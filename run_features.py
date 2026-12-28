import argparse
import csv
import sys
import time
from datetime import date
from pathlib import Path

import duckdb

BASE_DIR = Path(__file__).resolve().parent
CARPETA_SQL = BASE_DIR / "sql"

# Archivos que crean vistas (se ejecutan primero y en este orden).
VISTAS = ["01_lineas_limpias", "03_features_rfm_tendencia"]

CONSULTAS = [
    ("02_reporte_limpieza", "Reporte de limpieza", None),
    ("04_exportar_features", "Variables por cliente (primeras 10 filas)", 10),
    ("05_validacion_features", "Validacion de las variables", None),
]


def parsear_argumentos() -> argparse.Namespace:
    lector = argparse.ArgumentParser(
        description="Genera las variables de cada cliente con SQL analitico."
    )
    lector.add_argument(
        "--input",
        type=Path,
        default=BASE_DIR / "data" / "raw" / "online_retail_II.csv",
        help="CSV generado por preparar_datos.py",
    )
    lector.add_argument(
        "--fecha-referencia",
        type=date.fromisoformat,
        default=date(2011, 12, 1),
        help="Fecha de corte (AAAA-MM-DD): solo se usa informacion anterior a ella",
    )
    lector.add_argument(
        "--results",
        type=Path,
        default=BASE_DIR / "results",
        help="Carpeta donde se guardan los CSV de resultados",
    )
    return lector.parse_args()


def leer_sql(nombre: str) -> str:
    """Lee un archivo SQL y descarta todo lo que haya despues del ultimo punto y coma."""
    texto = (CARPETA_SQL / f"{nombre}.sql").read_text(encoding="utf-8")
    return texto[: texto.rindex(";") + 1]


def imprimir_tabla(columnas, filas, maximo=None) -> None:
    """Imprime una tabla alineada en la terminal."""
    mostradas = filas if maximo is None else filas[:maximo]
    textos = [[("" if v is None else str(v)) for v in fila] for fila in mostradas]
    anchos = [
        max(len(columnas[i]), *(len(f[i]) for f in textos)) if textos else len(columnas[i])
        for i in range(len(columnas))
    ]
    print("  ".join(c.ljust(anchos[i]) for i, c in enumerate(columnas)))
    print("  ".join("-" * a for a in anchos))
    for fila in textos:
        print("  ".join(v.ljust(anchos[i]) for i, v in enumerate(fila)))
    if maximo is not None and len(filas) > maximo:
        print(f"... ({len(filas) - maximo:,} filas mas en el CSV)")


def guardar_csv(ruta: Path, columnas, filas) -> None:
    ruta.parent.mkdir(parents=True, exist_ok=True)
    with ruta.open("w", newline="", encoding="utf-8") as archivo:
        escritor = csv.writer(archivo)
        escritor.writerow(columnas)
        escritor.writerows(filas)


def main() -> int:
    args = parsear_argumentos()

    if not args.input.exists():
        print(f"No se encontro el archivo: {args.input}")
        print("Ejecuta primero: python preparar_datos.py")
        return 1

    if args.fecha_referencia.day != 1:
        print("La fecha de referencia debe ser el dia 1 de un mes (para tener un ultimo mes completo).")
        return 1
    
    conexion = duckdb.connect(":memory:")
    conexion.execute("SET VARIABLE archivo = ?", [args.input.as_posix()])
    conexion.execute("SET VARIABLE fecha_referencia = ?", [args.fecha_referencia])
    print(f"Archivo: {args.input.name} | Fecha de referencia: {args.fecha_referencia}\n")

    tiempos = []
    try:
        for nombre in VISTAS:
            inicio = time.perf_counter()
            conexion.execute(leer_sql(nombre))
            tiempos.append((nombre, time.perf_counter() - inicio))

        for nombre, titulo, maximo in CONSULTAS:
            inicio = time.perf_counter()
            resultado = conexion.execute(leer_sql(nombre))
            columnas = [c[0] for c in resultado.description]
            filas = resultado.fetchall()
            tiempos.append((nombre, time.perf_counter() - inicio))

            print(f"=== {titulo} ===")
            imprimir_tabla(columnas, filas, maximo)
            guardar_csv(args.results / f"{nombre}.csv", columnas, filas)
            print()
    except duckdb.Error as error:
        print(f"Error de DuckDB: {error}")
        return 1

    print("=== Tiempos ===")
    for nombre, segundos in tiempos:
        print(f"{nombre}: {segundos * 1000:.0f} ms")
    return 0


if __name__ == "__main__":
    sys.exit(main())
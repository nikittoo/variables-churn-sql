# convierte el Excel en CSV

import argparse
import sys
from pathlib import Path

import pandas as pd

BASE_DIR = Path(__file__).resolve().parent

COLUMNAS = { #Traducciones
    "Invoice": "factura",
    "StockCode": "codigo_producto",
    "Description": "descripcion",
    "Quantity": "cantidad",
    "InvoiceDate": "fecha_factura",
    "Price": "precio_unitario",
    "Customer ID": "cliente_id",
    "Country": "pais",
}


def parsear_argumentos() -> argparse.Namespace:
    lector = argparse.ArgumentParser(
        description="Convierte el Excel de Online Retail II en un CSV unico."
    )
    lector.add_argument(
        "--input",
        type=Path,
        default=BASE_DIR / "data" / "raw" / "online_retail_II.xlsx",
        help="Archivo Excel de entrada",
    )
    lector.add_argument(
        "--output",
        type=Path,
        default=BASE_DIR / "data" / "raw" / "online_retail_II.csv",
        help="CSV de salida",
    )
    return lector.parse_args()


def a_texto(valor):
    """Devuelve el valor como texto limpio; los vacios quedan como None."""
    if pd.isna(valor) or valor == "":
        return None
    if isinstance(valor, float) and valor == int(valor):
        return str(int(valor))
    return str(valor)


def main() -> int:
    args = parsear_argumentos()

    if not args.input.exists():
        print(f"No se encontro el archivo: {args.input}")
        return 1

    print(f"Leyendo {args.input.name} (puede tardar un minuto)...")
    hojas = pd.read_excel(args.input, sheet_name=None, engine="calamine")

    partes = []
    for nombre_hoja, tabla in hojas.items():
        tabla = tabla.rename(columns=COLUMNAS)
        tabla["hoja"] = nombre_hoja
        print(f"  {nombre_hoja}: {len(tabla):,} filas")
        partes.append(tabla)
    datos = pd.concat(partes, ignore_index=True)

    for columna in ["factura", "codigo_producto", "descripcion", "pais"]:
        datos[columna] = datos[columna].map(a_texto)
    datos["cliente_id"] = pd.to_numeric(datos["cliente_id"], errors="coerce").astype("Int64")
    datos["fecha_factura"] = pd.to_datetime(datos["fecha_factura"])
    datos["cantidad"] = pd.to_numeric(datos["cantidad"])
    datos["precio_unitario"] = pd.to_numeric(datos["precio_unitario"])

    args.output.parent.mkdir(parents=True, exist_ok=True)
    datos.to_csv(args.output, index=False)
    print(f"Listo: {len(datos):,} filas guardadas en {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
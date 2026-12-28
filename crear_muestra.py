import argparse
import sys
from pathlib import Path

import pandas as pd

BASE_DIR = Path(__file__).resolve().parent


def parsear_argumentos() -> argparse.Namespace:
    lector = argparse.ArgumentParser(description="Crea una muestra pequena de online_retail_II.csv")
    lector.add_argument("--input", type=Path, default=BASE_DIR / "data" / "raw" / "online_retail_II.csv")
    lector.add_argument("--output", type=Path, default=BASE_DIR / "data" / "sample" / "online_retail_II_muestra.csv")
    lector.add_argument("--clientes", type=int, default=150, help="Cantidad de clientes a muestrear")
    lector.add_argument("--lineas-sin-cliente", type=int, default=500, help="Lineas sin cliente_id a incluir")
    lector.add_argument("--semilla", type=int, default=42)
    return lector.parse_args()


def main() -> int:
    args = parsear_argumentos()
    if not args.input.exists():
        print(f"No se encontro el archivo: {args.input}")
        print("Ejecuta primero: python preparar_datos.py")
        return 1

    datos = pd.read_csv(
        args.input,
        dtype={"factura": str, "codigo_producto": str, "descripcion": str, "pais": str, "hoja": str},
    )
    datos["cliente_id"] = datos["cliente_id"].astype("Int64")  # evita que se escriba como 15311.0

    clientes = datos["cliente_id"].dropna().unique()
    elegidos = pd.Series(clientes).sample(n=args.clientes, random_state=args.semilla)
    con_cliente = datos[datos["cliente_id"].isin(elegidos)]
    sin_cliente = datos[datos["cliente_id"].isna()].sample(n=args.lineas_sin_cliente, random_state=args.semilla)

    muestra = pd.concat([con_cliente, sin_cliente]).sort_index()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    muestra.to_csv(args.output, index=False)

    tamanio = args.output.stat().st_size / 1024
    print(f"Muestra guardada en {args.output} ({len(muestra):,} filas, {tamanio:,.0f} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
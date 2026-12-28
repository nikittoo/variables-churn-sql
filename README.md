# Variables de abandono (churn) con SQL analítico

Pipeline en **SQL (DuckDB)** que convierte ~1 millón de líneas de ventas de una tienda online en una tabla con **una fila por cliente** y variables listas para un modelo de predicción de abandono: Recency, Frequency, Monetary y tendencia de gasto.

El proyecto usa funciones de ventana (`LAG`, `AVG() OVER`, `COUNT() OVER`, `ROW_NUMBER`), una fecha de corte fija para no filtrar información del futuro, y un archivo de validación con 13 controles automáticos.

## Resultado

Con corte al **1/12/2011**, el pipeline genera 5.841 clientes en menos de un segundo (en mi equipo: la vista y la exportación suman menos de 0,5 s; el reporte de limpieza y la validación, unos pocos segundos más).

| cliente_id | recency_dias | frequency_pedidos | monetary_total | gasto_ultimo_mes | gasto_promedio_mensual_historico | trend_delta | meses_historial | dias_promedio_entre_pedidos |
|---|---|---|---|---|---|---|---|---|
| 12347 | 31 | 7 | 4696.71 | 0.0 | 361.29 | -361.29 | 13 | 60.8 |
| 12349 | 10 | 4 | 4428.69 | 1757.55 | 140.59 | 1616.96 | 19 | 190.3 |
| 12352 | 28 | 10 | 2849.84 | 311.73 | 211.51 | 100.22 | 12 | 39.6 |

Tabla completa: [`results/04_exportar_features.csv`](results/04_exportar_features.csv).

## Dataset

[Online Retail II](https://archive.ics.uci.edu/dataset/502/online+retail+ii) (UCI Machine Learning Repository, autor: Daqing Chen, licencia CC BY 4.0). Transacciones de una tienda online del Reino Unido entre el 1/12/2009 y el 9/12/2011: 1.067.371 líneas en dos hojas de Excel. Muchos clientes son mayoristas. Importes en libras (£).

El dataset **no está en el repo** (pesa ~44 MB en Excel y ~109 MB en CSV). Hay que descargarlo; la carpeta `data/sample/` trae una muestra para probar sin bajarlo.

## Variables

| Variable | Qué mide | Por qué sirve para predecir abandono |
|---|---|---|
| `recency_dias` | Días entre la última compra y la fecha de referencia | Un cliente que hace mucho que no compra tiene más probabilidad de haberse ido |
| `frequency_pedidos` | Cantidad de pedidos (facturas distintas) | Quien compró muchas veces está más enganchado que quien compró una sola vez |
| `monetary_total` | Gasto total en £ | Distingue a los clientes de más valor, donde perder uno cuesta más |
| `gasto_ultimo_mes` | Gasto en el último mes completo (noviembre de 2011) | Actividad más reciente |
| `gasto_promedio_mensual_historico` | Gasto mensual promedio desde la primera compra hasta octubre, contando los meses sin compras como 0 | Lo que el cliente gasta "normalmente" |
| `trend_delta` | `gasto_ultimo_mes` − promedio histórico | Si es negativo, el cliente gasta menos de lo habitual: señal temprana de abandono |
| `meses_historial` | Meses de antigüedad antes del último mes | Contexto para leer el promedio: con 1 mes de historia no es comparable a uno con 20 |
| `dias_promedio_entre_pedidos` | Días promedio entre un pedido y el siguiente | Ritmo habitual. Compararlo con `recency_dias` dice si el cliente ya pasó su ritmo normal |

Las variables no son un modelo ni una etiqueta de abandono: son el insumo para construirlo.

## Cómo se calculan (resumen)

1. **Limpieza** (`sql/01_lineas_limpias.sql`): vistas con las líneas válidas.
2. **Reporte de limpieza** (`sql/02_reporte_limpieza.sql`): cuántas filas se descartan y por qué.
3. **Variables** (`sql/03_features_rfm_tendencia.sql`): vista `features_cliente`, armada con una cadena de CTE:
   - `pedidos`: una fila por factura; **es el único lugar con filtro de período** (`fecha_factura < fecha_referencia`).
   - `LAG() OVER (PARTITION BY cliente_id ORDER BY fecha_pedido)`: días entre pedidos consecutivos.
   - Agregación `GROUP BY cliente_id`: Recency, Frequency, Monetary.
   - Calendario de meses (`generate_series`) cruzado con cada cliente mediante `LEFT JOIN` y `COALESCE(..., 0)`: los meses sin compras valen 0.
   - `AVG(CASE ...) OVER`, `COUNT(*) OVER` y `ROW_NUMBER() OVER (... ORDER BY mes DESC)`, todos con `PARTITION BY cliente_id`, para el promedio histórico y para ubicar el último mes.
4. **Exportación** (`sql/04_exportar_features.sql`) y **validación** (`sql/05_validacion_features.sql`).

## Decisiones de diseño

- **Fecha de referencia fija (2011-12-01), no `CURRENT_DATE`.** El resultado es reproducible y no cambia según el día en que se corra. Se puede cambiar con `--fecha-referencia`, pero tiene que ser el día 1 de un mes: así el "último mes" está completo.
- **Sin información del futuro.** Los datos terminan el 9/12/2011. Cortar el 1/12 deja afuera esas 9 jornadas incompletas, y ninguna variable usa compras posteriores al corte. Los 28 clientes que compran por primera vez recién en diciembre quedan fuera: a la fecha de referencia todavía no existían.
- **Valores nulos.**
  - Un mes sin compras vale **0**, no `NULL`, para que el promedio histórico lo cuente.
  - Si el cliente no tiene historial previo (compró por primera vez en el último mes), el promedio histórico es 0 (`COALESCE`) y `meses_historial` vale 0, para que se pueda distinguir.
  - `dias_promedio_entre_pedidos` **queda en `NULL`** para los 1.643 clientes de un solo pedido. Poner 0 diría "compra todos los días", lo contrario de la realidad. Es el único `NULL` de la tabla.
- **Solape entre hojas.** Las dos hojas del Excel se pisan del 1 al 9 de diciembre de 2010, con 22.523 filas idénticas. Se usa la hoja 2009-2010 solo hasta el 30/11/2010 y la hoja 2010-2011 completa, para no contar dos veces.
- **Líneas descartadas** (conteos en `results/02_reporte_limpieza.csv`; una misma línea puede cumplir más de una regla):

  | Regla | Líneas |
  |---|---|
  | Sin `cliente_id` | 235.287 |
  | Cantidad ≤ 0 (devoluciones) | 22.557 |
  | Precio ≤ 0 | 6.029 |
  | Cancelaciones (factura con prefijo `C`) | 19.165 |
  | Ajustes contables (prefijo `A`) | 6 |
  | Códigos administrativos o de prueba (`ADJUST`, `BANK CHARGES`, `TEST001`, etc.) | 187 |

  Quedan **790.969 líneas limpias**, de **5.869 clientes** y **36.894 facturas**.
- **Fecha del pedido = la primera hora de la factura.** 64 facturas tienen líneas con horas distintas.
- **Devoluciones y cancelaciones se excluyen**, no se restan del gasto. Es una simplificación: el gasto es bruto.

## Qué muestran los datos (a la fecha de corte)

- 4.178 clientes (71,5 %) no compraron en noviembre de 2011; 1.663 sí. La mediana de `gasto_ultimo_mes` es 0: es el comportamiento normal de este negocio, no un error.
- 191 clientes compraron por primera vez en el último mes (`meses_historial = 0`); su `trend_delta` es igual a su gasto de noviembre.
- 2.392 clientes (41 %) llevan más de 180 días sin comprar.
- Mediana de pedidos: 3. Mediana de gasto total: £855,97.
- El 10 % de los clientes que más gastan concentra el 63,5 % del importe, y el máximo es £569.501,50 (un mayorista).
- 4.418 clientes tienen `trend_delta` negativo.

## Validación

`sql/05_validacion_features.sql` ejecuta 13 controles y marca `OK` o `FALLA`: cantidad de clientes contra el cálculo directo desde las líneas limpias, sin duplicados, sin `NULL` inesperados, rangos lógicos, coherencia interna (gasto total = promedio histórico × meses + último mes; `trend_delta` = resta) y que los totales de pedidos e importe coincidan con las líneas limpias. Los 13 dan `OK` tanto con el dataset completo como con la muestra.

Además comparé a mano las variables contra un cálculo independiente en Pandas: coinciden exactamente en las 8 columnas.

## Cómo ejecutarlo

Requisitos: Python 3.10 o superior.

```bash
python -m venv .venv
.venv\Scripts\activate          # en Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt
```

**Con el dataset completo:**

1. Descargar `online_retail_II.xlsx` desde [UCI](https://archive.ics.uci.edu/dataset/502/online+retail+ii) y dejarlo en `data/raw/`.
2. Convertirlo a CSV y correr el pipeline:

```bash
python preparar_datos.py
python run_features.py
```

**Solo con la muestra** (150 clientes, ~2,7 MB, incluida en el repo):

```bash
python run_features.py --input data/sample/online_retail_II_muestra.csv --results results/muestra
```

Opciones de `run_features.py`: `--input`, `--fecha-referencia AAAA-MM-DD` (día 1 de un mes) y `--results`. La muestra se puede regenerar con `python crear_muestra.py` (semilla fija).

## Estructura

```text
.
├── sql/
│   ├── 01_lineas_limpias.sql        # vistas con las líneas válidas
│   ├── 02_reporte_limpieza.sql      # cuántas filas se descartan y por qué
│   ├── 03_features_rfm_tendencia.sql # vista features_cliente (consulta principal)
│   ├── 04_exportar_features.sql     # tabla final ordenada
│   └── 05_validacion_features.sql   # 13 controles de calidad
├── data/
│   ├── raw/                         # dataset completo (no versionado)
│   └── sample/                      # muestra para probar
├── results/                         # CSV generados (corrida completa)
│   └── muestra/                     # CSV de la corrida con la muestra
├── preparar_datos.py                # xlsx -> csv
├── run_features.py                  # ejecuta los SQL y guarda resultados
├── crear_muestra.py                 # genera la muestra
└── requirements.txt
```

## Limitaciones

- **No hay etiqueta de abandono.** Este proyecto construye las variables, no define ni predice quién abandona. Un siguiente paso natural sería definir la etiqueta (por ejemplo, "no compra en los próximos 90 días") con un corte más temprano y entrenar un modelo. Hoy solo hay 9 días de datos después de la fecha de corte, así que no alcanzan.
- **Un solo mes contra un promedio histórico** mezcla estacionalidad: noviembre es temporada alta en una tienda de regalos, así que el `trend_delta` de muchos clientes está inflado o deprimido por la época del año.
- **Mayoristas y valores extremos.** Pocos clientes concentran gran parte del importe; para un modelo habría que tratar los outliers.
- **Gasto bruto:** no descuenta devoluciones ni cancelaciones.
- **Un único dataset y un solo comercio**, en libras: las conclusiones no se generalizan.
- **Portabilidad.** Las partes propias de DuckDB son `read_csv`, `getvariable` y los archivos que dependen de ellas. El resto usa funciones de ventana, CTE y `generate_series`, que también existen en PostgreSQL, pero **no lo probé en otros motores**.

## Autor

Nicolás — [github.com/nikittoo](https://github.com/nikittoo)
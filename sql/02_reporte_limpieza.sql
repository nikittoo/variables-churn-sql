-- 02_reporte_limpieza.sql
-- Cuantas filas afecta cada regla de limpieza. Las reglas no son excluyentes:
-- una misma fila puede incumplir mas de una, por eso los descartes no suman el total.

WITH conteos AS (
    SELECT
        COUNT(*)                                                    AS total,
        COUNT(*) FILTER (WHERE cliente_id IS NULL)                  AS sin_cliente,
        COUNT(*) FILTER (WHERE cantidad <= 0)                       AS cantidad_no_positiva,
        COUNT(*) FILTER (WHERE precio_unitario <= 0)                AS precio_no_positivo,
        COUNT(*) FILTER (WHERE factura LIKE 'C%')                   AS cancelaciones,
        COUNT(*) FILTER (WHERE factura LIKE 'A%')                   AS ajustes_contables,
        COUNT(*) FILTER (WHERE codigo_producto IN
            ('ADJUST', 'ADJUST2', 'BANK CHARGES', 'TEST001', 'TEST002')) AS codigos_administrativos
    FROM lineas_sin_solape
)
SELECT 1 AS orden, 'Filas en el CSV (ambas hojas)' AS concepto,
       (SELECT COUNT(*) FROM read_csv(getvariable('archivo'), header = true)) AS filas
UNION ALL SELECT 2, 'Filas tras quitar el solape de hojas',    total                  FROM conteos
UNION ALL SELECT 3, '  con cliente_id vacio',                   sin_cliente            FROM conteos
UNION ALL SELECT 4, '  con cantidad menor o igual a 0',         cantidad_no_positiva   FROM conteos
UNION ALL SELECT 5, '  con precio menor o igual a 0',           precio_no_positivo     FROM conteos
UNION ALL SELECT 6, '  cancelaciones (factura con prefijo C)',  cancelaciones          FROM conteos
UNION ALL SELECT 7, '  ajustes contables (prefijo A)',          ajustes_contables      FROM conteos
UNION ALL SELECT 8, '  codigos administrativos o de prueba',    codigos_administrativos FROM conteos
UNION ALL SELECT 9, 'Filas limpias (cumplen todas las reglas)', (SELECT COUNT(*) FROM lineas_limpias)
UNION ALL SELECT 10, 'Clientes distintos en las filas limpias', (SELECT COUNT(DISTINCT cliente_id) FROM lineas_limpias)
UNION ALL SELECT 11, 'Facturas distintas en las filas limpias', (SELECT COUNT(DISTINCT factura) FROM lineas_limpias)
ORDER BY orden;
-- 05_validacion_features.sql
-- Controles de calidad sobre la vista `features_cliente`.
-- Cada fila compara un resultado con lo esperado; la columna `estado` dice OK o FALLA.

WITH parametros AS (
    SELECT CAST(getvariable('fecha_referencia') AS DATE) AS fecha_referencia
),

-- Totales calculados directo desde las lineas limpias, sin pasar por la tabla de variables.
referencia AS (
    SELECT
        COUNT(DISTINCT l.cliente_id) AS clientes,
        COUNT(DISTINCT l.factura)    AS facturas,
        SUM(l.importe)               AS importe_total
    FROM lineas_limpias AS l
    CROSS JOIN parametros AS p
    WHERE l.fecha_factura < p.fecha_referencia
),

controles AS (
    SELECT 1 AS orden, 'Clientes en la tabla = clientes con compras antes del corte' AS control,
           (SELECT COUNT(*) FROM features_cliente) AS resultado,
           (SELECT clientes FROM referencia)        AS esperado
    UNION ALL
    SELECT 2, 'Filas con cliente_id repetido',
           (SELECT COUNT(*) - COUNT(DISTINCT cliente_id) FROM features_cliente), 0
    UNION ALL
    SELECT 3, 'Valores NULL en las columnas que no admiten NULL',
           (SELECT COUNT(*) FILTER (WHERE cliente_id IS NULL OR recency_dias IS NULL
                                       OR frequency_pedidos IS NULL OR monetary_total IS NULL
                                       OR gasto_ultimo_mes IS NULL OR gasto_promedio_mensual_historico IS NULL
                                       OR trend_delta IS NULL OR meses_historial IS NULL)
            FROM features_cliente), 0
    UNION ALL
    SELECT 4, 'Clientes de un solo pedido sin dias_promedio_entre_pedidos (debe ser 0 de diferencia)',
           (SELECT COUNT(*) FILTER (WHERE dias_promedio_entre_pedidos IS NULL) FROM features_cliente)
         - (SELECT COUNT(*) FILTER (WHERE frequency_pedidos = 1) FROM features_cliente), 0
    UNION ALL
    SELECT 5, 'Clientes con recency_dias menor a 1',
           (SELECT COUNT(*) FILTER (WHERE recency_dias < 1) FROM features_cliente), 0
    UNION ALL
    SELECT 6, 'Clientes con frequency_pedidos menor a 1',
           (SELECT COUNT(*) FILTER (WHERE frequency_pedidos < 1) FROM features_cliente), 0
    UNION ALL
    SELECT 7, 'Clientes con monetary_total menor o igual a 0',
           (SELECT COUNT(*) FILTER (WHERE monetary_total <= 0) FROM features_cliente), 0
    UNION ALL
    SELECT 8, 'Clientes con gasto_ultimo_mes negativo',
           (SELECT COUNT(*) FILTER (WHERE gasto_ultimo_mes < 0) FROM features_cliente), 0
    UNION ALL
    SELECT 9, 'Gasto total distinto de (promedio historico x meses + ultimo mes), tolerancia 0.5',
           (SELECT COUNT(*) FILTER (WHERE ABS(monetary_total
                    - (gasto_promedio_mensual_historico * meses_historial + gasto_ultimo_mes)) > 0.5)
            FROM features_cliente), 0
    UNION ALL
    SELECT 10, 'trend_delta distinto de (ultimo mes - promedio historico), tolerancia 0.02',
           (SELECT COUNT(*) FILTER (WHERE ABS(trend_delta
                    - (gasto_ultimo_mes - gasto_promedio_mensual_historico)) > 0.02)
            FROM features_cliente), 0
    UNION ALL
    SELECT 11, 'Compro en el ultimo mes pero recency_dias es mayor a 30 (o al reves)',
           (SELECT COUNT(*) FILTER (WHERE (gasto_ultimo_mes > 0 AND recency_dias > 30)
                                       OR (gasto_ultimo_mes = 0 AND recency_dias <= 30))
            FROM features_cliente), 0
    UNION ALL
    SELECT 12, 'Pedidos: suma de frequency_pedidos menos facturas distintas',
           (SELECT SUM(frequency_pedidos) FROM features_cliente) - (SELECT facturas FROM referencia), 0
    UNION ALL
    SELECT 13, 'Importe: suma de monetary_total menos importe total (tolerancia 1.0)',
           CAST(ROUND((SELECT SUM(monetary_total) FROM features_cliente) - (SELECT importe_total FROM referencia), 0) AS BIGINT), 0
)

SELECT
    orden,
    control,
    resultado,
    esperado,
    CASE
        WHEN orden = 13 AND ABS(resultado) <= 1 THEN 'OK'
        WHEN resultado = esperado               THEN 'OK'
        ELSE 'FALLA'
    END AS estado
FROM controles
ORDER BY orden;
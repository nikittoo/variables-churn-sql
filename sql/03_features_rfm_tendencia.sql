CREATE OR REPLACE VIEW features_cliente AS
WITH parametros AS (
    SELECT
        CAST(getvariable('fecha_referencia') AS DATE)                                   AS fecha_referencia,
        CAST(CAST(getvariable('fecha_referencia') AS DATE) - INTERVAL '1 month' AS DATE) AS inicio_ultimo_mes
),

-- Una fila por factura. Una factura puede tener horas distintas entre sus lineas:
-- se toma la primera como fecha del pedido.
pedidos AS (
    SELECT
        l.cliente_id,
        l.factura,
        MIN(l.fecha_factura) AS fecha_pedido,
        SUM(l.importe)       AS importe_pedido
    FROM lineas_limpias AS l
    CROSS JOIN parametros AS p
    WHERE l.fecha_factura < p.fecha_referencia
    GROUP BY l.cliente_id, l.factura
),

-- Funcion de ventana LAG: dias entre cada pedido y el anterior del mismo cliente.
pedidos_con_intervalo AS (
    SELECT
        cliente_id,
        factura,
        fecha_pedido,
        importe_pedido,
        CAST(fecha_pedido AS DATE)
            - CAST(LAG(fecha_pedido) OVER (
                  PARTITION BY cliente_id
                  ORDER BY fecha_pedido, factura
              ) AS DATE) AS dias_desde_pedido_anterior
    FROM pedidos
),

-- Recency, Frequency y Monetary por cliente.
metricas_rfm AS (
    SELECT
        cliente_id,
        MAX(fecha_pedido)                AS ultima_compra,
        COUNT(DISTINCT factura)          AS frequency_pedidos,
        SUM(importe_pedido)              AS monetary_total,
        AVG(dias_desde_pedido_anterior)  AS dias_promedio_entre_pedidos
    FROM pedidos_con_intervalo
    GROUP BY cliente_id
),

-- Gasto de cada cliente en cada mes en que compro.
gasto_mensual AS (
    SELECT
        cliente_id,
        CAST(DATE_TRUNC('month', fecha_pedido) AS DATE) AS mes,
        SUM(importe_pedido)                             AS gasto_mes
    FROM pedidos
    GROUP BY cliente_id, CAST(DATE_TRUNC('month', fecha_pedido) AS DATE)
),

primer_mes_cliente AS (
    SELECT cliente_id, MIN(mes) AS primer_mes
    FROM gasto_mensual
    GROUP BY cliente_id
),

-- Todos los meses calendario, desde el primero con datos hasta el ultimo mes completo.
calendario AS (
    SELECT CAST(mes AS DATE) AS mes
    FROM generate_series(
        (SELECT MIN(mes) FROM gasto_mensual),
        (SELECT inicio_ultimo_mes FROM parametros),
        INTERVAL '1 month'
    ) AS t(mes)
),

-- Cada cliente con todos los meses desde su primera compra: los meses sin compras
-- quedan con gasto 0 (no NULL), para que el promedio histórico los cuente.
gasto_mensual_completo AS (
    SELECT
        pm.cliente_id,
        c.mes,
        COALESCE(g.gasto_mes, 0) AS gasto_mes
    FROM primer_mes_cliente AS pm
    INNER JOIN calendario AS c
        ON c.mes >= pm.primer_mes
    LEFT JOIN gasto_mensual AS g
        ON g.cliente_id = pm.cliente_id
       AND g.mes = c.mes
),

-- Funciones de ventana por cliente (PARTITION BY cliente_id):
--   promedio historico = promedio de los meses anteriores al ultimo mes (sin incluirlo);
--   la fila con posicion 1 contando desde el final es el ultimo mes.
gasto_con_ventanas AS (
    SELECT
        g.cliente_id,
        g.mes,
        g.gasto_mes,
        AVG(CASE WHEN g.mes < p.inicio_ultimo_mes THEN g.gasto_mes END) OVER (
            PARTITION BY g.cliente_id
        ) AS gasto_promedio_historico,
        COUNT(*) OVER (
            PARTITION BY g.cliente_id
        ) AS meses_en_calendario,
        ROW_NUMBER() OVER (
            PARTITION BY g.cliente_id
            ORDER BY g.mes DESC
        ) AS posicion_desde_el_final
    FROM gasto_mensual_completo AS g
    CROSS JOIN parametros AS p
),

tendencia_cliente AS (
    SELECT
        cliente_id,
        gasto_mes                 AS gasto_ultimo_mes,
        gasto_promedio_historico,
        meses_en_calendario - 1   AS meses_historial
    FROM gasto_con_ventanas
    WHERE posicion_desde_el_final = 1
)

SELECT
    r.cliente_id,
    p.fecha_referencia - CAST(r.ultima_compra AS DATE)                              AS recency_dias,
    r.frequency_pedidos,
    ROUND(r.monetary_total, 2)                                                      AS monetary_total,
    ROUND(t.gasto_ultimo_mes, 2)                                                    AS gasto_ultimo_mes,
    ROUND(COALESCE(t.gasto_promedio_historico, 0), 2)                               AS gasto_promedio_mensual_historico,
    ROUND(t.gasto_ultimo_mes - COALESCE(t.gasto_promedio_historico, 0), 2)          AS trend_delta,
    t.meses_historial,
    ROUND(r.dias_promedio_entre_pedidos, 1)                                         AS dias_promedio_entre_pedidos
FROM metricas_rfm AS r
INNER JOIN tendencia_cliente AS t
    ON t.cliente_id = r.cliente_id
CROSS JOIN parametros AS p;
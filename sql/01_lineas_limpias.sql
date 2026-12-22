
CREATE OR REPLACE VIEW lineas_sin_solape AS
SELECT *
FROM read_csv(getvariable('archivo'), header = true)
WHERE (hoja = 'Year 2009-2010' AND fecha_factura < TIMESTAMP '2010-12-01 00:00:00')
   OR hoja = 'Year 2010-2011';

CREATE OR REPLACE VIEW lineas_limpias AS
SELECT
    factura,
    cliente_id,
    codigo_producto,
    fecha_factura,
    cantidad,
    precio_unitario,
    cantidad * precio_unitario AS importe
FROM lineas_sin_solape
WHERE cliente_id IS NOT NULL
  AND cantidad > 0
  AND precio_unitario > 0
  AND factura NOT LIKE 'C%'
  AND factura NOT LIKE 'A%'
  AND codigo_producto NOT IN ('ADJUST', 'ADJUST2', 'BANK CHARGES', 'TEST001', 'TEST002');
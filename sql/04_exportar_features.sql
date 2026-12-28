-- 04_exportar_features.sql
-- Devuelve la tabla final de variables (una fila por cliente) para guardarla en results/.

SELECT *
FROM features_cliente
ORDER BY cliente_id;
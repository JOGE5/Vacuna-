-- Lectura candidata para el esquema de feature/healthcare-operations.
-- Parámetros psql: first_day y last_day. La salida se limita a conteos agregados.
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;

SELECT
    v.fecha AS local_date,
    v.centro_id::text AS site_id,
    v.vacuna_id::text AS vaccine_id,
    count(*) AS applied_doses,
    max(confirmacion.creado_en) AS last_event_recorded_at,
    transaction_timestamp() AS extract_started_at,
    'partial' AS quality_status
FROM operaciones_privadas.operaciones_vacunacion AS confirmacion
JOIN public.vacunaciones AS v ON v.id = confirmacion.vacunacion_id
WHERE v.fecha BETWEEN :'first_day'::date AND :'last_day'::date
GROUP BY v.fecha, v.centro_id, v.vacuna_id
ORDER BY local_date, site_id, vaccine_id;

COMMIT;

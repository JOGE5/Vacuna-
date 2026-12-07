-- Preflight de captura sobre el esquema inicial. Solo devuelve agregados.
-- Parámetros psql: first_day, last_day y visible_at, con zona horaria explícita.
BEGIN TRANSACTION READ ONLY;

WITH visible AS (
    SELECT
        centro_id,
        vacuna_id,
        count(*) AS filas_en_rango,
        count(*) FILTER (WHERE creado_en <= :'visible_at'::timestamptz) AS visibles_al_corte,
        count(*) FILTER (WHERE creado_en > :'visible_at'::timestamptz) AS registradas_despues,
        count(DISTINCT fecha) FILTER (
            WHERE creado_en <= :'visible_at'::timestamptz
        ) AS dias_con_aplicaciones_visibles
    FROM public.vacunaciones
    WHERE fecha BETWEEN :'first_day'::date AND :'last_day'::date
    GROUP BY centro_id, vacuna_id
)
SELECT
    centro_id::text AS site_id,
    vacuna_id::text AS vaccine_id,
    filas_en_rango,
    visibles_al_corte,
    registradas_despues,
    dias_con_aplicaciones_visibles,
    :'last_day'::date - :'first_day'::date + 1 - dias_con_aplicaciones_visibles
        AS dias_sin_aplicaciones_visibles_o_sin_reporte
FROM visible
ORDER BY centro_id, vacuna_id;

COMMIT;

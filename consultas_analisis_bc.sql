-- =====================================================================
-- Zonas de Baja California con auge turístico/comercial y poca oferta
-- inmobiliaria. Motor: PostgreSQL.
--
-- Cada bloque empieza con "-- name: <nombre>". analisis.py usa ese
-- nombre para guardar el resultado en resultados/<nombre>.csv.
--
-- {tabla_precios} y {tabla_noticias} se reemplazan desde analisis.py.
-- Las columnas de esas dos tablas (cve_mun, precio, m2, tipo_inmueble,
-- fecha, titulo) son supuestas: ajústalas al confirmar la base.
-- =====================================================================


-- ---------------------------------------------------------------------
-- A. CALIDAD DE DATOS
-- ---------------------------------------------------------------------

-- name: a1_tipos_columnas
-- Tipo de dato de las columnas clave. fecha_alta y per_ocu son texto.
SELECT column_name, data_type
FROM information_schema.columns
WHERE table_name = 'denue_inegi_oficial'
  AND column_name IN ('clee', 'codigo_act', 'per_ocu', 'cve_mun',
                      'municipio', 'localidad', 'latitud', 'longitud', 'fecha_alta')
ORDER BY column_name;

-- name: a2_resumen_calidad
-- Registros totales, fechas sin año legible, clee vacías o repetidas
-- y coordenadas fuera de Baja California.
SELECT
  COUNT(*)                                                             AS total_registros,
  COUNT(*) FILTER (WHERE fecha_alta IS NULL OR TRIM(fecha_alta) = '')  AS fecha_vacia,
  COUNT(*) FILTER (WHERE substring(fecha_alta FROM '(\d{4})') IS NULL) AS fecha_sin_anio,
  COUNT(*) FILTER (WHERE clee IS NULL OR TRIM(clee) = '')              AS clee_vacia,
  COUNT(*) - COUNT(DISTINCT clee)
    - COUNT(*) FILTER (WHERE clee IS NULL)                             AS clee_repetidas,
  COUNT(*) FILTER (WHERE latitud IS NULL OR longitud IS NULL
                      OR latitud  NOT BETWEEN 28 AND 32.8
                      OR longitud NOT BETWEEN -117.2 AND -112.6)       AS coords_sospechosas
FROM denue_inegi_oficial;

-- name: a3_formatos_fecha
-- Muestra de cómo viene escrita fecha_alta.
SELECT fecha_alta, COUNT(*) AS registros
FROM denue_inegi_oficial
GROUP BY fecha_alta
ORDER BY registros DESC
LIMIT 20;

-- name: a4_valores_per_ocu
-- Rangos de personal ocupado tal como vienen en la tabla.
SELECT per_ocu, COUNT(*) AS registros
FROM denue_inegi_oficial
GROUP BY per_ocu
ORDER BY registros DESC;

-- name: a5_nombres_municipio
-- Un mismo cve_mun escrito con nombres distintos.
SELECT cve_mun,
       COUNT(DISTINCT municipio)            AS variantes,
       STRING_AGG(DISTINCT municipio, ' | ') AS nombres,
       COUNT(*)                             AS registros
FROM denue_inegi_oficial
GROUP BY cve_mun
ORDER BY cve_mun;

-- name: a6_altas_por_anio
-- Altas por año en todo el directorio. Un salto brusco en un solo año
-- puede venir de un levantamiento del INEGI y no de aperturas reales.
SELECT substring(fecha_alta FROM '(\d{4})')::int AS anio_alta,
       COUNT(*)                                  AS altas
FROM denue_inegi_oficial
GROUP BY 1
ORDER BY 1;


-- ---------------------------------------------------------------------
-- B. VISTA BASE
-- Un registro por establecimiento, año de alta como número, empleo
-- estimado (punto medio del rango) y giro clasificado por SCIAN.
-- ---------------------------------------------------------------------

-- name: b0_vista_base
CREATE OR REPLACE TEMP VIEW v_base AS
SELECT
  d.id,
  d.clee,
  d.cve_mun,
  d.municipio,
  d.cve_loc,
  d.localidad,
  d.codigo_act,
  d.nombre_act,
  d.latitud,
  d.longitud,
  substring(d.fecha_alta FROM '(\d{4})')::int AS anio_alta,
  CASE
    WHEN d.per_ocu ILIKE '0 a 5%'     THEN 3
    WHEN d.per_ocu ILIKE '6 a 10%'    THEN 8
    WHEN d.per_ocu ILIKE '11 a 30%'   THEN 20.5
    WHEN d.per_ocu ILIKE '31 a 50%'   THEN 40.5
    WHEN d.per_ocu ILIKE '51 a 100%'  THEN 75.5
    WHEN d.per_ocu ILIKE '101 a 250%' THEN 175.5
    WHEN d.per_ocu ILIKE '251%'       THEN 251
  END AS empleo_est,
  CASE
    WHEN d.codigo_act / 100 IN (7224, 7225) THEN 'Restaurantes y bares'
    WHEN d.codigo_act / 100 = 7211          THEN 'Hoteles'
    WHEN d.codigo_act = 312131              THEN 'Vinícolas'
    WHEN d.codigo_act / 100 IN (4632, 4633) THEN 'Ropa, calzado y accesorios'
    WHEN d.codigo_act / 100 IN (5311, 5312) THEN 'Inmobiliarias'
    WHEN d.codigo_act / 100 IN (2361, 2362) THEN 'Edificación'
  END AS giro,
  CASE
    WHEN d.codigo_act / 100 IN (7224, 7225, 7211, 4632, 4633)
      OR d.codigo_act = 312131              THEN 'turismo_comercio'
    WHEN d.codigo_act / 100 IN (5311, 5312, 2361, 2362)
                                            THEN 'oferta_inmobiliaria'
  END AS categoria
FROM (
  -- Un registro por clee; si clee viene vacía se conserva cada fila por su id
  SELECT DISTINCT ON (COALESCE(NULLIF(TRIM(clee), ''), id::text)) *
  FROM denue_inegi_oficial
  ORDER BY COALESCE(NULLIF(TRIM(clee), ''), id::text), id
) d;

-- name: b1_registros_tras_limpieza
SELECT COUNT(*)                                                   AS registros_unicos,
       COUNT(*) FILTER (WHERE categoria = 'turismo_comercio')     AS turismo_comercio,
       COUNT(*) FILTER (WHERE categoria = 'oferta_inmobiliaria')  AS oferta_inmobiliaria,
       MIN(anio_alta)                                             AS primer_anio,
       MAX(anio_alta)                                             AS ultimo_anio
FROM v_base;


-- ---------------------------------------------------------------------
-- C. HALLAZGOS
-- ---------------------------------------------------------------------

-- name: h1_volumen_por_municipio_giro
-- Hallazgo 1. Dónde está la actividad turística y comercial.
SELECT cve_mun, mode() WITHIN GROUP (ORDER BY municipio) AS municipio, giro,
       COUNT(*)        AS establecimientos,
       SUM(empleo_est) AS empleo_estimado
FROM v_base
WHERE categoria = 'turismo_comercio'
GROUP BY cve_mun, giro
ORDER BY cve_mun, establecimientos DESC;

-- name: h2_altas_por_anio_municipio
-- Hallazgo 2 (serie). Altas de negocios turísticos por año y municipio.
SELECT cve_mun, mode() WITHIN GROUP (ORDER BY municipio) AS municipio, anio_alta, COUNT(*) AS altas
FROM v_base
WHERE categoria = 'turismo_comercio' AND anio_alta IS NOT NULL
GROUP BY cve_mun, anio_alta
ORDER BY cve_mun, anio_alta;

-- name: h3_brecha_municipio
-- Hallazgos 2 y 3. Por municipio: volumen, % de altas desde {anio_corte}
-- y razón negocios turísticos / negocios inmobiliarios.
SELECT cve_mun,
       mode() WITHIN GROUP (ORDER BY municipio)                                                  AS municipio,
       COUNT(*) FILTER (WHERE categoria = 'turismo_comercio')          AS turismo,
       COUNT(*) FILTER (WHERE categoria = 'oferta_inmobiliaria')       AS inmobiliario,
       SUM(empleo_est) FILTER (WHERE categoria = 'turismo_comercio')   AS empleo_turismo,
       ROUND(100.0 * COUNT(*) FILTER (WHERE categoria = 'turismo_comercio'
                                        AND anio_alta >= {anio_corte})
             / NULLIF(COUNT(*) FILTER (WHERE categoria = 'turismo_comercio'), 0), 1)
                                                                       AS pct_recientes,
       ROUND(COUNT(*) FILTER (WHERE categoria = 'turismo_comercio')::numeric
             / NULLIF(COUNT(*) FILTER (WHERE categoria = 'oferta_inmobiliaria'), 0), 1)
                                                                       AS razon_turismo_inmob
FROM v_base
GROUP BY cve_mun
ORDER BY razon_turismo_inmob DESC NULLS FIRST;

-- name: h4_brecha_localidad
-- Hallazgo 4. La misma razón por localidad, solo localidades con al
-- menos {min_turismo_localidad} negocios turísticos.
SELECT municipio, localidad, turismo, inmobiliario, vinicolas,
       ROUND(turismo::numeric / NULLIF(inmobiliario, 0), 1) AS razon_turismo_inmob
FROM (
  SELECT cve_mun, cve_loc,
         mode() WITHIN GROUP (ORDER BY municipio)                                            AS municipio,
         mode() WITHIN GROUP (ORDER BY localidad)                                            AS localidad,
         COUNT(*) FILTER (WHERE categoria = 'turismo_comercio')    AS turismo,
         COUNT(*) FILTER (WHERE categoria = 'oferta_inmobiliaria') AS inmobiliario,
         COUNT(*) FILTER (WHERE giro = 'Vinícolas')                AS vinicolas
  FROM v_base
  GROUP BY cve_mun, cve_loc
) t
WHERE turismo >= {min_turismo_localidad}
ORDER BY razon_turismo_inmob DESC NULLS FIRST
LIMIT 30;

-- name: h5_cuadrantes
-- Hallazgo 5. Cada municipio contra la mediana estatal de crecimiento
-- (% de altas recientes) y de brecha (razón turismo/inmobiliario).
WITH m AS (
  SELECT cve_mun, mode() WITHIN GROUP (ORDER BY municipio) AS municipio,
         COUNT(*) FILTER (WHERE categoria = 'turismo_comercio')::numeric
           / NULLIF(COUNT(*) FILTER (WHERE categoria = 'oferta_inmobiliaria'), 0) AS razon,
         COUNT(*) FILTER (WHERE categoria = 'turismo_comercio'
                            AND anio_alta >= {anio_corte})::numeric
           / NULLIF(COUNT(*) FILTER (WHERE categoria = 'turismo_comercio'), 0)    AS crec
  FROM v_base
  GROUP BY cve_mun
), med AS (
  SELECT percentile_cont(0.5) WITHIN GROUP (ORDER BY razon) AS med_razon,
         percentile_cont(0.5) WITHIN GROUP (ORDER BY crec)  AS med_crec
  FROM m
)
SELECT m.cve_mun, m.municipio,
       ROUND(m.razon, 2)                     AS razon_turismo_inmob,
       ROUND(100 * m.crec, 1)                AS pct_recientes,
       ROUND(med.med_razon::numeric, 2)      AS mediana_razon,
       ROUND(100 * med.med_crec::numeric, 1) AS mediana_pct_recientes,
       CASE
         WHEN m.razon >= med.med_razon AND m.crec >= med.med_crec THEN 'Oportunidad alta'
         WHEN m.razon >= med.med_razon                           THEN 'Brecha sin auge'
         WHEN m.crec  >= med.med_crec                            THEN 'Auge ya atendido'
         ELSE 'Baja prioridad'
       END AS cuadrante
FROM m CROSS JOIN med
ORDER BY cuadrante, razon_turismo_inmob DESC;

-- name: h6_precios_vs_brecha
-- Hallazgo 6. Cruce con la tabla de precios por clave de municipio.
WITH brecha AS (
  SELECT cve_mun, mode() WITHIN GROUP (ORDER BY municipio) AS municipio,
         COUNT(*) FILTER (WHERE categoria = 'turismo_comercio') AS turismo
  FROM v_base
  GROUP BY cve_mun
), oferta AS (
  SELECT cve_mun,
         COUNT(*)                                                             AS anuncios,
         percentile_cont(0.5) WITHIN GROUP (ORDER BY precio)                  AS precio_mediano,
         percentile_cont(0.5) WITHIN GROUP (ORDER BY precio / NULLIF(m2, 0))  AS precio_m2_mediano
  FROM {tabla_precios}
  WHERE precio > 0
  GROUP BY cve_mun
)
SELECT b.cve_mun, b.municipio, b.turismo, o.anuncios,
       ROUND(b.turismo::numeric / NULLIF(o.anuncios, 0), 2) AS turismo_por_anuncio,
       ROUND(o.precio_mediano::numeric, 0)                  AS precio_mediano,
       ROUND(o.precio_m2_mediano::numeric, 0)               AS precio_m2_mediano
FROM brecha b
LEFT JOIN oferta o USING (cve_mun)
ORDER BY turismo_por_anuncio DESC NULLS FIRST;

-- name: h7_noticias_por_municipio
-- Hallazgo 7. Notas por municipio y año con palabras clave.
SELECT municipio,
       EXTRACT(YEAR FROM fecha)::int AS anio,
       COUNT(*) FILTER (WHERE titulo ILIKE ANY (ARRAY['%vivienda%', '%fraccionamiento%',
                                                      '%desarrollo inmobiliario%', '%oficinas%']))
                                     AS notas_inmobiliario,
       COUNT(*) FILTER (WHERE titulo ILIKE ANY (ARRAY['%vino%', '%viñedo%', '%vinícola%',
                                                      '%turis%', '%restaurante%', '%hotel%']))
                                     AS notas_turismo
FROM {tabla_noticias}
GROUP BY municipio, anio
ORDER BY municipio, anio;

BEGIN;

\echo 'Insert or update PACA areas from shapefiles'
-- Data previously inserted in table tmp_paca_areas_source

WITH
area_attribute_values AS (
    SELECT
        bat.id_type,
        sa.area_code,
        attr.key,
        jsonb_agg(DISTINCT attr.value ORDER BY attr.value) AS unique_values
    FROM public.tmp_paca_areas_source AS sa
        JOIN ref_geo.bib_areas_types AS bat
            ON bat.type_code = sa.type_code
        CROSS JOIN LATERAL jsonb_each(sa.additional_data) AS attr
    GROUP BY bat.id_type, sa.area_code, attr.key
),
area_additional_data AS (
    SELECT
        id_type,
        area_code,
        jsonb_object_agg(
            key,
            CASE
                WHEN jsonb_array_length(unique_values) = 1 THEN unique_values -> 0
                ELSE unique_values
            END
        ) AS additional_data
    FROM area_attribute_values
    GROUP BY id_type, area_code
),
areas AS (
    SELECT
        bat.id_type,
        sa.area_code,
        MIN(sa.area_name) AS area_name,
        string_agg(DISTINCT NULLIF(sa.source, ''), ', ' ORDER BY NULLIF(sa.source, '')) AS source,
        COALESCE(aad.additional_data, '{}'::jsonb) AS additional_data,
        ST_Multi(ST_CollectionExtract(ST_UnaryUnion(ST_Collect(sa.geom)), 3)) AS geom
    FROM public.tmp_paca_areas_source AS sa
        JOIN ref_geo.bib_areas_types AS bat
            ON bat.type_code = sa.type_code
        LEFT JOIN area_additional_data AS aad
            ON aad.id_type = bat.id_type
            AND aad.area_code IS NOT DISTINCT FROM sa.area_code
    GROUP BY bat.id_type, sa.area_code, aad.additional_data
)
INSERT INTO ref_geo.l_areas (
    id_type,
    area_name,
    area_code,
    geom,
    centroid,
    geom_4326,
    "enable",
    source,
    additional_data
)
    SELECT
        id_type,
        area_name,
        area_code,
        geom,
        ST_Centroid(geom),
        ST_Transform(geom, 4326),
        TRUE,
        source,
        additional_data
    FROM areas
ON CONFLICT ON CONSTRAINT unique_id_type_area_code DO UPDATE
SET
    area_name = EXCLUDED.area_name,
    geom = EXCLUDED.geom,
    centroid = EXCLUDED.centroid,
    geom_4326 = EXCLUDED.geom_4326,
    "enable" = EXCLUDED."enable",
    source = COALESCE(EXCLUDED.source, ref_geo.l_areas.source),
    additional_data = COALESCE(ref_geo.l_areas.additional_data, '{}'::jsonb) || EXCLUDED.additional_data
WHERE
    ref_geo.l_areas.area_name IS DISTINCT FROM EXCLUDED.area_name
    OR public.ST_AsEWKB(ref_geo.l_areas.geom) IS DISTINCT FROM public.ST_AsEWKB(EXCLUDED.geom)
    OR public.ST_AsEWKB(ref_geo.l_areas.centroid) IS DISTINCT FROM public.ST_AsEWKB(EXCLUDED.centroid)
    OR public.ST_AsEWKB(ref_geo.l_areas.geom_4326) IS DISTINCT FROM public.ST_AsEWKB(EXCLUDED.geom_4326)
    OR ref_geo.l_areas."enable" IS DISTINCT FROM EXCLUDED."enable"
    OR ref_geo.l_areas.source IS DISTINCT FROM COALESCE(EXCLUDED.source, ref_geo.l_areas.source)
    OR COALESCE(ref_geo.l_areas.additional_data, '{}'::jsonb)
        IS DISTINCT FROM COALESCE(ref_geo.l_areas.additional_data, '{}'::jsonb) || EXCLUDED.additional_data;

COMMIT;
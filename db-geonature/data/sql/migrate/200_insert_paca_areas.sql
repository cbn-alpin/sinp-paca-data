BEGIN;

-- TODO: exract this code to execte it after bib insert

\echo 'Add the missing ENS area type'
SELECT setval(
    pg_get_serial_sequence('ref_geo.bib_areas_types', 'id_type'),
    COALESCE(MAX(id_type), 1),
    MAX(id_type) IS NOT NULL
)
FROM ref_geo.bib_areas_types;

INSERT INTO ref_geo.bib_areas_types (type_name, type_code)
    SELECT 'Espaces Naturels Sensibles', 'ENS'
    WHERE NOT EXISTS (
        SELECT 1
        FROM ref_geo.bib_areas_types
        WHERE type_code = 'ENS'
    );

INSERT INTO ref_geo.bib_areas_types (type_name, type_code)
    SELECT 'Établissement public de coopération intercommunale', 'EPCI'
    WHERE NOT EXISTS (
        SELECT 1
        FROM ref_geo.bib_areas_types
        WHERE type_code = 'EPCI'
    );

\echo 'Insert or update PACA areas from shapefiles'
-- TODO pour EPCI: champ "nature" qui précise le type de'EPCI : est ce q'uon crée 1 type par nature ?
CREATE TEMP TABLE tmp_paca_areas_source ON COMMIT DROP AS
    SELECT 'APB' AS type_code, nom AS area_name, id_mnhn::text AS area_code, geom
    FROM public.tmp_paca_areas_en_apb
    UNION ALL
    SELECT 'ENS', nom, id::bigint::text, geom FROM public.tmp_paca_areas_en_ens
    UNION ALL
    SELECT 'SIC', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_n2000_sic
    UNION ALL
    SELECT 'ZPS', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_n2000_zps
    UNION ALL
    SELECT 'AA', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_pn_aire_adhesion
    UNION ALL
    SELECT 'PNR', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_pnr
    UNION ALL
    SELECT 'ZC', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_pn_zone_coeur
    UNION ALL
    SELECT 'RBIOL', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_rbd
    UNION ALL
    SELECT 'RBIOL', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_rbi
    UNION ALL
    SELECT 'RBIOS', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_rb_zc
    UNION ALL
    SELECT 'RBIOS', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_rb_zt
    UNION ALL
    SELECT 'RBIOS', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_rb_ztamp
    UNION ALL
    SELECT 'RIPN', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_ripn
    UNION ALL
    SELECT 'RNCFS', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_rncfs
    UNION ALL
    SELECT 'RNN', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_rnn
    UNION ALL
    SELECT 'RNR', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_rnr
    UNION ALL
    SELECT 'SCEN', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_sites_cen
    UNION ALL
    SELECT 'SCEN', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_sites_cen_geres
    UNION ALL
    SELECT 'SCL', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_sites_cl
    UNION ALL
    SELECT 'SRAM', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_sites_ramsar
    UNION ALL
    SELECT 'ZNIEFF1', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_znieff1
    UNION ALL
    SELECT 'ZNIEFF1', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_znieff1_mer
    UNION ALL
    SELECT 'ZNIEFF2', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_znieff2
    UNION ALL
    SELECT 'ZNIEFF2', nom, id_mnhn::text, geom FROM public.tmp_paca_areas_en_znieff2_mer
    UNION ALL
    SELECT 'COM', nom_offici, code_insee::text, geom FROM public.tmp_paca_areas_ign_communes
    UNION ALL
    SELECT 'DEP', nom_dep, insee_dep::text, geom FROM public.tmp_paca_areas_ign_departements
    UNION ALL
    SELECT 'EPCI', nom, code_siren::text, geom FROM public.tmp_paca_areas_ign_epci
    UNION ALL
    SELECT 'SINP', nom, insee_reg::text, geom FROM public.tmp_paca_areas_ign_regions
;

-- DO $$
-- DECLARE
--     missing_area_types text;
--     invalid_area_count bigint;
-- BEGIN
--     SELECT string_agg(DISTINCT sa.type_code, ', ')
--     INTO missing_area_types
--     FROM tmp_paca_areas_source AS sa
--         LEFT JOIN ref_geo.bib_areas_types AS bat
--             ON bat.type_code = sa.type_code
--     WHERE bat.id_type IS NULL;

--     IF missing_area_types IS NOT NULL THEN
--         RAISE EXCEPTION 'Missing area type codes for PACA shapefiles: %', missing_area_types;
--     END IF;

--     SELECT COUNT(*)
--     INTO invalid_area_count
--     FROM tmp_paca_areas_source
--     WHERE NULLIF(BTRIM(area_code), '') IS NULL
--         OR NULLIF(BTRIM(area_name), '') IS NULL
--         OR geom IS NULL
--         OR NOT ST_IsValid(geom);

--     IF invalid_area_count > 0 THEN
--         RAISE EXCEPTION '% PACA shapefile features have empty required attributes, null geometry, or invalid geometry',
--             invalid_area_count;
--     END IF;
-- END $$;

WITH
areas AS (
    SELECT
        bat.id_type,
        sa.area_code,
        MIN(sa.area_name) AS area_name,
        ST_Multi(ST_CollectionExtract(ST_UnaryUnion(ST_Collect(sa.geom)), 3)) AS geom
    FROM tmp_paca_areas_source AS sa
        JOIN ref_geo.bib_areas_types AS bat
            ON bat.type_code = sa.type_code
    GROUP BY bat.id_type, sa.area_code
)
INSERT INTO ref_geo.l_areas (
    id_type,
    area_name,
    area_code,
    geom,
    centroid,
    geom_4326,
    "enable"
)
    SELECT
        id_type,
        area_name,
        area_code,
        geom,
        ST_Centroid(geom),
        ST_Transform(geom, 4326),
        TRUE
    FROM areas;

\echo 'Drop PACA shapefile staging tables'
DROP TABLE
    public.tmp_paca_areas_en_apb,
    public.tmp_paca_areas_en_ens,
    public.tmp_paca_areas_en_n2000_sic,
    public.tmp_paca_areas_en_n2000_zps,
    public.tmp_paca_areas_en_pn_aire_adhesion,
    public.tmp_paca_areas_en_pnr,
    public.tmp_paca_areas_en_pn_zone_coeur,
    public.tmp_paca_areas_en_rbd,
    public.tmp_paca_areas_en_rbi,
    public.tmp_paca_areas_en_rb_zc,
    public.tmp_paca_areas_en_rb_zt,
    public.tmp_paca_areas_en_rb_ztamp,
    public.tmp_paca_areas_en_ripn,
    public.tmp_paca_areas_en_rncfs,
    public.tmp_paca_areas_en_rnn,
    public.tmp_paca_areas_en_rnr,
    public.tmp_paca_areas_en_sites_cen,
    public.tmp_paca_areas_en_sites_cen_geres,
    public.tmp_paca_areas_en_sites_cl,
    public.tmp_paca_areas_en_sites_ramsar,
    public.tmp_paca_areas_en_znieff1,
    public.tmp_paca_areas_en_znieff1_mer,
    public.tmp_paca_areas_en_znieff2,
    public.tmp_paca_areas_en_znieff2_mer,
    public.tmp_paca_areas_ign_communes,
    public.tmp_paca_areas_ign_departements,
    public.tmp_paca_areas_ign_epci,
    public.tmp_paca_areas_ign_regions;

COMMIT;
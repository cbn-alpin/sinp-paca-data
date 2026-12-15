-- Add PACA protected areas and inventories from INPN layers to ref_geo.l_areas
-- Load the layers first with shp2pgsql into the tmp_areas schema, see README.md.
-- The trigger tri_insert_cor_area_synthese fills gn_synthese.cor_area_synthese with the new areas.
-- Not loaded: en_ens and en_sites_cen_geres have no area type, ign_communes and ign_departements are already in ref_geo,
-- ign_epci and ign_regions have no area type.

-- Enable timing
\timing

BEGIN;


\echo '----------------------------------------------------------------------------'
\echo 'Insert protected areas and inventories into ref_geo.l_areas'
INSERT INTO ref_geo.l_areas (
    id_type,
    area_code,
    area_name,
    geom,
    centroid,
    source,
    "enable"
)
    WITH areas AS (
        SELECT 'PNR' AS type_code, id_mnhn, nom, geom FROM tmp_areas.en_pnr
        UNION ALL SELECT 'ZC', id_mnhn, nom, geom FROM tmp_areas.en_pn_zone_coeur
        UNION ALL SELECT 'AA', id_mnhn, nom, geom FROM tmp_areas.en_pn_aire_adhesion
        UNION ALL SELECT 'RIPN', id_mnhn, nom, geom FROM tmp_areas.en_ripn
        UNION ALL SELECT 'APB', id_mnhn, nom, geom FROM tmp_areas.en_apb
        UNION ALL SELECT 'RNN', id_mnhn, nom, geom FROM tmp_areas.en_rnn
        UNION ALL SELECT 'RNR', id_mnhn, nom, geom FROM tmp_areas.en_rnr
        UNION ALL SELECT 'RNCFS', id_mnhn, nom, geom FROM tmp_areas.en_rncfs
        UNION ALL SELECT 'RBIOL', id_mnhn, nom, geom FROM tmp_areas.en_rbd
        UNION ALL SELECT 'RBIOL', id_mnhn, nom, geom FROM tmp_areas.en_rbi
        UNION ALL SELECT 'RBIOS', id_mnhn, nom, geom FROM tmp_areas.en_rb_zc
        UNION ALL SELECT 'RBIOS', id_mnhn, nom, geom FROM tmp_areas.en_rb_zt
        UNION ALL SELECT 'RBIOS', id_mnhn, nom, geom FROM tmp_areas.en_rb_ztamp
        UNION ALL SELECT 'SIC', id_mnhn, nom, geom FROM tmp_areas.en_n2000_sic
        UNION ALL SELECT 'ZPS', id_mnhn, nom, geom FROM tmp_areas.en_n2000_zps
        UNION ALL SELECT 'ZNIEFF1', id_mnhn, nom, geom FROM tmp_areas.en_znieff1
        UNION ALL SELECT 'ZNIEFF1', id_mnhn, nom, geom FROM tmp_areas.en_znieff1_mer
        UNION ALL SELECT 'ZNIEFF2', id_mnhn, nom, geom FROM tmp_areas.en_znieff2
        UNION ALL SELECT 'ZNIEFF2', id_mnhn, nom, geom FROM tmp_areas.en_znieff2_mer
        UNION ALL SELECT 'SCEN', id_mnhn, nom, geom FROM tmp_areas.en_sites_cen
        UNION ALL SELECT 'SCL', id_mnhn, nom, geom FROM tmp_areas.en_sites_cl
        UNION ALL SELECT 'SRAM', id_mnhn, nom, geom FROM tmp_areas.en_sites_ramsar
    ),
    -- Fix invalid polygons before the cor_area_synthese trigger uses them, l_areas needs MULTIPOLYGON.
    valid_areas AS (
        SELECT type_code, id_mnhn, nom, st_multi(st_collectionextract(st_makevalid(geom), 3)) AS geom
        FROM areas
    )
    SELECT
        ref_geo.get_id_area_type(a.type_code),
        a.id_mnhn,
        a.nom,
        a.geom,
        st_centroid(a.geom),
        'INPN',
        TRUE
    FROM valid_areas AS a
    WHERE NOT EXISTS (
        SELECT 'X'
        FROM ref_geo.l_areas AS la
        WHERE la.area_code = a.id_mnhn
            AND la.id_type = ref_geo.get_id_area_type(a.type_code)
    ) ;


\echo '----------------------------------------------------------------------------'
\echo 'COMMIT if all is ok:'
COMMIT;

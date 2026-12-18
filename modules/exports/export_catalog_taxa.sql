-- Regional catalogue of taxa, one line per taxon with its status and its observations by department
-- Adapted from export_catalogue_taxons_region.sql of sinp-aura-data, with the columns asked for PACA.
-- ref_geo has no region area in PACA, so the regional columns take the observations of the six departments,
-- each observation counted once. Observations at sea, outside every department, are not counted.
-- Same common filters as the park exports: presence only, without the observations that must not be shared.
-- The blurred geometry is not needed to count, a sensitive observation is counted in its department.
-- The sensitivity is the highest level among the counted observations of the taxon, NULL read as not sensitive.

-- Enable timing
\timing

BEGIN;

-- Give up rather than wait behind a download of the catalogue.
SET LOCAL lock_timeout = '30s';

\echo '----------------------------------------------------------------------------'
\echo 'Drop materialized view if exists gn_exports.catalog_taxa_region'
DROP MATERIALIZED VIEW IF EXISTS gn_exports.catalog_taxa_region;

\echo '----------------------------------------------------------------------------'
\echo 'Create materialized view gn_exports.catalog_taxa_region'

CREATE MATERIALIZED VIEW gn_exports.catalog_taxa_region AS
WITH
    departments AS (
        SELECT a.id_area, a.area_code
        FROM ref_geo.l_areas AS a
        WHERE a.id_type = ref_geo.get_id_area_type('DEP')
            AND a.area_code IN ('04', '05', '06', '13', '83', '84')
    ),
    observations AS (
        SELECT
            s.id_synthese,
            t.cd_ref,
            s.date_max,
            d.area_code,
            coalesce(sens.cd_nomenclature, '0') AS sensitivity
        FROM gn_synthese.synthese AS s
            JOIN taxonomie.taxref AS t
                ON t.cd_nom = s.cd_nom
            JOIN gn_synthese.cor_area_synthese AS cas
                ON cas.id_synthese = s.id_synthese
            JOIN departments AS d
                ON d.id_area = cas.id_area
            LEFT JOIN ref_nomenclatures.t_nomenclatures AS sens
                ON sens.id_nomenclature = s.id_nomenclature_sensitivity
            LEFT JOIN ref_nomenclatures.t_nomenclatures AS diff
                ON diff.id_nomenclature = s.id_nomenclature_diffusion_level
            LEFT JOIN ref_nomenclatures.t_nomenclatures AS obs
                ON obs.id_nomenclature = s.id_nomenclature_observation_status
        WHERE obs.cd_nomenclature = 'Pr' -- Présence
            AND coalesce(diff.cd_nomenclature, '0') != '4' -- Aucune diffusion
            AND coalesce(sens.cd_nomenclature, '0') NOT IN ('4', '2.8') -- Aucune diffusion
    ),
    counts AS (
        SELECT
            cd_ref,
            max(sensitivity) AS sensitivity,
            count(DISTINCT id_synthese) AS nb_paca,
            extract(YEAR FROM max(date_max))::integer AS year_paca,
            count(*) FILTER (WHERE area_code = '04') AS nb_04,
            extract(YEAR FROM max(date_max) FILTER (WHERE area_code = '04'))::integer AS year_04,
            count(*) FILTER (WHERE area_code = '05') AS nb_05,
            extract(YEAR FROM max(date_max) FILTER (WHERE area_code = '05'))::integer AS year_05,
            count(*) FILTER (WHERE area_code = '06') AS nb_06,
            extract(YEAR FROM max(date_max) FILTER (WHERE area_code = '06'))::integer AS year_06,
            count(*) FILTER (WHERE area_code = '13') AS nb_13,
            extract(YEAR FROM max(date_max) FILTER (WHERE area_code = '13'))::integer AS year_13,
            count(*) FILTER (WHERE area_code = '83') AS nb_83,
            extract(YEAR FROM max(date_max) FILTER (WHERE area_code = '83'))::integer AS year_83,
            count(*) FILTER (WHERE area_code = '84') AS nb_84,
            extract(YEAR FROM max(date_max) FILTER (WHERE area_code = '84'))::integer AS year_84
        FROM observations
        GROUP BY cd_ref
    ),
    -- A taxon can have several lines in a list, by synonym or by season for the birds.
    status AS (
        SELECT
            cd_ref,
            string_agg(DISTINCT code_statut, ', ' ORDER BY code_statut) FILTER (WHERE cd_type_statut = 'PN') AS protection_nationale,
            string_agg(DISTINCT code_statut, ', ' ORDER BY code_statut) FILTER (WHERE cd_type_statut = 'PR') AS protection_regionale,
            string_agg(DISTINCT code_statut, ', ' ORDER BY code_statut) FILTER (WHERE cd_type_statut = 'LRN') AS liste_rouge_nationale,
            string_agg(DISTINCT code_statut, ', ' ORDER BY code_statut) FILTER (WHERE cd_type_statut = 'LRR') AS liste_rouge_regionale
        FROM taxonomie.bdc_statut
        WHERE (cd_type_statut = 'PN' AND lb_adm_tr IN ('France', 'France métropolitaine'))
            OR (cd_type_statut = 'LRN' AND lb_adm_tr = 'France métropolitaine')
            OR (cd_type_statut IN ('PR', 'LRR') AND lb_adm_tr = 'Provence-Alpes-Côte-d''Azur')
        GROUP BY cd_ref
    )
SELECT
    c.cd_ref,
    t.nom_valide,
    t.nom_vern AS nom_vernaculaire,
    t.regne,
    t.classe,
    t.ordre,
    n.label_default AS sensibilite,
    st.protection_nationale,
    st.protection_regionale,
    st.liste_rouge_nationale,
    st.liste_rouge_regionale,
    c.nb_paca AS nb_occurrences_paca,
    c.year_paca AS derniere_obs_paca,
    c.nb_04 AS nb_occurrences_04,
    c.year_04 AS derniere_obs_04,
    c.nb_05 AS nb_occurrences_05,
    c.year_05 AS derniere_obs_05,
    c.nb_06 AS nb_occurrences_06,
    c.year_06 AS derniere_obs_06,
    c.nb_13 AS nb_occurrences_13,
    c.year_13 AS derniere_obs_13,
    c.nb_83 AS nb_occurrences_83,
    c.year_83 AS derniere_obs_83,
    c.nb_84 AS nb_occurrences_84,
    c.year_84 AS derniere_obs_84
FROM counts AS c
    JOIN taxonomie.taxref AS t
        ON t.cd_nom = c.cd_ref
    LEFT JOIN status AS st
        ON st.cd_ref = c.cd_ref
    LEFT JOIN ref_nomenclatures.t_nomenclatures AS n
        ON n.id_type = ref_nomenclatures.get_id_nomenclature_type('SENSIBILITE')
            AND n.cd_nomenclature = c.sensitivity
ORDER BY t.nom_valide
;

CREATE UNIQUE INDEX ON gn_exports.catalog_taxa_region (cd_ref) ;

\echo '----------------------------------------------------------------'
\echo 'COMMIT if all is ok:'
COMMIT;

-- Park synthese export, PNR or PN with its core and adhesion areas
-- Needs the areas from 001_add_protected_areas.sql and gn_exports.synthese_blurred from create_synthese_blurred.sql.
-- psql variables: view_name, area_codes (INPN codes, quoted, comma separated), sensitive_data (blurred or excluded).
-- With blurred, a sensitive observation gets its blurred geometry, without altitude and depth as in the blurred view
-- of the Export module. PACA also empties place name and precision. A sensitive observation without blurred geometry
-- is never exported.
-- NULL sensitivity is read as not sensitive, as in the SIT ZH exports.

-- Enable timing
\timing

BEGIN;

\echo '----------------------------------------------------------------------------'
\echo 'Drop materialized view if exists gn_exports.' :view_name
DROP MATERIALIZED VIEW IF EXISTS gn_exports.:"view_name";

\echo '----------------------------------------------------------------------------'
\echo 'Create materialized view gn_exports.' :view_name ', sensitive data' :sensitive_data

CREATE MATERIALIZED VIEW gn_exports.:"view_name" AS
WITH
    synthese_export AS (
        SELECT DISTINCT
            cas.id_synthese,
            -- 4 and 2.8 are sensitive too but are filtered out at the end, as in AURA.
            coalesce(sens.cd_nomenclature, '0') > '0' AS is_sensitive
        FROM gn_synthese.cor_area_synthese AS cas
            JOIN ref_geo.l_areas AS a
                ON a.id_area = cas.id_area
            JOIN gn_synthese.synthese AS s
                ON s.id_synthese = cas.id_synthese
            LEFT JOIN ref_nomenclatures.t_nomenclatures AS sens
                ON sens.id_nomenclature = s.id_nomenclature_sensitivity
        WHERE a.id_type IN (ref_geo.get_id_area_type('PNR'), ref_geo.get_id_area_type('ZC'), ref_geo.get_id_area_type('AA'))
            AND a.area_code IN (:area_codes)
    ),
    -- An observation on several municipalities gets them all, not one of them.
    blurred_geoms AS (
        SELECT sb.id_synthese, st_multi(st_union(sb.geom_4326)) AS geom_4326
        FROM gn_exports.synthese_blurred AS sb
            JOIN synthese_export AS se
                ON se.id_synthese = sb.id_synthese
        WHERE :'sensitive_data' = 'blurred'
        GROUP BY sb.id_synthese
    )
SELECT
    s.id_synthese,
    s.entity_source_pk_value AS id_source,
    s.unique_id_sinp AS id_perm_sinp,
    s.unique_id_sinp_grp AS id_perm_grp_sinp,
    s.date_min::date AS date_debut,
    s.date_max::date AS date_fin,
    s.cd_nom,
    s.meta_v_taxref AS version_taxref,
    s.nom_cite,
    s.count_min AS nombre_min,
    s.count_max AS nombre_max,
    CASE WHEN se.is_sensitive THEN NULL ELSE s.altitude_min END AS altitude_min,
    CASE WHEN se.is_sensitive THEN NULL ELSE s.altitude_max END AS altitude_max,
    CASE WHEN se.is_sensitive THEN NULL ELSE s.depth_min END AS profondeur_min,
    CASE WHEN se.is_sensitive THEN NULL ELSE s.depth_max END AS profondeur_max,
    s.observers AS observateurs,
    s.determiner AS determinateur,
    s.validator AS validateur,
    s.comment_context AS comment_releve,
    s.comment_description AS comment_occurrence,
    td.dataset_shortname AS jdd_nom_court,
    td.unique_dataset_id AS jdd_uuid,
    ta.acquisition_framework_name AS ca_name,
    ta.unique_acquisition_framework_id AS ca_uuid,
    s.reference_biblio,
    s.cd_hab AS code_habitat,
    h.lb_hab_fr AS habitat,
    CASE WHEN se.is_sensitive THEN NULL ELSE s.place_name END AS nom_lieu,
    CASE WHEN se.is_sensitive THEN NULL ELSE s."precision" END AS "precision",
    s.additional_data AS donnees_additionnelles,
    CASE WHEN se.is_sensitive THEN st_astext(sb.geom_4326) ELSE st_astext(s.the_geom_4326) END AS wkt_4326,
    n1.label_default AS nature_objet_geo,
    n2.label_default AS type_regroupement,
    s.grp_method AS methode_regroupement,
    n3.label_default AS comportement,
    n4.label_default AS technique_obs,
    n5.label_default AS statut_biologique,
    n6.label_default AS etat_biologique,
    n7.label_default AS naturalite,
    n8.label_default AS preuve_existante,
    n9.label_default AS precision_diffusion,
    n10.label_default AS stade_vie,
    n11.label_default AS sexe,
    n12.label_default AS objet_denombrement,
    n13.label_default AS type_denombrement,
    n14.label_default AS niveau_sensibilite,
    n15.label_default AS statut_observation,
    n16.label_default AS floutage_dee,
    n17.label_default AS statut_source,
    n18.label_default AS type_info_geo,
    n19.label_default AS methode_determination,
    n20.label_default AS statut_validation,
    CASE
        WHEN se.is_sensitive THEN
            'donnée sensible'
        ELSE 'donnée non sensible'
        END
        AS sensibilite,
    coalesce(s.meta_update_date, s.meta_create_date) AS derniere_action
FROM gn_synthese.synthese AS s
         JOIN synthese_export AS se
              ON se.id_synthese = s.id_synthese
         LEFT JOIN blurred_geoms AS sb
                   ON sb.id_synthese = s.id_synthese
         JOIN gn_meta.t_datasets AS td
              ON td.id_dataset = s.id_dataset
         JOIN gn_meta.t_acquisition_frameworks AS ta
              ON ta.id_acquisition_framework = td.id_acquisition_framework
         LEFT JOIN ref_habitats.habref AS h
                   ON h.cd_hab = s.cd_hab
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n1
                   ON s.id_nomenclature_geo_object_nature = n1.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n2
                   ON s.id_nomenclature_grp_typ = n2.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n3
                   ON s.id_nomenclature_behaviour = n3.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n4
                   ON s.id_nomenclature_obs_technique = n4.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n5
                   ON s.id_nomenclature_bio_status = n5.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n6
                   ON s.id_nomenclature_bio_condition = n6.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n7
                   ON s.id_nomenclature_naturalness = n7.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n8
                   ON s.id_nomenclature_exist_proof = n8.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n9
                   ON s.id_nomenclature_diffusion_level = n9.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n10
                   ON s.id_nomenclature_life_stage = n10.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n11
                   ON s.id_nomenclature_sex = n11.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n12
                   ON s.id_nomenclature_obj_count = n12.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n13
                   ON s.id_nomenclature_type_count = n13.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n14
                   ON s.id_nomenclature_sensitivity = n14.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n15
                   ON s.id_nomenclature_observation_status = n15.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n16
                   ON s.id_nomenclature_blurring = n16.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n17
                   ON s.id_nomenclature_source_status = n17.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n18
                   ON s.id_nomenclature_info_geo_type = n18.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n19
                   ON s.id_nomenclature_determination_method = n19.id_nomenclature
         LEFT JOIN ref_nomenclatures.t_nomenclatures AS n20
                   ON s.id_nomenclature_valid_status = n20.id_nomenclature
WHERE s.the_geom_4326 IS NOT NULL
  AND n15.cd_nomenclature = 'Pr' -- Présence
  AND coalesce(n9.cd_nomenclature, '0') != '4' -- Aucune diffusion
  AND coalesce(n14.cd_nomenclature, '0') NOT IN ('4', '2.8') -- Aucune diffusion
  AND (NOT se.is_sensitive OR (:'sensitive_data' = 'blurred' AND sb.geom_4326 IS NOT NULL))
;

CREATE UNIQUE INDEX ON gn_exports.:"view_name" (id_synthese) ;

\echo '----------------------------------------------------------------'
\echo 'COMMIT if all is ok:'
COMMIT;

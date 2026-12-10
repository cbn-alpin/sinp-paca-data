-- Migrate to GeoNature v2.16/2.17
-- Clean all necessary tables before migration in source db

BEGIN;


\echo '----------------------------------------------------------------------------'
\echo 'Update organism names to avoid duplicate entries on bib_organismes table'

UPDATE utilisateurs.bib_organismes AS bo SET
    nom_organisme = 'Département des Bouches-du-Rhône (doublon)'
WHERE bo.uuid_organisme = '5a433bd0-2088-25d9-e053-2614a8c026f8';

UPDATE utilisateurs.bib_organismes AS bo SET
    nom_organisme = 'EODD ingénieurs conseils (doublon)'
WHERE bo.uuid_organisme = 'a14a142d-a466-126f-e053-2614a8c0cfbe';


\echo '----------------------------------------------------------------------------'
\echo 'Update roles identifiants to avoid duplicate entries on t_roles table'

UPDATE utilisateurs.t_roles AS r SET
    identifiant = 'Laurence.caunegre (doublon)'
WHERE r.uuid_role = 'b0e65535-4691-4fae-a1b1-0a13f15376f7';

UPDATE utilisateurs.t_roles AS r SET
    identifiant = 'MDERRIEN06 (doublon)'
WHERE r.uuid_role = '9e0a4a71-951a-4505-ba8c-e26c90a64fa7';

\echo '----------------------------------------------------------------------------'
\echo 'Clean gn_synthese.t_sources'

UPDATE gn_synthese.synthese SET id_source = gn_synthese.get_id_source_by_name('Simethis')
WHERE id_source = gn_synthese.get_id_source_by_name('SI CBN') ;

DELETE FROM gn_synthese.t_sources WHERE name_source = 'SI CBN' ;

-- UPDATE gn_synthese.t_sources SET
--     desc_source = 'Data issues de l''importation via GN2PG depuis la base du Pôle Invertébrés.',
--     entity_source_pk_field = 'id_synthese',
--     url_source = 'https://orb.lpo-aura.org/#/synthese/occurrence/'
-- WHERE name_source = 'lpo' ;


\echo '----------------------------------------------------------------------------'
\echo 'COMMIT if all is OK:'
COMMIT ;
BEGIN;

\echo 'Add the missing area types'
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

INSERT INTO ref_geo.bib_areas_types (type_name, type_code)
    SELECT 'Région', 'REG'
    WHERE NOT EXISTS (
        SELECT 1
        FROM ref_geo.bib_areas_types
        WHERE type_code = 'REG'
    );

COMMIT;
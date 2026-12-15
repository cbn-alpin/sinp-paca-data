-- Declare a park export in the Export module and grant it to the park contact
-- Needs the view from export_park.sql. psql variables: view_name, label, description, email.
-- For the Export module 1.3. The recent versions also need t_exports.view_pk_column and cor_exports_roles.token.

BEGIN;

\echo '----------------------------------------------------------------------------'
\echo 'Insert export' :'label'
INSERT INTO gn_exports.t_exports (
    label,
    schema_name,
    view_name,
    "desc",
    public,
    id_licence
)
    SELECT
        :'label',
        'gn_exports',
        :'view_name',
        :'description',
        FALSE,
        l.id_licence
    FROM gn_exports.t_licences AS l
    WHERE l.name_licence = 'CHARTE de Silene-PACA'
        AND NOT EXISTS (
            SELECT 'X'
            FROM gn_exports.t_exports AS e
            WHERE e.schema_name = 'gn_exports'
                AND e.view_name = :'view_name'
        ) ;

\echo '----------------------------------------------------------------------------'
\echo 'Grant export to' :'email'
INSERT INTO gn_exports.cor_exports_roles (
    id_export,
    id_role
)
    SELECT
        e.id,
        r.id_role
    FROM gn_exports.t_exports AS e
        JOIN utilisateurs.t_roles AS r
            ON lower(r.email) = lower(:'email')
                AND r.active IS TRUE
                AND r.groupe IS FALSE
    WHERE e.schema_name = 'gn_exports'
        AND e.view_name = :'view_name'
        AND NOT EXISTS (
            SELECT 'X'
            FROM gn_exports.cor_exports_roles AS cer
            WHERE cer.id_export = e.id
                AND cer.id_role = r.id_role
        ) ;

\echo '----------------------------------------------------------------'
\echo 'COMMIT if all is ok:'
COMMIT;

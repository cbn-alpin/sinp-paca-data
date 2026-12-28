BEGIN;

\echo 'Insert COM in li_municipalities'
CREATE SEQUENCE IF NOT EXISTS ref_geo.li_municipalities_id_municipality_seq;
ALTER SEQUENCE ref_geo.li_municipalities_id_municipality_seq
    OWNED BY ref_geo.li_municipalities.id_municipality;
ALTER TABLE ref_geo.li_municipalities
    ALTER COLUMN id_municipality
    SET DEFAULT nextval('ref_geo.li_municipalities_id_municipality_seq'::regclass);

SELECT setval(
    'ref_geo.li_municipalities_id_municipality_seq',
    GREATEST(
        COALESCE(
            (SELECT MAX(id_municipality)::bigint FROM ref_geo.li_municipalities),
            1
        ),
        (SELECT last_value FROM ref_geo.li_municipalities_id_municipality_seq)
    ),
    (SELECT is_called FROM ref_geo.li_municipalities_id_municipality_seq)
        OR EXISTS (SELECT 1 FROM ref_geo.li_municipalities)
);

INSERT INTO ref_geo.li_municipalities (
    id_area, 
    insee_com, 
    nom_com, 
    insee_dep, 
    insee_reg, 
    -- insee_arr, -- WARNING: la BDD attend var(2) mais la donnée est en var(3)
    code_epci,
    "status"
)
    SELECT
        la.id_area,
        la.area_code,
        la.area_name,
        la.additional_data ->> 'insee_dep',
        la.additional_data ->> 'insee_reg',
        -- la.additional_data ->> 'insee_arr',
        RIGHT(la.additional_data ->> 'cleab_epci', 9),
        la.additional_data ->> 'statut'
    FROM ref_geo.l_areas AS la
    WHERE la.id_type = ref_geo.get_id_area_type('COM')
        AND substring(la.area_code FROM 1 FOR 2) IN ('04','05','06','13','83','84')
        AND NOT EXISTS (
            SELECT 'X'
            FROM ref_geo.li_municipalities AS lm
            WHERE lm.id_area = la.id_area
        ) ;
COMMIT;
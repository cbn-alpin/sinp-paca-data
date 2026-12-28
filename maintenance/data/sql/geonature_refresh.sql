-- Refresh all GeoNature SINP PACA specific materialized views

-- Enable timing
\timing

BEGIN ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.catalog_taxa_region:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.catalog_taxa_region ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.synthese_blurred:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.synthese_blurred ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pn_calanques:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pn_calanques ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pn_ecrins:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pn_ecrins ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pn_mercantour:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pn_mercantour ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pn_port_cros:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pn_port_cros ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pnr_alpilles:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pnr_alpilles ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pnr_baronnies_provencales:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pnr_baronnies_provencales ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pnr_camargue:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pnr_camargue ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pnr_luberon:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pnr_luberon ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pnr_mont_ventoux:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pnr_mont_ventoux ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pnr_prealpes_azur:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pnr_prealpes_azur ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pnr_queyras:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pnr_queyras ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pnr_sainte_baume:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pnr_sainte_baume ;
\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.pnr_verdon:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.pnr_verdon ;
\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.sit_zh_taxon_2023:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.sit_zh_taxon_2023 ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.sit_zh_taxon_sensitive:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.sit_zh_taxon_sensitive ;

\echo '----------------------------------------------------------------'
\echo 'Refreshing gn_exports.sit_zh_taxon_unsensitive:'
REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.sit_zh_taxon_unsensitive ;

\echo '----------------------------------------------------------------'
\echo 'COMMIT if all is ok:'
COMMIT;

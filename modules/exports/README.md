# Versions visées

Ces scripts visent Silene en production, GeoNature 2.10.0.dev0 (branche `feat/sinp`) avec le module Export 1.3.0.
Ils ont été joués en entier sur une copie de cette base, restaurée sous PostgreSQL 16 et PostGIS 3.6, la production
étant en 15 et 3.5.

Sur une version récente de GeoNature, les zonages, le floutage et les vues des parcs n'ont pas été joués, seulement
contrôlés : la requête des vues est acceptée et les types de zones existent. La déclaration `add_export.sql` ne passe
pas en l'état. Le module Export récent demande en plus `t_exports.view_pk_column`, ici `id_synthese` pour les parcs et
`cd_ref` pour le catalogue, et `cor_exports_roles.token`. La licence `CHARTE de Silene-PACA` doit aussi exister.

# Zonages des espaces naturels

Les exports par parc s'appuient sur les zonages de `ref_geo.l_areas`. Le script `001_add_protected_areas.sql`
y ajoute les espaces protégés et les inventaires de PACA fournis par l'INPN, à partir de l'archive de shapefiles
`couches_paca_20261022.zip`. À l'insertion, le trigger `tri_insert_cor_area_synthese` rattache les observations
de la Synthèse aux nouvelles zones dans `gn_synthese.cor_area_synthese`.

| Couches | Type de zone |
|---|---|
| `en_pnr` | `PNR` |
| `en_pn_zone_coeur`, `en_pn_aire_adhesion` | `ZC`, `AA` |
| `en_ripn`, `en_apb`, `en_rnn`, `en_rnr`, `en_rncfs` | `RIPN`, `APB`, `RNN`, `RNR`, `RNCFS` |
| `en_rbd`, `en_rbi` | `RBIOL` |
| `en_rb_zc`, `en_rb_zt`, `en_rb_ztamp` | `RBIOS` |
| `en_n2000_sic`, `en_n2000_zps` | `SIC`, `ZPS` |
| `en_znieff1`, `en_znieff1_mer` | `ZNIEFF1` |
| `en_znieff2`, `en_znieff2_mer` | `ZNIEFF2` |
| `en_sites_cen`, `en_sites_cl`, `en_sites_ramsar` | `SCEN`, `SCL`, `SRAM` |

## Avant de lancer

- Le rattachement des observations se fait dans la même transaction que l'insertion. Lancer le script quand
  aucun import n'écrit dans la Synthèse.
- Vérifier que `statement_timeout` vaut `0` pour `geonatadmin`, sinon le rattachement peut être interrompu et
  tout est annulé : `psql -h localhost -p 5432 -U geonatadmin -d geonature2db -c "SHOW statement_timeout"`

## Chargement

L'archive `couches_paca_20261022.zip` se télécharge sur le Drive :
https://drive.google.com/file/d/10Fwc4-j8BXbgEvYvpkqetSJQKzDmB3ZE/view. La déposer avec les scripts dans
`~/data/modules/export/` sur le serveur de base, puis l'extraire. Elle crée le dossier `couches_paca/` :

```bash
cd ~/data/modules/export/
unzip couches_paca_20261022.zip
```

Charger ensuite les couches dans le schéma de travail `tmp_areas`, réservé à ce chargement :

```bash
cd ~/data/modules/export/couches_paca/
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -c "DROP SCHEMA IF EXISTS tmp_areas CASCADE; CREATE SCHEMA tmp_areas;"
for couche in en_pnr en_pn_zone_coeur en_pn_aire_adhesion en_ripn en_apb en_rnn en_rnr en_rncfs en_rbd en_rbi en_rb_zc en_rb_zt en_rb_ztamp en_n2000_sic en_n2000_zps en_znieff1 en_znieff1_mer en_znieff2 en_znieff2_mer en_sites_cen en_sites_cl en_sites_ramsar; do shp2pgsql -c -D -s 2154 -W UTF-8 ${couche}.shp tmp_areas.${couche}; done > couches_paca.sql
grep -c "^CREATE TABLE" couches_paca.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -f couches_paca.sql
```

Le `grep` doit compter 22 tables, une par couche. Si le chargement échoue, repartir de la recréation de `tmp_areas`.

Lancer le script dans `tmux`, le rattachement des observations a pris 25 minutes sur une copie de la base :

```bash
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -f ~/data/modules/export/001_add_protected_areas.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -c "ANALYZE ref_geo.l_areas; ANALYZE gn_synthese.cor_area_synthese;"
```

Le script se rejoue sans doublon tant que `tmp_areas` existe. Une zone déjà présente, même type et même code,
n'est pas modifiée. Pour un nouveau millésime des couches il faut d'abord supprimer les zones à remplacer, repérées
par leur type, leur code et `source = 'INPN'`, en vérifiant les tables qui pointent vers elles.

Une fois les zones vérifiées, supprimer le schéma de travail :

```bash
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -c "DROP SCHEMA tmp_areas CASCADE;"
```

# Floutage des données sensibles

`create_synthese_blurred.sql` reprend le fichier du même nom de `sinp-aura-data`. Il crée la vue matérialisée
`gn_exports.synthese_blurred`, la géométrie floutée de chaque observation sensible. Seul le réglage diffère : en PACA
la sensibilité `1`, "Sensible - Diffusion à la Commune ou Znieff", est floutée à la commune et non à la maille de
5 km. Il se lance une seule fois par base, après les zonages, la vue se met ensuite à jour par un rafraîchissement :

```bash
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -f ~/data/modules/export/create_synthese_blurred.sql
```

# Exports des parcs

`export_park.sql` crée la vue matérialisée d'un parc, toutes les observations rattachées à ses zones. Un parc national
prend son coeur et son aire d'adhésion. `sensitive_data` choisit le sort des données sensibles :

- `blurred` : elles sortent avec leur géométrie floutée, sans altitude, profondeur, lieu-dit ni précision,
- `excluded` : elles ne sortent pas.

Une donnée sensible sans géométrie floutée ne sort jamais. `add_export.sql` déclare la vue dans le module Export et la
donne au compte actif du référent du parc.

Le mode se choisit parc par parc, sur la ligne `export_park.sql` de chaque parc, avec `-v sensitive_data=blurred` ou
`-v sensitive_data=excluded`. Les appels ci-dessous sont tous en `blurred` tant que le choix n'est pas fait pour chaque
partenaire. Pour changer le mode d'un parc déjà créé, relancer sa ligne avec l'autre valeur. Corriger ensuite la
description de l'export déjà déclaré, que `add_export.sql` ne modifie pas, par exemple "Observations du parc. Les
données sensibles ne sont pas exportées.".

| Parc | Vue | Codes INPN | Référent |
|---|---|---|---|
| PNR des Alpilles | `pnr_alpilles` | `'FR8000046'` | geoffrey.brun@parcduluberon.fr |
| PNR des Baronnies provençales | `pnr_baronnies_provencales` | `'FR8000052'` | geoffrey.brun@parcduluberon.fr |
| PNR de Camargue | `pnr_camargue` | `'FR8000011'` | geoffrey.brun@parcduluberon.fr |
| PNR du Luberon | `pnr_luberon` | `'FR8000003'` | geoffrey.brun@parcduluberon.fr |
| PNR du Mont-Ventoux | `pnr_mont_ventoux` | `'FR8000056'` | geoffrey.brun@parcduluberon.fr |
| PNR des Préalpes d'Azur | `pnr_prealpes_azur` | `'FR8000049'` | geoffrey.brun@parcduluberon.fr |
| PNR du Queyras | `pnr_queyras` | `'FR8000002'` | geoffrey.brun@parcduluberon.fr |
| PNR de Sainte-Baume | `pnr_sainte_baume` | `'FR8000053'` | geoffrey.brun@parcduluberon.fr |
| PNR du Verdon | `pnr_verdon` | `'FR8000033'` | geoffrey.brun@parcduluberon.fr |
| PN des Ecrins | `pn_ecrins` | `'FR3300005','FR3400005'` | à venir |
| PN du Mercantour | `pn_mercantour` | `'FR3300006','FR3400006'` | à venir |
| PN de Port-Cros et de Porquerolles | `pn_port_cros` | `'FR3300002','FR3400002'` | marie.clap@portcros-parcnational.fr |
| PN des Calanques | `pn_calanques` | `'FR3300010','FR3400010'` | pauline.delattre@calanques-parcnational.fr |

```bash
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_alpilles -v area_codes="'FR8000046'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_baronnies_provencales -v area_codes="'FR8000052'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_camargue -v area_codes="'FR8000011'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_luberon -v area_codes="'FR8000003'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_mont_ventoux -v area_codes="'FR8000056'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_prealpes_azur -v area_codes="'FR8000049'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_queyras -v area_codes="'FR8000002'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_sainte_baume -v area_codes="'FR8000053'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_verdon -v area_codes="'FR8000033'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pn_ecrins -v area_codes="'FR3300005','FR3400005'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pn_mercantour -v area_codes="'FR3300006','FR3400006'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pn_port_cros -v area_codes="'FR3300002','FR3400002'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pn_calanques -v area_codes="'FR3300010','FR3400010'" -v sensitive_data=blurred -f ~/data/modules/export/export_park.sql
```

```bash
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_alpilles -v label="PNR des Alpilles - Synthèse" -v description="Observations du parc. Les données sensibles sont floutées à la commune." -v email=geoffrey.brun@parcduluberon.fr -f ~/data/modules/export/add_export.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_baronnies_provencales -v label="PNR des Baronnies provençales - Synthèse" -v description="Observations du parc. Les données sensibles sont floutées à la commune." -v email=geoffrey.brun@parcduluberon.fr -f ~/data/modules/export/add_export.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_camargue -v label="PNR de Camargue - Synthèse" -v description="Observations du parc. Les données sensibles sont floutées à la commune." -v email=geoffrey.brun@parcduluberon.fr -f ~/data/modules/export/add_export.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_luberon -v label="PNR du Luberon - Synthèse" -v description="Observations du parc. Les données sensibles sont floutées à la commune." -v email=geoffrey.brun@parcduluberon.fr -f ~/data/modules/export/add_export.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_mont_ventoux -v label="PNR du Mont-Ventoux - Synthèse" -v description="Observations du parc. Les données sensibles sont floutées à la commune." -v email=geoffrey.brun@parcduluberon.fr -f ~/data/modules/export/add_export.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_prealpes_azur -v label="PNR des Préalpes d'Azur - Synthèse" -v description="Observations du parc. Les données sensibles sont floutées à la commune." -v email=geoffrey.brun@parcduluberon.fr -f ~/data/modules/export/add_export.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_queyras -v label="PNR du Queyras - Synthèse" -v description="Observations du parc. Les données sensibles sont floutées à la commune." -v email=geoffrey.brun@parcduluberon.fr -f ~/data/modules/export/add_export.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_sainte_baume -v label="PNR de Sainte-Baume - Synthèse" -v description="Observations du parc. Les données sensibles sont floutées à la commune." -v email=geoffrey.brun@parcduluberon.fr -f ~/data/modules/export/add_export.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pnr_verdon -v label="PNR du Verdon - Synthèse" -v description="Observations du parc. Les données sensibles sont floutées à la commune." -v email=geoffrey.brun@parcduluberon.fr -f ~/data/modules/export/add_export.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pn_port_cros -v label="PN de Port-Cros et de Porquerolles - Synthèse" -v description="Observations du parc. Les données sensibles sont floutées à la commune." -v email=marie.clap@portcros-parcnational.fr -f ~/data/modules/export/add_export.sql
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -v view_name=pn_calanques -v label="PN des Calanques - Synthèse" -v description="Observations du parc. Les données sensibles sont floutées à la commune." -v email=pauline.delattre@calanques-parcnational.fr -f ~/data/modules/export/add_export.sql
```

Chaque `INSERT` de la déclaration doit afficher `INSERT 0 1` au premier passage. Un `INSERT 0 0` sur le premier veut
dire que l'export est déjà déclaré ou que la licence `CHARTE de Silene-PACA` manque, sur le second que le droit est déjà
donné, que l'export n'a pas été déclaré ou que l'adresse ne correspond à aucun compte actif. En production les 13
exports ont été déclarés puis leurs droits repris par `exports-grp-admin.sql`, voir Accès aux exports.

La mise à jour des vues suit celle de la Synthèse. Elle commence par la vue floutée puis le catalogue et les 13 parcs.
La boucle suppose le catalogue déjà créé, sinon elle s'arrête sur lui :

```bash
(for vue in synthese_blurred catalog_taxa_region pnr_alpilles pnr_baronnies_provencales pnr_camargue pnr_luberon pnr_mont_ventoux pnr_prealpes_azur pnr_queyras pnr_sainte_baume pnr_verdon pn_ecrins pn_mercantour pn_port_cros pn_calanques; do psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -c "REFRESH MATERIALIZED VIEW CONCURRENTLY gn_exports.$vue;" || exit 1; done)
```

Relancer `export_park.sql` ne sert qu'à changer le mode ou les zones d'un parc, ou à appliquer une nouvelle version du
script, qu'un rafraîchissement ne reprend pas. Le `DROP` puis `CREATE` rend la vue
indisponible pendant sa construction.

# Accès aux exports

Un compte voit un export s'il peut ouvrir le module Export et si l'export est public ou donné à son compte ou à l'un
de ses groupes. `Grp_admin` ouvre tout GeoNature et `Grp_exports` seulement le module Export. Comme `Grp_exports` compte aussi
des partenaires, il n'est donné à aucun export des parcs.

`exports-grp-admin.sql` a été joué une fois le 2026-12-16, les 13 exports des parcs étant déclarés :

| Changement | Détail |
|---|---|
| Groupes | `jmgenis` dans `Grp_admin`, `brun_g`, `Mclap` et `pauline.delattre` dans `Grp_exports`, `brun_g` dans `Grp_sit_zh` |
| Exports des parcs | les comptes du CBNA donnés un par un sont retirés et `Grp_admin` est donné aux 13 |
| Référents | `brun_g` sur les 9 PNR, `Mclap` sur Port-Cros, `pauline.delattre` sur les Calanques |

Il s'arrête et annule tout si le résultat n'est pas 13 exports, 13 droits de `Grp_admin`, 11 droits de référents,
24 droits en tout et 5 appartenances aux groupes :

```bash
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -f ~/data/modules/export/exports-grp-admin.sql
```

Au premier passage il a affiché `INSERT 0 1`, `INSERT 0 3`, `INSERT 0 1`, `DELETE 78`, `INSERT 0 13` et `INSERT 0 11`,
puis les deux tableaux de contrôle, `DO` et `COMMIT`. Relancé, il affiche `DELETE 0` et des `INSERT 0 0`. Un nouveau
référent des Écrins ou du Mercantour entre dans `Grp_exports` depuis UsersHub puis reçoit son export par
`add_export.sql` avec son adresse.

# Catalogue régional des taxons

`export_catalog_taxa.sql` crée la vue matérialisée `gn_exports.catalog_taxa_region` avec une ligne par taxon et la
déclare en export public, visible de tous ceux qui ouvrent le module Export. Il reprend
`export_catalogue_taxons_region.sql` de `sinp-aura-data` en y ajoutant le rang, la sensibilité et les statuts.

| Colonnes | Source |
|---|---|
| `cd_ref`, nom valide, nom vernaculaire, règne, classe, ordre | `taxonomie.taxref` |
| Sensibilité | niveau le plus haut parmi les observations comptées du taxon, une sensibilité vide valant non sensible |
| Protection nationale | codes de `taxonomie.bdc_statut`, France et France métropolitaine |
| Liste rouge nationale | codes de `taxonomie.bdc_statut`, France métropolitaine |
| Protection régionale, liste rouge régionale | codes de `taxonomie.bdc_statut`, Provence-Alpes-Côte-d'Azur |
| Nombre d'observations et année de la dernière, pour PACA et chaque département | observations rattachées aux départements 04, 05, 06, 13, 83 et 84 |

`ref_geo` n'a pas de zone pour la région PACA. Les colonnes PACA comptent donc une seule fois chaque observation
rattachée à au moins un des six départements. Les observations en mer sans département ne sont pas comptées. Les
filtres sont ceux que partagent les exports des parcs : présences seulement et sans les observations à ne pas
diffuser. Une observation sensible est comptée dans son département sans besoin de géométrie floutée.

```bash
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -f ~/data/modules/export/export_catalog_taxa.sql
```

La déclaration affiche `INSERT 0 1` au premier passage et `INSERT 0 0` ensuite. Avant de valider, le script vérifie
qu'il existe une seule déclaration publique du catalogue avec la licence `CHARTE de Silene-PACA`, que le catalogue n'est
pas vide et que les six départements existent. Sinon il annule tout. Il abandonne au bout de 30 s s'il attend derrière
un téléchargement du catalogue. Le relancer recrée la vue, indisponible pendant sa construction. Pour la mettre à jour
sans interruption, la rafraîchir avec les autres vues.

# Retour arrière

`remove_park_exports.sql` retire d'un coup ce qu'ajoutent `create_synthese_blurred.sql`, `export_park.sql` et
`add_export.sql` : les 14 vues, les 2 fonctions et les 13 déclarations avec leurs droits, leurs planifications et leurs
journaux de téléchargement. Ni la Synthèse, ni les zones, ni les droits du module, ni les comptes ne sont touchés. Il
abandonne au bout de 30 s s'il attend derrière un téléchargement en cours :

```bash
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -f ~/data/modules/export/remove_park_exports.sql
```

Il ne retire pas les appartenances aux groupes ajoutées par `exports-grp-admin.sql`, à retirer au besoin depuis UsersHub.
Le catalogue se retire à part. Ses droits et ses planifications partent avec sa déclaration :

```bash
psql -h localhost -p 5432 -U geonatadmin -d geonature2db -v ON_ERROR_STOP=1 -c "BEGIN; SET LOCAL lock_timeout = '30s'; DELETE FROM gn_exports.t_exports_logs WHERE id_export IN (SELECT id FROM gn_exports.t_exports WHERE schema_name = 'gn_exports' AND view_name = 'catalog_taxa_region'); DELETE FROM gn_exports.t_exports WHERE schema_name = 'gn_exports' AND view_name = 'catalog_taxa_region'; DROP MATERIALIZED VIEW IF EXISTS gn_exports.catalog_taxa_region; COMMIT;"
```

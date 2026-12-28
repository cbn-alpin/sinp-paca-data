#!/bin/bash
# Encoding : UTF-8
set -euo pipefail

function printScriptUsage() {
    cat << EOF
Usage: ./$(basename "$BASH_SOURCE") [options]
     -h | --help: display this help
     -v | --verbose: display more infos
     -x | --debug: display debug script infos
     -c | --config: path to config file to use (default: config/settings.ini)
EOF
    exit 0
}

function parseScriptOptions() {
    for arg in "${@}"; do
        shift
        case "${arg}" in
            "--help") set -- "${@}" "-h" ;;
            "--verbose") set -- "${@}" "-v" ;;
            "--debug") set -- "${@}" "-x" ;;
            "--config") set -- "${@}" "-c" ;;
            "--"*) exitScript "ERROR: parameter '${arg}' invalid; use -h for help." 1 ;;
            *) set -- "${@}" "${arg}" ;;
        esac
    done

    while getopts "hvxc:" option; do
        case "${option}" in
            "h") printScriptUsage ;;
            "v") readonly verbose=true ;;
            "x") readonly debug=true; set -x ;;
            "c") setting_file_path="${OPTARG}" ;;
            *) exitScript "ERROR: parameter invalid; use -h for help." 1 ;;
        esac
    done
}

function main() {
    source "$(dirname "${BASH_SOURCE[0]}")/../../shared/lib/utils.bash"

    initScript "${@}"
    parseScriptOptions "${@}"
    loadScriptConfig "${setting_file_path-}"
    redirectOutput "${area_log_imports}"
    checkBinary "psql" "shp2pgsql" "find" "sort"

    printInfo "PACA shapefile import started at: ${fmt_time_start}"
    importPacaAreas
    displayTimeElapsed
}

function importPacaAreas() {
    printMsg "Import PACA shapefiles into ref_geo.l_areas..."
    # Data and scripts paths
    local shapefile_dir="${root_dir}/area/data/shp"
    local sql_file="${root_dir}/area/data/sql/100_insert_shapefiles.sql"

    # Utils vars
    local shapefiles=() #array of file paths
    local layers=() #array of layer name (file without ext)
    local -A mapping_by_layer=() #stores the mapping settings array
    local -A grids_mapping_by_layer=() #stores the mapping settings array
    local shapefile
    local layer
    local mapping

    # Mapping format: filename|type_code|area_name|area_code|source|additional_field...
    local filename
    local type_code
    local area_name
    local area_code
    local source
    local extra_fields
    local extra_field
    local additional_data_expression
    local extra_index
    local -a additional_fields=()

    # Pre-Checks
    if [[ -z "${dbgn_db_name}" || -z "${dbgn_db_user}" ]]; then
        exitScript "ERROR: configure the PostgreSQL database name and user in settings.ini." 1
    fi
    if ! declare -p area_shapefile_mappings >/dev/null 2>&1 || \
       [[ ${#area_shapefile_mappings[@]} -eq 0 ]]; then
        exitScript "ERROR: configure area_shapefile_mappings in settings.ini." 1
    fi
    if ! declare -p grids_shapefile_mappings >/dev/null 2>&1 || \
       [[ ${#grids_shapefile_mappings[@]} -eq 0 ]]; then
        exitScript "ERROR: configure grids_shapefile_mappings in settings.ini." 1
    fi

    # Build an array of mapping indexed by filename from settings
    for mapping in "${area_shapefile_mappings[@]}"; do
        IFS='|' read -r filename type_code area_name area_code source extra_fields <<< "${mapping}"
        if [[ -z "${filename}" || -z "${type_code}" || -z "${area_name}" || -z "${area_code}" ]]; then
            exitScript "ERROR: invalid shapefile mapping '${mapping}' in settings.ini; expected filename|type_code|area_name|area_code|source|additional_field..." 1
        fi
        if [[ -n "${mapping_by_layer["${filename}"]-}" ]]; then
            exitScript "ERROR: duplicate mapping for shapefile layer '${filename}' in settings.ini." 1
        fi
        mapping_by_layer["${filename}"]="${mapping}"
    done

    for mapping in "${grids_shapefile_mappings[@]}"; do
        IFS='|' read -r filename type_code area_name area_code source extra_fields <<< "${mapping}"
        if [[ -z "${filename}" || -z "${type_code}" || -z "${area_name}" || -z "${area_code}" ]]; then
            exitScript "ERROR: invalid shapefile mapping '${mapping}' in settings.ini; expected filename|type_code|area_name|area_code|source|additional_field..." 1
        fi
        if [[ -n "${grids_mapping_by_layer["${filename}"]-}" ]]; then
            exitScript "ERROR: duplicate mapping for shapefile layer '${filename}' in settings.ini." 1
        fi
        grids_mapping_by_layer["${filename}"]="${mapping}"
    done

    # Build an array of all shapefiles in shp folder
    mapfile -d '' -t shapefiles < <(find "${shapefile_dir}" -type f -name '*.shp' -print0 | sort -z)
    if [[ ${#shapefiles[@]} -eq 0 ]]; then
        exitScript "ERROR: no shapefiles found in ${shapefile_dir}." 1
    fi

    # Build an array from the shapefiles array and extract the name of the layer from the filename
    for shapefile in "${shapefiles[@]}"; do
        layer="${shapefile##*/}"
        layer="${layer%.shp}"
        if [[ -z "${mapping_by_layer[$layer]-}" && -z "${grids_mapping_by_layer[$layer]-}" ]]; then
            exitScript "ERROR: no settings.ini mapping for shapefile layer '${layer}'." 1
        fi
        layers+=("${layer}")
    done

    # Create the temporary table to store shapefiles data
    PGPASSWORD="${dbgn_db_password}" psql \
        -v ON_ERROR_STOP=1 \
        -h "${dbgn_db_host}" -p "${dbgn_db_port}" \
        -U "${dbgn_db_user}" -d "${dbgn_db_name}" \
        -c "DROP TABLE IF EXISTS public.tmp_paca_areas_source;
            CREATE TABLE public.tmp_paca_areas_source (
                type_code text NOT NULL,
                area_name text,
                area_code text,
                source text,
                additional_data jsonb NOT NULL DEFAULT '{}'::jsonb,
                geom geometry(Geometry, 2154)
            );"

    # Insert shapefiles raw data in the temporary table
    local index
    for index in "${!layers[@]}"; do
        layer="${layers[index]}"
        if [[ -z "${mapping_by_layer[$layer]-}" ]]; then
            continue
        fi
        shapefile="${shapefiles[index]}"
        mapping="${mapping_by_layer["${layer}"]}"
        IFS='|' read -r filename type_code area_name area_code source extra_fields <<< "${mapping}"
        additional_fields=()
        if [[ -n "${extra_fields:-}" ]]; then
            IFS='|' read -r -a additional_fields <<< "${extra_fields}"
        fi
        additional_data_expression="'{}'::jsonb"
        if [[ ${#additional_fields[@]} -gt 0 ]]; then
            additional_data_expression="jsonb_build_object("
            for extra_index in "${!additional_fields[@]}"; do
                extra_field="${additional_fields[extra_index]}"
                if [[ "${extra_index}" -gt 0 ]]; then
                    additional_data_expression+=", "
                fi
                additional_data_expression+="'${extra_field}', \"${extra_field}\""
            done
            additional_data_expression+=")"
        fi

        printInfo "Load ${layer}.shp into staging table..."
        shp2pgsql -d -D -s 2154 -g geom -W UTF-8 "${shapefile}" "public.tmp_geom_${layer}" | \
            PGPASSWORD="${dbgn_db_password}" psql \
                -v ON_ERROR_STOP=1 \
                -h "${dbgn_db_host}" -p "${dbgn_db_port}" \
                -U "${dbgn_db_user}" -d "${dbgn_db_name}"

        PGPASSWORD="${dbgn_db_password}" psql \
            -v ON_ERROR_STOP=1 \
            -h "${dbgn_db_host}" -p "${dbgn_db_port}" \
            -U "${dbgn_db_user}" -d "${dbgn_db_name}" \
            -c "INSERT INTO public.tmp_paca_areas_source
                    (type_code, area_name, area_code, source, additional_data, geom)
                SELECT '${type_code}', '${type_code}: ' || ${area_name}::text, ${area_code}::text,
                    NULLIF('${source}', '')::text, ${additional_data_expression}, geom
                FROM public.tmp_geom_${layer};
                DROP TABLE public.tmp_geom_${layer};"
    done

    for index in "${!layers[@]}"; do
        layer="${layers[index]}"
        if [[ -z "${grids_mapping_by_layer[$layer]-}" ]]; then
            continue
        fi
        shapefile="${shapefiles[index]}"
        mapping="${grids_mapping_by_layer["${layer}"]}"
        IFS='|' read -r filename type_code area_name area_code source extra_fields <<< "${mapping}"
        additional_fields=()
        if [[ -n "${extra_fields:-}" ]]; then
            IFS='|' read -r -a additional_fields <<< "${extra_fields}"
        fi
        additional_data_expression="'{}'::jsonb"
        if [[ ${#additional_fields[@]} -gt 0 ]]; then
            additional_data_expression="jsonb_build_object("
            for extra_index in "${!additional_fields[@]}"; do
                extra_field="${additional_fields[extra_index]}"
                if [[ "${extra_index}" -gt 0 ]]; then
                    additional_data_expression+=", "
                fi
                additional_data_expression+="'${extra_field}', \"${extra_field}\""
            done
            additional_data_expression+=")"
        fi

        printInfo "Load ${layer}.shp into staging table..."
        shp2pgsql -d -D -s 2154 -g geom -W UTF-8 "${shapefile}" "public.tmp_geom_${layer}" | \
            PGPASSWORD="${dbgn_db_password}" psql \
                -v ON_ERROR_STOP=1 \
                -h "${dbgn_db_host}" -p "${dbgn_db_port}" \
                -U "${dbgn_db_user}" -d "${dbgn_db_name}"
        PGPASSWORD="${dbgn_db_password}" psql \
            -v ON_ERROR_STOP=1 \
            -h "${dbgn_db_host}" -p "${dbgn_db_port}" \
            -U "${dbgn_db_user}" -d "${dbgn_db_name}" \
            -c "INSERT INTO public.tmp_paca_areas_source
                    (type_code, area_name, area_code, source, additional_data, geom)
                SELECT '${type_code}', 'M' || ${area_name}::text, '${type_code}' || CASE
                        WHEN strpos(${area_name}::text, 'L93') > 0 THEN
                            substring(${area_name}::text FROM strpos(${area_name}::text, 'L93') + 3)
                        ELSE ${area_name}::text
                    END,
                    NULLIF('${source}', '')::text, ${additional_data_expression}, geom
                FROM public.tmp_geom_${layer};
                DROP TABLE public.tmp_geom_${layer};"
    done

    # Insert data in l_areas
    PGPASSWORD="${dbgn_db_password}" psql \
        -v ON_ERROR_STOP=1 \
        -h "${dbgn_db_host}" -p "${dbgn_db_port}" \
        -U "${dbgn_db_user}" -d "${dbgn_db_name}" \
        -f "${sql_file}"

    # Delete temp table
    PGPASSWORD="${dbgn_db_password}" psql \
        -v ON_ERROR_STOP=1 \
        -h "${dbgn_db_host}" -p "${dbgn_db_port}" \
        -U "${dbgn_db_user}" -d "${dbgn_db_name}" \
        -c "DROP TABLE IF EXISTS public.tmp_paca_areas_source;"
}

main "${@}"
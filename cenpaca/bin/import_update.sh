#!/bin/bash
# Encoding : UTF-8
# Import some updated, deleted or new data in GeoNature Database the CEN-PACA Fauna Data.

#+----------------------------------------------------------------------------------------------------------+
# Configure script execute options
set -euo pipefail

# DESC: Usage help
# ARGS: None
# OUTS: None
function printScriptUsage() {
    cat << EOF
Usage: ./$(basename $BASH_SOURCE)[options]
     -h | --help: display this help
     -v | --verbose: display more infos
     -x | --debug: display debug script infos
     -c | --config: path to config file to use (default : config/settings.ini)
EOF
    exit 0
}

# DESC: Parameter parser
# ARGS: $@ (optional): Arguments provided to the script
# OUTS: Variables indicating command-line parameters and options
function parseScriptOptions() {
    # Transform long options to short ones
    for arg in "${@}"; do
        shift
        case "${arg}" in
            "--help") set -- "${@}" "-h" ;;
            "--verbose") set -- "${@}" "-v" ;;
            "--debug") set -- "${@}" "-x" ;;
            "--config") set -- "${@}" "-c" ;;
            "--"*) exitScript "ERROR : parameter '${arg}' invalid ! Use -h option to know more." 1 ;;
            *) set -- "${@}" "${arg}"
        esac
    done

    while getopts "hvxc:" option; do
        case "${option}" in
            "h") printScriptUsage ;;
            "v") readonly verbose=true ;;
            "x") readonly debug=true; set -x ;;
            "c") setting_file_path="${OPTARG}" ;;
            *) exitScript "ERROR : parameter invalid ! Use -h option to know more." 1 ;;
        esac
    done
}

# DESC: Main control flow
# ARGS: $@ (optional): Arguments provided to the script
# OUTS: None
function main() {
    #+----------------------------------------------------------------------------------------------------------+
    # Load utils
    source "$(dirname "${BASH_SOURCE[0]}")/../../shared/lib/utils.bash"

    #+----------------------------------------------------------------------------------------------------------+
    # Init script
    initScript "${@}"
    parseScriptOptions "${@}"
    loadScriptConfig "${setting_file_path-}"
    redirectOutput "${cp_log_imports}"
    checkSuperuser

    #+----------------------------------------------------------------------------------------------------------+
    # Start script
    printInfo "${app_name} script started at: ${fmt_time_start}"

    downloadDataArchive
    extractArchive
    prepareDb

    buildTablePrefix

    parseCsv "source" "so"
    executeCopy "source"
    displayStats "source"
    executeUpgradeScript "source" "insert"
    executeUpgradeScript "source" "update"

    parseCsv "organism" "o"
    executeCopy "organism"
    displayStats "organism"
    executeUpgradeScript "organism" "insert"
    executeUpgradeScript "organism" "update"
    
    # List of lines with unknown organism codes:
    # 63ae155d-6046-4012-a78c-8f10f909a261: 2, 5, 8, 9, 14, 22, 28, 29, 37, 48, 54, 60, 62, 64, 65, 75, 80, 84, 95, 97, 99, 107, 108, 113, 114, 120, 121, 124, 153, 156, 157, 161, 164, 165, 173, 174, 188, 189, 194, 197, 200, 201, 202, 211, 212, 227, 237, 238, 248, 251, 259, 261, 263, 264, 265, 274, 277, 280, 286, 321, 399
    # 5a433bd0-2078-25d9-e053-2614a8c026f8: 68, 91, 246, 284, 292, 301, 304, 345, 425
    # 0b8960d0-4688-43ae-b428-8d54e8aed7d1: 299
    # 548257cf-8e0c-443a-a41d-5dfd09f26fea: 308
    # 5a433bd0-1fbe-25d9-e053-2614a8c026f8: 309
    # fb15dde4-a9b5-4727-acbc-244d67149c6e: 311
    # 29d0fbc6-922e-4856-911e-8a33d76d438c: 312
    # 5a433bd0-20dd-25d9-e053-2614a8c026f8: 323
    # 65327dcc-8b28-11eb-833a-fab7a7562f4a: 325
    # 5a433bd0-1fb2-25d9-e053-2614a8c026f8: 329
    # 43ec210b-df69-48ff-b62d-ad0f39b0a367: 330
    # ece32005-cc60-49aa-a2ff-d8f70c538832: 334
    # 3c4ba340-cc30-4036-b20f-7cead6b289d8: 337
    # 1261c13f-a972-41bf-84fd-39c0d1d4a46a: 346
    # 27a81ccb-9923-4b62-ba7d-b48f9929e99a: 355
    # 5a433bd0-1fcf-25d9-e053-2614a8c026f8: 358
    # a14a142d-a3f0-126f-e053-2614a8c0cfbe: 369
    # b89c5d33-4753-4a65-9ec1-5182daa1dd00: 370
    # c93b812a-f0cf-4adc-b6df-c349103cb150: 371
    # 4074bda6-9dcf-4c37-9027-709a284c7d2d: 381
    # 33d70857-d746-4798-839a-e0f27e942a50: 387
    # e2196374-e5f4-44b9-8ebf-3ec1388639a6: 389
    # 5a433bd0-204c-25d9-e053-2614a8c026f8: 391
    # 62f6dc18-1b62-0553-e053-2614a8c052d6: 398, 421
    # c70abd49-aadf-4382-8e47-91d89b75a872: 403
    # 1bca4adb-9b14-45d8-b36f-caf515528cda: 417
    # 5a433bd0-2022-25d9-e053-2614a8c026f8: 420
    # 5f832fc3-7e58-3553-e053-2614a8c09903: 438
    parseCsv "user" "u"
    executeCopy "user"
    displayStats "user"
    executeUpgradeScript "user" "insert"
    executeUpgradeScript "user" "update"

    parseCsv "acquisition framework" "af"
    executeCopy "acquisition framework"
    displayStats "acquisition framework"
    executeUpgradeScript "acquisition framework" "insert"
    executeUpgradeScript "acquisition framework" "update"

    # psql:<stdin>:163: ERREUR:  une instruction insert ou update sur la table « t_datasets » viole la contrainte de clé
    # étrangère « fk_t_datasets_t_acquisition_frameworks »
    # DÉTAIL : La clé (id_acquisition_framework)=(1057) n'est pas présente dans la table « t_acquisition_frameworks ».
    parseCsv "dataset" "d"
    executeCopy "dataset"
    displayStats "dataset"
    executeUpgradeScript "dataset" "insert"
    executeUpgradeScript "dataset" "update"

    parseCsv "synthese" "s"
    executeCopy "synthese"
    displayStats "synthese"
    executeUpgradeScript "synthese" "insert"
    executeUpgradeScript "synthese" "update"

    reloadCorAreaSynthese

    executeUpgradeScript "synthese" "delete"
    executeUpgradeScript "dataset" "delete"
    executeUpgradeScript "acquisition framework" "delete"
    executeUpgradeScript "user" "delete"
    executeUpgradeScript "organism" "delete"
    executeUpgradeScript "source" "delete"

    #+----------------------------------------------------------------------------------------------------------+
    # Display script execution infos
    displayTimeElapsed
}

function downloadDataArchive() {
    printMsg "Downloading ${app_code^^} data archive..."

    if [[ ! -f "${raw_dir}/${cp_filename_archive}" ]]; then
        downloadSftp "${sftp_user}" "${sftp_pwd}" \
            "${sftp_host}" "${sftp_port}" \
            "/${app_code}/${cp_filename_archive}" "${raw_dir}/${cp_filename_archive}"
     else
        printVerbose "Archive file \"${cp_filename_archive}\" already downloaded." ${Gra}
    fi
}

function extractArchive() {
    printMsg "Extract import data CSV files..."

    if [[ -f "${raw_dir}/${cp_filename_archive}" ]]; then
        if [[ ! -f "${raw_dir}/${cp_filename_synthese}" ]]; then
            cd "${raw_dir}/"
            tar jxvf "${raw_dir}/${cp_filename_archive}"
        else
            printVerbose "CSV files already extracted." ${Gra}
        fi
    fi
}

function prepareDb() {
    printMsg "Insert utils functions into GeoNature database..."
    export PGPASSWORD="${db_pass}"; \
        psql -h "${db_host}" -U "${db_user}" -d "${db_name}" \
            -f "${sql_shared_dir}/utils_functions.sql"
}

function buildTablePrefix() {
    table_prefix="${app_code}_${cp_import_date//-/}"
}

function parseCsv() {
    if [[ $# -lt 2 ]]; then
        exitScript "Missing required argument to ${FUNCNAME[0]}()!" 2
    fi

    local type="${1,,}"
    local type_abbr="${2,,}"

    local data_type="${type// /_}"
    local data_type_abbr=$(echo "${type}" | sed 's/\(.\)[^ ]* */\1/g')
    if [[ "${#data_type_abbr}" = "1" ]]; then
        data_type_abbr="${data_type}"
    fi
    declare -n csv_file="cp_filename_${data_type_abbr}"
    local csv_to_import="${csv_file%.csv}_rti.csv"

    # Exit if CSV file not found
    if ! [[ -f "${raw_dir}/${csv_file}" ]]; then
        return 0
    fi

    printMsg "Parse ${type^^} CSV file..."
    if [[ ! -f "${raw_dir}/${csv_to_import}" ]]; then
        cd "${root_dir}/import-parser/"
        pipenv run python ./bin/gn_import_parser.py \
            --type "${type_abbr}" \
            --config "${conf_dir}/parser_actions_update.ini" \
            "${raw_dir}/${csv_file}"
    else
        printVerbose "${type^^} CSV file already parsed." ${Gra}
    fi
}

function executeCopy() {
    if [[ $# -lt 1 ]]; then
        exitScript "Missing required argument to ${FUNCNAME[0]}()!" 2
    fi

    local type="${1,,}"

    local data_type="${type// /_}"
    local data_type_abbr=$(echo "${type}" | sed 's/\(.\)[^ ]* */\1/g')
    if [[ "${#data_type_abbr}" = "1" ]]; then
        data_type_abbr="${data_type}"
    fi
    declare -n csv_file="cp_filename_${data_type_abbr}"
    local csv_to_import="${csv_file%.csv}_rti.csv"

    # Exit if CSV file not found
    if ! [[ -f "${raw_dir}/${csv_file}" ]]; then
        return 0
    fi

    local table="${table_prefix}_${data_type}"
    local sql_file="${sql_shared_dir}/update/${data_type}/copy.sql"
    local psql_var="${data_type_abbr}ImportTable"

    printMsg "Copy ${type^^} in GeoNature database..."
    export PGPASSWORD="${db_super_pass}"; \
        psql -h "${db_host}" -U "${db_super_user}" -d "${db_name}" \
            -v "${psql_var}=${table}" \
            -v gnDbOwner="${db_user}" \
            -v csvFilePath="${raw_dir}/${csv_to_import}" \
            -f "${sql_file}"
}

function displayStats() {
    if [[ $# -lt 1 ]]; then
        exitScript "Missing required argument to ${FUNCNAME[0]}()!" 2
    fi

    local type="${1,,}"

    local data_type="${type// /_}"
    local table="${table_prefix}_${data_type}"
    local data_type="${type// /_}"
    local data_type_abbr=$(echo "${type}" | sed 's/\(.\)[^ ]* */\1/g')
    if [[ "${#data_type_abbr}" = "1" ]]; then
        data_type_abbr="${data_type}"
    fi
    declare -n csv_file="cp_filename_${data_type_abbr}"

    # Exit if CSV file not found
    if ! [[ -f "${raw_dir}/${csv_file}" ]]; then
        return 0
    fi

    printMsg "Display ${type^^} stats..."
    export PGPASSWORD="${db_pass}"; \
        psql -h "${db_host}" -U "${db_user}" -d "${db_name}" \
            -v importTable="${table}" \
            -f "${sql_shared_dir}/update/stats.sql"

}

function executeUpgradeScript() {
    if [[ $# -lt 2 ]]; then
        exitScript "Missing required argument to ${FUNCNAME[0]}()!" 2
    fi

    local type="${1,,}"
    local action="${2,,}"

    local data_type="${type// /_}"
    local data_type_abbr=$(echo "${type}" | sed 's/\(.\)[^ ]* */\1/g')
    if [[ "${#data_type_abbr}" = "1" ]]; then
        data_type_abbr="${data_type}"
    fi
    declare -n csv_file="cp_filename_${data_type_abbr}"

    # Exit if CSV file not found
    if ! [[ -f "${raw_dir}/${csv_file}" ]]; then
        return 0
    fi

    local table="${table_prefix}_${data_type}"
    local sql_file="${sql_shared_dir}/update/${data_type}/${action}.sql"
    local psql_var="${data_type_abbr}ImportTable"

    printMsg "${action^} ${type^^} in destination table..."
    export PGPASSWORD="${db_pass}"; \
        sed "s/\${${psql_var}}/${table}/g" "${sql_file}" | \
        psql -h "${db_host}" -U "${db_user}" -d "${db_name}" \
            -v "${psql_var}=${table}" \
            -f -
}

function reloadCorAreaSynthese() {
    printMsg "Reload cor_area_synthese table..."
    local table="${table_prefix}_synthese"
    local sql_file="${sql_shared_dir}/update/synthese/reload.sql"

    checkSuperuser
    export PGPASSWORD="${db_pass}"; \
        sed "s/\${syntheseImportTable}/${table}/g" "${sql_file}" | \
        psql -h "${db_host}" -U "${db_user}" -d "${db_name}" \
            -f -
}

main "${@}"

#!/bin/bash
set -euo pipefail

# Paramètres : racine hwmon, pilote, label, unité confirmée.
# Sortie : température entière en millidegrés Celsius.
# Retour : 0 si valide, 1 si erreur ; détails sur stderr.
lire_temperature() {
    local racine=$1 pilote=$2 label=$3 unite=$4
    local dossier fichier nom etiquette entree="" nombre=0
    local valeur defaut base signe=1

    if [[ "$unite" != "millidegree_Celsius" ]]; then
        echo "Température : unité non confirmée" >&2
        return 1
    fi

    if [[ ! -d "$racine" || ! -r "$racine" || ! -x "$racine" ]]; then
        echo "Température : répertoire des sondes inaccessible" >&2
        return 1
    fi

    for dossier in "$racine"/hwmon*; do
        [[ -d "$dossier" ]] || continue
        [[ -r "$dossier/name" ]] || continue
        nom=$(cat "$dossier/name") || return 1
        [[ "$nom" == "$pilote" ]] || continue

        for fichier in "$dossier"/temp*_label; do
            [[ -f "$fichier" ]] || continue
            etiquette=$(cat "$fichier") || return 1
            [[ "$etiquette" == "$label" ]] || continue

            entree="${fichier%_label}_input"
            nombre=$((nombre + 1))
        done
    done

    if (( nombre != 1 )); then
        echo "Température : canal absent ou ambigu" >&2
        return 1
    fi

    base=${entree%_input}

    if [[ -e "${base}_fault" ]]; then
        defaut=$(cat "${base}_fault") || return 1
        if [[ "$defaut" != "0" ]]; then
            echo "Température : sonde défaillante" >&2
            return 1
        fi
    fi

    if [[ -e "${base}_enable" ]]; then
        defaut=$(cat "${base}_enable") || return 1
        if [[ "$defaut" != "1" ]]; then
            echo "Température : sonde désactivée" >&2
            return 1
        fi
    fi

    valeur=$(cat "$entree") || return 1

    if [[ ! "$valeur" =~ ^-?[0-9]+$ ]]; then
        echo "Température : valeur non numérique" >&2
        return 1
    fi

    if [[ "$valeur" == -* ]]; then
        signe=-1
        valeur=${valeur#-}
    fi

    printf '%s\n' "$((signe * 10#$valeur))"
}

main() {
    local pilote=${1:-} label=${2:-} unite=${3:-}
    local valeur absolue signe=""

    # Aucune sonde configurée : absence normale dans cette VM.
    if [[ -z "$pilote" && -z "$label" && -z "$unite" ]]; then
        echo "metric=temperature status=UNAVAILABLE"
        return 0
    fi

    if [[ -z "$pilote" || -z "$label" || -z "$unite" ]]; then
        echo "Température : configuration incomplète" >&2
        echo "metric=temperature status=UNKNOWN"
        return 1
    fi

    if ! valeur=$(lire_temperature \
        /sys/class/hwmon "$pilote" "$label" "$unite"); then
        echo "metric=temperature status=UNKNOWN"
        return 1
    fi

    absolue=$valeur
    if (( valeur < 0 )); then
        signe="-"
        absolue=$((-valeur))
    fi

    printf 'Température : %s%d.%03d °C (valeur=%d m°C)\n' \
        "$signe" "$((absolue / 1000))" \
        "$((absolue % 1000))" "$valeur"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi

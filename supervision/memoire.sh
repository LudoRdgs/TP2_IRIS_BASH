#!/bin/bash
set -euo pipefail

# Lit un fichier meminfo et renvoie : total disponible.
# Retour : 0 si valide, 1 sinon ; erreurs sur stderr.
lire_memoire() {
    local fichier=$1 cle valeur unite reste
    local total="" disponible=""

    if [[ ! -r "$fichier" ]]; then
        echo "Mémoire : fichier illisible" >&2
        return 1
    fi

    while read -r cle valeur unite reste; do
        case "$cle" in
            MemTotal:|MemAvailable:)
                if [[ ! "$valeur" =~ ^[0-9]+$ ||
                      "$unite" != "kB" || -n "$reste" ]]; then
                    echo "Mémoire : champ ou unité invalide" >&2
                    return 1
                fi

                if [[ "$cle" == "MemTotal:" ]]; then
                    total=$((10#$valeur))
                else
                    disponible=$((10#$valeur))
                fi
                ;;
        esac
    done < "$fichier"

    if [[ -z "$total" || -z "$disponible" ]]; then
        echo "Mémoire : champ obligatoire absent" >&2
        return 1
    fi

    printf '%s %s\n' "$total" "$disponible"
}

# Reçoit total et disponible, en kB.
# Renvoie le taux entier en centièmes de pourcentage.
# Retour : 0 si valide, 1 sinon.
calculer_memoire() {
    local total=$1 disponible=$2

    if (( total <= 0 || disponible < 0 || disponible > total )); then
        echo "Mémoire : valeurs incohérentes" >&2
        return 1
    fi

    printf '%s\n' "$((10000 * (total - disponible) / total))"
}

main() {
    local valeurs total disponible taux

    if ! valeurs=$(lire_memoire "${1:-/proc/meminfo}"); then
        echo "metric=memory status=UNKNOWN"
        return 1
    fi

    read -r total disponible <<< "$valeurs"

    if ! taux=$(calculer_memoire "$total" "$disponible"); then
        echo "metric=memory status=UNKNOWN"
        return 1
    fi

    printf 'Mémoire utilisée : %d.%02d %% (valeur=%d)\n' \
        "$((taux / 100))" "$((taux % 100))" "$taux"
}

# Permet aux tests de charger les fonctions sans lancer main.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi

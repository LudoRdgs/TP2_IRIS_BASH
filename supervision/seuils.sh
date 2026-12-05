#!/bin/bash
set -euo pipefail

# Usage : seuils.sh fichier mesure
# Sortie : WARN CRIT hysteresis ; retour 1 si configuration invalide.
main() {
    if (( $# != 2 )); then
        echo "Usage : $0 fichier mesure" >&2
        return 2
    fi

    local fichier=$1 recherche=$2
    local mesure warn crit hysteresis reste resultat="" nombre=0
    local -A vus=()

    if [[ ! -r "$fichier" ]]; then
        echo "Seuils : configuration illisible" >&2
        return 1
    fi

    while read -r mesure warn crit hysteresis reste ||
        [[ -n "$mesure" ]]; do

        [[ -n "$mesure" ]] || continue
        [[ "$mesure" != \#* ]] || continue

        case "$mesure" in
            cpu|memory|disk|temperature) ;;
            *)
                echo "Seuils : mesure inconnue" >&2
                return 1
                ;;
        esac

        if [[ -n "${vus[$mesure]:-}" || -n "$reste" ||
              ! "$warn" =~ ^[0-9]{1,6}$ ||
              ! "$crit" =~ ^[0-9]{1,6}$ ||
              ! "$hysteresis" =~ ^[0-9]{1,6}$ ]]; then
            echo "Seuils : ligne invalide ou dupliquée" >&2
            return 1
        fi

        warn=$((10#$warn))
        crit=$((10#$crit))
        hysteresis=$((10#$hysteresis))

        if (( warn <= 0 || crit <= warn ||
              hysteresis <= 0 || hysteresis > warn )); then
            echo "Seuils : valeurs incohérentes" >&2
            return 1
        fi

        if [[ "$mesure" != temperature ]] && (( crit > 10000 )); then
            echo "Seuils : pourcentage supérieur à 100 %" >&2
            return 1
        fi

        vus[$mesure]=1
        nombre=$((nombre + 1))

        if [[ "$mesure" == "$recherche" ]]; then
            resultat="$warn $crit $hysteresis"
        fi
    done < "$fichier"

    if (( nombre != 4 )) || [[ -z "$resultat" ]]; then
        echo "Seuils : quatre mesures distinctes requises" >&2
        return 1
    fi

    printf '%s\n' "$resultat"
}

main "$@"

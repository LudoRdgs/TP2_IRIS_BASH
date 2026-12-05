#!/bin/bash
set -euo pipefail

declare -A compteurs=()
invalides=0
autres=0
mesures=0

# Traite également une dernière ligne sans saut de ligne.
while IFS= read -r ligne || [[ -n "$ligne" ]]; do
    evenement=""
    metrique=""
    statut=""
    incorrect=0
    declare -A vus=()

    read -r -a champs <<< "$ligne"

    if (( ${#champs[@]} == 0 )); then
        incorrect=1
    fi

    for champ in "${champs[@]}"; do
        if [[ "$champ" != *=* ]]; then
            incorrect=1
            continue
        fi

        cle=${champ%%=*}
        valeur=${champ#*=}

        if [[ ! "$cle" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ||
              -z "$valeur" ]]; then
            incorrect=1
            continue
        fi

        if [[ -n "${vus[$cle]:-}" ]]; then
            incorrect=1
            continue
        fi
        vus[$cle]=1

        case "$cle" in
            event) evenement=$valeur ;;
            metric) metrique=$valeur ;;
            status) statut=$valeur ;;
        esac
    done

    if (( incorrect )) || [[ -z "$evenement" ]]; then
        invalides=$((invalides + 1))
        continue
    fi

    if [[ "$evenement" != sample ]]; then
        autres=$((autres + 1))
        continue
    fi

    case "$metrique" in
        cpu|memory|disk|temperature) ;;
        *)
            invalides=$((invalides + 1))
            continue
            ;;
    esac

    case "$statut" in
        INIT|OK|WARN|CRIT|UNKNOWN|UNAVAILABLE) ;;
        *)
            invalides=$((invalides + 1))
            continue
            ;;
    esac

    index="$metrique:$statut"
    compteurs[$index]=$(( ${compteurs[$index]:-0} + 1 ))
    mesures=$((mesures + 1))
done

for metrique in cpu memory disk temperature; do
    for statut in INIT OK WARN CRIT UNKNOWN UNAVAILABLE; do
        index="$metrique:$statut"
        printf 'metric=%s status=%s count=%s\n' \
            "$metrique" "$statut" "${compteurs[$index]:-0}"
    done
done

printf 'summary samples=%s other_events=%s invalid_lines=%s\n' \
    "$mesures" "$autres" "$invalides"

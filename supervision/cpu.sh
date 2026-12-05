#!/bin/bash
set -euo pipefail

# Lit les huit premiers compteurs de la ligne CPU globale.
# Paramètre : fichier au format /proc/stat.
# Sortie : huit entiers ; retour 1 et erreur sur stderr si invalide.
lire_cpu() {
    local fichier=$1 ligne i
    local -a champs

    if ! IFS= read -r ligne < "$fichier"; then
        echo "CPU : première ligne illisible" >&2
        return 1
    fi

    read -r -a champs <<< "$ligne"

    if [[ "${champs[0]:-}" != "cpu" || ${#champs[@]} -lt 9 ]]; then
        echo "CPU : ligne globale absente ou incomplète" >&2
        return 1
    fi

    for ((i = 1; i <= 8; i++)); do
        if [[ ! "${champs[i]}" =~ ^[0-9]+$ ]]; then
            echo "CPU : compteur invalide" >&2
            return 1
        fi
        champs[i]=$((10#${champs[i]}))
    done

    # guest et guest_nice sont déjà inclus dans user et nice.
    printf '%s %s %s %s %s %s %s %s\n' "${champs[@]:1:8}"
}

# Paramètres : deux chaînes de huit compteurs, avant puis après.
# Sortie : exécution, iowait et steal en centièmes de pourcentage.
# Retour : 1 si un compteur diminue ou si le total ne progresse pas.
calculer_cpu() {
    local -a avant apres delta
    local i total=0 execution
    read -r -a avant <<< "$1"
    read -r -a apres <<< "$2"

    if (( ${#avant[@]} != 8 || ${#apres[@]} != 8 )); then
        echo "CPU : huit compteurs attendus par relevé" >&2
        return 1
    fi

    for ((i = 0; i < 8; i++)); do
        if [[ ! "${avant[i]}" =~ ^[0-9]+$ ||
              ! "${apres[i]}" =~ ^[0-9]+$ ]]; then
            echo "CPU : compteur non numérique" >&2
            return 1
        fi

        delta[i]=$((10#${apres[i]} - 10#${avant[i]}))

        if (( delta[i] < 0 )); then
            echo "CPU : compteur en diminution" >&2
            return 1
        fi

        total=$((total + delta[i]))
    done

    if (( total <= 0 )); then
        echo "CPU : total sans progression" >&2
        return 1
    fi

    # Exécution = user + nice + system + irq + softirq.
    execution=$((delta[0] + delta[1] + delta[2] + delta[5] + delta[6]))

    printf '%s %s %s\n' \
        "$((10000 * execution / total))" \
        "$((10000 * delta[4] / total))" \
        "$((10000 * delta[7] / total))"
}

main() {
    local avant apres mesures execution iowait steal

    if ! avant=$(lire_cpu /proc/stat); then
        echo "metric=cpu status=UNKNOWN"
        return 1
    fi

    sleep 1

    if ! apres=$(lire_cpu /proc/stat); then
        echo "metric=cpu status=UNKNOWN"
        return 1
    fi

    if ! mesures=$(calculer_cpu "$avant" "$apres"); then
        echo "metric=cpu status=UNKNOWN"
        return 1
    fi

    read -r execution iowait steal <<< "$mesures"

    printf 'CPU exécution : %d.%02d %%\n' \
        "$((execution / 100))" "$((execution % 100))"
    printf 'CPU iowait    : %d.%02d %%\n' \
        "$((iowait / 100))" "$((iowait % 100))"
    printf 'CPU steal     : %d.%02d %%\n' \
        "$((steal / 100))" "$((steal % 100))"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi

#!/bin/bash
set -euo pipefail

# Recherche un montage exact dans mountinfo.
# Paramètres : fichier mountinfo, point de montage sans espace.
# Sortie : identité du montage ; retour 1 si absent ou ambigu.
lire_montage() {
    local fichier=$1 cible=$2 ligne identite="" nombre=0
    local -a champs

    if [[ ! -r "$fichier" ]]; then
        echo "Disque : mountinfo illisible" >&2
        return 1
    fi

    while IFS= read -r ligne; do
        read -r -a champs <<< "$ligne"
        if [[ "${champs[4]:-}" == "$cible" ]]; then
            identite="${champs[*]:0:5}"
            nombre=$((nombre + 1))
        fi
    done < "$fichier"

    if (( nombre != 1 )); then
        echo "Disque : montage absent ou ambigu : $cible" >&2
        return 1
    fi

    printf '%s\n' "$identite"
}

# Paramètres : blocs totaux, libres et disponibles.
# Sortie : occupation en centièmes de pourcentage.
# Retour : 1 si les valeurs sont invalides.
calculer_disque() {
    local b=$1 f=$2 a=$3 valeur utilises denominateur

    for valeur in "$b" "$f" "$a"; do
        if [[ ! "$valeur" =~ ^[0-9]+$ ]]; then
            echo "Disque : compteur non numérique" >&2
            return 1
        fi
    done

    b=$((10#$b))
    f=$((10#$f))
    a=$((10#$a))

    if (( b <= 0 || f > b || a > f )); then
        echo "Disque : compteurs incohérents" >&2
        return 1
    fi

    utilises=$((b - f))
    denominateur=$((utilises + a))

    if (( denominateur <= 0 )); then
        echo "Disque : dénominateur nul" >&2
        return 1
    fi

    printf '%s\n' "$((10000 * utilises / denominateur))"
}

# Mesure le montage racine uniquement.
# Retour : 1 si la lecture échoue ou si le montage change.
mesurer_disque() {
    local avant apres compteurs b f a taille inodes libres taux

    avant=$(lire_montage /proc/self/mountinfo /) || return 1

    if ! compteurs=$(stat -f --format='%b %f %a %S %c %d' -- /); then
        echo "Disque : lecture des compteurs impossible" >&2
        return 1
    fi

    apres=$(lire_montage /proc/self/mountinfo /) || return 1

    if [[ "$avant" != "$apres" ]]; then
        echo "Disque : identité du montage modifiée" >&2
        return 1
    fi

    read -r b f a taille inodes libres <<< "$compteurs"
    taux=$(calculer_disque "$b" "$f" "$a") || return 1
    printf '%s\n' "$taux"
}

main() {
    local taux

    if ! taux=$(mesurer_disque); then
        echo "metric=disk status=UNKNOWN"
        return 1
    fi

    printf 'Occupation racine : %d.%02d %% (valeur=%d)\n' \
        "$((taux / 100))" "$((taux % 100))" "$taux"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi

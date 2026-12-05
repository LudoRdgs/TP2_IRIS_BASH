#!/bin/bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/alertes.sh"

# Usage : bash etat.sh mesure valeur repertoire
# Cette étape conserve l'état ; elle ne crée pas encore d'événement.
main() {
    if (( $# != 3 )); then
        echo "Usage : $0 mesure valeur repertoire" >&2
        return 2
    fi

    local mesure=$1 valeur=$2 repertoire=$3
    local fichier resultat temporaire contenu
    local etat=INIT dernier=INIT candidat=INIT compteur=0
    local changement reste

    case "$mesure" in
        cpu|memory|disk|temperature) ;;
        *)
            echo "Mesure inconnue" >&2
            return 2
            ;;
    esac

    umask 077
    mkdir -p -- "$repertoire"

    # Le verrou reste détenu jusqu'à la fin du programme.
    exec 9>"$repertoire/.lock"
    if ! flock -n 9; then
        echo "État : une autre exécution est en cours" >&2
        return 1
    fi

    fichier="$repertoire/$mesure.state"

    if [[ -e "$fichier" ]]; then
        contenu=$(cat -- "$fichier") || return 1

        # Aucune utilisation de source ou eval sur les données.
        if [[ "$contenu" == *$'\n'* ]]; then
            echo "État : fichier multiligne invalide" >&2
            return 1
        fi

        read -r etat dernier candidat compteur reste <<< "$contenu"

        if [[ -z "$etat" || -z "$dernier" ||
              -z "$candidat" || -z "$compteur" || -n "$reste" ]]; then
            echo "État : fichier incomplet ou invalide" >&2
            return 1
        fi
    fi

    resultat=$(avancer_etat "$mesure" "$valeur" \
        "$etat" "$dernier" "$candidat" "$compteur") || return 1

    read -r etat dernier candidat compteur changement <<< "$resultat"

    # Écriture dans le même répertoire, puis remplacement atomique.
    temporaire=$(mktemp "$repertoire/.state.XXXXXX")
    if ! printf '%s %s %s %s\n' \
        "$etat" "$dernier" "$candidat" "$compteur" > "$temporaire"; then
        rm -f -- "$temporaire"
        return 1
    fi

    if ! mv -- "$temporaire" "$fichier"; then
        rm -f -- "$temporaire"
        return 1
    fi

    printf 'metric=%s status=%s last_valid=%s candidate=%s count=%s changed=%s\n' \
        "$mesure" "$etat" "$dernier" "$candidat" "$compteur" "$changement"

    # Une erreur de collecte doit produire un code technique non nul.
    if [[ "$etat" == UNKNOWN ]]; then
        return 1
    fi
}

main "$@"

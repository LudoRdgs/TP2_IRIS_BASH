#!/bin/bash
set -euo pipefail

# Usage : transition.sh repertoire real|integration|fixture mesure valeur
# Les fonctions et le createur d'evenements restent dans le meme dossier.
scripts=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$scripts/alertes.sh"

if (( $# != 4 )); then
    echo "Usage : $0 repertoire real|integration|fixture mesure valeur" >&2
    exit 2
fi
repertoire=$1
origine=$2
mesure=$3
valeur=$4
case "$origine" in real|integration|fixture) ;; *) exit 2 ;; esac
case "$mesure" in cpu|memory|disk|temperature) ;; *) exit 2 ;; esac

umask 077
base="$repertoire/$origine"
mkdir -p -- "$base/states" "$base/pending" "$base/archive"

# Ordre fixe : verrou de collecte, puis verrou d'envoi.
# Le second empeche l'emetteur de deplacer un evenement pendant la reprise.
exec 8>"$base/.collect.lock"
flock -n 8 || { echo "Transition : collecte deja en cours" >&2; exit 1; }
exec 7>"$base/.send.lock"
flock -w 10 7 || { echo "Transition : emetteur occupe" >&2; exit 1; }

journal="$base/.transaction"

# Une transaction contient le nouvel etat ET le contenu de l'evenement.
# Elle est publiee par renommage avant toute modification de l'etat final.
reprendre() {
    local cible temporaire evenement nom destination
    local -a evenements
    [[ -d "$journal" ]] || return 0
    cible=$(cat -- "$journal/metric") || return 1
    case "$cible" in cpu|memory|disk|temperature) ;; *)
        echo "Transition : journal invalide, examen necessaire" >&2
        return 1 ;;
    esac
    [[ -s "$journal/state" ]] || return 1

    shopt -s nullglob
    evenements=("$journal/$origine/pending/"*.event)
    if (( ${#evenements[@]} > 1 )); then
        echo "Transition : journal ambigu" >&2
        return 1
    fi

    for evenement in "${evenements[@]}"; do
        nom=${evenement##*/}
        # Si l'evenement est deja archive, ne pas le remettre en attente.
        if [[ -e "$base/archive/$nom" ]]; then
            cmp -- "$evenement" "$base/archive/$nom" || return 1
        elif [[ -e "$base/pending/$nom" ]]; then
            cmp -- "$evenement" "$base/pending/$nom" || return 1
        else
            temporaire=$(mktemp "$base/pending/.recover.XXXXXX")
            cp -- "$evenement" "$temporaire" || return 1
            mv -- "$temporaire" "$base/pending/$nom" || return 1
        fi
    done

    temporaire=$(mktemp "$base/states/.recover.XXXXXX")
    cp -- "$journal/state" "$temporaire" || return 1
    mv -- "$temporaire" "$base/states/$cible.state" || return 1

    # Le renommage retire atomiquement le journal actif. Une interruption
    # pendant le nettoyage ne laisse ainsi aucun journal partiellement efface.
    destination=$(mktemp -d "$base/.committed.XXXXXX")
    rmdir -- "$destination" || return 1
    mv -- "$journal" "$destination" || return 1
    rm -rf -- "$destination"
    printf 'event=recovery source=%s metric=%s status=COMMITTED\n' \
        "$origine" "$cible" >&2
}

reprendre

etat=INIT
dernier=INIT
candidat=INIT
compteur=0
fichier="$base/states/$mesure.state"
if [[ -e "$fichier" ]]; then
    contenu=$(cat -- "$fichier")
    if [[ "$contenu" == *$'\n'* ]]; then
        echo "Transition : etat multiligne invalide" >&2
        exit 1
    fi
    read -r etat dernier candidat compteur reste <<< "$contenu"
    if [[ -z "$etat" || -z "$dernier" || -z "$candidat" ||
          -z "$compteur" || -n "$reste" ]]; then
        echo "Transition : etat incomplet" >&2
        exit 1
    fi
fi

resultat=$(avancer_etat "$mesure" "$valeur" \
    "$etat" "$dernier" "$candidat" "$compteur")
read -r etat dernier candidat compteur changement <<< "$resultat"

preparation=$(mktemp -d "$base/.prepare.XXXXXX")
printf '%s\n' "$mesure" > "$preparation/metric"
printf '%s %s %s %s\n' "$etat" "$dernier" "$candidat" "$compteur" \
    > "$preparation/state"

if [[ "$changement" == 1 ]]; then
    bash "$scripts/evenement.sh" "$preparation" "$origine" \
        "$mesure" "$etat" >/dev/null
fi

mv -- "$preparation" "$journal"

# Point d'arret de test : autorise uniquement sur les simulations.
if [[ "$origine" == fixture && "${TP2_STOP_APRES_JOURNAL:-0}" == 1 ]]; then
    echo "Transition : interruption simulee apres publication du journal" >&2
    exit 75
fi

reprendre
printf 'event=sample source=%s metric=%s status=%s last_valid=%s candidate=%s count=%s changed=%s\n' \
    "$origine" "$mesure" "$etat" "$dernier" "$candidat" "$compteur" "$changement"
[[ "$etat" != UNKNOWN ]]

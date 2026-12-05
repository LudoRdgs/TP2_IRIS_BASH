#!/bin/bash
set -euo pipefail

# Usage : evenement.sh repertoire source mesure etat
# Sources : real, integration ou fixture.
# Sortie : chemin du fichier créé.
main() {
    if (( $# != 4 )); then
        echo "Usage : $0 repertoire source mesure etat" >&2
        return 2
    fi

    local repertoire=$1 source=$2 mesure=$3 etat=$4
    local id date_evenement attente temporaire destination

    case "$source" in
        real|integration|fixture) ;;
        *)
            echo "Événement : source invalide" >&2
            return 2
            ;;
    esac

    case "$mesure" in
        cpu|memory|disk|temperature) ;;
        *)
            echo "Événement : mesure invalide" >&2
            return 2
            ;;
    esac

    case "$etat" in
        OK|WARN|CRIT|UNKNOWN|UNAVAILABLE) ;;
        *)
            echo "Événement : état invalide" >&2
            return 2
            ;;
    esac

    umask 077
    attente="$repertoire/$source/pending"
    mkdir -p -- "$attente"

    # Verrou distinct de celui qui protège l'état des mesures.
    exec 9>"$repertoire/$source/.events.lock"
    if ! flock -n 9; then
        echo "Événement : création déjà en cours" >&2
        return 1
    fi

    IFS= read -r id < /proc/sys/kernel/random/uuid
    if [[ ! "$id" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
        echo "Événement : identifiant invalide" >&2
        return 1
    fi

    date_evenement=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    destination="$attente/$id.event"

    if [[ -e "$destination" ]]; then
        echo "Événement : identifiant déjà utilisé" >&2
        return 1
    fi

    temporaire=$(mktemp "$attente/.event.XXXXXX")
    trap 'rm -f -- "${temporaire:-}"' RETURN

    printf 'id=%s source=%s event=transition metric=%s status=%s timestamp=%s\n' \
        "$id" "$source" "$mesure" "$etat" "$date_evenement" \
        > "$temporaire"

    mv -- "$temporaire" "$destination"
    printf '%s\n' "$destination"
}

main "$@"

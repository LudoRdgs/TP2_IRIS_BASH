#!/bin/bash
set -euo pipefail

# Usage : envoyer.sh repertoire real|integration
# Récepteur local uniquement.
# Retour : 1 si un envoi échoue, 0 sinon, 2 si arguments invalides.
main() (
    if (( $# != 2 )); then
        echo "Usage : $0 repertoire real|integration" >&2
        exit 2
    fi

    repertoire=$1
    source=$2

    case "$source" in
        real|integration) ;;
        *)
            echo "Envoi : source interdite, notamment fixture" >&2
            exit 2
            ;;
    esac

    command -v curl >/dev/null || {
        echo "Envoi : curl absent" >&2
        exit 1
    }

    umask 077
    base="$repertoire/$source"
    mkdir -p -- "$base/pending" "$base/archive"

    exec 9>"$base/.send.lock"
    flock -n 9 || {
        echo "Envoi : une autre exécution est en cours" >&2
        exit 1
    }

    reponse=$(mktemp "$base/.response.XXXXXX")
    trap 'rm -f -- "$reponse"' EXIT

    nombre=0
    echec=0

    for fichier in "$base/pending/"*.event; do
        [[ -f "$fichier" ]] || continue
        (( nombre < 4 )) || break
        nombre=$((nombre + 1))

        nom=${fichier##*/}
        id=${nom%.event}

        if [[ ! "$id" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
            echo "Envoi : identifiant invalide : $nom" >&2
            echec=1
            continue
        fi

        # Vérifie aussi la source dans le contenu avant toute requête.
        if ! grep -Eq \
            "^id=$id source=$source event=transition metric=(cpu|memory|disk|temperature) status=(OK|WARN|CRIT|UNKNOWN|UNAVAILABLE) timestamp=[^ ]+$" \
            "$fichier"; then
            echo "Envoi : contenu ou source invalide : $nom" >&2
            echec=1
            continue
        fi

        if ! code=$(curl --silent --show-error \
            --noproxy '*' \
            --connect-timeout 2 --max-time 5 \
            --header 'Content-Type: text/plain' \
            --data-binary "@$fichier" \
            --output "$reponse" \
            --write-out '%{http_code}' \
            http://127.0.0.1:9080/); then
            echo "Envoi : échec réseau, événement conservé : $id" >&2
            echec=1
            continue
        fi

        if [[ "$code" != 202 || "$(cat "$reponse")" != "ACK $id" ]]; then
            echo "Envoi : accusé invalide (HTTP $code), événement conservé : $id" >&2
            echec=1
            continue
        fi

        if [[ -e "$base/archive/$nom" ]]; then
            echo "Envoi : archive déjà présente, examen nécessaire : $id" >&2
            echec=1
            continue
        fi

        mv -- "$fichier" "$base/archive/$nom"
        printf 'event=delivery id=%s source=%s status=ACK\n' "$id" "$source"
    done

    exit "$echec"
)

main "$@"

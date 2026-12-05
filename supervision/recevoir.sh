#!/bin/bash
set -euo pipefail
export LC_ALL=C

# Traite une requête HTTP sur stdin et répond sur stdout.
# Paramètre : répertoire de stockage des événements reçus.
repondre() {
    local code=$1 raison=$2 texte=$3
    printf 'HTTP/1.1 %s %s\r\n' "$code" "$raison"
    printf 'Content-Type: text/plain\r\n'
    printf 'Content-Length: %s\r\n' "${#texte}"
    printf 'Connection: close\r\n\r\n%s' "$texte"
    exit 0
}

repertoire=${1:?Répertoire de réception requis}
umask 077
mkdir -p -- "$repertoire"

if ! IFS= read -r -t 5 requete; then
    repondre 400 'Bad Request' 'Requete illisible'
fi
requete=${requete%$'\r'}

if [[ "$requete" != 'POST / HTTP/1.1' &&
      "$requete" != 'POST / HTTP/1.0' ]]; then
    repondre 400 'Bad Request' 'POST / attendu'
fi

longueur=""
fin=0

for ((i = 0; i < 32; i++)); do
    if ! IFS= read -r -t 5 ligne; then
        repondre 400 'Bad Request' 'Entetes incomplets'
    fi
    ligne=${ligne%$'\r'}

    if [[ -z "$ligne" ]]; then
        fin=1
        break
    fi

    if [[ "$ligne" != *:* ]]; then
        repondre 400 'Bad Request' 'Entete invalide'
    fi

    nom=${ligne%%:*}
    valeur=${ligne#*:}
    valeur="${valeur#"${valeur%%[![:blank:]]*}"}"
    valeur="${valeur%"${valeur##*[![:blank:]]}"}"

    case "${nom,,}" in
        content-length)
            if [[ -n "$longueur" || ! "$valeur" =~ ^[0-9]{1,4}$ ]]; then
                repondre 400 'Bad Request' 'Longueur invalide'
            fi
            longueur=$valeur
            ;;
        transfer-encoding|expect)
            repondre 400 'Bad Request' 'Encodage non pris en charge'
            ;;
    esac
done

if (( fin != 1 )) || [[ -z "$longueur" ]]; then
    repondre 400 'Bad Request' 'Longueur requise'
fi

longueur=$((10#$longueur))
if (( longueur < 1 || longueur > 2048 )); then
    repondre 400 'Bad Request' 'Taille refusee'
fi

if ! IFS= read -r -N "$longueur" -t 5 contenu; then
    repondre 400 'Bad Request' 'Corps incomplet'
fi

# Notre format autorise une seule ligne et un saut final facultatif.
contenu=${contenu%$'\n'}

motif='^id=([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}) source=(real|integration) event=transition metric=(cpu|memory|disk|temperature) status=(OK|WARN|CRIT|UNKNOWN|UNAVAILABLE) timestamp=[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'

if [[ ! "$contenu" =~ $motif ]]; then
    repondre 400 'Bad Request' 'Evenement invalide ou source interdite'
fi

id=${BASH_REMATCH[1]}

# Un seul processus décide à la fois pour les identifiants reçus.
exec 9>"$repertoire/.lock"
if ! flock -w 2 9; then
    repondre 503 'Service Unavailable' 'Recepteur occupe'
fi

destination="$repertoire/$id.event"

if [[ -e "$destination" ]]; then
    if ! existant=$(cat -- "$destination"); then
        repondre 500 'Internal Server Error' 'Lecture impossible'
    fi

    if [[ "$existant" != "$contenu" ]]; then
        repondre 409 'Conflict' 'Identifiant reutilise avec contenu different'
    fi
else
    temporaire=$(mktemp "$repertoire/.received.XXXXXX")
    trap 'rm -f -- "${temporaire:-}"' EXIT

    if ! printf '%s\n' "$contenu" > "$temporaire"; then
        repondre 500 'Internal Server Error' 'Ecriture impossible'
    fi

    if ! mv -- "$temporaire" "$destination"; then
        repondre 500 'Internal Server Error' 'Archivage impossible'
    fi
fi

printf 'event=received id=%s\n' "$id" >&2
repondre 202 Accepted "ACK $id"

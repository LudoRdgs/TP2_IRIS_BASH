#!/bin/bash
set -euo pipefail

scripts="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dossier=$(mktemp -d)
trap 'rm -rf "$dossier"' EXIT

{
    printf '%s\n' \
        'event=sample metric=cpu status=OK value=100' \
        'status=CRIT value=9600 metric=cpu event=sample' \
        'metric=memory event=sample status=WARN' \
        'ligne incorrecte' \
        'event=delivery id=test status=ACK' \
        'event=sample metric=disk status=INVENTE' \
        'event=sample metric=cpu status=OK status=CRIT'

    # Dernière ligne volontairement sans saut final.
    printf '%s' 'status=UNAVAILABLE event=sample metric=temperature'
} > "$dossier/journal"

bash "$scripts/log-summary.sh" \
    < "$dossier/journal" > "$dossier/resultat"

for attendu in \
    'metric=cpu status=OK count=1' \
    'metric=cpu status=CRIT count=1' \
    'metric=memory status=WARN count=1' \
    'metric=temperature status=UNAVAILABLE count=1' \
    'summary samples=4 other_events=1 invalid_lines=3'
do
    if ! grep -Fxq "$attendu" "$dossier/resultat"; then
        echo "ÉCHEC : $attendu" >&2
        cat "$dossier/resultat"
        exit 1
    fi
done

echo "PASS : clés dans un ordre variable"
echo "PASS : états comptés par métrique"
echo "PASS : lignes invalides et clés dupliquées séparées"
echo "PASS : événements autres que sample séparés"
echo "PASS : dernière ligne sans saut final traitée"

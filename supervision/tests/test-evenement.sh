#!/bin/bash
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/evenement.sh"
dossier=$(mktemp -d)
trap 'rm -rf "$dossier"' EXIT

premier=$(bash "$script" "$dossier" fixture memory WARN)
contenu_initial=$(cat "$premier")

second=$(bash "$script" "$dossier" fixture memory WARN)

[[ "$premier" != "$second" ]]
[[ -f "$premier" && -f "$second" ]]
echo "PASS : deux événements ont des fichiers distincts"

read -r id1 reste < "$premier"
read -r id2 reste < "$second"
[[ "$id1" != "$id2" ]]
echo "PASS : identifiants distincts"

[[ "$(cat "$premier")" == "$contenu_initial" ]]
echo "PASS : premier événement inchangé"

grep -Eq \
    '^id=[0-9a-f-]+ source=fixture event=transition metric=memory status=WARN timestamp=[^ ]+$' \
    "$premier"
echo "PASS : contenu et source fixture conservés"

[[ ! -e "$dossier/real" && ! -e "$dossier/integration" ]]
echo "PASS : événements simulés séparés des autres sources"

if bash "$script" "$dossier" source_invalide memory WARN \
    >"$dossier/sortie" 2>"$dossier/erreur"; then
    echo "ÉCHEC : source invalide acceptée" >&2
    exit 1
fi

[[ -s "$dossier/erreur" ]]
echo "PASS : source invalide refusée avec erreur sur stderr"

if bash "$script" "$dossier" fixture memory ETAT_INVALIDE \
    >"$dossier/sortie" 2>"$dossier/erreur"; then
    echo "ÉCHEC : état invalide accepté" >&2
    exit 1
fi

[[ -s "$dossier/erreur" ]]
echo "PASS : état invalide refusé avec erreur sur stderr"

echo "Tous les tests de création d'événements ont réussi."

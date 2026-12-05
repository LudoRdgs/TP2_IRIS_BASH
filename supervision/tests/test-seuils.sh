#!/bin/bash
set -euo pipefail

scripts="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dossier=$(mktemp -d)
trap 'rm -rf "$dossier"' EXIT

cat > "$dossier/valide" <<'DATA'
cpu 8500 9500 500
memory 8000 9000 500
disk 8000 9000 500
temperature 70000 85000 5000
DATA

verifier_refus() {
    local description=$1 fichier=$2

    if bash "$scripts/seuils.sh" "$fichier" cpu \
        >"$dossier/sortie" 2>"$dossier/erreur"; then
        echo "ÉCHEC : $description accepté" >&2
        exit 1
    fi

    [[ -s "$dossier/erreur" ]]
    echo "PASS : $description refusé avec erreur sur stderr"
}

resultat=$(bash "$scripts/seuils.sh" "$dossier/valide" cpu)
[[ "$resultat" == "8500 9500 500" ]]
echo "PASS : configuration valide"

sed '/^disk /d' "$dossier/valide" > "$dossier/absent"
verifier_refus "mesure manquante" "$dossier/absent"

cp "$dossier/valide" "$dossier/doublon"
printf 'cpu 8500 9500 500\n' >> "$dossier/doublon"
verifier_refus "mesure dupliquée" "$dossier/doublon"

sed 's/cpu 8500 9500 500/cpu 9500 8500 500/' \
    "$dossier/valide" > "$dossier/inverse"
verifier_refus "seuils inversés" "$dossier/inverse"

sed 's/cpu 8500 9500 500/cpu 8500 11000 500/' \
    "$dossier/valide" > "$dossier/limite"
verifier_refus "pourcentage supérieur à 100 %" "$dossier/limite"

sed 's/cpu 8500 9500 500/cpu 8500 9500 0/' \
    "$dossier/valide" > "$dossier/hysteresis"
verifier_refus "hystérésis nulle" "$dossier/hysteresis"

cp "$dossier/valide" "$dossier/code"
printf 'touch %s\n' "$dossier/NE_DOIT_PAS_EXISTER" >> "$dossier/code"
verifier_refus "ligne de commande dans la configuration" "$dossier/code"

[[ ! -e "$dossier/NE_DOIT_PAS_EXISTER" ]]
echo "PASS : configuration jamais exécutée comme du code"

echo "Tous les tests de configuration ont réussi."

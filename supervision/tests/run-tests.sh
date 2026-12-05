#!/bin/bash
set -euo pipefail

if (( BASH_VERSINFO[0] < 4 )); then
    echo "Les tests requièrent Bash 4.3 ou ultérieur, sur Linux." >&2
    exit 1
fi
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

# Les tests de référence doivent rester indépendants des réglages locaux.
unset TP2_SEUILS_FILE TP2_STOP_APRES_JOURNAL
for fichier in ./*.sh tests/*.sh; do
    bash -n "$fichier"
done
for test in tests/test-*.sh; do
    printf '\nTest : %s\n' "$test"
    bash "$test"
done
echo "Tous les tests ont réussi. Les essais systemd restent à exécuter dans la VM."

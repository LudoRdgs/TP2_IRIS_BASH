#!/bin/bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/../memoire.sh"

# Les fichiers de test sont séparés des données réelles.
dossier=$(mktemp -d)
trap 'rm -rf "$dossier"' EXIT

cat > "$dossier/valide" <<'DATA'
MemTotal:       1000000 kB
MemAvailable:    250000 kB
MemFree:          10000 kB
DATA

valeurs=$(lire_memoire "$dossier/valide")
read -r total disponible <<< "$valeurs"
resultat=$(calculer_memoire "$total" "$disponible")

if [[ "$resultat" != 7500 ]]; then
    echo "ÉCHEC : attendu 7500, obtenu $resultat" >&2
    exit 1
fi
echo "PASS : mémoire utilisée = 75.00 %, MemFree ignoré"

# Champ MemAvailable absent.
printf 'MemTotal: 1000000 kB\n' > "$dossier/absent"

if lire_memoire "$dossier/absent" > /dev/null 2>"$dossier/erreur"; then
    echo "ÉCHEC : champ absent accepté" >&2
    exit 1
fi
[[ -s "$dossier/erreur" ]]
echo "PASS : champ absent refusé, erreur sur stderr"

# Mauvaise unité.
printf 'MemTotal: 1000000 MB\nMemAvailable: 250000 kB\n' \
    > "$dossier/unite"

if lire_memoire "$dossier/unite" > /dev/null 2>"$dossier/erreur"; then
    echo "ÉCHEC : mauvaise unité acceptée" >&2
    exit 1
fi
[[ -s "$dossier/erreur" ]]
echo "PASS : mauvaise unité refusée"

for valeurs in "0 0" "100 101" "100 -1"; do
    read -r total disponible <<< "$valeurs"

    if calculer_memoire "$total" "$disponible" \
        > /dev/null 2>"$dossier/erreur"; then
        echo "ÉCHEC : valeurs incohérentes acceptées : $valeurs" >&2
        exit 1
    fi
    [[ -s "$dossier/erreur" ]]
    echo "PASS : valeurs incohérentes refusées ($valeurs)"
done

# Le programme principal doit traduire l'erreur par UNKNOWN.
if sortie=$(bash "$(dirname "${BASH_SOURCE[0]}")/../memoire.sh" \
    "$dossier/absent" 2>"$dossier/erreur"); then
    echo "ÉCHEC : le programme principal a renvoyé un succès" >&2
    exit 1
fi
[[ "$sortie" == "metric=memory status=UNKNOWN" ]]
[[ -s "$dossier/erreur" ]]
echo "PASS : erreur traduite en UNKNOWN avec code non nul"

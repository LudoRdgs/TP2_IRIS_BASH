#!/bin/bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/../disque.sh"

dossier=$(mktemp -d)
trap 'rm -rf "$dossier"' EXIT

verifier_refus() {
    local description=$1
    shift

    if "$@" >"$dossier/sortie" 2>"$dossier/erreur"; then
        echo "ÉCHEC : $description accepté" >&2
        exit 1
    fi

    if [[ ! -s "$dossier/erreur" ]]; then
        echo "ÉCHEC : aucun message sur stderr" >&2
        exit 1
    fi

    echo "PASS : $description refusé, erreur sur stderr"
}

resultat=$(calculer_disque 1000 200 150)
[[ "$resultat" == 8421 ]]
echo "PASS : occupation attendue = 84.21 %"

verifier_refus "total nul" calculer_disque 0 0 0
verifier_refus "blocs libres supérieurs au total" \
    calculer_disque 1000 1001 150
verifier_refus "disponibles supérieurs aux libres" \
    calculer_disque 1000 200 201
verifier_refus "dénominateur nul" calculer_disque 1000 1000 0
verifier_refus "compteur non numérique" calculer_disque invalide 200 150

# Données de montage simulées, séparées des sources réelles.
cat > "$dossier/mountinfo" <<'DATA'
29 1 254:1 / / rw,relatime - ext4 /dev/vda1 rw
DATA

identite=$(lire_montage "$dossier/mountinfo" /)
[[ "$identite" == "29 1 254:1 / /" ]]
echo "PASS : montage racine identifié"

mkdir "$dossier/simple-repertoire"
verifier_refus "simple répertoire non monté" \
    lire_montage /proc/self/mountinfo "$dossier/simple-repertoire"

# Deux entrées identiques doivent être traitées comme ambiguës.
cat "$dossier/mountinfo" "$dossier/mountinfo" > "$dossier/ambigu"
verifier_refus "montage ambigu" lire_montage "$dossier/ambigu" /

# Simule un changement d'identité pendant la mesure.
# Ces fonctions restent locales au sous-processus de test.
if (
    lire_montage() {
        if [[ ! -e "$dossier/deja-lu" ]]; then
            touch "$dossier/deja-lu"
            printf '29 1 254:1 / /\n'
        else
            printf '30 1 254:2 / /\n'
        fi
    }

    stat() {
        printf '1000 200 150 4096 100 80\n'
    }

    mesurer_disque
) >"$dossier/sortie" 2>"$dossier/erreur"; then
    echo "ÉCHEC : changement de montage accepté" >&2
    exit 1
fi

grep -q 'identité du montage modifiée' "$dossier/erreur"
echo "PASS : changement de montage détecté"

echo "Tous les tests disque ont réussi."

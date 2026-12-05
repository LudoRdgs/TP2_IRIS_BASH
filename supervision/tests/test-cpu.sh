#!/bin/bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/../cpu.sh"

dossier=$(mktemp -d)
trap 'rm -rf "$dossier"' EXIT

verifier_resultat() {
    local attendu=$1
    shift
    local obtenu

    obtenu=$("$@")
    if [[ "$obtenu" != "$attendu" ]]; then
        printf 'ÉCHEC : attendu "%s", obtenu "%s"\n' \
            "$attendu" "$obtenu" >&2
        exit 1
    fi
}

verifier_refus() {
    local description=$1
    shift

    if "$@" >"$dossier/sortie" 2>"$dossier/erreur"; then
        echo "ÉCHEC : $description accepté" >&2
        exit 1
    fi

    if [[ ! -s "$dossier/erreur" ]]; then
        echo "ÉCHEC : absence de message sur stderr" >&2
        exit 1
    fi

    echo "PASS : $description refusé, erreur sur stderr"
}

printf 'cpu 100 0 50 800 20 10 20 0 0 0\n' > "$dossier/a"
printf 'cpu 130 0 60 840 25 15 25 5 0 0\n' > "$dossier/b"

avant=$(lire_cpu "$dossier/a")
apres=$(lire_cpu "$dossier/b")

verifier_resultat "5000 500 500" calculer_cpu "$avant" "$apres"
echo "PASS : exécution=50.00 %, iowait=5.00 %, steal=5.00 %"

# guest et guest_nice ne doivent pas être ajoutés au total.
printf 'cpu 100 0 50 800 20 10 20 0 10 0\n' > "$dossier/guest-a"
printf 'cpu 130 0 60 840 25 15 25 5 30 0\n' > "$dossier/guest-b"

guest_avant=$(lire_cpu "$dossier/guest-a")
guest_apres=$(lire_cpu "$dossier/guest-b")

verifier_resultat "5000 500 500" \
    calculer_cpu "$guest_avant" "$guest_apres"
echo "PASS : guest non compté une seconde fois"

verifier_refus "delta nul" calculer_cpu "$avant" "$avant"

verifier_refus "compteur en diminution" calculer_cpu \
    "$avant" "99 0 60 840 25 15 25 5"

printf 'cpu 100 0 50 800 20 10 20\n' > "$dossier/incomplet"
verifier_refus "champ absent" lire_cpu "$dossier/incomplet"

printf 'cpu 100 0 invalide 800 20 10 20 0\n' > "$dossier/invalide"
verifier_refus "compteur non numérique" lire_cpu "$dossier/invalide"

echo "Tous les tests CPU ont réussi."

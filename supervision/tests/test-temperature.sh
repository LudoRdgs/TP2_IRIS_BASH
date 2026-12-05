#!/bin/bash
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/temperature.sh"
source "$script"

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

# Le numéro arbitraire hwmon7 vérifie l'absence de hwmon0 imposé.
mkdir -p "$dossier/hwmon7"
printf 'pilote_test\n' > "$dossier/hwmon7/name"
printf 'CPU test\n' > "$dossier/hwmon7/temp2_label"
printf '42500\n' > "$dossier/hwmon7/temp2_input"
printf '0\n' > "$dossier/hwmon7/temp2_fault"

valeur=$(lire_temperature \
    "$dossier" pilote_test "CPU test" millidegree_Celsius)
[[ "$valeur" == 42500 ]]

affichage=$(printf '%d.%03d' \
    "$((valeur / 1000))" "$((valeur % 1000))")
[[ "$affichage" == "42.500" ]]
echo "PASS : 42500 m°C = 42.500 °C, canal hwmon7/temp2 trouvé"

verifier_refus "sonde attendue absente" lire_temperature \
    "$dossier" pilote_absent "CPU test" millidegree_Celsius

verifier_refus "unité non confirmée" lire_temperature \
    "$dossier" pilote_test "CPU test" millivolt

printf '1\n' > "$dossier/hwmon7/temp2_fault"
verifier_refus "sonde défaillante" lire_temperature \
    "$dossier" pilote_test "CPU test" millidegree_Celsius
printf '0\n' > "$dossier/hwmon7/temp2_fault"

printf 'invalide\n' > "$dossier/hwmon7/temp2_input"
verifier_refus "valeur non numérique" lire_temperature \
    "$dossier" pilote_test "CPU test" millidegree_Celsius
printf '42500\n' > "$dossier/hwmon7/temp2_input"

printf 'CPU test\n' > "$dossier/hwmon7/temp3_label"
printf '43000\n' > "$dossier/hwmon7/temp3_input"
verifier_refus "plusieurs canaux correspondants" lire_temperature \
    "$dossier" pilote_test "CPU test" millidegree_Celsius

sortie=$(bash "$script")
[[ "$sortie" == "metric=temperature status=UNAVAILABLE" ]]
echo "PASS : aucune sonde configurée donne UNAVAILABLE et un code 0"

# Faux pilote volontairement absent : aucune écriture dans /sys.
if sortie=$(bash "$script" \
    pilote_tp2_inexistant "CPU test" millidegree_Celsius \
    2>"$dossier/erreur"); then
    echo "ÉCHEC : sonde attendue absente acceptée" >&2
    exit 1
fi

[[ "$sortie" == "metric=temperature status=UNKNOWN" ]]
[[ -s "$dossier/erreur" ]]
echo "PASS : sonde attendue absente donne UNKNOWN et un code non nul"

echo "Tous les tests température ont réussi."

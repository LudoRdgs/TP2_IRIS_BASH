#!/bin/bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/../alertes.sh"

etat=OK
dernier=OK
candidat=INIT
compteur=0

verifier_etape() {
    local valeur=$1 attendu=$2 obtenu

    obtenu=$(avancer_etat memory "$valeur" \
        "$etat" "$dernier" "$candidat" "$compteur")

    if [[ "$obtenu" != "$attendu" ]]; then
        printf 'ÉCHEC pour mesure=%s\nAttendu : %s\nObtenu  : %s\n' \
            "$valeur" "$attendu" "$obtenu" >&2
        exit 1
    fi

    read -r etat dernier candidat compteur changement <<< "$obtenu"
}

# Une mesure isolée ne doit pas confirmer WARN.
verifier_etape 8200 "OK OK WARN 1 0"
verifier_etape 7000 "OK OK INIT 0 0"
echo "PASS : confirmation interrompue remise à zéro"

# Trois mesures consécutives confirment WARN.
verifier_etape 8200 "OK OK WARN 1 0"
verifier_etape 8200 "OK OK WARN 2 0"
verifier_etape 8200 "WARN WARN INIT 0 1"
echo "PASS : WARN confirmé après trois mesures"

verifier_etape 8200 "WARN WARN INIT 0 0"
verifier_etape 7700 "WARN WARN INIT 0 0"
verifier_etape 7500 "WARN WARN INIT 0 0"
echo "PASS : absence de répétition et maintien dans l'hystérésis"

# UNKNOWN est immédiat et conserve le dernier niveau valide.
verifier_etape UNKNOWN "UNKNOWN WARN INIT 0 1"
verifier_etape UNKNOWN "UNKNOWN WARN INIT 0 0"
verifier_etape 7700 "UNKNOWN WARN WARN 1 0"
verifier_etape 7700 "UNKNOWN WARN WARN 2 0"
verifier_etape 7700 "WARN WARN INIT 0 1"
echo "PASS : UNKNOWN immédiat et reprise avec hystérésis"

# Passage à CRIT, puis absence de répétition.
verifier_etape 9200 "WARN WARN CRIT 1 0"
verifier_etape 9200 "WARN WARN CRIT 2 0"
verifier_etape 9200 "CRIT CRIT INIT 0 1"
verifier_etape 9200 "CRIT CRIT INIT 0 0"
verifier_etape 8700 "CRIT CRIT INIT 0 0"
echo "PASS : CRIT confirmé, sans répétition, hystérésis respectée"

# Retour à OK : sous 75 %, confirmé trois fois.
verifier_etape 7400 "CRIT CRIT OK 1 0"
verifier_etape 7400 "CRIT CRIT OK 2 0"
verifier_etape 7400 "OK OK INIT 0 1"
verifier_etape 7400 "OK OK INIT 0 0"
echo "PASS : retour à la normale confirmé sans répétition"

# Initialisation et absence de sonde.
etat=INIT
dernier=INIT
candidat=INIT
compteur=0
verifier_etape 7000 "INIT INIT OK 1 0"
verifier_etape 7000 "INIT INIT OK 2 0"
verifier_etape 7000 "OK OK INIT 0 1"
echo "PASS : initialisation confirmée après trois mesures"

resultat=$(avancer_etat temperature UNAVAILABLE INIT INIT INIT 0)
[[ "$resultat" == "UNAVAILABLE INIT INIT 0 1" ]]
echo "PASS : température non configurée traitée en UNAVAILABLE"

echo "Tous les tests de changements d'état ont réussi."

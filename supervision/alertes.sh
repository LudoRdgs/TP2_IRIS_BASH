#!/bin/bash

# Paramètres : mesure, valeur entière, dernier niveau valide.
# Sortie : niveau candidat OK, WARN ou CRIT.
# Retour : 1 si un paramètre est invalide, erreur sur stderr.
# La confirmation sur trois mesures sera ajoutée séparément.
classer_mesure() {
    local mesure=$1 valeur=$2 precedent=$3
    local warn crit hysteresis

    case "$mesure" in
        cpu)
            warn=8500
            crit=9500
            hysteresis=500
            ;;
        memory|disk)
            warn=8000
            crit=9000
            hysteresis=500
            ;;
        temperature)
            warn=70000
            crit=85000
            hysteresis=5000
            ;;
        *)
            echo "Alerte : mesure inconnue" >&2
            return 1
            ;;
    esac

    # TP2_SEUILS_CONFIG : configuration optionnelle, jamais sourcee.
    if [[ -n "${TP2_SEUILS_FILE:-}" ]]; then
        local seuils_config
        if ! seuils_config=$(bash "$(dirname -- "${BASH_SOURCE[0]}")/seuils.sh" \
            "$TP2_SEUILS_FILE" "$mesure"); then
            echo "Alerte : configuration des seuils invalide" >&2
            return 1
        fi
        read -r warn crit hysteresis <<< "$seuils_config"
    fi

    case "$precedent" in
        INIT|OK|WARN|CRIT) ;;
        *)
            echo "Alerte : dernier niveau valide incorrect" >&2
            return 1
            ;;
    esac

    if [[ ! "$valeur" =~ ^-?[0-9]+$ ]]; then
        echo "Alerte : valeur non numérique" >&2
        return 1
    fi

    # Conversion décimale explicite, y compris pour les négatifs.
    if [[ "$valeur" == -* ]]; then
        valeur=${valeur#-}
        valeur=$((-10#$valeur))
    else
        valeur=$((10#$valeur))
    fi

    if [[ "$mesure" != temperature ]] &&
        (( valeur < 0 || valeur > 10000 )); then
        echo "Alerte : pourcentage hors limites" >&2
        return 1
    fi

    # Une montée à CRIT est candidate dès le seuil critique.
    if (( valeur >= crit )); then
        echo CRIT

    # Un état critique est maintenu dans sa zone d'hystérésis.
    elif [[ "$precedent" == CRIT ]] &&
        (( valeur >= crit - hysteresis )); then
        echo CRIT

    elif (( valeur >= warn )); then
        echo WARN

    # Après WARN ou CRIT, le retour à OK exige de passer
    # strictement sous le seuil WARN diminué de l'hystérésis.
    elif [[ "$precedent" == WARN || "$precedent" == CRIT ]] &&
        (( valeur >= warn - hysteresis )); then
        echo WARN

    else
        echo OK
    fi
}

# Paramètres :
# 1 mesure, 2 valeur ou UNKNOWN/UNAVAILABLE,
# 3 état actuel, 4 dernier niveau valide,
# 5 candidat en attente, 6 nombre de confirmations.
#
# Sortie : état dernier_valide candidat compteur changement
# changement vaut 1 uniquement quand l'état affiché change.
# Retour : 1 si l'état fourni est invalide.
avancer_etat() {
    local mesure=$1 valeur=$2 etat=$3 dernier=$4
    local candidat=$5 compteur=$6
    local cible changement=0

    case "$etat" in
        INIT|OK|WARN|CRIT|UNKNOWN|UNAVAILABLE) ;;
        *)
            echo "État : état actuel invalide" >&2
            return 1
            ;;
    esac

    case "$dernier" in
        INIT|OK|WARN|CRIT) ;;
        *)
            echo "État : dernier niveau valide incorrect" >&2
            return 1
            ;;
    esac

    case "$candidat" in
        INIT|OK|WARN|CRIT) ;;
        *)
            echo "État : candidat invalide" >&2
            return 1
            ;;
    esac

    if [[ ! "$compteur" =~ ^[012]$ ]]; then
        echo "État : compteur invalide" >&2
        return 1
    fi

    case "$valeur" in
        UNKNOWN|UNAVAILABLE)
            [[ "$etat" == "$valeur" ]] || changement=1
            printf '%s %s INIT 0 %s\n' \
                "$valeur" "$dernier" "$changement"
            return 0
            ;;
    esac

    if ! cible=$(classer_mesure "$mesure" "$valeur" "$dernier"); then
        [[ "$etat" == UNKNOWN ]] || changement=1
        printf 'UNKNOWN %s INIT 0 %s\n' "$dernier" "$changement"
        return 0
    fi

    # Pas de transition si la mesure confirme l'état courant.
    if [[ "$cible" == "$etat" ]]; then
        printf '%s %s INIT 0 0\n' "$etat" "$dernier"
        return 0
    fi

    if [[ "$cible" == "$candidat" ]]; then
        compteur=$((compteur + 1))
    else
        candidat=$cible
        compteur=1
    fi

    if (( compteur == 3 )); then
        printf '%s %s INIT 0 1\n' "$cible" "$cible"
    else
        printf '%s %s %s %s 0\n' \
            "$etat" "$dernier" "$candidat" "$compteur"
    fi
}

#!/bin/bash
set -euo pipefail

scripts=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

source "$scripts/cpu.sh"
source "$scripts/memoire.sh"
source "$scripts/disque.sh"

# Ce programme lit uniquement les sources réelles de la VM.
# Usage : collecter.sh repertoire_etat
if (( $# != 1 )); then
    echo "Usage : $0 repertoire_etat" >&2
    exit 2
fi

repertoire=$1
umask 077
mkdir -p -- "$repertoire/real"

# Empêche deux collectes complètes de se chevaucher.
exec 9>"$repertoire/real/.cycle.lock"
flock -n 9 || {
    echo "Collecte : une autre collecte est en cours" >&2
    exit 1
}

erreur=0

enregistrer() {
    local mesure=$1 valeur=$2 unite=$3 sortie

    if sortie=$(bash "$scripts/transition.sh" \
        "$repertoire" real "$mesure" "$valeur"); then
        :
    else
        erreur=1
    fi

    if [[ -n "$sortie" ]]; then
        printf '%s value=%s unit=%s\n' "$sortie" "$valeur" "$unite"
    else
        echo "Collecte : aucune sortie pour $mesure" >&2
        erreur=1
    fi
}

# CPU : deux lectures séparées par une seconde.
cpu=UNKNOWN

if avant=$(lire_cpu /proc/stat); then
    sleep 1
    if apres=$(lire_cpu /proc/stat); then
        if mesures=$(calculer_cpu "$avant" "$apres"); then
            read -r cpu iowait steal <<< "$mesures"
            printf 'event=cpu_details source=real iowait=%s steal=%s unit=centipercent\n' \
                "$iowait" "$steal"
        fi
    fi
fi

enregistrer cpu "$cpu" centipercent

# Mémoire.
memoire=UNKNOWN

if valeurs=$(lire_memoire /proc/meminfo); then
    read -r total disponible <<< "$valeurs"
    if resultat=$(calculer_memoire "$total" "$disponible"); then
        memoire=$resultat
    fi
fi

enregistrer memory "$memoire" centipercent

# Montage racine.
disque=UNKNOWN

if resultat=$(mesurer_disque); then
    disque=$resultat
fi

enregistrer disk "$disque" centipercent

# Aucune sonde configurée dans cette VM.
enregistrer temperature UNAVAILABLE millidegree_Celsius

exit "$erreur"

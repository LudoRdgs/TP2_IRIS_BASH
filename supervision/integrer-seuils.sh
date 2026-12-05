#!/bin/bash
set -euo pipefail

# A executer sans sudo dans ~/tp2-supervision, avant l'installateur.
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
for fichier in alertes.sh installer-monitoring.sh seuils.sh seuils.conf; do
    [[ -f "$fichier" ]] || { echo "Fichier absent : $fichier" >&2; exit 1; }
done
bash seuils.sh seuils.conf cpu >/dev/null
travail=$(mktemp -d)
trap 'rm -rf -- "$travail"' EXIT

cat > "$travail/alertes.inc" <<'EOF'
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

EOF

if grep -Fq '# TP2_SEUILS_CONFIG' alertes.sh; then
    cp -- alertes.sh "$travail/alertes.sh"
else
    awk '
        NR == FNR { ajout = ajout $0 ORS; next }
        $0 == "    case \"$precedent\" in" { printf "%s", ajout; nombre++ }
        { print }
        END { if (nombre != 1) exit 1 }
    ' "$travail/alertes.inc" alertes.sh > "$travail/alertes.sh"
fi

cat > "$travail/installation.inc" <<'EOF'
# TP2_PRESERVER_SEUILS : ne jamais remplacer la configuration locale.
install -d -o root -g root -m 0755 /etc/tp2-supervision
if [[ ! -e /etc/tp2-supervision/seuils.conf ]]; then
    bash "$sources/seuils.sh" "$sources/seuils.conf" cpu >/dev/null
    install -o root -g root -m 0644 "$sources/seuils.conf" \
        /etc/tp2-supervision/seuils.conf
fi
bash "$destination/seuils.sh" /etc/tp2-supervision/seuils.conf cpu >/dev/null

EOF

if grep -Fq '# TP2_PRESERVER_SEUILS' installer-monitoring.sh; then
    cp -- installer-monitoring.sh "$travail/installer-monitoring.sh"
else
    awk '
        NR == FNR { ajout = ajout $0 ORS; next }
        /^systemd-analyze verify / { printf "%s", ajout; verification++ }
        /^ExecStart=\/bin\/bash .*\/collecter.sh / {
            print "Environment=TP2_SEUILS_FILE=/etc/tp2-supervision/seuils.conf"
            service++
        }
        { print }
        $0 == "fichiers=(" { print "    seuils.sh"; tableau++ }
        END { if (verification != 1 || service != 1 || tableau != 1) exit 1 }
    ' "$travail/installation.inc" installer-monitoring.sh \
        > "$travail/installer-monitoring.sh"
fi

bash -n "$travail/alertes.sh"
bash -n "$travail/installer-monitoring.sh"

# Verifie une configuration personnalisee sans toucher aux seuils installes.
cp -- seuils.sh "$travail/seuils.sh"
sed 's/^memory .*/memory 8100 9100 500/' seuils.conf > "$travail/personnalise.conf"
resultat=$(TP2_SEUILS_FILE="$travail/personnalise.conf" bash -c \
    'source "$1"; classer_mesure memory 8050 OK' bash "$travail/alertes.sh")
[[ "$resultat" == OK ]] || { echo "Echec de la configuration personnalisee" >&2; exit 1; }

# Sauvegardes conservees uniquement lors du premier passage.
for fichier in alertes.sh installer-monitoring.sh; do
    if [[ ! -e "$fichier.avant-seuils" ]]; then
        cp -p -- "$fichier" "$fichier.avant-seuils"
    fi
    cp -- "$travail/$fichier" "$fichier"
done

echo "PASS : seuils personnalises pris en compte"
echo "PASS : syntaxe des deux fichiers modifies"
echo "Integration terminee. Lancez maintenant sudo bash installer-monitoring.sh."

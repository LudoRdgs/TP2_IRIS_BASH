#!/bin/bash
set -euo pipefail

if (( EUID != 0 )); then
    echo "Installation à lancer avec sudo dans la VM Debian." >&2
    exit 1
fi

sources=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
destination=/usr/local/lib/tp2-supervision

fichiers=(
    seuils.sh recevoir.sh log-summary.sh
    cpu.sh memoire.sh disque.sh alertes.sh
    evenement.sh transition.sh collecter.sh envoyer.sh
)

# Vérifie tous les fichiers avant de commencer l'installation.
for fichier in "${fichiers[@]}"; do
    test -f "$sources/$fichier"
    bash -n "$sources/$fichier"
done

for outil in flock curl stat logger; do
    command -v "$outil" >/dev/null || {
        echo "Outil manquant : $outil" >&2
        exit 1
    }
done

for unite in tp2-recepteur.socket tp2-recepteur@.service; do
    test -f "$sources/systemd/$unite"
done

if ! id tp2-recepteur >/dev/null 2>&1; then
    useradd --system --no-create-home \
        --shell /usr/sbin/nologin tp2-recepteur
fi

if ! id tp2-monitor >/dev/null 2>&1; then
    useradd --system --no-create-home \
        --shell /usr/sbin/nologin tp2-monitor
fi

install -d -o root -g root -m 0755 "$destination"

for fichier in "${fichiers[@]}"; do
    install -o root -g root -m 0755 \
        "$sources/$fichier" "$destination/$fichier"
done

cat > /etc/systemd/system/tp2-collecte.service <<'UNIT'
[Unit]
Description=Collecte des mesures TP2
OnFailure=tp2-echec@%n.service

[Service]
Type=oneshot
User=tp2-monitor
Group=tp2-monitor
Environment=TP2_SEUILS_FILE=/etc/tp2-supervision/seuils.conf
ExecStart=/bin/bash /usr/local/lib/tp2-supervision/collecter.sh /var/lib/tp2-monitor
StateDirectory=tp2-monitor
StateDirectoryMode=0700
UMask=0077
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
TimeoutStartSec=90s
StandardOutput=journal
StandardError=journal
UNIT

cat > /etc/systemd/system/tp2-collecte.timer <<'UNIT'
[Unit]
Description=Collecte periodique TP2

[Timer]
OnBootSec=30s
OnUnitInactiveSec=30s
AccuracySec=1s
Unit=tp2-collecte.service

[Install]
WantedBy=timers.target
UNIT

cat > /etc/systemd/system/tp2-envoi.service <<'UNIT'
[Unit]
Description=Envoi des evenements TP2
OnFailure=tp2-echec@%n.service

[Service]
Type=oneshot
User=tp2-monitor
Group=tp2-monitor
ExecStart=/bin/bash /usr/local/lib/tp2-supervision/envoyer.sh /var/lib/tp2-monitor real
StateDirectory=tp2-monitor
StateDirectoryMode=0700
UMask=0077
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
TimeoutStartSec=45s
StandardOutput=journal
StandardError=journal
UNIT

cat > /etc/systemd/system/tp2-envoi.timer <<'UNIT'
[Unit]
Description=Envoi periodique des evenements TP2

[Timer]
OnBootSec=30s
OnUnitInactiveSec=30s
AccuracySec=1s
Unit=tp2-envoi.service

[Install]
WantedBy=timers.target
UNIT

cat > /etc/systemd/system/tp2-echec@.service <<'UNIT'
[Unit]
Description=Signalement local de l'echec de %i

[Service]
Type=oneshot
User=tp2-monitor
ExecStart=/usr/bin/logger -t tp2-echec -- event=service_failure unit=%i
NoNewPrivileges=yes
UNIT

# TP2_PRESERVER_SEUILS : ne jamais remplacer la configuration locale.
install -d -o root -g root -m 0755 /etc/tp2-supervision
if [[ ! -e /etc/tp2-supervision/seuils.conf ]]; then
    bash "$sources/seuils.sh" "$sources/seuils.conf" cpu >/dev/null
    install -o root -g root -m 0644 "$sources/seuils.conf" \
        /etc/tp2-supervision/seuils.conf
fi
bash "$destination/seuils.sh" /etc/tp2-supervision/seuils.conf cpu >/dev/null

for unite in tp2-recepteur.socket tp2-recepteur@.service; do
    install -o root -g root -m 0644 "$sources/systemd/$unite" \
        "/etc/systemd/system/$unite"
done

systemd-analyze verify \
    /etc/systemd/system/tp2-recepteur.socket \
    /etc/systemd/system/tp2-recepteur@.service \
    /etc/systemd/system/tp2-collecte.service \
    /etc/systemd/system/tp2-collecte.timer \
    /etc/systemd/system/tp2-envoi.service \
    /etc/systemd/system/tp2-envoi.timer \
    /etc/systemd/system/tp2-echec@.service

systemctl daemon-reload

echo "Installation terminée. Les unités conservent leur état d’activation actuel."
echo "Première activation : systemctl enable --now tp2-recepteur.socket tp2-collecte.timer tp2-envoi.timer"

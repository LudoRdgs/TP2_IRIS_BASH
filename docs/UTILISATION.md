# Notice d'utilisation

## Machines et prérequis

Le serveur pédagogique héberge KVM/libvirt. Le déploiement s'y fait avec le
compte élève et `qemu:///system`, sans sudo. La supervision et toutes les
commandes sudo de cette notice s'exécutent dans **la VM Debian 13**.

La supervision utilise Bash 4.3+, GNU coreutils, util-linux (`flock`), curl et
systemd. Les tests emploient des répertoires temporaires séparés des mesures
réelles. Ils ne nécessitent ni sudo ni une charge artificielle de la VM.

## Tester les programmes

```bash
cd TP2_IRIS_BASH/supervision
bash tests/run-tests.sh
```

Les huit tests couvrent les calculs, les entrées invalides, les changements
d'état, les événements, les seuils et l'analyse des journaux. La suite ne
remplace pas les essais HTTP, de reprise et systemd décrits dans le compte rendu.

Les scripts `etat.sh` et `integrer-seuils.sh` sont conservés comme étapes de
construction. L'installation actuelle utilise directement `transition.sh`
et les fonctions d'alertes déjà adaptées : ne pas relancer le script de migration.

## Première installation dans la VM

```bash
cd TP2_IRIS_BASH/supervision
sudo bash installer-monitoring.sh
sudo systemctl enable --now tp2-recepteur.socket tp2-collecte.timer tp2-envoi.timer
sudo systemctl start tp2-collecte.service
systemctl show tp2-collecte.service -p Result -p ExecMainStatus -p User
systemctl list-timers --all tp2-collecte.timer tp2-envoi.timer
ss -ltn 'sport = :9080'
```

L'installateur crée les comptes s'ils sont absents, installe le code root:root,
conserve la configuration locale existante et ne supprime pas les données d'état.
Il vérifie les unités puis recharge systemd. L'activation est une action séparée.
Une réinstallation ne désactive pas des timers déjà actifs.

Le récepteur utilise le compte `tp2-recepteur` et le collecteur/l'émetteur le
compte `tp2-monitor`. Aucun de ces comptes ne reçoit de droits sudo.

## Configuration

`/etc/tp2-supervision/seuils.conf` est un fichier de données :

```text
# mesure WARN CRIT hysteresis
cpu 8500 9500 500
memory 8000 9000 500
disk 8000 9000 500
temperature 70000 85000 5000
```

Les pourcentages sont multipliés par 100 ; les températures sont en millidegrés
Celsius. Le lecteur valide les quatre lignes et refuse les doublons, les
champs manquants et les valeurs incohérentes, sans exécuter le contenu.
Le service transmet le chemin au programme via `TP2_SEUILS_FILE`.
Les seuils du TP doivent être conservés pour les mesures remises.

Le collecteur est actuellement configuré pour une VM sans sonde : température
`UNAVAILABLE`. `temperature.sh` sait rechercher un pilote et un label, avec une
unité explicitement confirmée, mais l'activation d'une sonde réelle nécessiterait
d'adapter cet appel dans `collecter.sh`.

## Mettre à jour sans chevaucher une collecte

Ne pas remplacer les scripts pendant qu'un service les utilise. Dans la VM :

```bash
cd TP2_IRIS_BASH/supervision
(
    set -e
    sudo systemctl stop tp2-collecte.timer tp2-envoi.timer
    trap 'sudo systemctl start tp2-collecte.timer tp2-envoi.timer' EXIT
    sudo systemctl stop tp2-collecte.service tp2-envoi.service
    sudo systemctl stop tp2-recepteur.socket
    trap 'sudo systemctl start tp2-recepteur.socket tp2-collecte.timer tp2-envoi.timer' EXIT
    # Attendre la fin des éventuelles connexions en cours avant une mise à jour du récepteur.
    sudo systemctl list-units 'tp2-recepteur@*.service' --state=running
    # Les instances ont un RuntimeMaxSec de 30 secondes.
    # Si une instance est encore active, différer le remplacement du récepteur.
    sudo bash installer-monitoring.sh
)
```

Ne pas supprimer `/var/lib/tp2-monitor` ni les états pour une simple mise à jour.

## Consulter les résultats

```bash
sudo journalctl -u tp2-collecte.service -u tp2-envoi.service -b -o cat --no-pager
sudo journalctl -u 'tp2-recepteur@*' -b --no-pager
sudo journalctl -t tp2-echec -b --no-pager
sudo find /var/lib/tp2-monitor/real/states -name '*.state' -type f -exec cat {} \;
```

Les états comportent : état affiché, dernier niveau valide, candidat, compteur.
`INIT` attend trois mesures concordantes ; `UNKNOWN` est immédiat et provoque un
code technique non nul. `WARN` et `CRIT` valides ne constituent pas une panne du
programme. Le signalement `tp2-echec@` écrit dans le journal local ; il ne contacte
pas une personne et ne détecte pas l'arrêt complet de la VM.

Un service `oneshot` terminé peut être `inactive (dead)` avec `Result=success`.
Les échéances se contrôlent sur les timers. `OnUnitInactiveSec=30s` attend trente
secondes après la fin ; la durée de collecte s'ajoute à la période entre débuts.
Ces timers sont monotones ; `Persistent=true` n'y rattraperait pas les collectes
manquées pendant l'arrêt.

## Analyser dix minutes de journaux

```bash
debut=$(date -u -d '10 minutes ago' '+%Y-%m-%d %H:%M:%S UTC')
fin=$(date -u '+%Y-%m-%d %H:%M:%S UTC')
printf 'Période : %s → %s\n' "$debut" "$fin"
(
    set -o pipefail
    sudo journalctl -u tp2-collecte.service --since "$debut" --until "$fin" \
        -o cat --no-pager |
        bash /usr/local/lib/tp2-supervision/log-summary.sh
)
```

Les messages systemd non structurés sont classés parmi les lignes invalides.
`event=cpu_details` et `event=recovery` sont des événements autres que des mesures.

## Essai HTTP indépendant des mesures réelles

```bash
cd TP2_IRIS_BASH/supervision
dossier=$(mktemp -d)
fichier=$(bash evenement.sh "$dossier" integration memory WARN)
bash envoyer.sh "$dossier" integration
sudo cmp "$dossier/integration/archive/${fichier##*/}" \
    "/var/lib/tp2-recepteur/${fichier##*/}"
```

Le récepteur doit être actif. L'émetteur traite au maximum quatre fichiers par
exécution. Il ne les archive qu'après HTTP 202 et le corps `ACK <identifiant>`.
Les échecs restent en attente. La retransmission identique est acquittée sans
nouvel enregistrement ; un identifiant avec contenu différent provoque HTTP 409.
La source `fixture` est interdite par l'émetteur et par le récepteur.

Les essais d'arrêt/reprise s'effectuent avec `source=integration`, dans la VM,
en arrêtant puis redémarrant seulement `tp2-recepteur.socket`.

## Répertoire des captures

Ajouter les captures originales sous `docs/captures/` et les référencer dans le
compte rendu avec machine, date, commande et interprétation. Ne publier ni clé
privée, mot de passe, image disque, ISO, ni répertoire de données d'exécution.

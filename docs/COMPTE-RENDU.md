# Compte rendu du TP2 — Déploiement et supervision Bash

**Étudiant :** Ludovic Rodrigues — IRIS Nice, Mastère EISI.  
**Compte serveur :** `ludovic.rodrigues`.  
**VM :** `EISI-RODRIGUES-SRV01`, Debian 13 Trixie.  
**Origine des preuves :** sorties de commandes transmises pendant le TP les
4 et 5 décembre 2026. Ce document les synthétise ; ce ne sont pas des journaux
bruts exportés. Les captures originales restent à joindre. Les horaires UTC
du 5 décembre correspondent à UTC+1 à Paris.

## P0 — Préparation et plan

Ressources et réseau acceptés par l'enseignant selon l'étudiant : 2 vCPU,
2 Gio de RAM, disque QCOW2 de 10 Gio, NAT `192.168.253.0/24`, passerelle
`192.168.253.1`, réservation `192.168.253.10` pour `52:54:00:25:30:10`.
La plage DHCP prévue va de `.100` à `.200`.

Le serveur utilise `qemu:///system`, sans sudo pour le compte élève membre
de `libvirt`. Le stockage se trouve dans l'espace personnel de l'étudiant.
L'image prévue est `debian-13-genericcloud-amd64-20261026-2643.qcow2`.
Le support NoCloud fournit `user-data` et `meta-data` pour le compte `debian`,
sa clé publique et l'identité de l'instance.

À compléter : plan complet et validation datée, inventaire de capacité et des
chevauchements, schéma, empreintes SHA-256 et convention de noms demandée.
Les noms actuels ne suivent pas `eisi-<identifiant>-j3-<rôle>`.

## P1 — Déploiement et relance

Le 4 décembre, les consultations du réseau et du pool, la définition du réseau
et le démarrage de la VM ont renvoyé des refus d'accès. Le groupe `libvirt`
était présent. La cause exacte et l'action administrative ayant rétabli l'accès
ne sont pas établies par les sorties disponibles.

Le 5 décembre, la VM, le réseau `RODRIGUES-SRV01-VNET` et le pool
`RODRIGUES-SRV01` sont actifs. La réservation DHCP attribue bien `.10`.
Dans la VM, `cloud-init status --wait` retourne `done`. `ip route` montre la
passerelle attendue ; `lsblk` montre un disque de 10 Gio et une partition racine
d'environ 9,9 Gio. `findmnt /` identifie `/dev/vda1` en ext4.

Le test de relance conserve l'UUID
`0377f1cc-161c-493e-90c9-2d9223452271`, les deux supports attachés et les trois
volumes du pool. Le fichier `~/temoin-tp2.txt` conserve le texte
`Temoin TP2 — Ludovic Rodrigues`. La conclusion porte sur ce scénario testé,
pas sur une preuve générale d'idempotence.

Le déploiement historique reste incomplet au regard du sujet : import par
`vol-upload`, redimensionnement par `vol-resize`, contrôle des identités et
configurations avant modifications, scénario de reprise après le pool et refus
d'écart à fournir. Son choix UEFI doit être rapproché de la demande de
compatibilité BIOS. Ne pas supprimer la VM pour compléter ces preuves.

## P2 — CPU et mémoire

La lecture et le calcul sont séparés pour employer des fichiers simulés.
Le CPU utilise les huit premiers compteurs de la ligne globale de `/proc/stat`
sur deux relevés séparés par une seconde. `guest` et `guest_nice` ne sont pas
ajoutés une seconde fois. Exécution, iowait et steal sont calculés séparément.

Pour les données A/B du sujet, les deltas sont `30 0 10 40 5 5 5 5` : total 100,
exécution 50, iowait 5, steal 5. Résultats : `5000 500 500`, soit 50 %, 5 %, 5 %.
La formule soustrayant seulement idle donnerait 60 %, car elle inclurait iowait
et steal. Les tests signalent aussi delta nul, diminution, champ absent et
compteur non numérique sur stderr avec un code non nul.

La mémoire utilise `10000 × (MemTotal − MemAvailable) / MemTotal`, avec contrôle
des noms, des unités kB et des valeurs. Le jeu du sujet donne 7500, soit 75 % ;
`MemFree` n'est pas utilisé. Les tests couvrent les champs absents, unités et
valeurs incohérentes, ainsi que la traduction en UNKNOWN.

Collectes transmises : mémoire 13,30 %, CPU 0,49 %, avec code 0. Ces valeurs sont
des observations ponctuelles et varient entre les collectes.

## P3 — Disque et température

Le montage `/` est recherché exactement dans `/proc/self/mountinfo`. Son
identité est comparée avant et après `stat -f`. L'occupation vaut
`10000 × (B − F) / (B − F + A)`. Pour B=1000, F=200, A=150 : 8421, soit 84,21 %,
contre 80 % en divisant par B. Les blocs réservés expliquent la différence.

Les tests couvrent les compteurs incohérents, le dénominateur nul, un répertoire
non monté, un montage ambigu et un changement d'identité. Le refus d'un simple
répertoire évite de mesurer par erreur le système de fichiers parent.

La VM n'expose pas `/sys/class/hwmon` et aucune sonde n'est configurée :
UNAVAILABLE avec code 0. Les simulations vérifient 42500 m°C = 42,500 °C,
la découverte de `hwmon7/temp2`, les unités non confirmées, l'absence de canal,
les défauts et l'ambiguïté. Une sonde attendue en erreur produit UNKNOWN.
Aucune écriture n'a été effectuée dans `/sys`.

## P4 — États, événements et HTTP

Les seuils sont CPU 85/95 %, mémoire et disque 80/90 %, température 70/85 °C.
L'hystérésis vaut 5 points ou 5 °C. La sortie d'un niveau exige de passer
strictement sous son seuil diminué de l'hystérésis. Trois mesures consécutives
confirment une transition valide. UNKNOWN est immédiat et conserve le dernier
niveau valide. Les tests couvrent interruptions de confirmation, absence de
répétition, retour à OK et reprise après UNKNOWN.

Les états et événements sont conservés par source. Des verrous empêchent les
modifications concurrentes. Le journal de transaction est publié avant
l'application de l'état et de l'événement. Un arrêt simulé à cet endroit
retourne 75 ; la relance conserve l'identifiant de l'événement et n'en crée pas
un second. Le test réalisé ne démontre pas une résistance à la coupure électrique.

Chaque événement reste en attente jusqu'à HTTP 202 et `ACK <id>`. Le récepteur
Bash traite une requête par instance systemd sur `127.0.0.1:9080`.
Le test du doublon retourne 202 sans nouvel enregistrement ; le changement de
contenu avec le même identifiant retourne 409 et conserve l'original.

L'arrêt de la socket produit un échec curl et un code 1, événement conservé.
Après reprise : ACK, code 0, fichier reçu identique et événement archivé.
Un autre test vérifie quatre envois au premier passage et le cinquième au second.
Les événements `fixture` sont refusés ; `integration` sert aux essais HTTP.
Une réception HTTP n'est pas une notification à une personne.

## P5 — systemd et réinstallation

La collecte et l'envoi s'exécutent sous `tp2-monitor`, la réception sous
`tp2-recepteur`. Le code appartient à root. `StateDirectory` gère les répertoires
privés. Le compte technique n'a pas sudo et la collecte conserve l'accès aux
fichiers globaux de `/proc` ; `ProcSubset=pid` n'est pas configuré.

Les timers utilisent `OnBootSec=30s`, `OnUnitInactiveSec=30s`, `AccuracySec=1s`.
La collecte CPU dure une seconde : la période entre débuts dépasse trente
secondes. Pas de `RemainAfterExit=yes` ni de rattrapage monotone par Persistent.
La socket utilise `Accept=yes`, le service modèle `StandardInput=socket` et
`StandardOutput=inherit` pour lire et répondre sur la connexion.

`systemd-analyze verify` n'a affiché aucune erreur. Le service de collecte
retourne `Result=success`, `ExecMainStatus=0`, `User=tp2-monitor`. Les timers
affichent leurs échéances, les événements réels reçoivent leurs ACK.

La réinstallation des mêmes fichiers conserve l'identité du compte et les
empreintes des états. Une annotation locale de `seuils.conf` est conservée
intégralement, empreinte inchangée, puis la collecte réussit. La configuration
est validée sans source/eval. Le verrou de l'état a été testé : refus de la
seconde exécution, code 1, fichier inchangé.

L'installateur publié inclut en plus les étapes de réception auparavant
manuelles et installe l'analyseur. Cette version regroupée doit être retestée
dans la VM. Le service de signalement des échecs est défini, mais son
déclenchement via OnFailure n'a pas fait l'objet d'une preuve transmise.

## P6 — Analyse des journaux

Le programme lit les clés sans supposer leur ordre. Les tests couvrent les
lignes invalides, clés dupliquées, événements non sample et dernière ligne
sans saut final. Il n'exécute pas le contenu du journal.

Période réelle : **2026-12-05 20:32:07 UTC à 20:42:07 UTC**.

| Mesure | INIT | OK | WARN/CRIT/UNKNOWN | UNAVAILABLE |
|---|---:|---:|---:|---:|
| CPU | 2 | 13 | 0 | 0 |
| Mémoire | 2 | 13 | 0 | 0 |
| Disque | 2 | 13 | 0 | 0 |
| Température | 0 | 0 | 0 | 15 |

Résumé : 60 mesures, 75 autres événements, 45 lignes invalides, code 0.
Les messages systemd ne suivent pas le format clé=valeur ; les événements de
récupération et de détail CPU sont distincts des mesures. Le nombre de mesures
CRIT n'est pas le nombre de transitions, d'ACK ou de notifications humaines.

## P7 — Redémarrage et comparaison

Après redémarrage, à 20:43:48 UTC, les timers possèdent de nouvelles échéances,
la socket est active et les collectes restent directement OK. La comparaison
des empreintes des états avant/après ne produit aucune différence. L'identifiant
de démarrage après reprise est `0330481d-478e-4e90-9880-7ae2519a93ac` ; celui
d'avant n'a pas été transmis dans les résultats conservés ici.
L'intervalle d'arrêt reste sans mesures.

À **20:44:12 UTC**, dans la VM :

```text
bash disque.sh
Occupation racine : 9.89 % (valeur=989)

df -P /
Filesystem 1024-blocks Used   Available Capacity Mounted on
/dev/vda1  10113424    955464 8697304   10%      /
```

La mesure à deux décimales et l'affichage entier de df sont cohérents.
L'occupation du système de fichiers ne mesure ni les 10 Gio de capacité virtuelle
du disque, ni les octets réellement utilisés par le QCOW2 dans le pool hôte.

## Limites et pièces à compléter

- Joindre plan validé, inventaire, schéma et captures originales avec légendes.
- Compléter les écarts P0/P1 et récupérer le dernier script de déploiement.
- Les archives et événements reçus n'ont pas de purge automatique : prévoir une
  durée de conservation et une procédure de sauvegarde/purge après validation.
- Le journal gère le scénario d'interruption testé ; absence de fsync et de test
  de coupure électrique, pas de garantie de durabilité face à une panne matérielle.
- Le récepteur est un protocole HTTP volontairement limité, local à la VM ;
  il n'est pas conçu pour une exposition publique.
- Les tables Bash entières supposent des compteurs tenant dans l'entier machine.
- La configuration d'une sonde réelle est à adapter au pilote et à son unité.
- Réexécuter la suite et l'installation regroupée publiées dans le dépôt ;
  les tests VM rapportés concernent les fichiers transférés et les étapes manuelles.

**Aide reçue :** Lucia Caminos, assistance à la programmation, au diagnostic,
aux scénarios de tests et à la rédaction ; exécutions et résultats fournis par
Ludovic Rodrigues. Voir la notice et la synthèse pour l'exploitation.

# TP2 IRIS — VM Debian et supervision en Bash

Travail de Ludovic Rodrigues, Mastère EISI, IRIS Nice, Linux avancé, jour 3.
Le dépôt réunit le déploiement KVM/libvirt et la supervision Bash développée
et testée dans la VM Debian 13 `EISI-RODRIGUES-SRV01`.

## Organisation

| Chemin | Contenu |
|---|---|
| `deploy-vm.sh` | Script de déploiement initial, conservé sans modification |
| `supervision/` | Lectures CPU, mémoire, disque, température, états et HTTP |
| `supervision/tests/` | Tests Bash sur données simulées |
| `supervision/systemd/` | Unités exportées de la VM |
| [Notice](docs/UTILISATION.md) | Installation, tests, exploitation et mise à jour |
| [Compte rendu](docs/COMPTE-RENDU.md) | Résultats P0 à P7 et limites |
| [Synthèse](docs/SYNTHESE.md) | Sources noyau, formules et lien avec les outils de supervision |
| [Historique du déploiement](docs/deploiement-historique.md) | Ancien README, à lire avec les réserves ci-dessous |

## État du travail

Les résultats transmis depuis la VM le **5 décembre 2026** couvrent les calculs
P2/P3, les alertes et leur transmission P4, systemd et la réinstallation P5,
l'analyse des journaux P6 et la reprise après redémarrage P7.
Ils sont retranscrits dans le compte rendu ; aucune capture originale n'était
incluse dans l'archive reçue.

**P0/P1 restent partiellement à compléter.** Le script initial ne compare pas
tous les paramètres existants au plan, utilise directement `qemu-img` plutôt
que les opérations de volume demandées, et ne fournit pas les tests exigés de
reprise après le pool et de refus d'un écart. La validation rapportée concerne
le réseau et les ressources ; le plan complet signé n'est pas joint.
La version distante `script-tp2-deploy-vm-iris.sh` utilisée pour le test de
relance n'était pas dans l'archive : elle n'est pas présentée comme identique
au `deploy-vm.sh` historique.

## Démarrage rapide — dans la VM Debian uniquement

Prérequis : Bash 4.3 ou ultérieur, GNU coreutils, `flock`, `curl` et systemd.
Les tests ne nécessitent pas sudo.

```bash
git clone https://github.com/LudoRdgs/TP2_IRIS_BASH.git
cd TP2_IRIS_BASH/supervision
bash tests/run-tests.sh
sudo bash installer-monitoring.sh
sudo systemctl enable --now tp2-recepteur.socket tp2-collecte.timer tp2-envoi.timer
systemctl list-timers --all tp2-collecte.timer tp2-envoi.timer
```

Sur une VM où les timers tournent déjà, suivre la procédure de mise à jour
de la [notice](docs/UTILISATION.md) pour remplacer les scripts entre deux collectes.

Les programmes installés appartiennent à root. Les comptes `tp2-monitor` et
`tp2-recepteur` n'ont pas de droits sudo. La réception écoute uniquement
sur `127.0.0.1:9080`, dans la VM.

## Configuration et données

- Seuils locaux : `/etc/tp2-supervision/seuils.conf`, conservés à la réinstallation.
- États et événements : `/var/lib/tp2-monitor/real/`.
- Événements reçus : `/var/lib/tp2-recepteur/`.
- Sources `fixture`, `integration` et `real` séparées ; l'émetteur refuse `fixture`.
- Température non configurée dans cette VM : `UNAVAILABLE`.

L'installateur du dépôt inclut désormais le récepteur, ses unités et
`log-summary.sh`, auparavant installés manuellement. Cette intégration doit
être revérifiée par une installation sur Debian ; les tests systemd déjà
rapportés concernent l'installation effectuée pendant le TP.

## Déploiement historique

Sur le serveur pédagogique, les opérations libvirt utilisent `qemu:///system`
avec le compte élève, sans sudo. Les commandes sudo ci-dessus concernent
uniquement l'installation de la supervision **dans la VM**.

L'ancien README contient une procédure destructive de remise à zéro ; elle
ne fait pas partie du déploiement normal. Ne pas l'utiliser pour mettre à jour
la supervision. Les commentaires historiques sur le démarrage BIOS reflètent
un diagnostic local rapporté, pas une incompatibilité générale de Debian 13.
De même, `ssh-keyscan` collecte une clé mais ne l'authentifie pas : vérifier
l'empreinte via une référence indépendante fiable avant la première connexion.
La présence d'une clé dédiée ne garantit pas à elle seule un accès exclusif.

## Aide et références

Assistance de Lucia Caminos pour la construction, les tests et la documentation.
Les scripts ont été exécutés et les sorties transmises par Ludovic Rodrigues.

- [Documentation du noyau — proc](https://docs.kernel.org/filesystems/proc.html)
- [Documentation du noyau — hwmon](https://docs.kernel.org/hwmon/sysfs-interface.html)
- [GNU stat](https://www.gnu.org/software/coreutils/manual/html_node/stat-invocation.html)
- [systemd.timer](https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html)
- [systemd.socket](https://www.freedesktop.org/software/systemd/man/latest/systemd.socket.html)
- [virsh](https://www.libvirt.org/manpages/virsh.html)

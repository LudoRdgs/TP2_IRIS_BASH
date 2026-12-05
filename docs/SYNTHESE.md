# Synthèse — Indicateurs et chaîne de supervision

Les mesures sont calculées dans la VM Debian à partir des interfaces du noyau.
Un entier en centièmes de pourcentage conserve deux décimales sans calcul
flottant. Une mesure valide critique est différente d'une panne de collecte :
la première peut avoir un code d'exécution 0, la seconde produit UNKNOWN et
un code technique non nul.

| Indicateur | Source et formule | Fenêtre, unité | Erreurs et seuils |
|---|---|---|---|
| CPU exécution | `/proc/stat`, delta user+nice+system+irq+softirq divisé par le delta des huit compteurs | Deux relevés séparés par 1 s ; centièmes de % | Compteur absent, illisible, décroissant, total sans progression ; WARN 85 %, CRIT 95 % |
| CPU iowait/steal | Deltas iowait et steal divisés chacun par le même total | Même intervalle ; centièmes de % | Même validation ; affichés séparément, sans seuil propre dans ce programme |
| Mémoire | `/proc/meminfo`, `(MemTotal−MemAvailable)/MemTotal` | Instantané ; centièmes de % | Noms/unités kB, total non nul, cohérence ; WARN 80 %, CRIT 90 % |
| Racine | Montage exact dans `mountinfo`, compteurs `stat -f` ; `(B−F)/(B−F+A)` | Instantané, identité vérifiée autour de la lecture ; centièmes de % | Montage absent/ambigu/changé, compteurs invalides ; WARN 80 %, CRIT 90 % |
| Température | `/sys/class/hwmon`, pilote et label, unité du pilote confirmée | Instantané ; millidegrés Celsius | Non configurée : UNAVAILABLE ; attendue mais absente/en défaut/ambiguë : UNKNOWN ; WARN 70 °C, CRIT 85 °C |

Les pourcentages ci-dessus sont multipliés par 10000 dans les calculs entiers.
Le CPU est une proportion d'activité pendant un intervalle. La charge moyenne
de `/proc/loadavg` représente un nombre moyen de tâches exécutables ou en
attente non interruptible : ce n'est pas un pourcentage CPU.
Le compteur iowait a des limites d'interprétation documentées par le noyau ;
une diminution est refusée par le programme, conformément au scénario du TP.

La collecte périodique débute trente secondes après l'inactivité précédente ;
la période inclut donc la durée du programme. Une transition OK/WARN/CRIT exige
trois mesures consécutives. L'hystérésis de 5 points ou 5 °C stabilise les
retours. UNKNOWN est immédiat et préserve le dernier niveau valide.

Les changements confirmés deviennent des événements identifiés, stockés avant
envoi. HTTP 202 avec ACK confirme une réception par le programme local. Une
réponse réseau, un fichier reçu et une notification à une personne sont trois
faits différents. Les retransmissions identiques ne créent pas un second
enregistrement. La conservation des archives doit être limitée par une
politique explicite pour éviter une croissance sans borne.

Dans une chaîne habituelle, **node_exporter** expose des métriques système,
**Prometheus** les collecte et conserve leurs séries temporelles, **Grafana**
les visualise et **Alertmanager** traite le routage, le regroupement et les
notifications d'alertes. Ce TP réalise une chaîne pédagogique Bash/systemd/HTTP,
sans installer ces outils. Il faut conserver les définitions et fenêtres de
mesure pour comparer des résultats issus de chaînes différentes.

**KVM** fournit la virtualisation dans le noyau Linux et **QEMU** les machines
et périphériques virtuels. **libvirt/virsh** administrent les domaines, réseaux
et stockages utilisés ici. **Proxmox VE** est une plateforme d'administration
qui ajoute des fonctions d'exploitation telles que contrôle d'accès, gestion
centralisée, sauvegardes et suivi des opérations ; il n'est pas utilisé pour
déployer la VM de ce TP. Le script ne remplace pas ces fonctions : il conserve
des états locaux et couvre les scénarios explicitement testés.

Références : [proc](https://docs.kernel.org/filesystems/proc.html),
[hwmon](https://docs.kernel.org/hwmon/sysfs-interface.html),
[stat](https://www.gnu.org/software/coreutils/manual/html_node/stat-invocation.html),
[systemd.timer](https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html).

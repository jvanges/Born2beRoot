*This project has been created as part of the 42 curriculum by jvan-ges.*

# Born2beRoot

## Description

Born2beRoot est un projet d'administration système dont l'objectif est de construire et de sécuriser un petit serveur virtuel. Le serveur fonctionne sans interface graphique et utilise un stockage LVM chiffré, SSH sur le port 4242, un pare-feu restrictif, du contrôle d'accès obligatoire, une politique de mots de passe robuste et un accès `sudo` audité. Un script de surveillance diffuse les principales métriques de la machine toutes les dix minutes.

La partie bonus ajoute des volumes logiques distincts, un site WordPress fonctionnel servi par lighttpd avec MariaDB et PHP, ainsi que Fail2ban pour protéger SSH contre les échecs d'authentification répétés.

## Project description — Description du projet

### Choix du système d'exploitation

**Debian 13.8 stable** a été retenu pour la simplicité de son installateur, la richesse de sa documentation, son vaste écosystème de paquets et son intégration d'AppArmor. Sa branche stable, volontairement conservatrice, convient bien à un petit serveur. Rocky Linux constitue également un choix stable et bénéficie d'un excellent suivi dans le monde de l'entreprise, mais l'administration de DNF/RPM et de SELinux présente une courbe d'apprentissage plus importante pour ce projet.

- **Debian et Rocky Linux :** Debian utilise APT et des paquets `.deb` ; Rocky utilise DNF, des paquets `.rpm` et suit RHEL. Debian utilise AppArmor par défaut, tandis que Rocky utilise SELinux. Les deux distributions permettent de construire des serveurs stables et sécurisés.
- **APT et APTitude :** `apt` est l'interface standard en ligne de commande utilisée pour installer et mettre à jour les paquets. `aptitude` est une autre interface de haut niveau, notamment interactive, qui dispose de ses propres outils de résolution des dépendances. Les deux s'appuient sur le système de paquets Debian.
- **AppArmor et SELinux :** ces deux mécanismes assurent du contrôle d'accès obligatoire. Les profils AppArmor confinent généralement les programmes selon des chemins et restent relativement simples à lire. SELinux applique un contrôle fondé sur des étiquettes et des types, plus fin mais plus complexe à administrer.
- **UFW et firewalld :** UFW fournit une interface simple, orientée règles. Firewalld organise les interfaces et les règles en zones et permet des modifications dynamiques à chaud. Sur une Debian actuelle, UFW s'appuie sur le cadre nftables du noyau par l'intermédiaire du système de pare-feu.
- **VirtualBox et UTM :** VirtualBox est multiplateforme et gère directement des machines virtuelles x86. UTM est une interface macOS construite autour de QEMU, particulièrement utile sur Apple Silicon pour virtualiser ARM nativement ou émuler x86. VirtualBox est utilisé ici parce que l'hôte retenu est un système Linux x86_64.

### Stockage et partitionnement

La machine virtuelle possède un disque **VDI de 20 Gio**, alloué dynamiquement. `/boot` occupe une partition non chiffrée de 1 Gio afin de permettre l'initialisation du stockage. L'espace restant appartient à un volume physique chiffré par LUKS. LVM fournit les volumes logiques suivants :

| Volume logique | Point de montage | Taille minimale |
|---|---|---:|
| `root` | `/` | 4 Gio |
| `swap` | swap | 1 Gio |
| `home` | `/home` | 3 Gio |
| `var` | `/var` | 3 Gio |
| `tmp` | `/tmp` | 1 Gio |
| `var_log` | `/var/log` | 2 Gio |
| `srv` | `/srv` | 3 Gio |
| `opt` | `/opt` | 1 Gio |

Cette organisation limite les conséquences d'une croissance incontrôlée des journaux ou des fichiers temporaires. Les tailles indiquées sont les minima demandés par la recette de partitionnement ; l'installateur peut agrandir le dernier volume logique avec l'espace restant du groupe de volumes. Les tailles restent volontairement modestes afin d'éviter une consommation inutile du disque virtuel.

### Sécurité et gestion des comptes

- Le hostname est `jvan-ges42` ; le compte `jvan-ges` appartient aux groupes `user42` et `sudo`.
- SSH écoute sur le port **4242**, accepte les comptes utilisateurs ordinaires et refuse la connexion directe de root.
- UFW démarre avec la machine, refuse le trafic entrant par défaut et autorise uniquement **4242/tcp** et **80/tcp**. Le port 80 est exclusivement nécessaire au bonus WordPress.
- AppArmor est activé au démarrage.
- Les mots de passe expirent après 30 jours, ne peuvent pas être modifiés plus d'une fois tous les deux jours et produisent un avertissement sept jours avant leur expiration.
- `pam_pwquality` exige au moins dix caractères, une majuscule, une minuscule et un chiffre. Il refuse un mot de passe contenant le nom d'utilisateur ou plus de trois caractères identiques consécutifs. Hors root, le nouveau mot de passe doit contenir au moins sept caractères absents de l'ancien ; la pile PAM exempte root de cette dernière comparaison tout en lui appliquant les autres règles.
- `sudo` autorise trois tentatives, affiche un message personnalisé, exige un TTY, restreint les chemins de recherche des exécutables et journalise les commandes ainsi que leurs entrées et sorties dans `/var/log/sudo/`.
- Fail2ban surveille SSH et bannit temporairement les clients après plusieurs échecs. Ce service supplémentaire a été choisi parce qu'il renforce directement le service d'administration exposé sans faire doublon avec la pile web.

### Services installés

Seuls des services destinés au serveur sont installés : aucun serveur X.org, Wayland, environnement de bureau ou serveur graphique n'est présent. OpenSSH, cron, UFW, AppArmor, MariaDB, lighttpd, PHP-CGI et Fail2ban sont activés. WordPress utilise sa propre base de données et un compte MariaDB dédié dont les privilèges sont limités à cette base.

`/usr/local/bin/monitoring.sh` est lancé au démarrage par la configuration cron de root. Il affiche l'architecture, les processeurs, la mémoire, le disque, la charge, le dernier démarrage, LVM, les connexions, les utilisateurs, le réseau et les métriques `sudo` au moyen de `wall`, puis attend 600 secondes. Pour l'interrompre pendant l'évaluation sans modifier le fichier :

```sh
sudo pkill -f '^/bin/bash /usr/local/bin/monitoring.sh$'
```

Un redémarrage de la VM le relance par l'intermédiaire de cron.

## Instructions

### Démarrer la machine virtuelle et y accéder

Démarrez **Born2beRoot** dans VirtualBox et saisissez la phrase secrète LUKS dans la console. Une interface graphique est nécessaire uniquement sur l'hôte VirtualBox pour saisir cette phrase ; aucune n'est installée dans l'invité.

```sh
VBoxManage startvm Born2beRoot
ssh -p 4242 jvan-ges@<adresse-ipv4-vm>
```

Sur l'hôte de provisionnement, la redirection NAT expose SSH sous `127.0.0.1:2222` et WordPress à l'adresse <http://127.0.0.1:8080/>. WordPress utilise cette adresse comme URL canonique : le port 8080 de l'hôte est redirigé vers le port 80 de l'invité. L'administration WordPress se trouve sous `/wp-admin/`.

Les mots de passe et la phrase secrète du disque ne sont volontairement pas commités. Ils sont conservés dans `.work/credentials.txt` sur l'hôte de provisionnement, avec les permissions `0600`, et doivent être changés s'ils sont divulgués.

### Commandes utiles d'administration et de vérification

```sh
hostnamectl
id jvan-ges
lsblk -o NAME,TYPE,FSTYPE,SIZE,MOUNTPOINTS
sudo lvs
sudo ss -tulpn
sudo ufw status verbose
sudo aa-status
ssh -p 4242 root@<adresse-ipv4-vm>  # doit être refusé
sudo visudo -c
sudo chage -l jvan-ges
sudo journalctl -u ssh
sudo fail2ban-client status sshd
curl --connect-to 127.0.0.1:8080:127.0.0.1:80 -I http://127.0.0.1:8080/
```

Pour créer le compte et le groupe demandés pendant l'évaluation :

```sh
sudo groupadd evaluation
sudo useradd -m -s /bin/bash -G evaluation newuser
sudo passwd newuser
sudo chage -l newuser
```

### Signature et évaluation

Le disque virtuel est volontairement exclu de Git. Après l'arrêt final de la VM, sa signature SHA-1 est enregistrée dans `signature.txt` :

```sh
sha1sum "$HOME/VirtualBox VMs/Born2beRoot/Born2beRoot.vdi"
VBoxManage snapshot Born2beRoot list  # aucun snapshot avant l'évaluation
```

Démarrer ou modifier la VM change son disque et donc sa signature. Conservez la machine rendue éteinte avant la vérification de la signature. Une copie séparée du disque peut être conservée pour les évaluations suivantes ; aucun snapshot ne doit exister au début de chaque soutenance.

## Resources — Ressources

- [Guide d'installation Debian et exemple de preseed](https://www.debian.org/releases/stable/example-preseed.txt)
- [Manuel utilisateur Oracle VirtualBox](https://www.virtualbox.org/manual/)
- [Documentation AppArmor pour Debian](https://wiki.debian.org/AppArmor)
- [Documentation UFW pour Debian](https://wiki.debian.org/Uncomplicated%20Firewall%20%28ufw%29)
- [Manuel de `sudoers`](https://www.sudo.ws/docs/man/sudoers.man/)
- [Manuel de `pam_pwquality`](https://manpages.debian.org/stable/libpam-pwquality/pam_pwquality.8.en.html)
- [Documentation d'installation de WordPress](https://developer.wordpress.org/advanced-administration/before-install/howto-install/)
- [Documentation de lighttpd](https://redmine.lighttpd.net/projects/lighttpd/wiki/Docs)
- [Documentation de Fail2ban](https://github.com/fail2ban/fail2ban/wiki)
- [Préconfiguration du chiffrement complet du disque](https://www.linuxjournal.com/content/preseeding-full-disk-encryption)

### Utilisation de l'IA

L'IA a été utilisée pour rédiger l'automatisation VirtualBox/preseed, la configuration de sécurité Debian, les scripts de surveillance et de validation ainsi que cette documentation. Des contrôles statiques et la génération de l'ISO ont été réalisés pendant la préparation ; les scripts de validation fournis testent la VM obtenue sur la machine locale. Aucun service d'IA n'est nécessaire au fonctionnement du serveur.

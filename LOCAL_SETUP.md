# Création locale de la VM Born2beRoot

Le VPS utilisé pour préparer ce dépôt n'expose pas VT-x/AMD-V : il ne peut pas démarrer la VM VirtualBox. Exécutez donc ces scripts sur une machine Linux x86_64 avec virtualisation matérielle et VirtualBox. Ils n'ont pas encore pu être testés sur une VM réelle.

## 1. Prérequis

- VirtualBox 7.x avec `VBoxManage` ;
- `xorriso`, `curl`, `python3`, OpenSSH client, `setsid` et `sha1sum` ;
- environ 5 Gio d'espace libre pour l'ISO, la VM et sa copie ;
- VT-x/AMD-V activé dans le BIOS/UEFI de la machine.

Sur Ubuntu ou Debian :

```sh
sudo apt-get update
sudo apt-get install -y virtualbox xorriso curl python3 openssh-client util-linux
grep -Ec '(vmx|svm)' /proc/cpuinfo  # doit renvoyer une valeur positive
```

L'Extension Pack Oracle n'est pas nécessaire.

## 2. Récupérer les scripts

```sh
git clone --branch provisioning git@github.com:jvanges/Born2beRoot.git
cd Born2beRoot
```

Le dossier `.work/` est ignoré par Git. Les mots de passe, clés, ISO et disques y restent locaux.

## 3. Installer et provisionner Debian

```sh
./scripts/create_vm.sh jvan-ges
```

Le script télécharge Debian 13.8, vérifie son SHA-256, construit une ISO avec preseed, crée la VM de 20 Gio et attend la fin du provisionnement. L'installation et le téléchargement des paquets peuvent prendre de 20 à 60 minutes.

**Au démarrage du système installé**, la console VirtualBox demande la phrase secrète LUKS. Dans un second terminal, depuis ce dépôt :

```sh
./scripts/unlock_vm.sh
```

Cette commande envoie la phrase secrète à la console. Elle doit être exécutée uniquement lorsque la demande LUKS est visible. Les identifiants générés se trouvent dans `.work/credentials.txt` (`chmod 600`). Ne les publiez pas.

Si le provisionnement échoue, la console reste disponible et le journal est dans `/var/log/born2beroot-setup.log`. Conservez la VM et le journal pour le diagnostic au lieu de tout supprimer.

## 4. Valider, redémarrer et signer

Une fois `create_vm.sh` terminé avec le message `VM prete` :

```sh
./scripts/finalize_vm.sh
```

Ce script :

1. contrôle le stockage chiffré, LVM, SSH, UFW, AppArmor, les comptes, les mots de passe, `sudo`, le monitoring, WordPress, MariaDB et Fail2ban ;
2. teste la connexion SSH d'un nouveau compte et le refus de root ;
3. teste les trois échecs et le message personnalisé de `sudo` ;
4. redémarre la VM et refait les contrôles ;
5. l'arrête proprement, retire l'ISO contenant les secrets d'installation et vérifie l'absence de snapshots ;
6. conserve une copie du VDI dans `.work/` et génère le vrai `signature.txt`.

Lors du redémarrage, exécutez une nouvelle fois `./scripts/unlock_vm.sh` au moment de la demande LUKS.

**Ne redémarrez plus la VM après la génération de la signature.** Toute modification du VDI invalide le hash. La copie `.work/Born2beRoot.vdi.backup` permet de restaurer le disque pour une évaluation ultérieure.

## 5. Publier le rendu final

Le dépôt final ne contient que `README.md` et `signature.txt`. Depuis le clone local, après une finalisation réussie :

```sh
git switch --orphan main
git rm -r --cached .
git add README.md signature.txt
git commit -m "Born2beRoot: ajouter le rendu final"
git push -u origin main
```

La branche `provisioning` conserve séparément les fichiers d'automatisation. Ne committez jamais `.work/`, les ISO, les VDI, les clés SSH ou les mots de passe.

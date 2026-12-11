#!/bin/bash
set -Eeuo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# Fichier genere localement par create_vm.sh, avec des valeurs alphanumeriques.
source "$ROOT/.work/credentials.txt"
printf 'Envoi de la phrase secrete LUKS a la console VirtualBox...\n'
VBoxManage controlvm Born2beRoot keyboardputstring "$LUKS_PASSWORD"
sleep 1
VBoxManage controlvm Born2beRoot keyboardputscancode 1c 9c

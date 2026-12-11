#!/bin/bash
set -Eeuo pipefail
export LC_ALL=C
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK="$ROOT/.work"
VM_NAME='Born2beRoot'
VDI="$HOME/VirtualBox VMs/$VM_NAME/$VM_NAME.vdi"
source "$WORK/credentials.txt"
SSH_OPTIONS=(-i "$WORK/id_ed25519" -p 2222 -o BatchMode=yes
	-o IdentitiesOnly=yes -o StrictHostKeyChecking=no
	-o "UserKnownHostsFile=$WORK/known_hosts" -o ConnectTimeout=8
	-o LogLevel=ERROR)

printf '\n=== Validation avant redemarrage ===\n'
"$ROOT/scripts/validate_host.sh"
OLD_BOOT_ID=$(ssh "${SSH_OPTIONS[@]}" "$LOGIN@127.0.0.1" \
	'cat /proc/sys/kernel/random/boot_id')
printf '\n=== Redemarrage pour verifier la persistance ===\n'
printf '%s\n' "$USER_PASSWORD" | ssh -tt "${SSH_OPTIONS[@]}" \
	"$LOGIN@127.0.0.1" "sudo -S -p '' systemctl reboot" || true
printf 'A la demande LUKS, executez scripts/unlock_vm.sh dans un autre terminal.\n'
sleep 15
SECONDS=0
until ssh "${SSH_OPTIONS[@]}" "$LOGIN@127.0.0.1" \
	"test \"\$(cat /proc/sys/kernel/random/boot_id)\" != '$OLD_BOOT_ID' && test -f /var/lib/born2beroot-provisioned && systemctl is-active --quiet ssh lighttpd mariadb fail2ban apparmor" \
	2>/dev/null; do
	if (( SECONDS > 1200 )); then
		echo 'La VM n est pas redevenue disponible dans le delai imparti.' >&2
		exit 1
	fi
	sleep 10
done
curl -fsS --retry 10 --retry-delay 5 --retry-connrefused \
	http://127.0.0.1:8080/ | grep -q 'Born2beRoot'
printf '\n=== Validation apres redemarrage ===\n'
"$ROOT/scripts/validate_host.sh"

printf '\n=== Arret et signature du disque ===\n'
printf '%s\n' "$USER_PASSWORD" | ssh -tt "${SSH_OPTIONS[@]}" \
	"$LOGIN@127.0.0.1" "sudo -S -p '' systemctl poweroff" || true
SECONDS=0
until VBoxManage showvminfo "$VM_NAME" --machinereadable | grep -q 'VMState="poweroff"'; do
	if (( SECONDS > 300 )); then
		echo 'La VM ne s est pas arretee proprement.' >&2
		exit 1
	fi
	sleep 5
done
VBoxManage storageattach "$VM_NAME" --storagectl IDE --port 0 \
	--device 0 --type dvddrive --medium none
SNAPSHOTS=$(VBoxManage snapshot "$VM_NAME" list --machinereadable)
printf '%s\n' "$SNAPSHOTS" > "$WORK/snapshots.txt"
if [ -n "$SNAPSHOTS" ]; then
	echo 'Des snapshots existent ; la signature ne sera pas generee.' >&2
	exit 1
fi
cp --reflink=auto "$VDI" "$WORK/$VM_NAME.vdi.backup"
sha1sum "$VDI" | awk '{print $1}' > "$ROOT/signature.txt"
printf '\nSignature generee dans %s/signature.txt\n' "$ROOT"
printf 'Sauvegarde locale : %s/%s.vdi.backup\n' "$WORK" "$VM_NAME"
printf 'Ne redemarrez plus la VM avant la verification de sa signature.\n'

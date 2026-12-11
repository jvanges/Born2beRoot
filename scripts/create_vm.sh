#!/bin/bash
set -Eeuo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK="$ROOT/.work"
SCRIPTS="$ROOT/scripts"
ISO="$WORK/downloads/debian-13.8.0-amd64-netinst.iso"
ISO_ROOT="$WORK/iso"
PRESEED_ISO="$WORK/born2beroot-preseed.iso"
VM_NAME='Born2beRoot'
LOGIN=${1:?"Usage: $0 <login-42>"}
if [[ ! "$LOGIN" =~ ^[a-z][a-z0-9-]{1,15}$ ]]; then
	echo 'Login 42 invalide.' >&2
	exit 1
fi
for command in VBoxManage xorriso ssh ssh-keygen python3 curl sha256sum; do
	command -v "$command" >/dev/null || {
		echo "Commande manquante : $command" >&2
		exit 1
	}
done
if VBoxManage list vms | grep -q "\"$VM_NAME\""; then
	echo "La VM $VM_NAME existe deja ; elle ne sera pas ecrasee." >&2
	exit 1
fi

umask 077
mkdir -p "$WORK/downloads" "$ISO_ROOT"
if [ ! -f "$ISO" ]; then
	echo 'Telechargement de Debian 13.8 (environ 758 Mio)...'
	curl -fL --retry 3 \
		https://cdimage.debian.org/debian-cd/current/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso \
		-o "$ISO.part"
	printf '3770c7a54890f7574a68a8b402e553806a81d6bccfb379554caad3a9a857931e  %s\n' "$ISO.part" | sha256sum -c -
	mv "$ISO.part" "$ISO"
fi
printf '3770c7a54890f7574a68a8b402e553806a81d6bccfb379554caad3a9a857931e  %s\n' "$ISO" | sha256sum -c -
random_password() {
	python3 -I -c 'import secrets, string
alphabet = string.ascii_letters + string.digits
chars = [secrets.choice(string.ascii_lowercase), secrets.choice(string.ascii_uppercase), secrets.choice(string.digits)]
chars += [secrets.choice(alphabet) for _ in range(29)]
secrets.SystemRandom().shuffle(chars)
print("".join(chars))'
}
INSTALL_ROOT_PASSWORD=$(random_password)
INSTALL_USER_PASSWORD=$(random_password)
ROOT_PASSWORD=$(random_password)
USER_PASSWORD=$(random_password)
LUKS_PASSWORD=$(random_password)
DB_PASSWORD=$(random_password)
WP_PASSWORD=$(random_password)
cat > "$WORK/credentials.txt" <<EOF
LOGIN=$LOGIN
INSTALL_ROOT_PASSWORD=$INSTALL_ROOT_PASSWORD
INSTALL_USER_PASSWORD=$INSTALL_USER_PASSWORD
ROOT_PASSWORD=$ROOT_PASSWORD
USER_PASSWORD=$USER_PASSWORD
LUKS_PASSWORD=$LUKS_PASSWORD
DB_PASSWORD=$DB_PASSWORD
WP_PASSWORD=$WP_PASSWORD
EOF
chmod 0600 "$WORK/credentials.txt"
ssh-keygen -q -t ed25519 -N '' -f "$WORK/id_ed25519"

render() {
	local source=$1 destination=$2
	sed -e "s/__LOGIN__/$LOGIN/g" \
		-e "s/__INSTALL_ROOT_PASSWORD__/$INSTALL_ROOT_PASSWORD/g" \
		-e "s/__INSTALL_USER_PASSWORD__/$INSTALL_USER_PASSWORD/g" \
		-e "s/__ROOT_PASSWORD__/$ROOT_PASSWORD/g" \
		-e "s/__USER_PASSWORD__/$USER_PASSWORD/g" \
		-e "s/__LUKS_PASSWORD__/$LUKS_PASSWORD/g" \
		-e "s/__DB_PASSWORD__/$DB_PASSWORD/g" \
		-e "s/__WP_PASSWORD__/$WP_PASSWORD/g" \
		"$source" > "$destination"
}

render "$SCRIPTS/preseed.cfg.template" "$WORK/preseed.cfg"
render "$SCRIPTS/firstboot.sh.template" "$WORK/firstboot.sh"
chmod 0700 "$WORK/firstboot.sh"
find "$ISO_ROOT" -mindepth 1 -delete
xorriso -osirrox on -indev "$ISO" -extract / "$ISO_ROOT"
chmod -R u+w "$ISO_ROOT"
cp "$WORK/preseed.cfg" "$ISO_ROOT/preseed.cfg"
mkdir -p "$ISO_ROOT/born2beroot"
cp "$WORK/firstboot.sh" "$ISO_ROOT/born2beroot/firstboot.sh"
cp "$SCRIPTS/monitoring.sh" "$ISO_ROOT/born2beroot/monitoring.sh"
cp "$SCRIPTS/born2beroot-firstboot.service" "$ISO_ROOT/born2beroot/"
cp "$SCRIPTS/sshd_config" "$ISO_ROOT/born2beroot/sshd_config"
cp "$WORK/id_ed25519.pub" "$ISO_ROOT/born2beroot/authorized_keys"
cat > "$ISO_ROOT/isolinux/isolinux.cfg" <<'EOF'
default auto
prompt 0
timeout 1
label auto
	kernel /install.amd/vmlinuz
	append auto=true priority=critical preseed/file=/cdrom/preseed.cfg vga=788 initrd=/install.amd/initrd.gz --- quiet
EOF
xorriso -as mkisofs -r -V 'BORN2BEROOT' -J -joliet-long \
	-o "$PRESEED_ISO" -b isolinux/isolinux.bin -c isolinux/boot.cat \
	-no-emul-boot -boot-load-size 4 -boot-info-table "$ISO_ROOT"

VM_DIR="$HOME/VirtualBox VMs"
VM_HOME="$VM_DIR/$VM_NAME"
VBoxManage createvm --name "$VM_NAME" --ostype Debian_64 \
	--register --basefolder "$VM_DIR"
VBoxManage modifyvm "$VM_NAME" --memory 2048 --cpus 2 --vram 16 \
	--nic1 nat --natpf1 'ssh,tcp,127.0.0.1,2222,,4242' \
	--natpf1 'wordpress,tcp,127.0.0.1,8080,,80' \
	--audio-driver=none --clipboard-mode=disabled --drag-and-drop=disabled \
	--boot1=disk --boot2=dvd --boot3=none --boot4=none
VBoxManage createmedium disk --filename "$VM_HOME/$VM_NAME.vdi" \
	--size 20480 --format VDI
VBoxManage storagectl "$VM_NAME" --name SATA --add sata \
	--controller IntelAhci --portcount 2
VBoxManage storageattach "$VM_NAME" --storagectl SATA --port 0 \
	--device 0 --type hdd --medium "$VM_HOME/$VM_NAME.vdi"
VBoxManage storagectl "$VM_NAME" --name IDE --add ide
VBoxManage storageattach "$VM_NAME" --storagectl IDE --port 0 \
	--device 0 --type dvddrive --medium "$PRESEED_ISO"
VBoxManage startvm "$VM_NAME" --type "${VM_START_TYPE:-gui}"

SSH_OPTIONS=(-i "$WORK/id_ed25519" -p 2222 -o BatchMode=yes
	-o StrictHostKeyChecking=no -o "UserKnownHostsFile=$WORK/known_hosts"
	-o ConnectTimeout=5 -o LogLevel=ERROR)
echo 'Installation lancee ; attente du provisionnement (90 minutes maximum).'
echo 'A la demande de la phrase secrete LUKS, executez scripts/unlock_vm.sh dans un autre terminal.'
while (( SECONDS < 5400 )); do
	if ssh "${SSH_OPTIONS[@]}" "$LOGIN@127.0.0.1" \
		'test -f /var/lib/born2beroot-provision-failed' 2>/dev/null; then
		echo 'Le provisionnement a echoue ; dernieres lignes du journal :' >&2
		ssh "${SSH_OPTIONS[@]}" "$LOGIN@127.0.0.1" \
			'tail -n 60 /var/log/born2beroot-setup.log' >&2 || true
		exit 1
	fi
	if ssh "${SSH_OPTIONS[@]}" "$LOGIN@127.0.0.1" \
		'test -f /var/lib/born2beroot-provisioned' 2>/dev/null; then
		echo "VM prete. Identifiants locaux : $WORK/credentials.txt"
		exit 0
	fi
	if ! VBoxManage showvminfo "$VM_NAME" --machinereadable | grep -q 'VMState="running"'; then
		echo 'La VM s est arretee avant la fin du provisionnement.' >&2
		exit 1
	fi
	sleep 10
done
VBoxManage controlvm "$VM_NAME" screenshotpng "$WORK/timeout.png" || true
echo 'Delai depasse ; capture : '"$WORK/timeout.png" >&2
exit 1

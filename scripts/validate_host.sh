#!/bin/bash
set -Eeuo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK="$ROOT/.work"
source "$WORK/credentials.txt"
sed "s/__LOGIN__/$LOGIN/g" "$ROOT/scripts/validate_root.sh.template" > "$WORK/validate_root.sh"
SSH_OPTIONS=(-i "$WORK/id_ed25519" -p 2222 -o BatchMode=yes
	-o IdentitiesOnly=yes -o StrictHostKeyChecking=no
	-o "UserKnownHostsFile=$WORK/known_hosts" -o ConnectTimeout=8
	-o LogLevel=ERROR)
run_root_file() {
	{ printf '%s\n' "$USER_PASSWORD"; cat "$1"; } | \
		ssh -tt "${SSH_OPTIONS[@]}" "$LOGIN@127.0.0.1" \
		"sudo -S -p '' /bin/bash -s"
}
run_root_file "$WORK/validate_root.sh"

# Verifie qu'un nouveau compte peut reellement ouvrir une session SSH.
cat > "$WORK/create_evaluation_user.sh" <<EOF
set -e
groupadd evaluation
useradd -m -s /bin/bash -G evaluation eval42
printf 'eval42:%s\n' '$INSTALL_USER_PASSWORD' | chpasswd
chage --maxdays 30 --mindays 2 --warndays 7 eval42
EOF
run_root_file "$WORK/create_evaluation_user.sh"
cat > "$WORK/askpass.sh" <<'EOF'
#!/bin/sh
printf '%s\n' "$B2BR_ASKPASS_PASSWORD"
EOF
chmod 0700 "$WORK/askpass.sh"
PASSWORD_SSH_OPTIONS=(-p 2222 -o PubkeyAuthentication=no
	-o PreferredAuthentications=password,keyboard-interactive
	-o NumberOfPasswordPrompts=1 -o StrictHostKeyChecking=no
	-o "UserKnownHostsFile=$WORK/known_hosts" -o ConnectTimeout=8
	-o LogLevel=ERROR)
B2BR_ASKPASS_PASSWORD=$INSTALL_USER_PASSWORD \
	SSH_ASKPASS="$WORK/askpass.sh" SSH_ASKPASS_REQUIRE=force DISPLAY=:0 \
	setsid -w ssh "${PASSWORD_SSH_OPTIONS[@]}" eval42@127.0.0.1 \
	'id && hostname'
printf 'OK   Un nouveau compte peut se connecter en SSH sur 4242.\n'

# Un echec avec Permission denied est precisement le resultat attendu pour root.
set +e
root_output=$(B2BR_ASKPASS_PASSWORD=$ROOT_PASSWORD \
	SSH_ASKPASS="$WORK/askpass.sh" SSH_ASKPASS_REQUIRE=force DISPLAY=:0 \
	setsid -w ssh "${PASSWORD_SSH_OPTIONS[@]}" root@127.0.0.1 true 2>&1)
root_status=$?
set -e
if [ "$root_status" -ne 0 ] && grep -q 'Permission denied' <<< "$root_output"; then
	printf 'OK   La connexion SSH root est refusee.\n'
else
	printf 'FAIL La connexion SSH root n a pas ete refusee correctement.\n%s\n' "$root_output" >&2
	exit 1
fi

# Trois mauvaises tentatives doivent echouer avec le message personnalise.
set +e
sudo_output=$(printf 'incorrect\nincorrect\nincorrect\n' | \
	ssh -tt "${SSH_OPTIONS[@]}" "$LOGIN@127.0.0.1" \
	"sudo -k -S -p '' true" 2>&1)
sudo_status=$?
set -e
if [ "$sudo_status" -ne 0 ] && grep -q 'Acces refuse : mot de passe sudo incorrect' <<< "$sudo_output"; then
	printf 'OK   sudo refuse trois essais avec son message personnalise.\n'
else
	printf 'FAIL Le comportement de sudo est incorrect.\n%s\n' "$sudo_output" >&2
	exit 1
fi
cat > "$WORK/remove_evaluation_user.sh" <<'EOF'
userdel -r eval42
groupdel evaluation
EOF
run_root_file "$WORK/remove_evaluation_user.sh"
rm -f "$WORK/askpass.sh" "$WORK/create_evaluation_user.sh" \
	"$WORK/remove_evaluation_user.sh"
printf '\nValidation fonctionnelle terminee avec succes.\n'

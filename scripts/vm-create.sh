#!/bin/bash
# Clones the prebuilt macOS image and locks it down while it is still on Tart's
# private NAT. The image ships with admin/admin and Gatekeeper off, so a VM that
# fails here is deleted. (Ansible later turns off its passwordless sudo.)
# Usage: CIDER_PASSWORD=... CIDER_SSH_PUBLIC_KEY=... vm-create.sh <vm> <image> <mac>
set -euo pipefail
vm_name=$1 image=$2 mac_address=$3
script_dir=$(cd "$(dirname "$0")" && pwd)

[[ ${CIDER_PASSWORD:-} =~ ^[A-Za-z][A-Za-z0-9]{11,}$ ]] ||
  { echo "cider_password: need 12+ letters and digits, starting with a letter" >&2; exit 1; }
ssh_public_key=${CIDER_SSH_PUBLIC_KEY:-}
# The vault line is YAML, so the value may be quoted; a public key has no quotes.
ssh_public_key=${ssh_public_key//[\"\']/}
[[ $ssh_public_key =~ ^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp[0-9]+)\ [A-Za-z0-9+/=]+ ]] ||
  { echo "cider_ssh_public_key: not an SSH public key (one line)" >&2; exit 1; }
if tart list --quiet | grep -qx "$vm_name"; then echo "VM $vm_name already exists" >&2; exit 1; fi

tart clone "$image" "$vm_name"
finished=
cleanup() {
  [[ $finished ]] && return
  echo "Setup failed: deleting $vm_name" >&2
  tart stop "$vm_name" >/dev/null 2>&1 || true
  tart delete "$vm_name"
}
trap cleanup EXIT
tart set "$vm_name" --mac "$mac_address"

tart run --no-graphics "$vm_name" &
vm_process_id=$!
guest_ip=$(tart ip "$vm_name" --wait 180)

run_in_guest() {
  SSH_ASKPASS="$script_dir/default-password" SSH_ASKPASS_REQUIRE=force ssh \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o PubkeyAuthentication=no \
    -o ConnectTimeout=5 "admin@$guest_ip" "$@"
}
for _ in $(seq 60); do run_in_guest true 2>/dev/null && break; sleep 5; done

# sysadminctl cannot save the auto-login password over SSH (error 22), and the image
# already names admin as the auto-login user, so only its saved password is replaced.
auto_login_secret=$(printf %s "$CIDER_PASSWORD" | "$script_dir/kcpassword" | base64)

# The script and the new password go over stdin, not the ssh command line.
guest_output=$({
  printf 'new_password=%q\nssh_public_key=%q\nauto_login_secret=%q\n' \
    "$CIDER_PASSWORD" "$ssh_public_key" "$auto_login_secret"
  cat <<'REMOTE'
set -eu
mkdir -p -m 700 ~/.ssh
echo "$ssh_public_key" > ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
dscl . -passwd /Users/admin admin "$new_password"
security set-keychain-password -o admin -p "$new_password" ~/Library/Keychains/login.keychain-db
echo "$auto_login_secret" | base64 -d | sudo tee /etc/kcpassword >/dev/null
sudo chmod 600 /etc/kcpassword
sudo spctl --global-enable
spctl --status | grep -q 'assessments enabled'
printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\n' |
  sudo tee /etc/ssh/sshd_config.d/000-cider.conf >/dev/null
echo LOCKED-DOWN
sudo shutdown -h now
REMOTE
} | run_in_guest bash -s) || true
[[ $guest_output == *LOCKED-DOWN* ]] || { echo "Lockdown did not finish: $guest_output" >&2; exit 1; }

wait "$vm_process_id"
finished=1
echo "VM $vm_name is ready (stopped)."

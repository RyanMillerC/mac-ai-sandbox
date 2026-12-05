#!/bin/bash
# Clones the prebuilt macOS image and locks it down while it is still on Tart's
# private NAT. The image ships with admin/admin and Gatekeeper off, so a VM that
# fails here is deleted. (Ansible later turns off its passwordless sudo.)
# Usage: BRIDGE_PASSWORD=... vm-create.sh <vm> <image> <mac> <ssh-public-key-file>
set -euo pipefail
vm=$1 image=$2 mac=$3 pubkey_file=$4
dir=$(cd "$(dirname "$0")" && pwd)

[[ ${BRIDGE_PASSWORD:-} =~ ^[A-Za-z][A-Za-z0-9]{11,}$ ]] ||
  { echo "apple_bridge_password: need 12+ letters and digits, starting with a letter" >&2; exit 1; }
pubkey=$(cat "$pubkey_file")
if tart list --quiet | grep -qx "$vm"; then echo "VM $vm already exists" >&2; exit 1; fi

tart clone "$image" "$vm"
done_ok=
cleanup() {
  [[ $done_ok ]] && return
  echo "Setup failed: deleting $vm" >&2
  tart stop "$vm" >/dev/null 2>&1 || true
  tart delete "$vm"
}
trap cleanup EXIT
plutil -replace macAddress -string "$mac" "$HOME/.tart/vms/$vm/config.json"

tart run --no-graphics "$vm" &
vm_pid=$!
ip=$(tart ip "$vm" --wait 180)

guest() {
  SSH_ASKPASS="$dir/default-password" SSH_ASKPASS_REQUIRE=force ssh \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o PubkeyAuthentication=no \
    -o ConnectTimeout=5 "admin@$ip" "$@"
}
for _ in $(seq 60); do guest true 2>/dev/null && break; sleep 5; done

# The script and the new password go over stdin, not the ssh command line.
out=$({
  printf 'new=%q\nkey=%q\n' "$BRIDGE_PASSWORD" "$pubkey"
  cat <<'REMOTE'
set -eu
mkdir -p -m 700 ~/.ssh
echo "$key" > ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
dscl . -passwd /Users/admin admin "$new"
security set-keychain-password -o admin -p "$new" ~/Library/Keychains/login.keychain-db
sudo sysadminctl -autologin set -userName admin -password "$new"
sudo spctl --global-enable
spctl --status | grep -q 'assessments enabled'
printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\n' |
  sudo tee /etc/ssh/sshd_config.d/000-apple-bridge.conf >/dev/null
echo LOCKED-DOWN
sudo shutdown -h now
REMOTE
} | guest bash -s) || true
[[ $out == *LOCKED-DOWN* ]] || { echo "Lockdown did not finish: $out" >&2; exit 1; }

wait "$vm_pid"
done_ok=1
echo "VM $vm is ready (stopped)."

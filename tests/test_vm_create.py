"""vm-create.sh against fake tart/ssh: success keeps the VM, failure deletes it."""
import os
import subprocess
import tempfile
from pathlib import Path

SCRIPT = Path(__file__).parent.parent / "scripts/vm-create.sh"
VALID_PASSWORD = "abcdefghijkl1"
VALID_PUBLIC_KEY = "ssh-ed25519 AAAA test"
FAKE_COMMANDS = {
    "tart": '#!/bin/sh\necho "$1" >> "$CALLS"\n[ "$1" = ip ] && echo 192.0.2.1\nexit 0\n',
    "ssh": '#!/bin/sh\ncase "$*" in *"bash -s") cat >/dev/null; echo "$GUEST_SAYS" ;; esac\n',
}


def run_vm_create(guest_says, password=VALID_PASSWORD, public_key=VALID_PUBLIC_KEY):
    """Return the script's exit code and the tart subcommands it called."""
    with tempfile.TemporaryDirectory() as fake_bin:
        for name, body in FAKE_COMMANDS.items():
            fake = Path(fake_bin, name)
            fake.write_text(body)
            fake.chmod(0o755)
        calls_file = Path(fake_bin, "calls")
        calls_file.touch()
        environment = dict(os.environ, PATH=fake_bin + ":" + os.environ["PATH"], CALLS=str(calls_file),
                           GUEST_SAYS=guest_says, CIDER_PASSWORD=password,
                           CIDER_SSH_PUBLIC_KEY=public_key)
        result = subprocess.run([SCRIPT, "vm", "image", "02:00:00:00:00:01"],
                                env=environment, capture_output=True)
        return result.returncode, calls_file.read_text().split()


exit_code, calls = run_vm_create("LOCKED-DOWN")
assert exit_code == 0 and "delete" not in calls and "set" in calls, (exit_code, calls)
for quoted_key in ['"' + VALID_PUBLIC_KEY + '"', "'" + VALID_PUBLIC_KEY + "'"]:
    exit_code, calls = run_vm_create("LOCKED-DOWN", public_key=quoted_key)
    assert exit_code == 0, (quoted_key, exit_code, calls)
exit_code, calls = run_vm_create("broken")
assert exit_code != 0 and "delete" in calls, (exit_code, calls)
for bad_input in [{"password": "admin"}, {"public_key": "not a key"}, {"public_key": ""}]:
    exit_code, calls = run_vm_create("LOCKED-DOWN", **bad_input)
    assert exit_code != 0 and "clone" not in calls, (bad_input, exit_code, calls)
# "admin" is what the image ships: 12 bytes, as seen on the VM.
CIPHER_KEY = bytes.fromhex("7d895223d2bcddeaa3b91f")
for password in ["admin", "abcdefghijkl", VALID_PASSWORD]:
    encoded = subprocess.run([SCRIPT.with_name("kcpassword")], input=password.encode(),
                             capture_output=True, check=True).stdout
    decoded = bytes(byte ^ CIPHER_KEY[index % len(CIPHER_KEY)] for index, byte in enumerate(encoded))
    assert len(encoded) % 12 == 0 and decoded.rstrip(b"\0") == password.encode() != decoded, password
print("vm-create: ok")

"""vm-create.sh against fake tart/ssh: success keeps the VM, failure deletes it."""
import os
import subprocess
import tempfile
from pathlib import Path

SCRIPT = Path(__file__).parent.parent / "scripts/vm-create.sh"
FAKES = {
    "tart": '#!/bin/sh\necho "$1" >> "$CALLS"\n[ "$1" = ip ] && echo 192.0.2.1\nexit 0\n',
    "ssh": '#!/bin/sh\ncase "$*" in *"bash -s") cat >/dev/null; echo "$GUEST_SAYS" ;; esac\n',
    "plutil": "#!/bin/sh\n",
}


def run(guest_says, password):
    with tempfile.TemporaryDirectory() as tmp:
        for name, body in FAKES.items():
            path = Path(tmp, name)
            path.write_text(body)
            path.chmod(0o755)
        key, calls = Path(tmp, "key.pub"), Path(tmp, "calls")
        key.write_text("ssh-ed25519 AAAA test\n")
        calls.touch()
        env = dict(os.environ, PATH=tmp + ":" + os.environ["PATH"], CALLS=str(calls),
                   GUEST_SAYS=guest_says, BRIDGE_PASSWORD=password)
        result = subprocess.run([SCRIPT, "vm", "image", "02:00:00:00:00:01", key],
                                env=env, capture_output=True)
        return result.returncode, calls.read_text().split()


code, calls = run("LOCKED-DOWN", "abcdefghijkl1")
assert code == 0 and "delete" not in calls, (code, calls)
code, calls = run("broken", "abcdefghijkl1")
assert code != 0 and "delete" in calls, (code, calls)
code, calls = run("LOCKED-DOWN", "admin")
assert code != 0 and "clone" not in calls, (code, calls)
print("vm-create: ok")

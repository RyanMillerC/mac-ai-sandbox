import contextlib
import io
import plistlib
import runpy
import subprocess
from pathlib import Path
from unittest import mock

wrapper = runpy.run_path(str(Path(__file__).parent.parent / "roles/mac/files/run"))
parse, run_in_desktop_session = wrapper["parse"], wrapper["run_in_desktop_session"]

assert parse("remindctl add 'Buy milk; rm -rf /'") == ["/opt/homebrew/bin/remindctl", "add", "Buy milk; rm -rf /"]
assert parse("remindctl")
assert parse("memo notes -fl")
assert parse("memo notes -f Work -v 2")
for bad in ["", "id", "bash -c id", "remindctl export", "remindctl open 1", "/bin/sh", "memo",
            "memo rem", "memo notes -e", "memo notes -ex", "memo notes -d", "memo notes -v x",
            "memo notes -f", "remindctl add 'unclosed"]:
    assert parse(bad) is None, bad


def fake_launchctl(command, **_):
    action = command[1]
    if action == "bootstrap":
        job = plistlib.loads(Path(command[3]).read_bytes())
        Path(job["StandardOutPath"]).write_text(" ".join(job["ProgramArguments"]))
        Path(job["StandardErrorPath"]).write_text("warning")
    return subprocess.CompletedProcess(command, 0, stdout="last exit code = 3" if action == "print" else "")


output, errors = io.StringIO(), io.StringIO()
with mock.patch("subprocess.run", fake_launchctl), \
        contextlib.redirect_stdout(output), contextlib.redirect_stderr(errors):
    assert run_in_desktop_session(["remindctl", "today"]) == 3
assert (output.getvalue(), errors.getvalue()) == ("remindctl today", "warning")
print("wrapper: ok")

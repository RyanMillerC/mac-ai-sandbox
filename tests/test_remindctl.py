import contextlib
import io
import plistlib
import runpy
import subprocess
from pathlib import Path
from unittest import mock

wrapper = runpy.run_path(str(Path(__file__).parent.parent / "roles/mac/files/remindctl"))
run_in_desktop_session = wrapper["run_in_desktop_session"]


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
print("remindctl: ok")

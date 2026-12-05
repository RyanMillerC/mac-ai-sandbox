import runpy
from pathlib import Path

parse = runpy.run_path(str(Path(__file__).parent.parent / "roles/mac/files/run"))["parse"]

assert parse("remindctl add 'Buy milk; rm -rf /'") == ["/opt/homebrew/bin/remindctl", "add", "Buy milk; rm -rf /"]
assert parse("remindctl")
assert parse("memo notes -fl")
assert parse("memo notes -f Work -v 2")
for bad in ["", "id", "bash -c id", "remindctl export", "remindctl open 1", "/bin/sh", "memo",
            "memo rem", "memo notes -e", "memo notes -ex", "memo notes -d", "memo notes -v x",
            "memo notes -f", "remindctl add 'unclosed"]:
    assert parse(bad) is None, bad
print("wrapper: ok")

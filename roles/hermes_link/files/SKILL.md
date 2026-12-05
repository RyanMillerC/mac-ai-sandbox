---
name: cider
description: "Apple Reminders and Notes on a remote Mac: list, add, complete reminders; read notes."
version: 1.0.0
platforms: [linux]
prerequisites:
  commands: [cider]
---

# Apple Reminders and Notes

This host is not a Mac. Run `~/.local/bin/cider <command>`; it executes
on the user's Mac. Only the commands below are allowed.

## Reminders

```bash
cider remindctl today --json        # also: tomorrow week overdue upcoming all completed
cider remindctl list --json         # reminder lists
cider remindctl search "milk" --json
cider remindctl add "Call mom" --list Personal --due "2027-01-03 09:00"
cider remindctl edit 4A83 --due tomorrow
cider remindctl complete 4A83
cider remindctl delete 4A83 --force
```

Ask before deleting. Use IDs from `--json` output, not list positions.

## Notes (read-only)

```bash
cider memo notes              # numbered list
cider memo notes -fl          # folders
cider memo notes -f Work      # one folder
cider memo notes -v 3         # read note 3
```

iMessage does not go through this command: use the messaging gateway.

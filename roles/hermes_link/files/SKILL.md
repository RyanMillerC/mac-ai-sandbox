---
name: apple-bridge
description: "Apple Reminders and Notes on a remote Mac: list, add, complete reminders; read notes."
version: 1.0.0
platforms: [linux]
prerequisites:
  commands: [apple-bridge]
---

# Apple Reminders and Notes

This host is not a Mac. Run `~/.local/bin/apple-bridge <command>`; it executes
on the user's Mac. Only the commands below are allowed.

## Reminders

```bash
apple-bridge remindctl today --json        # also: tomorrow week overdue upcoming all completed
apple-bridge remindctl list --json         # reminder lists
apple-bridge remindctl search "milk" --json
apple-bridge remindctl add "Call mom" --list Personal --due "2027-01-03 09:00"
apple-bridge remindctl edit 4A83 --due tomorrow
apple-bridge remindctl complete 4A83
apple-bridge remindctl delete 4A83 --force
```

Ask before deleting. Use IDs from `--json` output, not list positions.

## Notes (read-only)

```bash
apple-bridge memo notes              # numbered list
apple-bridge memo notes -fl          # folders
apple-bridge memo notes -f Work      # one folder
apple-bridge memo notes -v 3         # read note 3
```

iMessage does not go through this command: use the messaging gateway.

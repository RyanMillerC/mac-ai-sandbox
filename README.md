# mac-ai-sandbox

Gives Hermes Agent (on `hermes.taco.moe`) access to iMessage, Reminders and
Notes through a Mac: a Tart VM for testing, a physical Mac later.
The machine is named `cider`.

- iMessage: [BlueBubbles](https://bluebubbles.app) on the Mac, Hermes's built-in gateway
- Reminders (read/write), Notes (read-only): `remindctl` and `memo` over SSH

**Status: never run on a Mac.** Only `make test` has run.

## Prerequisites

- Apple silicon Mac, macOS 26 or newer, Homebrew, about 80 GB free (24 GB download)
- `~/.ssh/id_ed25519` (or `SSH_KEY=...`) that can also log in to
  `hermes.taco.moe` as `ryan` with passwordless sudo
- Hermes already set up by `rhel-hermes-sandbox`
- An Apple Account for the bridge (a separate one is safer)
- An Ansible Vault password at `~/ansible/mac-ai-sandbox.pw` (or pass
  `VAULT_PASS_FILE=<path>`), protecting `~/ansible/mac-ai-sandbox.yml` (or
  `VAULT_FILE=<path>`)

## Vault

`make vault-edit` creates the file, then edits it:

```yaml
# Mac login. 12+ letters and digits, starting with a letter.
cider_password: <mac-login>
# BlueBubbles API. Letters and digits (it goes in URLs), starting with a letter.
bluebubbles_password: <api-password>
# Who may message Hermes, comma-separated: your numbers and iMessage emails.
bluebubbles_allowed_users: "+15551234567,you@example.com"
```

## Usage

```
make deps
make vault-edit
make vm-create     # unattended
                   # add DHCP reservation + DNS: cider.taco.moe, MAC 02:00:AB:1E:00:01
make vm-start
make configure
# manual steps below, once
make permissions
make verify
```

`make vm-create` clones a prebuilt [Cirrus Labs image](https://github.com/cirruslabs/macos-image-templates),
pinned by digest in the `Makefile`. Before the VM reaches your LAN it sets your
password and SSH key and turns Gatekeeper on. `make configure` turns off the
image's passwordless sudo.

`make test` runs the script tests and playbook syntax checks.

## Manual steps

Apple requires a person for these. Do them in the VM window.

1. System Settings: sign in to the Apple Account (2FA). Enable iCloud for
   Reminders and Notes.
2. Messages: sign in and check that iMessage is on.
3. System Settings > Privacy & Security > Full Disk Access: add
   `/Applications/BlueBubbles.app`. Allow its other prompts (Messages control,
   Contacts, Accessibility).
4. Restart BlueBubbles (log out and in, or `make vm-stop vm-start`).
5. Run `make permissions` and click Allow on each prompt.

The account password is in the vault (`make vault-edit`).

## Physical Mac

Skip the `vm-*` targets. During macOS setup create the user `admin` with the
vault's `cider_password`, turn on Remote Login, add your public key to
`~/.ssh/authorized_keys`, enable automatic login, disable screen lock and
FileVault. Then `make configure CIDER_HOST=<name>` and the manual steps.

## Security

- Hermes can read and send iMessages, and read and change reminders. It holds
  the BlueBubbles password, which gives full API access to Messages.
- Its SSH key runs only the commands allowed in `roles/mac/files/run`.
- BlueBubbles is plain HTTP, with the password in URLs. Keep it on a trusted LAN.
- BlueBubbles is allowed to send webhooks to LAN addresses (Hermes needs it).
- The VM disk comes from a third party (Cirrus Labs). It has Screen Sharing and
  Remote Login on; SSH is then limited to keys, Screen Sharing takes the password.
- Automatic login means anyone with the Mac has the account.
- The image's SSH host keys are probably the same for everyone who uses it
  (unchecked). Use a physical Mac for anything lasting.

## Risks to the first run

- iMessage may refuse to activate in a VM.
- The privacy prompts may not appear for commands run over SSH.
- BlueBubbles is not notarized; macOS may block it.
- iCloud sign-in may fail on a VM cloned from an image.
- `vm-create` may fail turning Gatekeeper back on (it then deletes the VM).

# mac-ai-sandbox

Sets up a Mac that exposes iMessage, Reminders and Notes to Hermes Agent: a
Tart VM for testing, a physical Mac later. The machine is named `cider`.

This repo configures the Mac only. It never logs in to the Hermes host.

- iMessage: [BlueBubbles](https://bluebubbles.app) server
- Reminders (read/write), Notes (read-only): `remindctl` and `memo` over SSH

**Status: never run on a Mac.** Only `make test` has run.

## Prerequisites

- Apple silicon Mac, macOS 26 or newer, Homebrew, about 80 GB free (24 GB download)
- An SSH key pair that your SSH agent or `ssh` normally uses. The repo never
  reads key files: you put the public key in the vault. If the private key has a
  passphrase, load it with `ssh-add` first.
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
# Your SSH public key (the one line from `cat ~/.ssh/id_rsa.pub`), quoted or not.
cider_ssh_public_key: <public-key>
# Optional: Hermes's SSH public key, for Reminders and Notes.
hermes_ssh_public_key: "ssh-ed25519 AAAA... hermes"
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

Apple requires a person for these. Do them over Screen Sharing
(`vnc://cider.taco.moe`, user `admin`).

1. System Settings: sign in to the Apple Account (2FA). Enable iCloud for
   Reminders and Notes.
2. Messages: sign in and check that iMessage is on.
3. System Settings > Privacy & Security > Full Disk Access: add
   `/Applications/BlueBubbles.app`. Allow its other prompts (Messages control,
   Contacts, Accessibility).
4. Restart BlueBubbles (log out and in, or `make vm-stop vm-start`).
5. Run `make permissions` and click Allow on each prompt.

The account password is in the vault (`make vault-edit`).

## Connecting Hermes

Do this on the Hermes host yourself.

- iMessage: set `BLUEBUBBLES_SERVER_URL=http://cider.taco.moe:1234`,
  `BLUEBUBBLES_PASSWORD`, `BLUEBUBBLES_WEBHOOK_HOST` (the Hermes host's LAN IP)
  and `BLUEBUBBLES_ALLOWED_USERS`
  ([Hermes docs](https://hermes-agent.nousresearch.com/docs/user-guide/messaging/bluebubbles)).
  `cider` must be able to reach the webhook port, 8645.
- Reminders and Notes: create an SSH key there, put its public half in the vault
  as `hermes_ssh_public_key`, run `make configure`, then use
  `ssh admin@cider.taco.moe remindctl today`.

## Physical Mac

Skip the `vm-*` targets.

1. In macOS setup, create the user `admin` with the vault's `cider_password`.
   Leave FileVault off.
2. System Settings: turn on Remote Login and Screen Sharing, and set "Require
   password after screen saver begins" to Never.
3. First run: `make configure CIDER_HOST=<name> ARGS=-k` (asks for the password;
   installs your SSH key). Later runs omit `ARGS=-k`.
4. Reboot, do the manual steps above, then `make verify CIDER_HOST=<name>`.

`make configure` owns `~/.ssh/authorized_keys`: it holds only the two vault keys.
It does not change the account password.

## Security

- Hermes can read and send iMessages, and read and change reminders. It holds
  the BlueBubbles password, which gives full API access to Messages.
- The Hermes SSH key runs only the commands allowed in `roles/mac/files/run`.
- BlueBubbles is plain HTTP, with the password in URLs. Keep it on a trusted LAN.
- BlueBubbles is allowed to send webhooks to LAN addresses (Hermes needs it).
- The VM disk comes from a third party (Cirrus Labs). It has Screen Sharing and
  Remote Login on; SSH is then limited to keys, Screen Sharing takes the password.
- Automatic login means anyone with the Mac has the account.
- The image's SSH host keys are probably the same for everyone who uses it
  (unchecked). Use a physical Mac for anything lasting.

## Risks to the first run

- iMessage may refuse to activate in a VM.
- macOS gives no Reminders prompt over SSH, so the wrapper runs `remindctl`
  in the desktop session: someone must be logged in. Notes over SSH is untested.
- BlueBubbles is not notarized; macOS may block it.
- iCloud sign-in may fail on a VM cloned from an image.
- `vm-create` may fail turning Gatekeeper back on (it then deletes the VM).

CIDER_HOST ?= cider.taco.moe
HERMES_HOST ?= hermes.taco.moe
VM ?= cider
# Pinned: Cirrus Labs vanilla Tahoe, uploaded 2026-08-18. SIP is on in this variant.
IMAGE ?= ghcr.io/cirruslabs/macos-tahoe-vanilla@sha256:eeec54bfe1f076e27786c5d92b89187a05b1d109b5071eb2dcdf02d596e34640
VM_MAC ?= 02:00:AB:1E:00:01
IFACE ?= $(shell route -n get default 2>/dev/null | awk '/interface:/{print $$2}')
SSH_KEY ?= ${HOME}/.ssh/id_ed25519
VAULT_PASS_FILE ?= ${HOME}/ansible/mac-ai-sandbox.pw
VAULT_FILE ?= ${HOME}/ansible/mac-ai-sandbox.yml

VAULT := --vault-password-file ${VAULT_PASS_FILE}
PLAYBOOK := CIDER_HOST=${CIDER_HOST} HERMES_HOST=${HERMES_HOST} ansible-playbook -i inventory/hosts.yml \
	--private-key ${SSH_KEY} ${VAULT} -e @${VAULT_FILE}

.PHONY: help deps vault-init vault-edit vm-create vm-start vm-stop vm-delete configure permissions verify test

help:
	@echo "make deps                          - Install Ansible and Tart (Homebrew)"
	@echo "make vault-init ALLOWED_USERS=...  - Create the vault with random passwords"
	@echo "make vault-edit                    - Edit the vault"
	@echo "make vm-create                     - Clone and lock down the macOS VM (24 GB download)"
	@echo "make vm-start | vm-stop | vm-delete"
	@echo "make configure                     - Configure the Mac and Hermes (idempotent)"
	@echo "make permissions                   - Trigger the macOS privacy prompts"
	@echo "make verify                        - End-to-end checks"
	@echo "make test                          - Repo self-checks (no VM needed)"

deps:
	brew tap openai/tools
	# Homebrew trusts the formula named on install, but not softnet, which tart depends on.
	brew trust --formula openai/tools/softnet
	brew install ansible openai/tools/tart

# ALLOWED_USERS: comma-separated phone numbers or emails allowed to message Hermes.
vault-init:
	@test -n "${ALLOWED_USERS}" || { echo "Set ALLOWED_USERS=+15551234567,you@example.com"; exit 1; }
	@test ! -e ${VAULT_FILE} || { echo "${VAULT_FILE} already exists"; exit 1; }
	@mkdir -p $(dir ${VAULT_FILE}) $(dir ${VAULT_PASS_FILE})
	@umask 077; test -e ${VAULT_PASS_FILE} || openssl rand -hex 24 > ${VAULT_PASS_FILE}
	@umask 077; printf 'cider_password: ab%s\nbluebubbles_password: ab%s\nbluebubbles_allowed_users: "%s"\n' \
		"$$(openssl rand -hex 12)" "$$(openssl rand -hex 16)" '${ALLOWED_USERS}' \
		| ansible-vault encrypt ${VAULT} --output ${VAULT_FILE}
	@echo "Created ${VAULT_FILE}"

vault-edit:
	ansible-vault edit ${VAULT_FILE} ${VAULT}

# Runs on Tart's private NAT; only vm-start puts the VM on the LAN. The fixed MAC
# lets you give it a DHCP reservation.
vm-create:
	@CIDER_PASSWORD="$$(ansible-vault view ${VAULT_FILE} ${VAULT} | sed -n 's/^cider_password: *//p')" \
		scripts/vm-create.sh '${VM}' '${IMAGE}' '${VM_MAC}' '${SSH_KEY}.pub'
	@echo "Reserve an address for ${CIDER_HOST}, MAC ${VM_MAC}, then: make vm-start"

# Opens a window: you need it for the Apple Account sign-in and privacy prompts.
vm-start:
	nohup tart run --net-bridged='${IFACE}' '${VM}' > /tmp/${VM}.log 2>&1 &

vm-stop:
	tart stop '${VM}'

vm-delete:
	tart delete '${VM}'

configure:
	${PLAYBOOK} playbooks/configure.yml

permissions:
	${PLAYBOOK} playbooks/permissions.yml

verify:
	${PLAYBOOK} playbooks/verify.yml

test:
	python3 tests/test_wrapper.py
	python3 tests/test_vm_create.py
	for p in playbooks/*.yml; do ansible-playbook -i inventory/hosts.yml --syntax-check $$p || exit 1; done

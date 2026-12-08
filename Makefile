CIDER_HOST ?= cider.taco.moe
VM ?= cider
# Pinned: Cirrus Labs vanilla Tahoe, uploaded 2026-08-18. SIP is on in this variant.
IMAGE ?= ghcr.io/cirruslabs/macos-tahoe-vanilla@sha256:eeec54bfe1f076e27786c5d92b89187a05b1d109b5071eb2dcdf02d596e34640
VM_MAC ?= 02:00:AB:1E:00:01
IFACE ?= $(shell route -n get default 2>/dev/null | awk '/interface:/{print $$2}')
VAULT_PASS_FILE ?= ${HOME}/ansible/mac-ai-sandbox.pw
VAULT_FILE ?= ${HOME}/ansible/mac-ai-sandbox.yml

VAULT := --vault-password-file ${VAULT_PASS_FILE}
PLAYBOOK := CIDER_HOST=${CIDER_HOST} ansible-playbook -i inventory/hosts.yml \
	${VAULT} -e @${VAULT_FILE}

.PHONY: help deps vault-edit vm-create vm-start vm-stop vm-delete configure permissions verify test

help:
	@echo "=== VARIABLES ==========================================================================="
	@echo
	@echo "   CIDER_HOST:      ${CIDER_HOST}"
	@echo "   VAULT_PASS_FILE: ${VAULT_PASS_FILE}"
	@echo "   VAULT_FILE:      ${VAULT_FILE}"
	@echo
	@echo "========================================================================================="
	@echo
	@echo "=== COMMANDS ============================================================================"
	@echo
	@echo "make help             - Show this message"
	@echo "make deps             - Install Ansible and Tart (Homebrew)"
	@echo "make vault-edit       - Create or edit the Ansible Vault file"
	@echo "make vm-create        - Clone and lock down the macOS VM (24 GB download)"
	@echo "make vm-start         - Start the VM on the LAN, headless"
	@echo "make vm-stop          - Stop the VM"
	@echo "make vm-delete        - Delete the VM"
	@echo "make configure        - Configure the Mac (idempotent)"
	@echo "make permissions      - Trigger the macOS privacy prompts"
	@echo "make verify           - End-to-end checks"
	@echo "make test             - Repo self-checks (no VM needed)"
	@echo
	@echo "========================================================================================="

deps:
	brew tap openai/tools
	# Homebrew trusts the formula named on install, but not softnet, which tart depends on.
	brew trust --formula openai/tools/softnet
	brew install ansible openai/tools/tart

# "edit" cannot create a missing file, so the first run uses "create".
vault-edit:
	ansible-vault $$(test -e ${VAULT_FILE} && echo edit || echo create) ${VAULT_FILE} ${VAULT}

# Runs on Tart's private NAT; only vm-start puts the VM on the LAN. The fixed MAC
# lets you give it a DHCP reservation.
vm-create:
	@vault_text="$$(ansible-vault view ${VAULT_FILE} ${VAULT})"; \
	CIDER_PASSWORD="$$(echo "$$vault_text" | sed -n 's/^cider_password: *//p')" \
	CIDER_SSH_PUBLIC_KEY="$$(echo "$$vault_text" | sed -n 's/^cider_ssh_public_key: *//p')" \
		scripts/vm-create.sh '${VM}' '${IMAGE}' '${VM_MAC}'
	@echo "Reserve an address for ${CIDER_HOST}, MAC ${VM_MAC}, then: make vm-start"

# Headless: use Screen Sharing for the Apple Account sign-in and privacy prompts.
vm-start:
	nohup tart run --no-graphics --net-bridged='${IFACE}' '${VM}' > ${VM}.log 2>&1 &

vm-stop:
	tart stop '${VM}'

vm-delete:
	tart delete '${VM}'

configure:
	${PLAYBOOK} ${ARGS} playbooks/configure.yml

permissions:
	${PLAYBOOK} playbooks/permissions.yml

verify:
	${PLAYBOOK} playbooks/verify.yml

test:
	python3 tests/test_remindctl.py
	python3 tests/test_vm_create.py
	for p in playbooks/*.yml; do ansible-playbook -i inventory/hosts.yml --syntax-check $$p || exit 1; done

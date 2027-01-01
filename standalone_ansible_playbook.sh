#!/usr/bin/env bash
set -Eeuo pipefail

REPO_BRANCH="${REPO_BRANCH:-${1:-feature/debian-ansible-provisioning}}"
GITHUB_REPO_URL="${GITHUB_REPO_URL:-${2:-https://github.com/Kipjr/cloud-init_linux.git}}"
PLAYBOOK_NAME="${PLAYBOOK_NAME:-site.yml}"
ANSIBLE_ARG="${3:-}"
POSITIONAL_COUNT=$(( $# < 3 ? $# : 3 ))
shift "$POSITIONAL_COUNT"
CACHE_ROOT="${XDG_CACHE_HOME:-$HOME/.cache}/cloud-init_linux"
REPO_DIR="${CLOUD_INIT_REPO_DIR:-}"

log() { printf '[cloud-init_linux] %s\n' "$*"; }
die() { log "ERROR: $*"; exit 1; }

apt_install() {
    if [[ $EUID -eq 0 ]]; then
        apt-get update
        apt-get install -y "$@"
    else
        command -v sudo >/dev/null 2>&1 || die "sudo is required to install system packages"
        sudo apt-get update
        sudo apt-get install -y "$@"
    fi
}

if [[ -z "$REPO_DIR" ]]; then
    if [[ -f "$PWD/$PLAYBOOK_NAME" && -d "$PWD/.git" ]]; then
        REPO_DIR="$PWD"
    elif [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
        SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
        if [[ -f "$SCRIPT_DIR/$PLAYBOOK_NAME" && -d "$SCRIPT_DIR/.git" ]]; then REPO_DIR="$SCRIPT_DIR"; fi
    fi
fi

if [[ -z "$REPO_DIR" ]]; then
    mkdir -p "$CACHE_ROOT"
    REPO_DIR="$CACHE_ROOT/$REPO_BRANCH"
    mkdir -p "$(dirname -- "$REPO_DIR")"
    if [[ -d "$REPO_DIR/.git" ]]; then
        log "Repository already exists at $REPO_DIR; using the downloaded checkout."
    else
        rm -rf -- "$REPO_DIR"
        if ! command -v git >/dev/null 2>&1; then apt_install git; fi
        git clone --depth 1 --branch "$REPO_BRANCH" "$GITHUB_REPO_URL" "$REPO_DIR"
    fi
fi

[[ -f "$REPO_DIR/$PLAYBOOK_NAME" ]] || die "Playbook not found: $REPO_DIR/$PLAYBOOK_NAME"
[[ -f "$REPO_DIR/collections/requirements.yml" ]] || die "Collection requirements file is missing."

if ! command -v python3 >/dev/null 2>&1 || ! python3 -m venv --help >/dev/null 2>&1; then
    apt_install python3 python3-venv python3-pip git
fi

VENV_DIR="${REPO_DIR}/.venv"
if [[ ! -x "$VENV_DIR/bin/ansible-playbook" ]]; then
    python3 -m venv "$VENV_DIR"
    "$VENV_DIR/bin/python" -m pip install --upgrade pip ansible
fi

export PATH="$VENV_DIR/bin:$PATH"
cd "$REPO_DIR"
ansible-galaxy collection install -r collections/requirements.yml
if [[ -f roles/requirements.yml ]]; then ansible-galaxy role install -r roles/requirements.yml; fi

EXTRA_ARGS=()
if [[ -n "${ANSIBLE_EXTRA_ARGS:-}" ]]; then read -r -a EXTRA_ARGS <<< "$ANSIBLE_EXTRA_ARGS"; fi
if [[ -n "$ANSIBLE_ARG" ]]; then read -r -a CLI_EXTRA_ARGS <<< "$ANSIBLE_ARG"; EXTRA_ARGS+=("${CLI_EXTRA_ARGS[@]}"); fi

log "Executing $PLAYBOOK_NAME from $REPO_DIR"
exec ansible-playbook -i inventory "$PLAYBOOK_NAME" "${EXTRA_ARGS[@]}" "$@"

#!/usr/bin/env bash
set -euo pipefail

if [[ "$(id -u)" -eq 0 ]]; then
    echo "Run as a regular user."
    exit 1
fi

REPO_BRANCH="${1:-master}"
GITHUB_REPO_URL="${2:-https://github.com/Kipjr/cloud-init_linux.git}"
ANSIBLE_ARGS=( "${@:3}" )
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

sudo apt-get update
sudo apt-get install -y git python3-venv python3-pip

if [[ ! -d "${SCRIPT_DIR}/.git" ]]; then
    TMPDIR="$(mktemp -d -p /tmp ansible.XXXXXX)"
    git clone --depth 1 --branch "${REPO_BRANCH}" "${GITHUB_REPO_URL}" "${TMPDIR}/repo"
    exec "${TMPDIR}/repo/standalone_ansible_playbook.sh" "${REPO_BRANCH}" "${GITHUB_REPO_URL}" "${ANSIBLE_ARGS[@]}"
fi

cd "${SCRIPT_DIR}"
python3 -m venv .venv
# shellcheck disable=SC1091
source .venv/bin/activate
python -m pip install --upgrade pip ansible

ansible-galaxy collection install -r collections/requirements.yml
ansible-galaxy role install -r roles/requirements.yml
ansible-playbook -K -i inventory "${ANSIBLE_ARGS[@]}" site.yml

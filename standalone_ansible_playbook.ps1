#!/usr/bin/env pwsh

[CmdletBinding()]
param (
    [Parameter(Position = 0)]
    [string]$Branch = "dev",
    [Parameter(Position = 1)]
    [string]$GitHubRepoUrl = "https://github.com/Kipjr/cloud-init_linux.git",
    [Parameter(Position = 2)]
    [string]$WorkingDir = (Join-Path ([System.IO.Path]::GetTempPath()) "cloud-init_linux"),
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$AnsibleArgs
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if (-not $IsLinux) {
    throw "This bootstrap script runs Ansible on a Debian or Ubuntu management host. Run it from Linux with PowerShell 7."
}

if ((id -u) -eq 0) {
    throw "Run as a regular user. Ansible will request sudo privileges when required."
}

sudo apt-get update
if ($LASTEXITCODE -ne 0) {
    throw "APT package index update failed."
}
sudo apt-get install -y git python3-venv python3-pip
if ($LASTEXITCODE -ne 0) {
    throw "Bootstrap package installation failed."
}

foreach ($command in @("git", "python3", "sudo")) {
    if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
        throw "Required command not found: $command"
    }
}

$RepoPath = if (Test-Path (Join-Path $PSScriptRoot ".git")) {
    $PSScriptRoot
} else {
    if (Test-Path $WorkingDir) {
        Remove-Item -Path $WorkingDir -Recurse -Force
    }
    New-Item -Path $WorkingDir -ItemType Directory -Force | Out-Null
    git clone --depth 1 --branch $Branch $GitHubRepoUrl $WorkingDir
    if ($LASTEXITCODE -ne 0) {
        throw "Git clone failed."
    }
    $WorkingDir
}

$VenvPath = Join-Path $RepoPath ".venv"
if (-not (Test-Path $VenvPath)) {
    python3 -m venv $VenvPath
    if ($LASTEXITCODE -ne 0) {
        throw "Python virtual environment creation failed."
    }
}

$Python = Join-Path $VenvPath "bin/python"
$AnsiblePlaybook = Join-Path $VenvPath "bin/ansible-playbook"
$Galaxy = Join-Path $VenvPath "bin/ansible-galaxy"

& $Python -m pip install --upgrade pip ansible
if ($LASTEXITCODE -ne 0) {
    throw "Ansible installation failed."
}

Push-Location $RepoPath
try {
    & $Galaxy collection install -r collections/requirements.yml
    if ($LASTEXITCODE -ne 0) {
        throw "Ansible collection installation failed."
    }

    & $Galaxy role install -r roles/requirements.yml
    if ($LASTEXITCODE -ne 0) {
        throw "Ansible role installation failed."
    }

    & $AnsiblePlaybook -K -i inventory @AnsibleArgs site.yml
    if ($LASTEXITCODE -ne 0) {
        throw "Ansible playbook execution failed."
    }
}
finally {
    Pop-Location
}

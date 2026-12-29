<# PowerShell 7 bootstrap for Debian-based Ansible controllers. #>
[CmdletBinding()]
param(
    [string]$GitHubRepoUrl = "https://github.com/Kipjr/cloud-init_linux.git",
    [string]$RepoBranch = "feature/debian-ansible-provisioning",
    [string]$PlaybookName = "site.yml",
    [string]$WorkingDir = ""
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

function Write-Log { param([string]$Message) Write-Host "[cloud-init_linux] $Message" }
function Install-DebianPackages {
    param([string[]]$Packages)
    if (-not $IsLinux) { throw "Automatic dependency installation is supported on Debian-based Linux only." }
    $Uid = (& id -u).Trim()
    if ($Uid -eq "0") {
        & apt-get update
        if ($LASTEXITCODE -ne 0) { throw "apt-get update failed." }
        & apt-get install -y @Packages
    }
    else {
        & sudo apt-get update
        if ($LASTEXITCODE -ne 0) { throw "sudo apt-get update failed." }
        & sudo apt-get install -y @Packages
    }
    if ($LASTEXITCODE -ne 0) { throw "Package installation failed." }
}
function Invoke-Checked { # Preserve native command exit codes. param([string]$File, [string[]]$Arguments) & $File @Arguments; if ($LASTEXITCODE -ne 0) { throw "$File failed with exit code $LASTEXITCODE" } }

if (-not $WorkingDir) { $WorkingDir = (Get-Location).Path }
$RepoDir = $env:CLOUD_INIT_REPO_DIR
if (-not $RepoDir) {
    $Candidates = @($WorkingDir, $PSScriptRoot) | Where-Object { $_ -and (Test-Path (Join-Path $_ $PlaybookName)) -and (Test-Path (Join-Path $_ ".git")) }
    if ($Candidates.Count -gt 0) { $RepoDir = $Candidates[0] }
}

if (-not $RepoDir) {
    $CacheRoot = if ($env:XDG_CACHE_HOME) { $env:XDG_CACHE_HOME } else { Join-Path $HOME ".cache" }
    $RepoDir = Join-Path (Join-Path $CacheRoot "cloud-init_linux") $RepoBranch
    if (Test-Path (Join-Path $RepoDir ".git")) {
        Write-Log "Repository already exists at $RepoDir; using the downloaded checkout."
    } else {
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
            Install-DebianPackages -Packages @("git")
        }
        if (Test-Path $RepoDir) { Remove-Item -Path $RepoDir -Recurse -Force }
        New-Item -ItemType Directory -Force -Path (Split-Path $RepoDir) | Out-Null
        Invoke-Checked -File git -Arguments @("clone", "--depth", "1", "--branch", $RepoBranch, $GitHubRepoUrl, $RepoDir)
    }
}

if (-not (Test-Path (Join-Path $RepoDir $PlaybookName))) { throw "Playbook not found: $RepoDir/$PlaybookName" }
if (-not (Test-Path (Join-Path $RepoDir "collections/requirements.yml"))) { throw "Collection requirements file is missing." }

if (-not (Get-Command python3 -ErrorAction SilentlyContinue)) {
    Install-DebianPackages -Packages @("python3", "python3-venv", "python3-pip", "git")
}

$VenvDir = Join-Path $RepoDir ".venv"
$AnsiblePlaybook = Join-Path $VenvDir "bin/ansible-playbook"
if (-not (Test-Path $AnsiblePlaybook)) {
    Invoke-Checked -File python3 -Arguments @("-m", "venv", $VenvDir)
    $Python = Join-Path $VenvDir "bin/python"
    Invoke-Checked -File $Python -Arguments @("-m", "pip", "install", "--upgrade", "pip", "ansible")
}
$AnsibleGalaxy = Join-Path $VenvDir "bin/ansible-galaxy"
$env:PATH = "$(Join-Path $VenvDir 'bin'):$env:PATH"

Push-Location $RepoDir
try {
    Invoke-Checked -File $AnsibleGalaxy -Arguments @("collection", "install", "-r", "collections/requirements.yml")
    if (Test-Path "roles/requirements.yml") { Invoke-Checked -File $AnsibleGalaxy -Arguments @("role", "install", "-r", "roles/requirements.yml") }
    $ExtraArgs = @()
    if ($env:ANSIBLE_EXTRA_ARGS) { $ExtraArgs = $env:ANSIBLE_EXTRA_ARGS -split '\s+' }
    Write-Log "Executing $PlaybookName from $RepoDir"
    Invoke-Checked -File $AnsiblePlaybook -Arguments (@("-i", "inventory", $PlaybookName) + $ExtraArgs)
}
finally { Pop-Location }

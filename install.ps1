#Requires -Version 7.0
<#
.SYNOPSIS
Link agent configuration, skills, and prompt settings into the home directory on native Windows.

.DESCRIPTION
The Windows counterpart of install.sh. It creates real symbolic links, so Developer Mode
(Settings > System > For developers) or an elevated shell is required. WSL uses install.sh.

.EXAMPLE
pwsh -ExecutionPolicy Bypass -File .\install.ps1 -DryRun
#>
[CmdletBinding()]
param(
    [switch]$AgentOnly,
    [switch]$SkillsOnly,
    [switch]$HooksOnly,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# tests/test_install_ps1.py compares these tables with what install.sh links.
$BaseLinks = @(
    @{ Source = 'starship.toml'; Destination = '.config/starship.toml' }
    @{ Source = 'ccstatusline.json'; Destination = '.config/ccstatusline/settings.json' }
)
$AgentLinks = @(
    @{ Source = 'agent/CLAUDE.md'; Destination = '.claude/CLAUDE.md' }
    @{ Source = 'agent/AGENTS.md'; Destination = '.codex/AGENTS.md' }
    @{ Source = 'agent/AGENTS.md'; Destination = '.gemini/GEMINI.md' }
    @{ Source = 'agent/AGENTS.md'; Destination = '.pi/agent/AGENTS.md' }
    @{ Source = 'agent/pi-pstack-models.md'; Destination = '.pi/agent/pstack-models.md' }
    @{ Source = 'agent/agents'; Destination = '.claude/agents' }
    @{ Source = 'agent/settings.json'; Destination = '.claude/settings.json' }
)
$SkillRuntimes = @(
    @{ SkillsHome = '.claude/skills'; Runtime = 'claude' }
    @{ SkillsHome = '.codex/skills'; Runtime = 'codex' }
    @{ SkillsHome = '.cursor/skills'; Runtime = 'cursor' }
    @{ SkillsHome = '.gemini/skills'; Runtime = 'gemini' }
    @{ SkillsHome = '.pi/agent/skills'; Runtime = 'pi' }
)

function Write-Log([string]$Message) {
    Write-Host "==> $Message"
}

function Write-Warn([string]$Message) {
    [Console]::Error.WriteLine("WARN: $Message")
}

function Stop-Usage([string]$Message) {
    [Console]::Error.WriteLine($Message)
    exit 2
}

function Join-Full([string]$Base, [string]$Relative) {
    [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($Base, $Relative))
}

function Get-RawLinkTarget([string]$Path) {
    # The stored target when Path itself is a symbolic link (dangling ones included), otherwise $null.
    $target = [System.IO.FileInfo]::new($Path).LinkTarget
    if ($null -eq $target) {
        $target = [System.IO.DirectoryInfo]::new($Path).LinkTarget
    }
    $target
}

function Get-LinkTarget([string]$Path) {
    $target = Get-RawLinkTarget $Path
    if ($null -eq $target) {
        return $null
    }
    [System.IO.Path]::GetFullPath($target, [System.IO.Path]::GetDirectoryName($Path))
}

function Test-Exists([string]$Path) {
    [System.IO.File]::Exists($Path) -or [System.IO.Directory]::Exists($Path) -or ($null -ne (Get-LinkTarget $Path))
}

function Test-SamePath([string]$Left, [string]$Right) {
    $comparison = $IsWindows ? [System.StringComparison]::OrdinalIgnoreCase : [System.StringComparison]::Ordinal
    $trim = [char[]]@('\', '/')
    [string]::Equals(
        [System.IO.Path]::GetFullPath($Left).TrimEnd($trim),
        [System.IO.Path]::GetFullPath($Right).TrimEnd($trim),
        $comparison)
}

function Test-Under([string]$Path, [string]$Root) {
    $comparison = $IsWindows ? [System.StringComparison]::OrdinalIgnoreCase : [System.StringComparison]::Ordinal
    $prefix = [System.IO.Path]::GetFullPath($Root).TrimEnd([char[]]@('\', '/')) + [System.IO.Path]::DirectorySeparatorChar
    [System.IO.Path]::GetFullPath($Path).StartsWith($prefix, $comparison)
}

function Invoke-Step([string]$Description, [scriptblock]$Action) {
    if ($DryRun) {
        Write-Host "DRY-RUN: $Description"
        return
    }
    & $Action
}

function New-Directory([string]$Path) {
    Invoke-Step "mkdir $Path" { [void][System.IO.Directory]::CreateDirectory($Path) }
}

function Get-NextBackupPath([string]$Path) {
    if (-not (Test-Under $Path $TargetHome)) {
        throw "Refusing to back up a path outside target home: $Path"
    }
    $relative = [System.IO.Path]::GetRelativePath($TargetHome, $Path)
    # Backups stay outside the runtime discovery roots, including skills and agents.
    $base = Join-Full $BackupRoot "$relative.dotbackup.$(Get-Date -Format 'yyyyMMddHHmmss')"
    $candidate = $base
    $suffix = 1
    while (Test-Exists $candidate) {
        $candidate = "$base.$suffix"
        $suffix++
    }
    $candidate
}

function Backup-Path([string]$Path) {
    if (-not (Test-Exists $Path)) {
        return
    }
    $backup = Get-NextBackupPath $Path
    Write-Log "Backing up $Path to $backup"
    New-Directory ([System.IO.Path]::GetDirectoryName($backup))
    Invoke-Step "move $Path $backup" {
        $rawTarget = Get-RawLinkTarget $Path
        if ($null -ne $rawTarget) {
            # The .NET move APIs refuse a dangling link, so a link is recreated at the backup path.
            New-SymbolicLink $rawTarget $backup ([System.IO.Directory]::Exists($Path))
            Remove-LinkEntry $Path
        } elseif ([System.IO.Directory]::Exists($Path)) {
            [System.IO.Directory]::Move($Path, $backup)
        } else {
            [System.IO.File]::Move($Path, $backup)
        }
    }
}

function Remove-LinkEntry([string]$Path) {
    # Windows removes a directory symlink as a directory; everywhere else a link is a file.
    if ($IsWindows -and [System.IO.File]::GetAttributes($Path).HasFlag([System.IO.FileAttributes]::Directory)) {
        [System.IO.Directory]::Delete($Path, $false)
    } else {
        [System.IO.File]::Delete($Path)
    }
}

function Remove-Link([string]$Path) {
    if ($null -eq (Get-RawLinkTarget $Path)) {
        return
    }
    Write-Log "Unlinking managed symlink: $Path"
    Invoke-Step "unlink $Path" { Remove-LinkEntry $Path }
}

function New-SymbolicLink([string]$Target, [string]$Path, [bool]$AsDirectory) {
    try {
        if ($AsDirectory) {
            [void][System.IO.Directory]::CreateSymbolicLink($Path, $Target)
        } else {
            [void][System.IO.File]::CreateSymbolicLink($Path, $Target)
        }
    } catch {
        if (-not $IsWindows) {
            throw
        }
        # A copy would go stale on the next git pull, so there is no fallback.
        throw "Could not create a symbolic link at $Path ($($_.Exception.Message)). Enable Developer Mode (Settings > System > For developers) or run this script from an elevated PowerShell, then run it again."
    }
}

function New-Link([string]$Source, [string]$Destination) {
    Invoke-Step "symlink $Destination -> $Source" {
        New-SymbolicLink $Source $Destination ([System.IO.Directory]::Exists($Source))
    }
}

function Set-Link([string]$Source, [string]$Destination) {
    if (-not (Test-Exists $Source)) {
        Write-Warn "Missing source: $Source"
        return
    }
    $current = Get-LinkTarget $Destination
    if ($null -ne $current -and (Test-SamePath $current $Source)) {
        Write-Log "Already linked: $Destination"
        return
    }
    Backup-Path $Destination
    New-Directory ([System.IO.Path]::GetDirectoryName($Destination))
    New-Link $Source $Destination
    Write-Log "Linked $Destination -> $Source"
}

function Initialize-RealDirectory([string]$Destination, [string]$ManagedWholeLink) {
    # Returns $true when Destination did not exist as a real directory before this call.
    $replacing = $false
    $current = Get-LinkTarget $Destination
    if ($null -ne $current) {
        $replacing = $true
        if (Test-SamePath $current $ManagedWholeLink) {
            Remove-Link $Destination
        } else {
            Backup-Path $Destination
        }
    } elseif ([System.IO.File]::Exists($Destination)) {
        $replacing = $true
        Backup-Path $Destination
    } elseif (-not [System.IO.Directory]::Exists($Destination)) {
        $replacing = $true
    }
    if ($replacing) {
        New-Directory $Destination
    }
    $replacing
}

function Test-ReservedSkillName([string]$Name) {
    $Name -eq '.system' -or $Name -like '*.dotbackup.*'
}

function Remove-StaleSkillLinks([string]$SkillsHome) {
    foreach ($existing in [System.IO.Directory]::GetFileSystemEntries($SkillsHome)) {
        $name = [System.IO.Path]::GetFileName($existing)
        if (Test-ReservedSkillName $name) {
            continue
        }
        $target = Get-LinkTarget $existing
        if ($null -eq $target -or -not (Test-Under $target $SkillSource)) {
            continue
        }
        if (-not [System.IO.File]::Exists((Join-Full $SkillSource "$name/SKILL.md"))) {
            Remove-Link $existing
        }
    }
}

function Copy-Tree([string]$Source, [string]$Destination) {
    [void][System.IO.Directory]::CreateDirectory($Destination)
    foreach ($file in [System.IO.Directory]::GetFiles($Source)) {
        [System.IO.File]::Copy($file, (Join-Full $Destination ([System.IO.Path]::GetFileName($file))))
    }
    foreach ($directory in [System.IO.Directory]::GetDirectories($Source)) {
        Copy-Tree $directory (Join-Full $Destination ([System.IO.Path]::GetFileName($directory)))
    }
}

function Install-CodexSystemSkills([string]$SkillsHome, [bool]$ParentReplaced) {
    $sourceSystem = Join-Full $SkillSource '.system'
    $destSystem = Join-Full $SkillsHome '.system'
    if (-not [System.IO.Directory]::Exists($sourceSystem)) {
        Write-Warn "Codex system skill snapshot is unavailable: $sourceSystem"
        return
    }
    if ($DryRun -and $ParentReplaced) {
        Invoke-Step "copy $sourceSystem $destSystem" { }
        return
    }
    $current = Get-LinkTarget $destSystem
    if ($null -eq $current -and [System.IO.Directory]::Exists($destSystem)) {
        Write-Log "Preserving Codex-owned system skills: $destSystem"
        return
    }
    if ($null -ne $current -and (Test-SamePath $current $sourceSystem)) {
        Remove-Link $destSystem
    } else {
        Backup-Path $destSystem
    }
    Invoke-Step "copy $sourceSystem $destSystem" { Copy-Tree $sourceSystem $destSystem }
    Write-Log "Bootstrapped Codex-owned system skills: $destSystem"
}

function Install-SkillLinks([string]$SkillsHome, [string]$Runtime) {
    $parentReplaced = Initialize-RealDirectory $SkillsHome $SkillSource
    if (-not $parentReplaced) {
        Remove-StaleSkillLinks $SkillsHome
    }
    foreach ($skill in ([System.IO.Directory]::GetDirectories($SkillSource) | Sort-Object)) {
        $name = [System.IO.Path]::GetFileName($skill)
        if ((Test-ReservedSkillName $name) -or -not [System.IO.File]::Exists((Join-Full $skill 'SKILL.md'))) {
            continue
        }
        $destination = Join-Full $SkillsHome $name
        if ($DryRun -and $parentReplaced) {
            # The directory is not really created in a dry run, so the destination cannot be inspected.
            Invoke-Step "symlink $destination -> $skill" { }
            continue
        }
        Set-Link $skill $destination
    }
    if ($Runtime -eq 'codex') {
        Install-CodexSystemSkills $SkillsHome $parentReplaced
    }
}

function Install-AllSkillLinks {
    foreach ($runtime in $SkillRuntimes) {
        Install-SkillLinks (Join-Full $TargetHome $runtime.SkillsHome) $runtime.Runtime
    }
    $prompts = Join-Full $RepoRoot 'agent/prompts'
    if ([System.IO.Directory]::Exists($prompts)) {
        foreach ($prompt in ([System.IO.Directory]::GetFiles($prompts, '*.md') | Sort-Object)) {
            Set-Link $prompt (Join-Full $TargetHome ".pi/agent/prompts/$([System.IO.Path]::GetFileName($prompt))")
        }
    }
}

function Install-Links([object[]]$Links) {
    foreach ($link in $Links) {
        Set-Link (Join-Full $RepoRoot $link.Source) (Join-Full $TargetHome $link.Destination)
    }
}

function Install-Hooks {
    $script = Join-Full $RepoRoot 'agent/hooks/required-skills.py'
    # py comes first: on Windows a bare python can be the Microsoft Store stub that only prints an install hint.
    $launchers = @(
        @{ Command = 'py'; Arguments = @('-3') }
        @{ Command = 'python3'; Arguments = @() }
        @{ Command = 'python'; Arguments = @() }
    )
    foreach ($launcher in $launchers) {
        if (-not (Get-Command $launcher.Command -CommandType Application -ErrorAction SilentlyContinue)) {
            continue
        }
        $arguments = @($launcher.Arguments) + @($script, 'install', '--home', $TargetHome)
        if ($DryRun) {
            $arguments += '--dry-run'
        }
        & $launcher.Command @arguments
        exit $LASTEXITCODE
    }
    [Console]::Error.WriteLine('Python 3.11 or later is required for the hooks. Tried: py -3, python3, python.')
    exit 1
}

$modeCount = @($AgentOnly, $SkillsOnly, $HooksOnly).Where({ $_.IsPresent }).Count
if ($modeCount -gt 1) {
    Stop-Usage 'Only one of -AgentOnly, -SkillsOnly, and -HooksOnly may be used.'
}
$Mode = if ($AgentOnly) { 'agent' } elseif ($SkillsOnly) { 'skills' } elseif ($HooksOnly) { 'hooks' } else { 'links' }

$rawHome = if ($env:DOTFILES_TARGET_HOME) { $env:DOTFILES_TARGET_HOME } else { $HOME }
if (-not [System.IO.Path]::IsPathFullyQualified($rawHome)) {
    Stop-Usage "DOTFILES_TARGET_HOME must be an absolute path: $rawHome"
}
if ($rawHome -split '[\\/]' -contains '..') {
    Stop-Usage "DOTFILES_TARGET_HOME must not contain '..': $rawHome"
}
$separators = [char[]]@('\', '/')
$fullHome = [System.IO.Path]::GetFullPath($rawHome)
$TargetHome = $fullHome.TrimEnd($separators)
if ($TargetHome -eq [System.IO.Path]::GetPathRoot($fullHome).TrimEnd($separators)) {
    Stop-Usage 'DOTFILES_TARGET_HOME must not resolve to a filesystem root.'
}

$RepoRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$SkillSource = Join-Full $RepoRoot 'agent/skills'
$BackupRoot = Join-Full $TargetHome '.local/state/dotfiles/backups'
$platform = $IsWindows ? 'windows' : ($IsMacOS ? 'macos' : 'linux')

try {
    Write-Log "mode=$Mode platform=$platform target_home=$TargetHome dry_run=$([int]$DryRun.IsPresent)"
    switch ($Mode) {
        'hooks' { Install-Hooks }
        'skills' { Install-AllSkillLinks }
        'agent' {
            Install-Links $AgentLinks
            Install-AllSkillLinks
        }
        'links' {
            Install-Links $BaseLinks
            Install-Links $AgentLinks
            Install-AllSkillLinks
        }
    }
    Write-Log 'Install completed'
} catch {
    [Console]::Error.WriteLine("ERROR: $($_.Exception.Message)")
    exit 1
}

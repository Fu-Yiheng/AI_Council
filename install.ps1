# install.ps1 - Install, update, or uninstall the tri-council skill for Antigravity on Windows.
#
# Usage:
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -SkipDoctor
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall
#
# Note: Copies as a real directory mirror (not an NTFS junction) because Antigravity
# auto-discovery can skip NTFS junctions under ~/.agents/skills/.

param(
  [switch]$Uninstall,
  [switch]$SkipDoctor,
  [switch]$CheckAll
)

$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$SrcSkill = Join-Path $RepoRoot 'skills\tri-council'
$DestRoot = Join-Path $HOME '.agents\skills'
$DestSkill = Join-Path $DestRoot 'tri-council'

if ($Uninstall) {
  if (-not (Test-Path -LiteralPath $DestSkill)) {
    Write-Output "Not installed: $DestSkill"
    exit 0
  }
  $item = Get-Item -LiteralPath $DestSkill -Force
  if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
    [System.IO.Directory]::Delete($DestSkill)
    Write-Output "Removed link: $DestSkill"
  } else {
    Remove-Item -LiteralPath $DestSkill -Recurse -Force
    Write-Output "Removed directory: $DestSkill"
  }
  Write-Output "Note: session archives under $HOME\.gemini\tri-council\sessions were preserved."
  exit 0
}

if (-not (Test-Path -LiteralPath (Join-Path $SrcSkill 'SKILL.md'))) {
  Write-Error "Skill source not found: $SrcSkill"
  exit 2
}

New-Item -ItemType Directory -Force -Path $DestRoot | Out-Null

if (Test-Path -LiteralPath $DestSkill) {
  $existing = Get-Item -LiteralPath $DestSkill -Force
  if ($existing.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
    Write-Output "Replacing existing junction/symlink with a real directory: $DestSkill"
    [System.IO.Directory]::Delete($DestSkill)
  }
}

New-Item -ItemType Directory -Force -Path $DestSkill | Out-Null
& robocopy $SrcSkill $DestSkill /MIR /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) {
  Write-Error "robocopy failed with exit code $LASTEXITCODE"
  exit 1
}

Write-Output "Installed (real directory mirror):"
Write-Output "  From: $SrcSkill"
Write-Output "  To:   $DestSkill"

if (-not $SkipDoctor) {
  Write-Output ''
  $councilScript = Join-Path $DestSkill 'scripts\council.ps1'
  $docArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $councilScript, 'doctor', '-Chair', 'gemini')
  if ($CheckAll) { $docArgs += '-All' }
  & powershell @docArgs
  $rc = $LASTEXITCODE
  Write-Output ''
  Write-Output 'Next step: restart Antigravity (or start a new chat) and say: "Check tri-council environment" / "检查三方讨论环境".'
  exit $rc
}

Write-Output 'Next step: restart Antigravity (or start a new chat) and run doctor to verify local CLI logins.'
exit 0

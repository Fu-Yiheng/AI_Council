<#
council.ps1 -- Tri-Council orchestrator (GPT + Opus + Gemini roundtable).
Pure Windows PowerShell 5.1, ASCII-only script, UTF-8 (no BOM) file I/O.

Designed for Antigravity (Gemini as Chair: -Chair gemini, calls local GPT CLI + local Opus CLI in parallel),
with a unified adapter interface reserved for Claude Code (Opus as Chair: -Chair opus, calls local GPT CLI + local Gemini CLI).

Modes (REQUIRED at init; never silently defaulted):
  debate   Equal roundtable: parallel blind opening + divergence-board cross-examination + adjudication.
  panel    Specialized complementary roles (GPT math/code, Opus rigor/structure, Gemini multimodal/consistency) + cross-examination.
  inquiry  Structured hearing: user designates -Presenter (gemini|gpt|opus) to submit materials (dossier_<presenter>.md),
           the other two models make independent blind judgments, and the inquiring Chair verifies & summarizes.

Subcommands:
  doctor   [-Chair gemini|opus] [-All] [-Live]
  init     -Mode debate|panel|inquiry [-Presenter gemini|gpt|opus] [-Dossier <file.md>]
           -Brief <file.md> -Name <ascii> -Project <dir> [-Chair gemini|opus]
           [-OpusModel claude-opus-5-5] [-OpusEffort xhigh|max] [-GptModel gpt-6.3-astra] [-GptEffort high] [-GeminiModel gemini-4-neon-xhigh]
           [-AddDir "a;b"] [-Image "a.png;b.png"] [-Attach "f1;f2"] [-Transcript <jsonl>]
           [-Anonymous] [-MaxRounds 2] [-OpusBudgetUsd 10] [-TimeoutMin 60] [-SessionDir <dir>] [-SessionsRoot <dir>]
  open     (either -Session <dir> created by init, OR the same creation flags as init)
           For debate/panel: runs Round 1 external participants in TRUE PARALLEL.
           For inquiry: runs present (if needed) then judge.
  present  -Session <dir> [-TimeoutMin 60] [-OpusBudgetUsd 10]
           Inquiry Stage 1: runs the external -Presenter to generate dossier_<presenter>.md and renders judge prompts.
  judge    -Session <dir> [-Dossier <file.md>] [-TimeoutMin 60] [-OpusBudgetUsd 10]
           Inquiry Stage 2: sends dossier_<presenter>.md to the other two models; runs external judge(s) in parallel.
  rebut    -Session <dir> -Board <board.md> [-Round <N>] [-Image "a.png;b.png"] [-Attach "f1;f2"]
           [-TimeoutMin 60] [-OpusBudgetUsd 10] [-Force]
           Runs Round N (default last+1) cross-examination in TRUE PARALLEL via each worker's continue/resume.
  retry    -Session <dir> -Member gpt|opus|gemini [-Round <N>] [-TimeoutMin 60] [-OpusBudgetUsd 10]
           Re-runs ONLY one failed/timed-out participant (use -Round 0 to retry inquiry present stage).
  status   [-Session <dir>] [-List] [-SessionsRoot <dir>]

Strict rules enforced by script:
  1. -Mode is REQUIRED and must be 'debate', 'panel', or 'inquiry' (never silently defaulted).
  2. For -Mode inquiry, -Presenter is REQUIRED and must be 'gemini', 'gpt', or 'opus'.
  3. Whenever 'opus' is an external participant (-Chair gemini), -OpusEffort defaults to 'xhigh' and must be 'max' or 'xhigh' (-OpusModel defaults to 'claude-opus-5-5').
  4. GPT always uses local Codex CLI (gpt.ps1), defaulting to 'gpt-6.3-astra' / 'high'; 'ultra' effort blocked unless -AllowUltra.
  5. All external workers run read-only; sessions live outside project/cloud dirs by default (%USERPROFILE%\.gemini\tri-council\sessions).

Optional config file: %USERPROFILE%\.tri-council\config.json
  Keys: sessions_dir, gpt_script, opus_script, gemini_script, python
Environment overrides:
  TRI_COUNCIL_CONFIG, TRI_COUNCIL_SESSIONS_DIR, TRI_COUNCIL_GPT_SCRIPT,
  TRI_COUNCIL_OPUS_SCRIPT, TRI_COUNCIL_GEMINI_SCRIPT, TRI_COUNCIL_PYTHON
#>
[CmdletBinding()]
param(
  [Parameter(Position = 0)]
  [ValidateSet('doctor', 'init', 'open', 'present', 'judge', 'rebut', 'retry', 'status', 'help')]
  [string]$Command = 'help',

  [string]$Chair = 'gemini',
  [string]$Mode = '',
  [string]$Presenter = '',
  [string]$Dossier = '',
  [string]$Brief = '',
  [string]$Name = '',
  [string]$Project = '.',
  [string]$AddDir = '',
  [string]$Image = '',
  [string]$Attach = '',
  [string]$Transcript = '',
  [string]$Session = '',
  [string]$SessionDir = '',
  [string]$SessionsRoot = '',
  [string]$Board = '',
  [string]$Member = '',
  [int]$Round = -1,

  [string]$GptModel = 'gpt-6.3-astra',
  [string]$GptEffort = 'high',
  [string]$OpusModel = 'claude-opus-5-5',
  [string]$OpusEffort = 'xhigh',
  [double]$OpusBudgetUsd = 10,
  [string]$GeminiModel = '',

  [int]$MaxRounds = 2,
  [int]$TimeoutMin = 60,
  [switch]$Anonymous,
  [switch]$AllowUltra,
  [switch]$All,
  [switch]$Live,
  [switch]$List,
  [switch]$Force
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }
Remove-TypeData -TypeName System.Array -ErrorAction SilentlyContinue

$Utf8NoBom = New-Object System.Text.UTF8Encoding $false
$Inv = [Globalization.CultureInfo]::InvariantCulture
$SkillDir = Split-Path -Parent $PSScriptRoot

function Read-Utf8([string]$Path) {
  return [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
}

function Load-UserConfig {
  $cfgPath = if ($env:TRI_COUNCIL_CONFIG) { $env:TRI_COUNCIL_CONFIG } else { Join-Path $env:USERPROFILE '.tri-council\config.json' }
  if ($cfgPath -and (Test-Path -LiteralPath $cfgPath -PathType Leaf)) {
    try { return ((Read-Utf8 $cfgPath) | ConvertFrom-Json) } catch { }
  }
  return $null
}

$UserCfg = Load-UserConfig

if (-not $SessionsRoot) {
  if ($env:TRI_COUNCIL_SESSIONS_DIR) {
    $SessionsRoot = $env:TRI_COUNCIL_SESSIONS_DIR
  } elseif ($UserCfg -and $UserCfg.sessions_dir) {
    $SessionsRoot = [string]$UserCfg.sessions_dir
  } else {
    $SessionsRoot = Join-Path $env:USERPROFILE '.gemini\tri-council\sessions'
  }
}

# ---------------------------------------------------------------- helpers

function Say([string]$Text) { [Console]::Out.WriteLine($Text) }
function Fail([string]$Text, [int]$Code = 2) { [Console]::Error.WriteLine("council.ps1: $Text"); exit $Code }

function Write-Utf8([string]$Path, [string]$Text) {
  $parent = Split-Path -Parent $Path
  if ($parent -and -not (Test-Path -LiteralPath $parent)) {
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
  }
  [System.IO.File]::WriteAllText($Path, $Text, $Utf8NoBom)
}

function ConvertTo-WinArg([string]$Text) {
  if ($null -eq $Text -or $Text.Length -eq 0) { return '""' }
  if ($Text -notmatch '[\s"]') { return $Text }
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.Append('"')
  $bs = 0
  foreach ($ch in $Text.ToCharArray()) {
    if ($ch -eq [char]'\') { $bs++; continue }
    if ($ch -eq [char]'"') { [void]$sb.Append(('\' * (2 * $bs + 1)) + '"'); $bs = 0; continue }
    if ($bs -gt 0) { [void]$sb.Append('\' * $bs); $bs = 0 }
    [void]$sb.Append($ch)
  }
  if ($bs -gt 0) { [void]$sb.Append('\' * (2 * $bs)) }
  [void]$sb.Append('"')
  return $sb.ToString()
}

function Join-WinArgs([string[]]$ArgList) {
  return ((@($ArgList) | ForEach-Object { ConvertTo-WinArg ([string]$_) }) -join ' ')
}

function Split-PathArg([string]$Raw) {
  $res = New-Object System.Collections.ArrayList
  if ([string]::IsNullOrWhiteSpace($Raw)) { return @() }
  if (Test-Path -LiteralPath $Raw.Trim()) {
    [void]$res.Add((Resolve-Path -LiteralPath $Raw.Trim()).ProviderPath)
    return @($res)
  }
  foreach ($part in ($Raw -split ';')) {
    $t = $part.Trim()
    if (-not $t) { continue }
    if (-not (Test-Path -LiteralPath $t)) { Fail "Path not found: $t" 2 }
    [void]$res.Add((Resolve-Path -LiteralPath $t).ProviderPath)
  }
  return @($res)
}

function Stop-ProcTree([int]$ProcessId) {
  $prev = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try { & taskkill.exe /T /F /PID $ProcessId > $null 2> $null } catch { }
  $ErrorActionPreference = $prev
}

function Render-Template([string]$Path, [hashtable]$Vars) {
  $txt = Read-Utf8 $Path
  foreach ($k in $Vars.Keys) {
    $txt = $txt.Replace('{{' + $k + '}}', [string]$Vars[$k])
  }
  return $txt
}

function Save-State($S) {
  $S.updated_at = (Get-Date).ToString('s')
  $json = ConvertTo-Json -InputObject $S -Depth 12
  Write-Utf8 (Join-Path $S.session_dir 'state.json') ($json + "`n")
}

function Load-State([string]$Dir) {
  if (-not $Dir) { Fail '-Session <session_dir> is required.' 2 }
  $sf = Join-Path $Dir 'state.json'
  if (-not (Test-Path -LiteralPath $sf)) { Fail "state.json not found in session folder: $Dir" 2 }
  $obj = (Read-Utf8 $sf) | ConvertFrom-Json
  foreach ($arrName in @('add_dirs', 'images', 'attachments', 'rounds', 'externals', 'judges', 'external_judges')) {
    if ($null -eq $obj.$arrName) {
      $obj | Add-Member -NotePropertyName $arrName -NotePropertyValue @() -Force
    }
    $obj.$arrName = @($obj.$arrName | Where-Object { $_ })
  }
  foreach ($strName in @('presenter', 'dossier_file')) {
    if ($null -eq $obj.$strName) {
      $obj | Add-Member -NotePropertyName $strName -NotePropertyValue '' -Force
    }
  }
  if ($null -eq $obj.dossier_ready) {
    $obj | Add-Member -NotePropertyName dossier_ready -NotePropertyValue $false -Force
  }
  return $obj
}

# ---------------------------------------------------------------- adapter discovery

function Find-GptScript {
  $cfgVal = if ($UserCfg -and $UserCfg.gpt_script) { [string]$UserCfg.gpt_script } else { '' }
  $cands = @(
    $env:TRI_COUNCIL_GPT_SCRIPT,
    $cfgVal,
    (Join-Path $env:USERPROFILE '.agents\skills\gpt-worker\scripts\gpt.ps1'),
    (Join-Path $env:USERPROFILE '.gemini\skills\gpt-worker\scripts\gpt.ps1')
  )
  foreach ($c in $cands) {
    if ($c -and (Test-Path -LiteralPath $c -PathType Leaf)) { return (Resolve-Path -LiteralPath $c).ProviderPath }
  }
  return ''
}

function Find-OpusScript {
  $cfgVal = if ($UserCfg -and $UserCfg.opus_script) { [string]$UserCfg.opus_script } else { '' }
  $cands = @(
    $env:TRI_COUNCIL_OPUS_SCRIPT,
    $cfgVal,
    (Join-Path $env:USERPROFILE '.codex\skills\opus-worker\scripts\opus.ps1'),
    (Join-Path $env:USERPROFILE '.agents\skills\opus-worker\scripts\opus.ps1')
  )
  foreach ($c in $cands) {
    if ($c -and (Test-Path -LiteralPath $c -PathType Leaf)) { return (Resolve-Path -LiteralPath $c).ProviderPath }
  }
  return ''
}

function Find-GeminiScript {
  $cfgVal = if ($UserCfg -and $UserCfg.gemini_script) { [string]$UserCfg.gemini_script } else { '' }
  $cands = @(
    $env:TRI_COUNCIL_GEMINI_SCRIPT,
    $cfgVal,
    (Join-Path $env:USERPROFILE '.claude\skills\gemini-worker\scripts\gemini.py'),
    (Join-Path $env:USERPROFILE '.agents\skills\gemini-worker\scripts\gemini.py')
  )
  foreach ($c in $cands) {
    if ($c -and (Test-Path -LiteralPath $c -PathType Leaf)) { return (Resolve-Path -LiteralPath $c).ProviderPath }
  }
  return ''
}

function Find-ExtractTurnsScript([string]$GptScriptPath) {
  if ($GptScriptPath) {
    $p = Join-Path (Split-Path -Parent $GptScriptPath) 'extract_user_turns.ps1'
    if (Test-Path -LiteralPath $p -PathType Leaf) { return $p }
  }
  return ''
}

function Find-PythonForGemini {
  if ($env:TRI_COUNCIL_PYTHON -and (Test-Path -LiteralPath $env:TRI_COUNCIL_PYTHON -PathType Leaf)) {
    return (Resolve-Path -LiteralPath $env:TRI_COUNCIL_PYTHON).ProviderPath
  }
  if ($UserCfg -and $UserCfg.python -and (Test-Path -LiteralPath $UserCfg.python -PathType Leaf)) {
    return (Resolve-Path -LiteralPath $UserCfg.python).ProviderPath
  }
  $cfg = Join-Path $env:USERPROFILE '.gemini-worker\config.json'
  if (Test-Path -LiteralPath $cfg -PathType Leaf) {
    try {
      $obj = (Read-Utf8 $cfg) | ConvertFrom-Json
      if ($obj.python -and (Test-Path -LiteralPath $obj.python -PathType Leaf)) { return [string]$obj.python }
    } catch { }
  }
  $venvs = Join-Path $env:USERPROFILE '.venvs'
  if (Test-Path -LiteralPath $venvs) {
    $hit = Get-ChildItem -LiteralPath $venvs -Directory -ErrorAction SilentlyContinue |
      ForEach-Object { Join-Path $_.FullName 'Scripts\python.exe' } |
      Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if ($hit) { return $hit }
  }
  $cmd = Get-Command python -ErrorAction SilentlyContinue
  if ($cmd -and $cmd.Source -and ($cmd.Source -notlike '*\WindowsApps\*')) { return $cmd.Source }
  return ''
}

function Get-ExternalMembers([string]$ChairName) {
  switch ($ChairName) {
    'gemini' { return @('gpt', 'opus') }
    'opus'   { return @('gpt', 'gemini') }
    default  { Fail "Invalid -Chair '$ChairName'. Supported: gemini (Antigravity) or opus (Claude Code)." 2 }
  }
}

function Get-MemberLabels([bool]$IsAnon) {
  if ($IsAnon) {
    return [ordered]@{
      gemini = 'Panelist A'
      gpt    = 'Panelist B'
      opus   = 'Panelist C'
    }
  }
  return [ordered]@{
    gemini = 'Gemini'
    gpt    = 'GPT'
    opus   = 'Opus'
  }
}

function Assert-InputsForNewSession {
  if (@('gemini', 'opus') -notcontains $Chair) {
    Fail "Invalid -Chair '$Chair'. Supported: gemini, opus" 2
  }
  if (@('debate', 'panel', 'inquiry') -notcontains $Mode) {
    Fail "-Mode is REQUIRED and must be 'debate', 'panel', or 'inquiry' (got '$Mode'). Ask the user to choose debate (equal roundtable), panel (specialized roles), or inquiry (designated presenter + two independent judges + chair summary) before starting." 2
  }
  if ($Mode -eq 'inquiry') {
    if (@('gemini', 'gpt', 'opus') -notcontains $Presenter) {
      Fail "-Presenter is REQUIRED for inquiry mode and must be 'gemini', 'gpt', or 'opus' (got '$Presenter'). Ask the user who provides the materials." 2
    }
    if ($Dossier -and -not (Test-Path -LiteralPath $Dossier -PathType Leaf)) {
      Fail "Dossier file not found: $Dossier" 2
    }
  }
  $externals = Get-ExternalMembers $Chair
  if ($externals -contains 'opus') {
    if (@('max', 'xhigh') -notcontains $OpusEffort) {
      Fail "-OpusEffort must be 'xhigh' (default) or 'max' (got '$OpusEffort')." 2
    }
  }
  if (@('low', 'medium', 'high', 'xhigh', 'max', 'ultra') -notcontains $GptEffort) {
    Fail "Invalid -GptEffort '$GptEffort'." 2
  }
  if ($GptEffort -eq 'ultra' -and -not $AllowUltra) {
    Fail "-GptEffort 'ultra' is blocked by default to avoid heavy quota burn. Pass -AllowUltra if explicitly requested." 2
  }
  if (-not $Brief) { Fail '-Brief <file.md> is required.' 2 }
  if (-not (Test-Path -LiteralPath $Brief -PathType Leaf)) { Fail "Brief file not found: $Brief" 2 }
  if ($Name -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,47}$') {
    Fail '-Name is required: 1-48 ASCII letters, digits, dot, dash or underscore.' 2
  }
  if (-not (Test-Path -LiteralPath $Project -PathType Container)) { Fail "Project directory not found: $Project" 2 }
  if ($MaxRounds -lt 1 -or $MaxRounds -gt 5) { Fail '-MaxRounds must be between 1 and 5.' 2 }
  if ($TimeoutMin -le 0) { Fail '-TimeoutMin must be positive.' 2 }
  if ($OpusBudgetUsd -le 0) { Fail '-OpusBudgetUsd must be positive.' 2 }
}

# ---------------------------------------------------------------- prompt rendering

function Get-SharedPromptVars($S) {
  $userMsgLine = if ($S.user_messages) { "- 用户原话记录：$($S.user_messages)`n" } else { '' }
  $addDirsLine = if (@($S.add_dirs).Count -gt 0) { "- 附加只读目录：" + (@($S.add_dirs) -join '; ') + "`n" } else { '' }
  $imgSection = if (@($S.images).Count -gt 0) {
    "- 附带图像：`n" + ((@($S.images) | ForEach-Object { "  - $_" }) -join "`n") + "`n"
  } else { '' }
  $attSection = if (@($S.attachments).Count -gt 0) {
    "- 指定重点文件（绝对路径）：`n" + ((@($S.attachments) | ForEach-Object { "  - $_" }) -join "`n") + "`n"
  } else { '' }
  return @{
    BRIEF_PATH         = $S.brief_file
    USER_MESSAGES_LINE = $userMsgLine
    PROJECT_DIR        = $S.project
    ADD_DIRS_LINE      = $addDirsLine
    IMAGES_SECTION     = $imgSection
    ATTACH_SECTION     = $attSection
  }
}

function Write-Round1Prompts($S) {
  $labels = $S.labels
  $chairLabel = $labels.($S.chair)
  $shared = Get-SharedPromptVars $S

  foreach ($m in @('gemini', 'gpt', 'opus')) {
    $tplName = if ($S.mode -eq 'debate') { 'debate_r1.md' } else { "panel_r1_${m}.md" }
    $tplPath = Join-Path $SkillDir ("prompts\" + $tplName)
    $vars = $shared.Clone()
    $vars['SELF_LABEL'] = $labels.$m
    $vars['CHAIR_LABEL'] = $chairLabel
    $rendered = Render-Template -Path $tplPath -Vars $vars
    Write-Utf8 (Join-Path $S.session_dir "r1_prompt_${m}.md") $rendered
  }
}

function Write-InquiryPresentPrompt($S) {
  $labels = $S.labels
  $shared = Get-SharedPromptVars $S
  $judges = @($S.judges)
  $tplPath = Join-Path $SkillDir 'prompts\inquiry_present.md'
  $vars = $shared.Clone()
  $vars['PRESENTER_LABEL'] = $labels.($S.presenter)
  $vars['CHAIR_LABEL'] = $labels.($S.chair)
  $vars['JUDGE_1_LABEL'] = $labels.($judges[0])
  $vars['JUDGE_2_LABEL'] = $labels.($judges[1])
  $rendered = Render-Template -Path $tplPath -Vars $vars
  Write-Utf8 (Join-Path $S.session_dir ("dossier_prompt_{0}.md" -f $S.presenter)) $rendered
}

function Write-InquiryJudgePrompts($S) {
  if (-not $S.dossier_file -or -not (Test-Path -LiteralPath $S.dossier_file -PathType Leaf)) {
    Fail "Dossier file not ready: $($S.dossier_file)" 1
  }
  $labels = $S.labels
  $shared = Get-SharedPromptVars $S
  $judges = @($S.judges)
  $tplPath = Join-Path $SkillDir 'prompts\inquiry_judge.md'
  $dossierText = Read-Utf8 $S.dossier_file
  $dossierInline = if ($dossierText.Length -le 30000) {
    "`n---`n" + $dossierText.Trim() + "`n---`n"
  } else {
    ("`n（材料包较长，共 {0} 字符，请直接打开文件完整阅读：{1}）`n" -f $dossierText.Length, $S.dossier_file)
  }

  for ($idx = 0; $idx -lt $judges.Count; $idx++) {
    $jm = $judges[$idx]
    $peer = $judges[1 - $idx]
    $vars = $shared.Clone()
    $vars['SELF_LABEL'] = $labels.$jm
    $vars['CHAIR_LABEL'] = $labels.($S.chair)
    $vars['PRESENTER_LABEL'] = $labels.($S.presenter)
    $vars['PEER_JUDGE_LABEL'] = $labels.$peer
    $vars['DOSSIER_PATH'] = $S.dossier_file
    $vars['DOSSIER_INLINE'] = $dossierInline
    $rendered = Render-Template -Path $tplPath -Vars $vars
    Write-Utf8 (Join-Path $S.session_dir ("r1_prompt_{0}.md" -f $jm)) $rendered
  }
}

function Write-RebuttalPrompts($S, [int]$RoundNum, [string]$BoardPath) {
  $labels = $S.labels
  $chairLabel = $labels.($S.chair)
  $boardText = Read-Utf8 $BoardPath
  $boardInline = "`n---`n" + $boardText.Trim() + "`n---`n"
  $tplPath = Join-Path $SkillDir 'prompts\rebuttal.md'

  foreach ($m in @('gemini', 'gpt', 'opus')) {
    $rendered = Render-Template -Path $tplPath -Vars @{
      ROUND        = $RoundNum
      MODE         = $S.mode
      SELF_LABEL   = $labels.$m
      CHAIR_LABEL  = $chairLabel
      BOARD_PATH   = $BoardPath
      BOARD_INLINE = $boardInline
    }
    Write-Utf8 (Join-Path $S.session_dir ("r{0}_prompt_{1}.md" -f $RoundNum, $m)) $rendered
  }
}

# ---------------------------------------------------------------- parallel runner

function New-AdapterSpec($S, [string]$MemberName, [int]$RoundNum, [string]$Stage, [string[]]$ExtraImages, [string[]]$ExtraAttach) {
  $psExe = Join-Path $PSHOME 'powershell.exe'
  $workersDir = Join-Path $S.session_dir 'workers'
  New-Item -ItemType Directory -Force -Path $workersDir | Out-Null

  $isPresent = ($Stage -eq 'present')
  $promptFile = if ($isPresent) {
    Join-Path $S.session_dir ("dossier_prompt_{0}.md" -f $MemberName)
  } else {
    Join-Path $S.session_dir ("r{0}_prompt_{1}.md" -f $RoundNum, $MemberName)
  }
  if (-not (Test-Path -LiteralPath $promptFile -PathType Leaf)) {
    Fail "Prompt file not found for $MemberName (stage=$Stage, round=$RoundNum): $promptFile" 1
  }

  $tag = if ($isPresent) { 'present' } else { "r$RoundNum" }
  $stdoutLog = Join-Path $workersDir ("{0}_{1}_stdout.log" -f $MemberName, $tag)
  $stderrLog = Join-Path $workersDir ("{0}_{1}_stderr.log" -f $MemberName, $tag)
  $destMd = if ($isPresent) { [string]$S.dossier_file } else { Join-Path $S.session_dir ("r{0}_{1}.md" -f $RoundNum, $MemberName) }
  $part = $S.participants.$MemberName
  $tSec = [int]($S.timeout_min * 60)
  $hasExistingJob = ($part.job_dir) -and (Test-Path -LiteralPath (Join-Path $part.job_dir 'job.json'))
  $useContinue = (-not $isPresent) -and ($RoundNum -gt 1) -and $hasExistingJob

  if ($MemberName -eq 'gpt') {
    $gptScript = Find-GptScript
    if (-not $gptScript) { Fail 'gpt.ps1 not found. Set TRI_COUNCIL_GPT_SCRIPT or install gpt-worker.' 1 }
    $gptJobDir = Join-Path $workersDir 'gpt'
    $args = New-Object System.Collections.ArrayList
    foreach ($x in @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $gptScript)) { [void]$args.Add($x) }

    if (-not $useContinue) {
      foreach ($x in @(
        'ask',
        '-Brief', $promptFile,
        '-Project', [string]$S.project,
        '-Name', ([string]$S.name + '_gpt'),
        '-JobDir', $gptJobDir,
        '-Model', [string]$S.gpt_model,
        '-Effort', [string]$S.gpt_effort,
        '-TimeoutSec', [string]$tSec
      )) { [void]$args.Add($x) }
      if ($S.user_messages) { [void]$args.Add('-UserMessages'); [void]$args.Add([string]$S.user_messages) }
      if (@($S.images).Count -gt 0) { [void]$args.Add('-Image'); [void]$args.Add((@($S.images) -join ';')) }
      if ($S.allow_ultra) { [void]$args.Add('-AllowUltra') }
    } else {
      foreach ($x in @(
        'continue',
        '-Job', [string]$part.job_dir,
        '-Message', $promptFile,
        '-Model', [string]$S.gpt_model,
        '-Effort', [string]$S.gpt_effort,
        '-TimeoutSec', [string]$tSec
      )) { [void]$args.Add($x) }
      if (@($ExtraImages).Count -gt 0) { [void]$args.Add('-Image'); [void]$args.Add((@($ExtraImages) -join ';')) }
      if ($S.allow_ultra) { [void]$args.Add('-AllowUltra') }
    }
    return [pscustomobject]@{
      member       = 'gpt'
      stage        = $Stage
      exe          = $psExe
      args         = @($args)
      cwd          = [string]$S.project
      stdout_log   = $stdoutLog
      stderr_log   = $stderrLog
      dest_md      = $destMd
      expected_dir = $gptJobDir
      is_continue  = $useContinue
      pre_dirs     = @()
    }
  }

  if ($MemberName -eq 'opus') {
    $opusScript = Find-OpusScript
    if (-not $opusScript) { Fail 'opus.ps1 not found. Set TRI_COUNCIL_OPUS_SCRIPT or install opus-worker.' 1 }
    $opusJobsRoot = Join-Path $workersDir 'opus_jobs'
    New-Item -ItemType Directory -Force -Path $opusJobsRoot | Out-Null
    $preDirs = @(Get-ChildItem -LiteralPath $opusJobsRoot -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)

    $args = New-Object System.Collections.ArrayList
    foreach ($x in @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $opusScript)) { [void]$args.Add($x) }

    if (-not $useContinue) {
      $opusAdds = New-Object System.Collections.ArrayList
      [void]$opusAdds.Add([string]$S.session_dir)
      foreach ($d in @($S.add_dirs)) { [void]$opusAdds.Add([string]$d) }
      foreach ($x in @(
        'run',
        '-Brief', $promptFile,
        '-Name', ([string]$S.name),
        '-Project', [string]$S.project,
        '-Mode', 'review',
        '-Model', [string]$S.opus_model,
        '-Effort', [string]$S.opus_effort,
        '-BudgetUsd', ([double]$S.opus_budget_usd).ToString($Inv),
        '-TimeoutMin', [string]$S.timeout_min,
        '-JobsRoot', $opusJobsRoot,
        '-AddDir', (@($opusAdds) -join ';')
      )) { [void]$args.Add($x) }
    } else {
      foreach ($x in @(
        'continue',
        '-Job', [string]$part.job_dir,
        '-Message', $promptFile,
        '-Effort', [string]$S.opus_effort,
        '-BudgetUsd', ([double]$S.opus_budget_usd).ToString($Inv),
        '-TimeoutMin', [string]$S.timeout_min
      )) { [void]$args.Add($x) }
    }
    return [pscustomobject]@{
      member       = 'opus'
      stage        = $Stage
      exe          = $psExe
      args         = @($args)
      cwd          = [string]$S.project
      stdout_log   = $stdoutLog
      stderr_log   = $stderrLog
      dest_md      = $destMd
      expected_dir = $opusJobsRoot
      is_continue  = $useContinue
      pre_dirs     = $preDirs
    }
  }

  if ($MemberName -eq 'gemini') {
    $gemScript = Find-GeminiScript
    if (-not $gemScript) { Fail 'gemini.py not found. Set TRI_COUNCIL_GEMINI_SCRIPT or install gemini-worker.' 1 }
    $pyExe = Find-PythonForGemini
    if (-not $pyExe) { Fail 'Python for gemini.py not found. Set TRI_COUNCIL_PYTHON or configure ~/.gemini-worker/config.json.' 1 }

    $args = New-Object System.Collections.ArrayList
    foreach ($x in @('-X', 'utf8', $gemScript)) { [void]$args.Add($x) }

    if (-not $useContinue) {
      foreach ($x in @(
        'review',
        '--brief', $promptFile,
        '--name', ([string]$S.name + '_gem'),
        '--project', [string]$S.project,
        '--timeout-min', [string]$S.timeout_min
      )) { [void]$args.Add($x) }
      if ($S.gemini_model) { [void]$args.Add('--model'); [void]$args.Add([string]$S.gemini_model) }
      $allAttach = New-Object System.Collections.ArrayList
      [void]$allAttach.Add([string]$S.brief_file)
      if ($S.user_messages) { [void]$allAttach.Add([string]$S.user_messages) }
      if ((-not $isPresent) -and $S.dossier_file -and (Test-Path -LiteralPath $S.dossier_file -PathType Leaf)) {
        [void]$allAttach.Add([string]$S.dossier_file)
      }
      foreach ($a in @($S.attachments)) { [void]$allAttach.Add([string]$a) }
      foreach ($im in @($S.images)) { [void]$allAttach.Add([string]$im) }
      foreach ($a in @($allAttach | Select-Object -Unique)) {
        [void]$args.Add('--attach'); [void]$args.Add($a)
      }
      foreach ($d in @($S.add_dirs)) { [void]$args.Add('--add-dir'); [void]$args.Add([string]$d) }
    } else {
      foreach ($x in @(
        'continue',
        '--job', [string]$part.job_dir,
        '--message', $promptFile,
        '--timeout-min', [string]$S.timeout_min
      )) { [void]$args.Add($x) }
      if ($S.gemini_model) { [void]$args.Add('--model'); [void]$args.Add([string]$S.gemini_model) }
    }
    return [pscustomobject]@{
      member       = 'gemini'
      stage        = $Stage
      exe          = $pyExe
      args         = @($args)
      cwd          = [string]$S.project
      stdout_log   = $stdoutLog
      stderr_log   = $stderrLog
      dest_md      = $destMd
      expected_dir = ''
      is_continue  = $useContinue
      pre_dirs     = @()
    }
  }

  Fail "Unknown member: $MemberName" 2
}

function Collect-AdapterResult($S, $Spec, [int]$RoundNum, [int]$ExitCode, [bool]$TimedOut, [double]$ElapsedMin) {
  $m = $Spec.member
  $stdoutText = if (Test-Path -LiteralPath $Spec.stdout_log) { Read-Utf8 $Spec.stdout_log } else { '' }
  $part = $S.participants.$m

  $jobDir = [string]$part.job_dir
  $srcOut = ''
  $summary = [ordered]@{
    member       = $m
    stage        = $Spec.stage
    round        = $RoundNum
    status       = 'error'
    exit_code    = $ExitCode
    timed_out    = $TimedOut
    duration_min = [Math]::Round($ElapsedMin, 2)
    job_dir      = ''
    output_file  = ''
    detail       = ''
  }

  if ($m -eq 'gpt') {
    if (-not $jobDir) { $jobDir = $Spec.expected_dir }
    $summary.job_dir = $jobDir
    $jf = Join-Path $jobDir 'job.json'
    if (Test-Path -LiteralPath $jf) {
      try {
        $j = (Read-Utf8 $jf) | ConvertFrom-Json
        $part.job_dir = $jobDir
        if ($j.session_id) { $part.session_id = [string]$j.session_id }
        $lastRd = @($j.rounds) | Select-Object -Last 1
        if ($lastRd) {
          $srcOut = [string]$lastRd.output_file
          $summary.detail = ("cmds={0}/{1} in={2} cached={3} out={4}" -f $lastRd.cmd_ok, $lastRd.cmd_total, $lastRd.input_tokens, $lastRd.cached_input_tokens, $lastRd.output_tokens)
          if ($lastRd.status -eq 'ok' -and $ExitCode -eq 0 -and -not $TimedOut) { $summary.status = 'ok' }
        }
      } catch { }
    }
  }
  elseif ($m -eq 'opus') {
    if (-not $Spec.is_continue) {
      $mJob = [regex]::Match($stdoutText, '(?m)^job:\s*(.+?)\s*$')
      if ($mJob.Success -and (Test-Path -LiteralPath $mJob.Groups[1].Value.Trim())) {
        $jobDir = $mJob.Groups[1].Value.Trim()
      } else {
        $nowDirs = @(Get-ChildItem -LiteralPath $Spec.expected_dir -Directory -ErrorAction SilentlyContinue | Sort-Object CreationTime -Descending)
        $newDir = $nowDirs | Where-Object { $Spec.pre_dirs -notcontains $_.FullName } | Select-Object -First 1
        if ($newDir) { $jobDir = $newDir.FullName }
      }
    }
    $summary.job_dir = $jobDir
    if ($jobDir -and (Test-Path -LiteralPath (Join-Path $jobDir 'job.json'))) {
      try {
        $j = (Read-Utf8 (Join-Path $jobDir 'job.json')) | ConvertFrom-Json
        $part.job_dir = $jobDir
        if ($j.session_id) { $part.session_id = [string]$j.session_id }
        $lastRd = @($j.rounds) | Select-Object -Last 1
        if ($lastRd) {
          $rNum = [int]$lastRd.round
          $srcOut = Join-Path $jobDir ("r{0}_report.md" -f $rNum)
          $c = if ($null -ne $lastRd.cost_usd) { ([double]$lastRd.cost_usd).ToString('0.00', $Inv) } else { '?' }
          $summary.detail = ("turns={0} cost_eq={1}USD denials={2} status={3}" -f $lastRd.turns, $c, $lastRd.denials, $lastRd.status)
          if ($lastRd.status -eq 'ok' -and $ExitCode -eq 0 -and -not $TimedOut) { $summary.status = 'ok' }
        }
      } catch { }
    }
  }
  elseif ($m -eq 'gemini') {
    if (-not $Spec.is_continue) {
      $mJob = [regex]::Match($stdoutText, '(?m)^job:\s*(.+?)\s*$')
      if ($mJob.Success -and (Test-Path -LiteralPath $mJob.Groups[1].Value.Trim())) {
        $jobDir = $mJob.Groups[1].Value.Trim()
      }
    }
    $summary.job_dir = $jobDir
    if ($jobDir -and (Test-Path -LiteralPath (Join-Path $jobDir 'job.json'))) {
      try {
        $j = (Read-Utf8 (Join-Path $jobDir 'job.json')) | ConvertFrom-Json
        $part.job_dir = $jobDir
        if ($j.conversation_id) { $part.session_id = [string]$j.conversation_id }
        $nRd = @($j.rounds).Count
        if ($nRd -gt 0) {
          $srcOut = Join-Path $jobDir ("r{0}_response.md" -f $nRd)
          $summary.detail = ("rounds={0} model={1} status={2}" -f $nRd, $j.model, $j.status)
          if ($j.status -eq 'ok' -and $ExitCode -eq 0 -and -not $TimedOut) { $summary.status = 'ok' }
        }
      } catch { }
    }
  }

  if ($TimedOut) { $summary.status = 'timeout' }

  if ($srcOut -and (Test-Path -LiteralPath $srcOut) -and ((Get-Item -LiteralPath $srcOut).Length -gt 0)) {
    Copy-Item -LiteralPath $srcOut -Destination $Spec.dest_md -Force
    $summary.output_file = $Spec.dest_md
  } else {
    $summary.status = if ($TimedOut) { 'timeout' } else { 'error' }
  }

  $part.last_status = $summary.status
  $part.last_round = $RoundNum
  return [pscustomobject]$summary
}

function Invoke-ParallelAdapters($S, [string[]]$Members, [int]$RoundNum, [string]$Stage, [string[]]$ExtraImages, [string[]]$ExtraAttach) {
  $specs = @()
  foreach ($m in $Members) {
    $specs += (New-AdapterSpec -S $S -MemberName $m -RoundNum $RoundNum -Stage $Stage -ExtraImages $ExtraImages -ExtraAttach $ExtraAttach)
  }

  $procs = @()
  $t0 = Get-Date
  $deadline = $t0.AddMinutes([double]$S.timeout_min + 2.0)

  foreach ($sp in $specs) {
    $argStr = Join-WinArgs $sp.args
    $p = Start-Process -FilePath $sp.exe -ArgumentList $argStr -WorkingDirectory $sp.cwd `
      -NoNewWindow -PassThru -RedirectStandardOutput $sp.stdout_log -RedirectStandardError $sp.stderr_log
    $null = $p.Handle
    $procs += [pscustomobject]@{
      spec      = $sp
      proc      = $p
      started   = Get-Date
      timed_out = $false
      finished  = $false
      elapsed   = 0.0
    }
    $lbl = if ($Stage -eq 'present') { 'present (dossier)' } else { "round $RoundNum" }
    Say ("[{0}] launched {1} (pid={2})" -f $sp.member, $lbl, $p.Id)
  }

  while ($true) {
    $allDone = $true
    foreach ($item in $procs) {
      if ($item.finished) { continue }
      if ($item.proc.HasExited) {
        $item.proc.WaitForExit()
        $item.finished = $true
        $item.elapsed = ((Get-Date) - $item.started).TotalMinutes
        Say ("[{0}] finished {1} (exit={2}, {3:0.1} min)" -f $item.spec.member, $Stage, $item.proc.ExitCode, $item.elapsed)
      } elseif ((Get-Date) -ge $deadline) {
        $item.timed_out = $true
        Stop-ProcTree $item.proc.Id
        $item.finished = $true
        $item.elapsed = ((Get-Date) - $item.started).TotalMinutes
        Say ("[{0}] TIMED OUT {1} after {2:0.1} min" -f $item.spec.member, $Stage, $item.elapsed)
      } else {
        $allDone = $false
      }
    }
    if ($allDone) { break }
    Start-Sleep -Seconds 3
  }

  $results = @()
  $allOk = $true
  foreach ($item in $procs) {
    $exitCode = if ($item.timed_out) { 124 } else { $item.proc.ExitCode }
    $r = Collect-AdapterResult -S $S -Spec $item.spec -RoundNum $RoundNum -ExitCode $exitCode -TimedOut $item.timed_out -ElapsedMin $item.elapsed
    $results += $r
    if ($r.status -ne 'ok') { $allOk = $false }
  }

  $existing = @($S.rounds | Where-Object { [int]$_.round -eq $RoundNum }) | Select-Object -First 1
  if ($existing) {
    $keptRes = @($existing.workers | Where-Object { $Members -notcontains $_.member })
    $existing.workers = @(@($keptRes) + @($results))
    $existing.updated_at = (Get-Date).ToString('s')
  } else {
    $rdRec = [pscustomobject][ordered]@{
      round      = $RoundNum
      stage      = $Stage
      updated_at = (Get-Date).ToString('s')
      workers    = @($results)
    }
    $S.rounds = @(@($S.rounds) + @($rdRec) | Sort-Object { [int]$_.round })
  }
  if ($RoundNum -gt [int]$S.current_round) { $S.current_round = $RoundNum }
  Save-State $S

  $hdr = if ($Stage -eq 'present') {
    "=== Tri-Council Inquiry Present Summary (presenter=$($S.presenter), chair=$($S.chair)) ==="
  } else {
    "=== Tri-Council Round $RoundNum Summary (mode=$($S.mode), chair=$($S.chair)) ==="
  }
  Say ''
  Say $hdr
  Say ("session: {0}" -f $S.session_dir)
  foreach ($r in $results) {
    Say ("  [{0}] status={1} | {2} min | {3}" -f $r.member, $r.status, $r.duration_min, $r.detail)
    if ($r.output_file) { Say ("        output: {0}" -f $r.output_file) }
    if ($r.status -ne 'ok') {
      $sp = ($specs | Where-Object { $_.member -eq $r.member } | Select-Object -First 1)
      Say ("        stdout: {0}" -f $sp.stdout_log)
      Say ("        stderr: {0}" -f $sp.stderr_log)
      Say ("        retry:  council.ps1 retry -Session `"{0}`" -Member {1} -Round {2}" -f $S.session_dir, $r.member, $RoundNum)
    }
  }
  return $allOk
}

# ---------------------------------------------------------------- subcommands

function Invoke-Doctor {
  Say '=== tri-council doctor ==='
  Say ("[OK] PowerShell: {0}" -f $PSVersionTable.PSVersion.ToString())
  Say ("[OK] sessions root: {0}" -f $SessionsRoot)

  $checkMembers = if ($All) { @('gpt', 'opus', 'gemini') } else { Get-ExternalMembers $Chair }
  Say ("Checking adapters for chair='{0}' (members: {1})" -f $Chair, ($checkMembers -join ', '))
  $bad = 0
  $psExe = Join-Path $PSHOME 'powershell.exe'

  if ($checkMembers -contains 'gpt') {
    Say '--- [1] GPT adapter (local Codex CLI via gpt.ps1) ---'
    $gpt = Find-GptScript
    if (-not $gpt) {
      Say '[X]  gpt.ps1 not found. Install gpt-worker or set TRI_COUNCIL_GPT_SCRIPT.'
      $bad = 1
    } else {
      Say "[OK] gpt.ps1: $gpt"
      $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
      $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $gpt, 'doctor')
      if ($Live) { $a += '-Live' }
      & $psExe @a
      $rc = $LASTEXITCODE
      $ErrorActionPreference = $prev
      if ($rc -ne 0) { $bad = 1 }
    }
  }

  if ($checkMembers -contains 'opus') {
    Say '--- [2] Opus adapter (local Claude Code CLI via opus.ps1) ---'
    $opus = Find-OpusScript
    if (-not $opus) {
      Say '[X]  opus.ps1 not found. Install opus-worker or set TRI_COUNCIL_OPUS_SCRIPT.'
      $bad = 1
    } else {
      Say "[OK] opus.ps1: $opus"
      $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
      $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $opus, 'doctor')
      if ($Live) { $a += '-Live' }
      & $psExe @a
      $rc = $LASTEXITCODE
      $ErrorActionPreference = $prev
      if ($rc -ne 0) { $bad = 1 }
    }
  }

  if ($checkMembers -contains 'gemini') {
    Say '--- [3] Gemini adapter (local agy CLI via gemini.py; Claude-chair interface) ---'
    $gem = Find-GeminiScript
    $py = Find-PythonForGemini
    if (-not $gem) {
      Say '[X]  gemini.py not found. Install gemini-worker or set TRI_COUNCIL_GEMINI_SCRIPT.'
      $bad = 1
    } elseif (-not $py) {
      Say '[X]  Python executable for gemini.py not found.'
      $bad = 1
    } else {
      Say "[OK] gemini.py: $gem"
      Say "[OK] python:    $py"
      $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
      $a = @('-X', 'utf8', $gem, 'doctor')
      if ($Live) { $a += '--live' }
      & $py @a
      $rc = $LASTEXITCODE
      $ErrorActionPreference = $prev
      if ($rc -ne 0) { $bad = 1 }
    }
  }

  Say ''
  if ($bad -eq 0) { Say 'Tri-Council doctor: ALL OK'; exit 0 }
  Say 'Tri-Council doctor: ISSUES FOUND (see [X] above)'; exit 1
}

function New-CouncilSession {
  Assert-InputsForNewSession

  $projFull = (Resolve-Path -LiteralPath $Project).ProviderPath
  $addList = Split-PathArg $AddDir
  $imgList = Split-PathArg $Image
  $attList = Split-PathArg $Attach

  if ($SessionDir) {
    $sDir = $SessionDir
    New-Item -ItemType Directory -Force -Path $sDir | Out-Null
    $sDir = (Resolve-Path -LiteralPath $sDir).ProviderPath
  } else {
    New-Item -ItemType Directory -Force -Path $SessionsRoot | Out-Null
    $stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
    $sDir = Join-Path $SessionsRoot ("{0}_{1}_{2}" -f $stamp, $Mode, $Name)
    New-Item -ItemType Directory -Force -Path $sDir | Out-Null
  }

  $briefDest = Join-Path $sDir 'BRIEF.md'
  $briefSrc = (Resolve-Path -LiteralPath $Brief).ProviderPath
  if ($briefSrc -ine $briefDest) { Copy-Item -LiteralPath $briefSrc -Destination $briefDest -Force }

  $userMsgDest = ''
  if ($Transcript) {
    if (-not (Test-Path -LiteralPath $Transcript -PathType Leaf)) { Fail "Transcript not found: $Transcript" 2 }
    $extScript = Find-ExtractTurnsScript (Find-GptScript)
    if ($extScript) {
      $userMsgDest = Join-Path $sDir 'user_messages.md'
      & (Join-Path $PSHOME 'powershell.exe') -NoProfile -ExecutionPolicy Bypass -File $extScript -Transcript $Transcript -Out $userMsgDest | Out-Null
    }
  }

  $labels = Get-MemberLabels ([bool]$Anonymous)
  $externals = Get-ExternalMembers $Chair
  $judges = @()
  $extJudges = @()
  $dossierDest = ''
  $dossierReady = $false

  if ($Mode -eq 'inquiry') {
    $judges = @('gemini', 'gpt', 'opus' | Where-Object { $_ -ne $Presenter })
    $extJudges = @($judges | Where-Object { $_ -ne $Chair })
    $dossierDest = Join-Path $sDir ("dossier_{0}.md" -f $Presenter)
    if ($Dossier) {
      $dSrc = (Resolve-Path -LiteralPath $Dossier).ProviderPath
      if ($dSrc -ine $dossierDest) { Copy-Item -LiteralPath $dSrc -Destination $dossierDest -Force }
      $dossierReady = $true
    }
  }

  $roleFor = {
    param([string]$m)
    if ($Mode -eq 'inquiry') {
      if ($m -eq $Presenter -and $m -eq $Chair) { return 'chair+presenter' }
      if ($m -eq $Presenter) { return 'presenter' }
      if ($m -eq $Chair) { return 'chair+judge' }
      return 'judge'
    }
    if ($m -eq $Chair) { return 'chair' }
    return 'worker'
  }

  $S = [pscustomobject][ordered]@{
    version         = 2
    name            = $Name
    mode            = $Mode
    chair           = $Chair
    externals       = @($externals)
    presenter       = $Presenter
    judges          = @($judges)
    external_judges = @($extJudges)
    dossier_file    = $dossierDest
    dossier_ready   = $dossierReady
    anonymous       = [bool]$Anonymous
    labels          = $labels
    project         = $projFull
    session_dir     = $sDir
    brief_file      = $briefDest
    user_messages   = $userMsgDest
    add_dirs        = @($addList)
    images          = @($imgList)
    attachments     = @($attList)
    gpt_model       = $GptModel
    gpt_effort      = $GptEffort
    allow_ultra     = [bool]$AllowUltra
    opus_model      = $OpusModel
    opus_effort     = $OpusEffort
    opus_budget_usd = $OpusBudgetUsd
    gemini_model    = $GeminiModel
    max_rounds      = $MaxRounds
    timeout_min     = $TimeoutMin
    current_round   = 0
    created_at      = (Get-Date).ToString('s')
    updated_at      = (Get-Date).ToString('s')
    participants    = [ordered]@{
      gemini = [ordered]@{ role = (& $roleFor 'gemini'); job_dir = ''; session_id = ''; last_round = 0; last_status = 'init' }
      gpt    = [ordered]@{ role = (& $roleFor 'gpt');    job_dir = ''; session_id = ''; last_round = 0; last_status = 'init' }
      opus   = [ordered]@{ role = (& $roleFor 'opus');   job_dir = ''; session_id = ''; last_round = 0; last_status = 'init' }
    }
    rounds          = @()
  }

  Save-State $S
  if ($Mode -eq 'inquiry') {
    Write-InquiryPresentPrompt $S
    if ($dossierReady) { Write-InquiryJudgePrompts $S }
  } else {
    Write-Round1Prompts $S
  }
  return $S
}

function Invoke-InquiryPresent($S) {
  if ($S.mode -ne 'inquiry') { Fail "present is only for inquiry mode (session mode is '$($S.mode)')." 2 }
  if ($S.presenter -eq $S.chair) {
    Say ("Presenter '{0}' is also the Chair." -f $S.presenter)
    Say ("Write the materials directly to: {0}" -f $S.dossier_file)
    Say ("(Prompt guide: {0})" -f (Join-Path $S.session_dir ("dossier_prompt_{0}.md" -f $S.presenter)))
    Say ("Then run: council.ps1 judge -Session `"{0}`"" -f $S.session_dir)
    return $true
  }
  $ok = Invoke-ParallelAdapters -S $S -Members @([string]$S.presenter) -RoundNum 0 -Stage 'present' -ExtraImages @() -ExtraAttach @()
  if ($ok) {
    $S.dossier_ready = $true
    Write-InquiryJudgePrompts $S
    Save-State $S
    Say ("Dossier ready: {0}" -f $S.dossier_file)
    if (@($S.judges) -contains $S.chair) {
      Say ("next: run council.ps1 judge -Session `"{0}`" asynchronously while Chair ({1}) independently writes r1_{1}.md (guide: r1_prompt_{1}.md)." -f $S.session_dir, $S.chair)
    } else {
      Say ("next: run council.ps1 judge -Session `"{0}`"" -f $S.session_dir)
    }
  }
  return $ok
}

function Invoke-InquiryJudge($S) {
  if ($S.mode -ne 'inquiry') { Fail "judge is only for inquiry mode (session mode is '$($S.mode)')." 2 }
  if ($Dossier) {
    if (-not (Test-Path -LiteralPath $Dossier -PathType Leaf)) { Fail "Dossier file not found: $Dossier" 2 }
    $dSrc = (Resolve-Path -LiteralPath $Dossier).ProviderPath
    if ($dSrc -ine $S.dossier_file) { Copy-Item -LiteralPath $dSrc -Destination $S.dossier_file -Force }
  }
  if (-not (Test-Path -LiteralPath $S.dossier_file -PathType Leaf) -or ((Get-Item -LiteralPath $S.dossier_file).Length -eq 0)) {
    if ($S.presenter -eq $S.chair) {
      Fail ("Dossier not found: {0}. Chair ({1}) must write it first or pass -Dossier <file.md>." -f $S.dossier_file, $S.chair) 2
    } else {
      Fail ("Dossier not found: {0}. Run 'council.ps1 present -Session `"{1}`"' first." -f $S.dossier_file, $S.session_dir) 2
    }
  }
  $S.dossier_ready = $true
  Write-InquiryJudgePrompts $S
  Save-State $S

  $extJudges = @($S.external_judges)
  if ($extJudges.Count -eq 0) {
    Say 'No external judges to run.'
    return $true
  }
  $ok = Invoke-ParallelAdapters -S $S -Members $extJudges -RoundNum 1 -Stage 'round' -ExtraImages @() -ExtraAttach @()
  if ($ok) {
    Say ("All external judge(s) finished. Inquiring Chair ({0}) now verifies locally and writes council_summary.md." -f $S.chair)
  }
  return $ok
}

function Invoke-Status {
  if ($Session) {
    $S = Load-State $Session
    Say ("session:   {0}" -f $S.session_dir)
    Say ("name:      {0}  |  mode: {1}  |  chair: {2}  |  anonymous: {3}" -f $S.name, $S.mode, $S.chair, $S.anonymous)
    if ($S.mode -eq 'inquiry') {
      Say ("inquiry:   presenter={0} (dossier_ready={1}) -> judges={2}" -f $S.presenter, $S.dossier_ready, (@($S.judges) -join ', '))
      Say ("dossier:   {0}" -f $S.dossier_file)
    }
    Say ("project:   {0}" -f $S.project)
    Say ("models:    gpt={0}/{1}  opus={2}/{3}  gemini={4}" -f $S.gpt_model, $S.gpt_effort, $S.opus_model, $S.opus_effort, $S.gemini_model)
    Say ("rounds:    current={0} / max={1}" -f $S.current_round, $S.max_rounds)
    foreach ($rd in @($S.rounds)) {
      $stLbl = if ($rd.stage) { $rd.stage } else { 'round' }
      Say ("  Round {0} [{1}] ({2}):" -f $rd.round, $stLbl, $rd.updated_at)
      foreach ($w in @($rd.workers)) {
        Say ("    [{0}] {1} ({2} min) {3} -> {4}" -f $w.member, $w.status, $w.duration_min, $w.detail, $w.output_file)
      }
    }
    exit 0
  }

  if (-not (Test-Path -LiteralPath $SessionsRoot)) {
    Say "No tri-council sessions yet: $SessionsRoot"
    exit 0
  }
  $dirs = Get-ChildItem -LiteralPath $SessionsRoot -Directory -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 20
  if (@($dirs).Count -eq 0) { Say "No sessions found in $SessionsRoot"; exit 0 }
  foreach ($d in @($dirs)) {
    $sf = Join-Path $d.FullName 'state.json'
    if (Test-Path -LiteralPath $sf) {
      try {
        $S = (Read-Utf8 $sf) | ConvertFrom-Json
        $extra = if ($S.mode -eq 'inquiry') { " presenter=$($S.presenter)" } else { '' }
        Say ("{0}  [{1}{2}]  chair={3}  rounds={4}/{5}" -f $d.Name, $S.mode, $extra, $S.chair, $S.current_round, $S.max_rounds)
      } catch {
        Say ("{0}  [corrupt state.json]" -f $d.Name)
      }
    }
  }
  exit 0
}

function Show-Help {
  Say 'usage: council.ps1 doctor|init|open|present|judge|rebut|retry|status [options]'
  Say '  doctor   [-Chair gemini|opus] [-All] [-Live]'
  Say '  init     -Mode debate|panel|inquiry [-Presenter gemini|gpt|opus] [-Dossier <file.md>] -Brief <file.md> -Name <ascii> -Project <dir> [-GptModel gpt-6.3-astra] [-GptEffort high] [-OpusModel claude-opus-5-5] [-OpusEffort xhigh|max] ...'
  Say '  open     (-Session <dir> | init options)   # debate/panel Round 1; inquiry runs present (if needed) + judge'
  Say '  present  -Session <dir>                    # inquiry Stage 1: external presenter generates dossier'
  Say '  judge    -Session <dir> [-Dossier <file>]  # inquiry Stage 2: sends dossier to the other two models'
  Say '  rebut    -Session <dir> -Board <board.md> [-Round N] [-Force]'
  Say '  retry    -Session <dir> -Member gpt|opus|gemini [-Round N]  # -Round 0 retries inquiry present'
  Say '  status   [-Session <dir>] [-List]'
}

# ---------------------------------------------------------------- dispatch

switch ($Command) {
  'doctor' { Invoke-Doctor }

  'init' {
    $S = New-CouncilSession
    Say ("tri-council session initialized: {0}" -f $S.session_dir)
    if ($S.mode -eq 'inquiry') {
      Say ("mode: inquiry | chair(inquirer): {0} | presenter: {1} | judges: {2} | anonymous: {3}" -f $S.chair, $S.presenter, (@($S.judges) -join ', '), $S.anonymous)
      if ($S.presenter -eq $S.chair) {
        if ($S.dossier_ready) {
          Say ("dossier ready: {0}" -f $S.dossier_file)
          Say ("next: run council.ps1 judge -Session `"{0}`"" -f $S.session_dir)
        } else {
          Say ("presenter guide: {0}" -f (Join-Path $S.session_dir ("dossier_prompt_{0}.md" -f $S.presenter)))
          Say ("next: Chair ({0}) writes {1}, then runs: council.ps1 judge -Session `"{2}`"" -f $S.chair, $S.dossier_file, $S.session_dir)
        }
      } else {
        Say ("next: run council.ps1 present -Session `"{0}`" (generates dossier_{1}.md), then council.ps1 judge -Session `"{0}`"" -f $S.session_dir, $S.presenter)
      }
    } else {
      Say ("mode: {0} | chair: {1} | externals: {2} | anonymous: {3}" -f $S.mode, $S.chair, (@($S.externals) -join ', '), $S.anonymous)
      Say ("chair prompt guide: {0}" -f (Join-Path $S.session_dir ("r1_prompt_{0}.md" -f $S.chair)))
      Say ("next: write r1_{0}.md (blind opening) and run: council.ps1 open -Session `"{1}`"" -f $S.chair, $S.session_dir)
    }
    exit 0
  }

  'present' {
    $S = if ($Session) { Load-State $Session } else { New-CouncilSession }
    if ($PSBoundParameters.ContainsKey('TimeoutMin')) { $S.timeout_min = $TimeoutMin; Save-State $S }
    if ($PSBoundParameters.ContainsKey('OpusBudgetUsd')) { $S.opus_budget_usd = $OpusBudgetUsd; Save-State $S }
    $ok = Invoke-InquiryPresent $S
    if ($ok) { exit 0 } else { exit 1 }
  }

  'judge' {
    $S = Load-State $Session
    if ($PSBoundParameters.ContainsKey('TimeoutMin')) { $S.timeout_min = $TimeoutMin; Save-State $S }
    if ($PSBoundParameters.ContainsKey('OpusBudgetUsd')) { $S.opus_budget_usd = $OpusBudgetUsd; Save-State $S }
    $ok = Invoke-InquiryJudge $S
    if ($ok) { exit 0 } else { exit 1 }
  }

  'open' {
    $S = if ($Session) { Load-State $Session } else { New-CouncilSession }
    if ($PSBoundParameters.ContainsKey('TimeoutMin')) { $S.timeout_min = $TimeoutMin; Save-State $S }
    if ($PSBoundParameters.ContainsKey('OpusBudgetUsd')) { $S.opus_budget_usd = $OpusBudgetUsd; Save-State $S }
    if ($S.mode -eq 'inquiry') {
      if ($Dossier) {
        if (-not (Test-Path -LiteralPath $Dossier -PathType Leaf)) { Fail "Dossier file not found: $Dossier" 2 }
        $dSrc = (Resolve-Path -LiteralPath $Dossier).ProviderPath
        if ($dSrc -ine $S.dossier_file) { Copy-Item -LiteralPath $dSrc -Destination $S.dossier_file -Force }
        $S.dossier_ready = $true; Save-State $S
      }
      if (-not (Test-Path -LiteralPath $S.dossier_file -PathType Leaf) -or ((Get-Item -LiteralPath $S.dossier_file).Length -eq 0)) {
        if ($S.presenter -eq $S.chair) {
          Fail ("Chair ({0}) is the presenter. Write {1} first (or pass -Dossier <file.md>), then run judge/open." -f $S.chair, $S.dossier_file) 2
        }
        $pOk = Invoke-InquiryPresent $S
        if (-not $pOk) { exit 1 }
      }
      $jOk = Invoke-InquiryJudge $S
      if ($jOk) { exit 0 } else { exit 1 }
    } else {
      $ok = Invoke-ParallelAdapters -S $S -Members @($S.externals) -RoundNum 1 -Stage 'round' -ExtraImages @() -ExtraAttach @()
      if ($ok) { exit 0 } else { exit 1 }
    }
  }

  'rebut' {
    $S = Load-State $Session
    if (-not $Board) { Fail '-Board <board.md> is required for rebut.' 2 }
    if (-not (Test-Path -LiteralPath $Board -PathType Leaf)) { Fail "Board file not found: $Board" 2 }
    $targetRound = if ($Round -gt 0) { $Round } else { [int]$S.current_round + 1 }
    if ($targetRound -lt 2) { $targetRound = 2 }
    if ($targetRound -gt [int]$S.max_rounds -and -not $Force) {
      Fail ("Round {0} exceeds MaxRounds ({1}). Stop and adjudicate, or pass -Force to continue." -f $targetRound, $S.max_rounds) 2
    }
    if ($PSBoundParameters.ContainsKey('TimeoutMin')) { $S.timeout_min = $TimeoutMin }
    if ($PSBoundParameters.ContainsKey('OpusBudgetUsd')) { $S.opus_budget_usd = $OpusBudgetUsd }

    $boardDest = Join-Path $S.session_dir ("board_r{0}.md" -f ($targetRound - 1))
    $boardSrc = (Resolve-Path -LiteralPath $Board).ProviderPath
    if ($boardSrc -ine $boardDest) { Copy-Item -LiteralPath $boardSrc -Destination $boardDest -Force }

    $extraImgs = Split-PathArg $Image
    $extraAtts = Split-PathArg $Attach
    Write-RebuttalPrompts -S $S -RoundNum $targetRound -BoardPath $boardDest
    Save-State $S

    $ok = Invoke-ParallelAdapters -S $S -Members @($S.externals) -RoundNum $targetRound -Stage 'round' -ExtraImages $extraImgs -ExtraAttach $extraAtts
    if ($ok) { exit 0 } else { exit 1 }
  }

  'retry' {
    $S = Load-State $Session
    if (@('gpt', 'opus', 'gemini') -notcontains $Member) { Fail "-Member must be gpt, opus, or gemini (got '$Member')." 2 }
    if (@($S.externals) -notcontains $Member) { Fail "Member '$Member' is not an external worker for chair '$($S.chair)'." 2 }
    $targetRound = if ($Round -ge 0) { $Round } else { [Math]::Max(1, [int]$S.current_round) }
    $stage = if ($targetRound -eq 0 -and $S.mode -eq 'inquiry' -and $Member -eq $S.presenter) { 'present' } else { 'round' }
    if ($PSBoundParameters.ContainsKey('TimeoutMin')) { $S.timeout_min = $TimeoutMin }
    if ($PSBoundParameters.ContainsKey('OpusBudgetUsd')) { $S.opus_budget_usd = $OpusBudgetUsd }
    Save-State $S

    $ok = Invoke-ParallelAdapters -S $S -Members @($Member) -RoundNum $targetRound -Stage $stage -ExtraImages @() -ExtraAttach @()
    if ($ok -and $stage -eq 'present') {
      $S.dossier_ready = $true
      Write-InquiryJudgePrompts $S
      Save-State $S
    }
    if ($ok) { exit 0 } else { exit 1 }
  }

  'status' { Invoke-Status }

  default { Show-Help; exit 0 }
}

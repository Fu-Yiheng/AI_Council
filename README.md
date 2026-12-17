# AI_Council (`tri-council`)

An Antigravity plugin and skill for running structured **three-way AI roundtable discussions** among **GPT** (local Codex CLI), **Claude Opus** (local Claude Code CLI), and **Gemini** (Antigravity) — using your existing subscriptions with **zero extra API keys**.

Built to eliminate anchoring, sycophancy, and unverified hallucinations in multi-model discussions through **parallel blind opening**, **divergence-board cross-examination**, and **local evidence adjudication**.

> **Platform**: Windows 10 / 11 (pure Windows PowerShell 5.1 — no Git Bash or WSL required).  
> [中文说明见下方](#中文说明)

---

## Key Features

1. **Two Explicit Discussion Modes (Mandatory Choice at Launch)**
   - **`debate` (Equal Roundtable)**: All three models independently analyze the same brief in parallel without seeing each other's opening stances, then cross-examine only the unresolved divergences. Best for theoretical derivations, experimental design, paper rebuttal strategy, and architectural trade-offs.
   - **`panel` (Specialized Complementary Roles)**: Assigns each model a complementary lens before cross-examination:
     - **GPT**: math derivations, code/algorithmic logic, numerical sanity checks, and hard edge cases;
     - **Opus**: global structure, scientific rigor, methodology/reviewer-2 critique, and systemic risks;
     - **Gemini**: multimodal figures/tables, long-context cross-file consistency, and requirement alignment.
   - Both `SKILL.md` and `council.ps1` enforce `-Mode debate|panel` (no silent default) and `-OpusEffort xhigh|max` when Opus runs externally.

2. **True Three-Way Parallel Blind Opening**
   - `council.ps1 open` launches local GPT CLI and local Opus CLI **concurrently** in read-only mode while the Chair (Gemini) writes its own `r1_gemini.md` before reading external responses.
   - Prevents anchoring bias and cuts wall-clock latency to `max(GPT, Opus)` instead of the sum.

3. **Divergence-Board Rebuttal & Evidence Adjudication**
   - Agreed, verified points are locked after Round 1 so Round 2 spends tokens strictly on numbered divergences (`D1, D2, ...`).
   - Supports `-Anonymous` (`Panelist A / B / C`) mode, same-session continuation (`continue` / `resume`), hard round caps (`MaxRounds = 2` by default), and single-member recovery (`council.ps1 retry -Member gpt|opus|gemini`) without losing the other model's completed run.
   - **No model output is treated as ground truth**: the Chair verifies disputed claims against local files/code/data before writing `council_summary.md`.

4. **Antigravity First + Reserved Claude Code Chair Interface**
   - Defaults to `-Chair gemini` (Antigravity orchestrating local `gpt.ps1` + `opus.ps1`).
   - Already implements `-Chair opus` (Claude Code orchestrating local `gpt.ps1` + `gemini.py`), sharing the exact same prompts, templates, and session archive format. See [claude-chair-interface.md](skills/tri-council/references/claude-chair-interface.md).

---

## Architecture

```text
Phase 0: Shared BRIEF.md + constraints + optional user transcript
   |
   v  [Parallel Blind Opening - no model sees the others' Round 1]
Phase 1:
   |-- Gemini (Chair)  --> r1_gemini.md
   |-- GPT    (CLI)    --> r1_gpt.md      (session persisted)
   +-- Opus   (CLI)    --> r1_opus.md     (session persisted)
   |
   v  [Chair locks consensus & builds numbered divergence board]
Phase 2: board_r1.md --> Parallel Rebuttal (Round 2, optional Round 3)
   |-- GPT    continue --> r2_gpt.md      (concede / rebut with file:line evidence)
   |-- Opus   continue --> r2_opus.md     (concede / rebut with file:line evidence)
   +-- Gemini          --> r2_gemini.md
   |
   v  [Chair verifies disputes locally & stops on convergence/cap/subjective split]
Phase 3: council_summary.md (consensus, verified decisions, rejected claims, user decisions)
```

---

## Prerequisites

- **Windows 10 / 11** (Windows PowerShell 5.1)
- **Google Antigravity** (App, IDE, or `agy` CLI) signed in with your Google account
- **GPT local CLI worker** (`gpt-worker`, e.g. [Fu-Yiheng/gemini-gpt-worker](https://github.com/Fu-Yiheng/gemini-gpt-worker)) with **Codex CLI** signed in via ChatGPT subscription
- **Opus local CLI worker** (`opus-worker`, calling local `claude.exe` signed in via Claude subscription)
- *(Optional, for `-Chair opus` from Claude Code)* **Gemini local CLI worker** ([Fu-Yiheng/gemini-worker](https://github.com/Fu-Yiheng/gemini-worker))

`council.ps1` auto-discovers adapter scripts from:
1. Environment variables: `TRI_COUNCIL_GPT_SCRIPT`, `TRI_COUNCIL_OPUS_SCRIPT`, `TRI_COUNCIL_GEMINI_SCRIPT`, `TRI_COUNCIL_PYTHON`
2. Optional config file: `$HOME\.tri-council\config.json` (keys: `gpt_script`, `opus_script`, `gemini_script`, `python`, `sessions_dir`)
3. Standard skill locations:
   - `$HOME\.agents\skills\gpt-worker\scripts\gpt.ps1`
   - `$HOME\.codex\skills\opus-worker\scripts\opus.ps1` or `$HOME\.agents\skills\opus-worker\scripts\opus.ps1`
   - `$HOME\.claude\skills\gemini-worker\scripts\gemini.py`

---

## Installation

### Option 1: Git Clone + One-Click Install (Recommended)

```powershell
git clone https://github.com/Fu-Yiheng/AI_Council.git
cd AI_Council
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

- Installs `skills\tri-council` into `$HOME\.agents\skills\tri-council` as a **real directory mirror** (not an NTFS junction, so Antigravity auto-discovery always loads it).
- Uninstall anytime (session archives are preserved):
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall
  ```

### Option 2: Antigravity Plugin Install (CLI)

```powershell
agy plugin install <path-to-AI_Council>
```

After installation, restart Antigravity (or start a new chat) and check your adapters:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" doctor -Chair gemini
```

---

## Usage

In Antigravity, invoke the skill in natural language and specify **`debate`** or **`panel`** (if omitted, the agent will ask you first along with Opus effort `xhigh`/`max`):

- *"Start a `debate` tri-council with GPT, Opus (xhigh), and Gemini on our experimental design in `plan.md`."*
- *"Run a `panel` tri-council (anonymous, Opus max) to audit `paper.tex`, `analysis.py`, and `fig2.png`."*
- *"Check tri-council environment."*

### CLI Quick Reference

```powershell
$COUNCIL = "$HOME\.agents\skills\tri-council\scripts\council.ps1"

# 1. Check adapters (-All includes the reserved Claude-chair Gemini adapter)
powershell -NoProfile -ExecutionPolicy Bypass -File $COUNCIL doctor -Chair gemini

# 2. Initialize a session (-Mode debate|panel and -OpusEffort xhigh|max are required)
powershell -NoProfile -ExecutionPolicy Bypass -File $COUNCIL init `
  -Mode panel -OpusEffort xhigh -Brief ".\brief.md" -Name "design_audit" -Project "."

# 3. Launch GPT + Opus in parallel for Round 1 (while Chair writes r1_gemini.md)
powershell -NoProfile -ExecutionPolicy Bypass -File $COUNCIL open -Session "<session_dir>"

# 4. Launch Round 2 cross-examination from the Chair's divergence board
powershell -NoProfile -ExecutionPolicy Bypass -File $COUNCIL rebut -Session "<session_dir>" -Board "<session_dir>\board_r1.md"

# 5. Retry only one failed/timed-out member without discarding the other
powershell -NoProfile -ExecutionPolicy Bypass -File $COUNCIL retry -Session "<session_dir>" -Member opus -Round 1

# 6. Inspect sessions
powershell -NoProfile -ExecutionPolicy Bypass -File $COUNCIL status -List
```

Session archives are stored outside project/cloud-sync directories by default:
`$HOME\.gemini\tri-council\sessions\<YYYY-MM-DD_HHMMSS>_<mode>_<Name>\` (override via `TRI_COUNCIL_SESSIONS_DIR`).

---

## License

MIT — see [LICENSE](LICENSE).

---

<a id="中文说明"></a>
## 中文说明

**AI_Council (`tri-council`)** 是一个面向 **Google Antigravity** 的三方圆桌协同技能与插件，用于组织 **GPT（本机 Codex CLI）**、**Claude Opus（本机 Claude Code CLI）** 与 **Gemini（Antigravity）** 同台讨论，全程复用已有订阅，**无需额外 API Key**。

### 核心设计

1. **双模式并存，发起必选（禁止静默默认）**：
   - **`debate`（平等圆桌）**：三方同题独立盲开 → 主持人提炼分歧板 → 针对分歧编号（`D1, D2, ...`）交叉质询 → 本地核实裁决。适合理论推导、实验方案设计、审稿意见回复、论文立意争论。
   - **`panel`（分工互补）**：按三家强项分配专属审视视角后再交叉质询——**GPT** 专攻数学推导/代码逻辑与硬漏洞；**Opus** 专攻结构叙事/科研严谨性与系统风险；**Gemini** 专攻多模态图件/长上下文与跨文件一致性。
   - 发起时必须明确 `-Mode debate|panel`（以及 Opus 参与时的 `-OpusEffort xhigh|max`），未指定时脚本拦截并提示先问用户。
2. **真三方并发盲开，消除锚定从众**：
   - `council.ps1 open` 并发拉起本地只读 GPT 与 Opus，同时主持人（Gemini）在看外部结果前先写完 `r1_gemini.md`，既消除互相锚定，又把耗时压到最慢单家。
3. **分歧板聚焦 + 本地核实铁律**：
   - Round 1 已确认共识直接锁定，Round 2 只针对分歧表用各自 `continue` 续聊有据反驳；支持 `-Anonymous`（`Panelist A/B/C` 匿名标签）与 `retry` 单方补跑；任何模型的输出都必须由主持人回到本地文件核实后才写入 `council_summary.md`。
4. **Antigravity 主入口 + 预留 Claude Code 发起接口**：
   - 当前默认 `-Chair gemini`（Antigravity 发起）；同时在 `council.ps1` 与 [claude-chair-interface.md](skills/tri-council/references/claude-chair-interface.md) 完整预留 `-Chair opus`（Claude Code 发起，并发调用本地 `gpt.ps1` + `gemini.py`）。

### 安装与自检（Windows）

```powershell
git clone https://github.com/Fu-Yiheng/AI_Council.git
cd AI_Council
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

安装完成后重启 Antigravity（或新开对话），直接说「检查三方讨论环境」或「开个 `debate` / `panel` 三方圆桌让 GPT、Opus、Gemini 讨论一下……」。

- **可选配置文件**：如需自定义底层 `gpt.ps1` / `opus.ps1` / `gemini.py` 路径，可在 `$HOME\.tri-council\config.json` 中填写 `gpt_script`、`opus_script`、`gemini_script`、`python`、`sessions_dir`，或设置对应环境变量 `TRI_COUNCIL_*`。
- **会话记录默认路径**：`$HOME\.gemini\tri-council\sessions\<时间>_<模式>_<短名>\`（位于项目目录和同步盘之外）。

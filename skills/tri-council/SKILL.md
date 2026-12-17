---
name: tri-council
description: >-
  组织 GPT（本机 Codex CLI）、Claude Opus（本机 Claude Code CLI）与 Gemini（Antigravity）三方同台讨论的圆桌协同工作流。
  支持两种讨论模式（发起时必须由用户明确指定）：(1) debate（平等圆桌，三方同题独立盲开 + 分歧板交叉质询）；(2) panel（分工互补，GPT 专攻数学/代码与硬漏洞、Opus 专攻结构叙事/科研严谨性与系统风险、Gemini 专攻多模态图件/长上下文与跨文件一致性，再交叉质询）。
  全程走本机订阅 CLI（零额外 API 费用）、默认只读不改文件、首轮并发盲开消除锚定、最终由主持人逐条核实本地证据后裁决。
  当用户说「让 GPT、Opus、Gemini 讨论/辩论/评一下」「开个三方圆桌」「tri-council」「开个 debate / panel」「检查三方讨论环境」时使用。
---

# Tri-Council：GPT + Opus + Gemini 三方圆桌讨论 (`tri-council`)

本技能脚本位于与本 `SKILL.md` 同级的 `scripts\council.ps1`（常规安装路径 `$HOME\.agents\skills\tri-council\scripts\council.ps1`；若以插件方式安装，以本 `SKILL.md` 所在目录为准）。
当前以 **Antigravity（Gemini 任主持人，`-Chair gemini`）** 为主入口；同时在 `scripts\council.ps1` 与 [references/claude-chair-interface.md](./references/claude-chair-interface.md) 中完整预留了 **Claude Code（Opus 任主持人，`-Chair opus`）** 发起接口。

---

## 1. 发起前的两项必填确认（铁律，严禁自行默认）

每次发起新的三方讨论前，**必须确认以下两项**；只要用户在本轮对话里还没明说，就在动手前用一句简短清晰的话一次问完（不要反复追问）：

1. **讨论模式（`-Mode`，脚本强制必填）**：必须由用户明确选择 `debate` 或 `panel`：
   - **`debate`（平等圆桌）**：三方同题独立盲开，再针对分歧板交叉质询（适合理论推导、实验方案设计、审稿意见回复、论文立意争论）；
   - **`panel`（分工互补）**：按强项分配专属审视视角——**GPT** 专攻数学/代码逻辑与硬漏洞、**Opus** 专攻结构叙事/科研严谨性与系统风险、**Gemini** 专攻多模态图件/长上下文与跨文件一致性，再交叉质询。
2. **Opus 思考强度（`-OpusEffort`，脚本强制必填）**：沿用 `opus-worker` 规矩，必须由用户指定 **`xhigh`** 或 **`max`**（本对话内已指定则沿用，未指定就与模式一起问）。

其余参数可采用安全默认值（用户若另有要求则照做）：
- **GPT 后端与强度**：固定走**本机 Codex CLI**（`gpt.ps1`），默认 `gpt-6.2-sol` + `xhigh`（严禁默认用 `ultra`）；
- **轮数上限**：默认 `MaxRounds = 2`（Round 1 并行盲开 + Round 2 分歧质询；复杂议题用户可指定 3）；
- **标签方式**：默认具名（`Gemini / GPT / Opus`）；用户说「匿名 / 盲评」时加 `-Anonymous`（映射为 `Panelist A / B / C`）；
- **读写权限**：全程**只读**，三方只讨论不改源码；定案后再由用户决定谁去执行修改。

---

## 2. 角色分工与核心铁律

- **主持人（你，Antigravity / Gemini）**：负责写共享 `BRIEF.md`、在看外部报告前先写自己的盲开意见 `r1_gemini.md`、调度 `council.ps1` 并发拉起 GPT 与 Opus、提炼「已锁定共识 + 分歧矩阵」(`board_r1.md`)、**逐条回到本地原始文件核实争议点**，并产出最终裁决汇报。
- **外部参会专家（并行、只读、零额外 API 费用）**：
  - **GPT**：通过本机 `gpt.ps1` 调用 Codex CLI（ChatGPT 订阅）；
  - **Opus**：通过本机 `opus.ps1` 调用 Claude Code CLI（Claude 订阅）。
- **核心防幻觉与防从众铁律**：
  1. **真盲开**：你必须在**阅读 `r1_gpt.md` 和 `r1_opus.md` 之前**，先写完并落盘自己的 `r1_gemini.md`（最好在后台并发跑外部两家的同时写，既消除锚定又省时间）。
  2. **外部回复不是事实**：GPT 和 Opus 的任何数字、引用、代码行号和结论都必须由你回到本地文件核实，严禁盲从或直接写入论文/代码。
  3. **隐私与隔离检查**：外发给 GPT（OpenAI）和 Opus（Anthropic）前，核对当前工作区 `AGENTS.md` 与用户约束；严禁包含 `.env`、密钥、凭据或课题要求封存隔离的测试集/真值数据，并在 `BRIEF.md`「禁止读取」一节明示。

---

## 3. 环境检查（首次使用或报错时先跑）

脚本入口（默认 `$HOME\.agents\skills\tri-council\scripts\council.ps1`）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" doctor -Chair gemini
```

- 如需连同预留的 Claude 发起接口（`gemini.py`）一起体检，加 `-All`；需要真实冒烟调用加 `-Live`。
- 若 `opus` 报未登录，将脚本打印的 `claude.exe auth login --claudeai` 命令原样转告用户，请用户在自己终端完成登录，切勿绕过。

---

## 4. 标准四阶段执行流程

### Phase 0：准备共享议题包（`BRIEF.md`）并初始化会话
1. 参考 [templates/BRIEF.md](./templates/BRIEF.md) 写一份中立、可验证的 `BRIEF.md`（写进当前对话临时目录或直接先写草稿，脚本会自动拷进会话目录）：
   - 写清背景、核心问题（3–5 个）、关键本地文件绝对路径、硬约束、已知弱点、禁止读取路径；
   - **不要把待验证的期望数值或诱导性倾向写死在 Brief 里**，避免三家一起凑数。
2. 先执行 `init` 建立独立会议室目录（默认位于项目与同步盘之外的 `%USERPROFILE%\.gemini\tri-council\sessions\<时间>_<mode>_<Name>\`）：
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" init `
     -Chair gemini `
     -Mode <debate|panel> `
     -OpusEffort <xhigh|max> `
     -Brief "<brief_draft.md>" `
     -Name "<ascii_slug>" `
     -Project "<项目根目录>" `
     -Transcript "<Artifact Directory Path>\.system_generated\logs\transcript.jsonl" `
     -GptModel gpt-6.2-sol -GptEffort xhigh `
     -MaxRounds 2
   ```
   - 可选参数：`-AddDir "<dir1;dir2>"`、`-Image "<img1.png;img2.png>"`、`-Anonymous`、`-OpusBudgetUsd 10`、`-TimeoutMin 60`。

### Phase 1：三方并行盲开（Blind Opening）
1. **立即异步启动 GPT + Opus 并行 Round 1**（在 `run_command` 中设 `WaitMsBeforeAsync: 5000`、`NotificationTimeoutSeconds: 1200`，让系统完成后自动唤醒，**不要轮询**）：
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" open -Session "<session_dir>"
   ```
2. **就在等待后台通知的同一时间**，你（Gemini）亲自读原始文件/图件，按 `<session_dir>\r1_prompt_gemini.md` 的视角与格式，独立写出你自己的盲开意见并保存到 `<session_dir>\r1_gemini.md`！
   - 做到**真正三方并行**，且你写完 `r1_gemini.md` 时完全没见过 GPT 和 Opus 的结论。
3. 收到 `open` 完成通知后：
   - 若某一方超时或失败（另一方已成功），**不要重跑成功的一方**，修复原因后只重跑失败方：
     ```powershell
     powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" retry -Session "<session_dir>" -Member <gpt|opus> -Round 1
     ```
   - 分别读取 `<session_dir>\r1_gpt.md` 和 `<session_dir>\r1_opus.md`（并检查摘要里是否有 `cmds=0`、高 `denials` 等异常）。

### Phase 2：提炼分歧板 & 交叉质询（Round 2，可提前收口）
1. 对照 `r1_gemini.md`、`r1_gpt.md`、`r1_opus.md`，做两件事：
   - **初步核查事实**：把三方一致且经你确认无误的要点锁进「已锁定共识」；
   - **判断是否需要 Round 2**：若三方已经高度收敛、所有核心问题都有充分本地证据且无实质分歧，直接跳过 Round 2 进入 Phase 3（省时间省额度）。
2. 若存在实质分歧或单方发现的重大疑点：
   - 按 [templates/BOARD.md](./templates/BOARD.md) 在 `<session_dir>\board_r1.md` 写出结构化分歧板（编号 `D1, D2, ...`；若启用了 `-Anonymous`，正文严格只用 `Panelist A / B / C`）；
   - 异步运行 `rebut`（复用各自 session 并发续聊，省 token）：
     ```powershell
     powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" rebut `
       -Session "<session_dir>" `
       -Board "<session_dir>\board_r1.md"
     ```
   - 同步写出你自己的 `<session_dir>\r2_gemini.md`（对每条 `D1, D2, ...` 给出表态与本地证据）。
3. **硬停止条件（满足任一即止，防无限扯皮）**：
   - 核心分歧已通过本地证据收敛；
   - 达到 `MaxRounds`（默认 2 轮，最多 3 轮）；
   - 剩余分歧本质是**用户主观取舍**（投稿策略、工作量权衡、风格偏好）。

### Phase 3：本地核实、裁决落盘与汇报交付
1. 读完 `<session_dir>\r2_gpt.md` 与 `<session_dir>\r2_opus.md`。
2. **逐条核验争议点**：亲自打开涉及的文件、公式、表格或运行只读验证脚本，确认到底谁对、谁错、谁出现了幻觉。
3. 按 [templates/SUMMARY.md](./templates/SUMMARY.md) 将完整裁决纪要写入 `<session_dir>\council_summary.md`。
4. 向用户输出**精炼的结构化汇报**：
   - 会议概览（`debate`/`panel`、轮数、模型强度）；
   - 一句话裁决结论与已核实的三方共识；
   - 核心分歧的本地核实结果（明确谁对谁错与证据位置）；
   - 需要用户拍板的决策点；
   - 参会模型耗时/用量与 `<session_dir>\council_summary.md` 链接。

---

## 5. 常用维护命令速查

- 查看最近会话列表：`council.ps1 status -List`
- 查看单场会话状态：`council.ps1 status -Session "<session_dir>"`
- 单方补跑失败轮次：`council.ps1 retry -Session "<session_dir>" -Member <gpt|opus> -Round <N>`
- 预留的 Claude Code 发起接口说明：见 [references/claude-chair-interface.md](./references/claude-chair-interface.md)。

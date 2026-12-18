---
name: tri-council
description: >-
  组织 GPT（本机 Codex CLI）、Claude Opus（本机 Claude Code CLI）与 Gemini（Antigravity）三方同台讨论的圆桌协同工作流。
  支持三种模式（发起时必须由用户明确指定）：
  (1) debate（平等圆桌，三方同题独立盲开 + 分歧板交叉质询）；
  (2) panel（分工互补，GPT 专攻数学/代码与硬漏洞、Opus 专攻结构叙事/科研严谨性与系统风险、Gemini 专攻多模态图件/长上下文与跨文件一致性，再交叉质询）；
  (3) inquiry（质询模式，由用户指定某一方提供材料，向另外两方同步提交后由另两方互不可见地做出独立判断，最后由提出质询的 AI 核实并总结）。
  全程走本机订阅 CLI（零额外 API 费用）、默认只读不改文件、并发防锚定、最终由主持人逐条核实本地证据后裁决。
  当用户说「让 GPT、Opus、Gemini 讨论/辩论/评一下」「开个三方圆桌」「tri-council」「开个 debate / panel / inquiry」「发起质询」「让 XX 提供材料给另外两个判断」「检查三方讨论环境」时使用。
---

# Tri-Council：GPT + Opus + Gemini 三方圆桌讨论 (`tri-council`)

本技能脚本位于与本 `SKILL.md` 同级的 `scripts\council.ps1`（常规安装路径 `$HOME\.agents\skills\tri-council\scripts\council.ps1`；若以插件方式安装，以本 `SKILL.md` 所在目录为准）。
当前以 **Antigravity（Gemini 任主持人，`-Chair gemini`）** 为主入口；同时在 `scripts\council.ps1` 与 [references/claude-chair-interface.md](./references/claude-chair-interface.md) 中完整预留了 **Claude Code（Opus 任主持人，`-Chair opus`）** 发起接口。

---

## 1. 发起前的必填确认（铁律，严禁自行默认）

每次发起新的三方讨论前，**必须确认以下必填项**；只要用户在本轮对话里还没明说，就在动手前用一句简短清晰的话一次问完（不要反复追问）：

1. **讨论模式（`-Mode`，脚本强制必填）**：必须由用户明确选择以下三种之一：
   - **`debate`（平等圆桌）**：三方同题独立盲开，再针对分歧板交叉质询（适合理论推导、实验方案设计、审稿意见回复、论文立意争论）；
   - **`panel`（分工互补）**：按强项分配专属审视视角——**GPT** 专攻数学/代码逻辑与硬漏洞、**Opus** 专攻结构叙事/科研严谨性与系统风险、**Gemini** 专攻多模态图件/长上下文与跨文件一致性，再交叉质询；
   - **`inquiry`（质询模式）**：用户指定谁提供材料，发给另外两个 AI 互不可见地做独立判断，最后由提出质询的 AI（当前即主持人 Gemini）本地核实并总结。
2. **仅 `inquiry` 模式必填：材料提供方（`-Presenter`，脚本强制必填）**：
   - 必须由用户指定 **`gemini`**、**`gpt`** 或 **`opus`** 之一来整理并提供待质询材料。
3. **Opus 思考强度（`-OpusEffort`，脚本强制必填）**：
   - 沿用 `opus-worker` 规矩，必须由用户指定 **`xhigh`** 或 **`max`**（本对话内已指定则沿用，未指定就与模式/提供方一起问）。

其余参数可采用安全默认值（用户若另有要求则照做）：
- **GPT 后端与强度**：固定走**本机 Codex CLI**（`gpt.ps1`），默认 `gpt-6.2-sol` + `xhigh`（严禁默认用 `ultra`）；
- **轮数上限**：`debate` / `panel` 默认 `MaxRounds = 2`（盲开 + 质询，最多 3）；`inquiry` 默认 1 轮独立判断后直接总结（若发现重大争议可再选跑 `rebut` 追问）；
- **标签方式**：默认具名（`Gemini / GPT / Opus`）；用户说「匿名 / 盲评」时加 `-Anonymous`（映射为 `Panelist A / B / C`）；
- **读写权限**：全程**只读**，三方只讨论不改源码；定案后再由用户决定谁去执行修改。

---

## 2. 角色分工与核心铁律

- **主持人 / 质询发起与总结方（你，Antigravity / Gemini）**：负责写共享 `BRIEF.md`、调度 `council.ps1`、遵守盲写规则（未读外部回复前先落盘自己的意见）、**逐条回到本地原始文件核实争议点**，并产出最终裁决/质询总结汇报。
- **外部参会专家（并行、只读、零额外 API 费用）**：
  - **GPT**：通过本机 `gpt.ps1` 调用 Codex CLI（ChatGPT 订阅）；
  - **Opus**：通过本机 `opus.ps1` 调用 Claude Code CLI（Claude 订阅）。
- **核心防幻觉与防从众铁律**：
  1. **真独立**：`debate` / `panel` 的 Round 1 以及 `inquiry` 的 Stage 2 独立判断中，你必须在**阅读其他评审输出之前**先写完并落盘自己的 `r1_gemini.md`。
  2. **材料与外部回复都不是事实**：无论是被质询方提交的 `dossier_<presenter>.md`，还是外部 AI 的判断与数字，都必须回到本地文件核实，严禁盲从。
  3. **隐私与隔离检查**：外发前核对当前工作区 `AGENTS.md` 与用户约束；严禁包含 `.env`、密钥、凭据或课题封存测试集/真值数据，并在 `BRIEF.md`「禁止读取」一节明示。

---

## 3. 环境检查（首次使用或报错时先跑）

脚本入口（默认 `$HOME\.agents\skills\tri-council\scripts\council.ps1`）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" doctor -Chair gemini
```

- 如需连同预留的 Claude 发起接口（`gemini.py`）一起体检，加 `-All`；需要真实冒烟调用加 `-Live`。
- 若 `opus` 报未登录，将脚本打印的 `claude.exe auth login --claudeai` 命令原样转告用户，请用户在自己终端完成登录，切勿绕过。

---

## 4A. 执行流程：`debate` 与 `panel` 模式

### Phase 0：准备共享议题包（`BRIEF.md`）并初始化会话
1. 参考 [templates/BRIEF.md](./templates/BRIEF.md) 写一份中立、可验证的 `BRIEF.md`（不硬塞待验证期望值）。
2. 执行 `init` 建立会话目录（默认 `%USERPROFILE%\.gemini\tri-council\sessions\<时间>_<mode>_<Name>\`）：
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

### Phase 1：三方并行盲开
1. 异步启动 GPT + Opus 并行 Round 1（`WaitMsBeforeAsync: 5000`、`NotificationTimeoutSeconds: 1200`，禁止轮询）：
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" open -Session "<session_dir>"
   ```
2. **等待后台通知的同时**，你（Gemini）按 `<session_dir>\r1_prompt_gemini.md` 独立写出 `<session_dir>\r1_gemini.md`（未读外部回复前完成）。
3. 收到通知后读取 `r1_gpt.md` 和 `r1_opus.md`（若单方失败，仅用 `retry -Member <gpt|opus> -Round 1` 补跑）。

### Phase 2：分歧板 & 交叉质询（可提前收口）
1. 若三方已高度收敛且证据核实无误，直接跳到 Phase 3。
2. 否则按 [templates/BOARD.md](./templates/BOARD.md) 写 `<session_dir>\board_r1.md`，异步运行 `rebut`（并发续聊）并同步写 `r2_gemini.md`：
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" rebut `
     -Session "<session_dir>" `
     -Board "<session_dir>\board_r1.md"
   ```
3. 满足任一硬停止条件即止：分歧收敛 / 达到 `MaxRounds` / 剩余分歧属用户主观取舍。

### Phase 3：本地核实、裁决落盘与汇报
- 逐条回本地文件核验争议点，按 [templates/SUMMARY.md](./templates/SUMMARY.md) 写 `<session_dir>\council_summary.md` 并向用户精炼汇报。

---

## 4B. 执行流程：`inquiry`（质询模式）

> 流程：**指定一方提交材料（`dossier_<presenter>.md`） → 另两方互不可见做独立判断（`r1_<judge1>.md`、`r1_<judge2>.md`） → 提出质询的 AI（主持人）本地核实并做最终总结（`council_summary.md`）**。

### Step 0：初始化质询会话
写好 `BRIEF.md`（说明质询议题、背景文件与核查重点）并执行 `init`：
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" init `
  -Chair gemini `
  -Mode inquiry `
  -Presenter <gemini|gpt|opus> `
  -OpusEffort <xhigh|max> `
  -Brief "<brief_draft.md>" `
  -Name "<ascii_slug>" `
  -Project "<项目根目录>" `
  -Transcript "<Artifact Directory Path>\.system_generated\logs\transcript.jsonl"
```
- 若材料已经写好为现成文件，可直接附加 `-Dossier "<existing_dossier.md>"`。

### Step 1：材料提供方整理并提交材料（`dossier_<presenter>.md`）
- **情况 A：用户指定 `gemini` 提供材料（`-Presenter gemini`）**
  - 你（Gemini）对照 `<session_dir>\dossier_prompt_gemini.md` 与本地原始文件，认真整理材料包并写入 `<session_dir>\dossier_gemini.md`（如实披露证据路径、假设、薄弱点和待核查问题 `Q1, Q2, ...`）。
- **情况 B：用户指定 `gpt` 或 `opus` 提供材料（`-Presenter gpt` 或 `-Presenter opus`）**
  - 异步运行 `present`（`WaitMsBeforeAsync: 5000`、`NotificationTimeoutSeconds: 1200`），让指定外部 AI 先整理提交材料包：
    ```powershell
    powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" present -Session "<session_dir>"
    ```
  - 完成后产物自动落盘至 `<session_dir>\dossier_<presenter>.md`，且脚本自动为另外两个 AI 渲染好独立评审提示词 `r1_prompt_<judge>.md`。（若失败可用 `retry -Session "<session_dir>" -Member <presenter> -Round 0` 补跑。）

### Step 2：向另外两个 AI 提供材料并做独立判断（双盲、并行）
- **情况 A（`-Presenter gemini` → 另两方为 `gpt` + `opus`）**：
  - 异步运行 `judge`，脚本**并发**把 `dossier_gemini.md` 提供给 **GPT** 和 **Opus**，两者互不可见做出独立判断，产出 `r1_gpt.md` 与 `r1_opus.md`：
    ```powershell
    powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" judge -Session "<session_dir>"
    ```
- **情况 B（`-Presenter gpt` 或 `-Presenter opus` → 另两方为 `gemini` + 另一外部 AI）**：
  1. 先异步运行 `judge` 拉起另一家外部 AI（例如 Presenter 是 GPT 时拉起 Opus；Presenter 是 Opus 时拉起 GPT）：
     ```powershell
     powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME\.agents\skills\tri-council\scripts\council.ps1" judge -Session "<session_dir>"
     ```
  2. **就在等待外部 AI 完成的同时**，你（Gemini）在不看对方输出的前提下，独立阅读 `<session_dir>\dossier_<presenter>.md` 与本地原始文件，按 `<session_dir>\r1_prompt_gemini.md` 写出你自己的独立判断并保存到 `<session_dir>\r1_gemini.md`！

### Step 3：提出质询的 AI（主持人）核实并做最终总结
1. 读取全部两份独立判断（`r1_<judge1>.md`、`r1_<judge2>.md`）以及原始材料包 `dossier_<presenter>.md`。
2. **逐条本地核实**：对照原始代码/数据/论文文件核验两位评审指出的每一条 `critical` / `major` 缺陷，区分：
   - 两位独立评审**共同命中**的高置信度问题；
   - 仅单方发现、经核实成立的关键盲区；
   - 两位评审意见相反的分歧点（由你本地核验判定谁对谁错）；
   - 被证伪的误判或幻觉。
3. *(可选)* 若用户明确希望让材料提供方针对质询意见做一轮答辩或二次复核，可整理 `board_r1.md` 后运行 `council.ps1 rebut -Session "<session_dir>" -Board "<session_dir>\board_r1.md"`。
4. 按 [templates/SUMMARY.md](./templates/SUMMARY.md) 将最终质询总结写入 `<session_dir>\council_summary.md`，向用户输出精炼汇报（材料方结论、两位独立评审的裁断对比、本地核实后的最终结论、必改缺陷与待用户拍板项、档案链接）。

---

## 5. 常用维护命令速查

- 查看最近会话列表：`council.ps1 status -List`
- 查看单场会话状态：`council.ps1 status -Session "<session_dir>"`
- 单方补跑失败轮次：`council.ps1 retry -Session "<session_dir>" -Member <gpt|opus> -Round <N>`（`inquiry` 材料阶段补跑用 `-Round 0`）
- 预留的 Claude Code 发起接口说明：见 [references/claude-chair-interface.md](./references/claude-chair-interface.md)。

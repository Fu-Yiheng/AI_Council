# Claude Code 发起接口规范（`-Chair opus` 预留契约）

本技能当前以 **Antigravity（Gemini 任主持人，`-Chair gemini`）** 为主战场，同时在脚本层、目录结构与提示词层已经为 **Claude Code（Opus 任主持人，`-Chair opus`）** 预留了完整、一致的接入契约，完整支持 `debate`、`panel` 和 `inquiry` 三种模式。

## 1. 同一套内核，只换主持人与外部适配对

| 维度 | Antigravity 发起（当前主用） | Claude Code 发起（已预留接口） |
|---|---|---|
| `-Chair` 参数 | `gemini`（默认） | `opus` |
| 主持人自写文件 | `rN_gemini.md`（或 `dossier_gemini.md`） | `rN_opus.md`（或 `dossier_opus.md`） |
| 并行外部 Worker 1 | `gpt`（本地 `gpt.ps1` / Codex CLI） | `gpt`（本地 `gpt.ps1` / Codex CLI） |
| 并行外部 Worker 2 | `opus`（本地 `opus.ps1` / `claude.exe`） | `gemini`（本地 `gemini.py` / `agy.exe`） |
| 必填发起参数 | `-Mode debate\|panel\|inquiry`（`inquiry` 另需 `-Presenter`；默认 GPT `gpt-6.3-astra`/`high`，Opus `claude-opus-5-5`/`xhigh`） | `-Mode debate\|panel\|inquiry`（`inquiry` 另需 `-Presenter`；默认 GPT `gpt-6.3-astra`/`high`，可选 `-GeminiModel`） |
| 会话档案格式 | `state.json` + `dossier_*.md` + `rN_{gemini,gpt,opus}.md` + `board_rN.md` + `council_summary.md` | **完全一致** |

## 2. `council.ps1` 已实现的 `-Chair opus` 命令签名

```powershell
# 1. 环境自检（检查 gpt.ps1 + gemini.py）
powershell -NoProfile -ExecutionPolicy Bypass -File "<tri-council>\scripts\council.ps1" doctor -Chair opus

# 2A. debate / panel 模式（并发调本地 GPT + Gemini；Opus 自己同步写 r1_opus.md）
powershell -NoProfile -ExecutionPolicy Bypass -File "<tri-council>\scripts\council.ps1" open `
  -Chair opus `
  -Mode debate `
  -Brief "<BRIEF.md>" `
  -Name "<slug>" `
  -Project "<项目目录>" `
  -Attach "<文件1;文件2>" `
  -GptModel gpt-6.3-astra -GptEffort high `
  -GeminiModel gemini-4-neon-xhigh

# 2B. inquiry（质询）模式：例如指定 GPT 提供材料，Opus 与 Gemini 独立判断，Opus 最终总结
powershell -NoProfile -ExecutionPolicy Bypass -File "<tri-council>\scripts\council.ps1" init `
  -Chair opus -Mode inquiry -Presenter gpt -Brief "<BRIEF.md>" -Name "<slug>" -Project "<项目目录>" -Attach "<文件1;文件2>"
powershell -NoProfile -ExecutionPolicy Bypass -File "<tri-council>\scripts\council.ps1" present -Session "<session_dir>"
powershell -NoProfile -ExecutionPolicy Bypass -File "<tri-council>\scripts\council.ps1" judge   -Session "<session_dir>"

# 3. 发起 Round 2 交叉质询（并发续聊 GPT + Gemini）
powershell -NoProfile -ExecutionPolicy Bypass -File "<tri-council>\scripts\council.ps1" rebut `
  -Session "<session_dir>" `
  -Board "<session_dir>\board_r1.md" `
  -Attach "<可选新增需读文件>"
```

## 3. Claude 端接入时的关键注意事项

1. **`gemini.py` 的只读路径约束**：
   - `gemini-worker` 中 `agy` 的 `gw-reader` agent **只能按显式绝对路径读文件，不能列目录或 grep 搜索**。
   - 因此 `-Chair opus` 发起时，务必通过 `-Attach "<file1;file2>"` 把核心文件的绝对路径传给 `council.ps1`，`council.ps1` 会自动把 `-Attach`（以及 `inquiry` 模式的 `dossier_<presenter>.md`）转成 `gemini.py review --attach ...`。
2. **Python 路径解析**：
   - `council.ps1` 会依次读取 `TRI_COUNCIL_PYTHON`、`$HOME\.tri-council\config.json`、`$HOME\.gemini-worker\config.json` 与本地 venv/PATH 来启动 `gemini.py`，避免命中 WindowsApps 空壳 `python`。
3. **防止循环调用**：
   - 当 Claude Code 作为主持人调用 `gpt` 与 `gemini` 时，`council.ps1` 通过 `--ignore-user-config`（GPT）与 `gw-reader`（Gemini）保证外部 worker 不会反向调用 Claude。
4. **后续如何在 Claude Code 侧启用**：
   - 只需在 `$HOME\.claude\skills\tri-council\` 放一份面向 Claude Code 的薄壳 `SKILL.md`（指向同一套 `scripts/council.ps1`、默认 `-Chair opus`），无需重写调度逻辑或模板。

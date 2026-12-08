<#
.SYNOPSIS
    给一个项目目录初始化 fact 记忆（fact/ + _TEMPLATE.md + AGENTS.md 约定段）。

.DESCRIPTION
    幂等：已有的文件不会覆盖（除非 -Force）。
    AGENTS.md 里如果已经有 fact 约定段，就跳过，不会重复追加。

.EXAMPLE
    fact-init                     # 在当前目录初始化
    fact-init D:\hermes\newproj   # 指定目录
    fact-init . -Force            # 强制重写 _TEMPLATE.md
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Path = '.',
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$enc = New-Object System.Text.UTF8Encoding($false)

function Write-Utf8([string]$p, [string]$t) { [IO.File]::WriteAllText($p, $t, $enc) }

if (-not (Test-Path $Path)) { throw "目录不存在: $Path" }
$root = (Resolve-Path $Path).Path
$factDir = Join-Path $root 'fact'
$created = New-Object System.Collections.Generic.List[string]
$skipped = New-Object System.Collections.Generic.List[string]

# ---------------------------------------------------------------- 1. fact/
if (-not (Test-Path $factDir)) {
    New-Item -ItemType Directory -Path $factDir | Out-Null
    $created.Add('fact/')
}
else { $skipped.Add('fact/') }

# ---------------------------------------------------------------- 2. _TEMPLATE.md
$tplPath = Join-Path $factDir '_TEMPLATE.md'
$tplText = @'
---
summary: 一句话结论（哪里、什么现象、怎么办）
confidence: observed
detail: 一段话说清。触发条件是……。根因是……（不确定就写"未确认"）。正确做法是……。试过但不行：① ……；② ……
evidence: 一行。$ 命令 → 关键输出；$ 命令 → 关键输出
---

<!--
这是 ARTEX 的 fact 格式：只有四个字段，没有正文段落。

复制本文件到 fact/ 下，改名成 <x|q|v>-<英文短横线主题>.md，然后填这四个字段。

  summary     一句话总结（哪里、什么现象、怎么办）
  confidence  observed = 亲眼看到 / 亲手跑到 | inferred = 推断、文档推测、只试过一次
  detail      一段连续文本：触发条件 → 根因 → 正确做法 → 试过但不行
  evidence    一行关键证据，用 ； 分隔多条命令。目的是"别人照这条能复核"

文件名前缀是判断，不在文件里：
  x-  封路：这条路已确认不通，手段已穷尽，evidence 扎实
  q-  存疑：试过但没确认，或只试过一次，允许再复核一次
  v-  可行：这样做能成

写入纪律（照抄 ARTEX 的 record_fact 规则）：
  1. 一次探索只写一条。多个观察汇总成一个结论包，不要一步一条。
  2. 只写增量。只印证已有结论、没新增的，不记。
  3. 只写真实看到的。evidence 要能让别人复核。
  4. 否定结论要先当观察，标 inferred；写成"我试了什么、看到什么、看起来不通"，
     不要一上来就写"这条路绝对不行"。

升级路径：试过一次不通 → q-；换办法仍不通或证据已扎实 → 改名 x-，并把第二次的手段写进 detail。
-->
'@
if (-not (Test-Path $tplPath) -or $Force) {
    Write-Utf8 $tplPath $tplText
    $created.Add('fact/_TEMPLATE.md')
}
else { $skipped.Add('fact/_TEMPLATE.md') }

# ---------------------------------------------------------------- 3. AGENTS.md
$agentsPath = Join-Path $root 'AGENTS.md'
$section = @'

## 项目记忆：`fact/`

**开工前先 `ls fact/`**，按文件名前缀判断：

| 前缀 | 含义 | 怎么处理 |
|---|---|---|
| `x-` | 封路，已确认不通 | **别再试**，需要细节就打开看 `evidence` |
| `q-` | 存疑，试过但没确认 | 允许再复核**一次** |
| `v-` | 可行，这样做能成 | 照着做 |

前缀是**判断**，文件内容是**观察**。观察必须真，判断可以改（改判断 = 改文件名）。

**要写新 fact 时**先读 `fact/_TEMPLATE.md`。

### 怎么读（分三层，别每次都全读）

```powershell
# 第一层：有哪些、哪条是死路 —— 只读文件名，不读内容
ls fact/

# 第二层：所有结论的一句话 —— 只读 summary + confidence
Select-String -Path fact\*.md -Pattern '^(summary|confidence):' | ForEach-Object { $_.Line }

# 第三层：真要复核某一条 —— 才读全文
type fact\<某个文件>.md
```

每次都全读等于浪费 summary 这个字段。

### 文件格式（严格对齐 ARTEX 的四个字段，无正文段落）

```markdown
---
summary: 一句话结论（哪里、什么现象、怎么办）
confidence: observed        # observed = 亲眼看到 | inferred = 推断、只试过一次
detail: 一段话。触发条件是……。根因是……。正确做法是……。试过但不行：① ……；② ……
evidence: 一行。$ 命令 → 关键输出；$ 命令 → 关键输出
---
```

就这四个字段。不加 `tried`、不加 `created`、不写正文段落。

### 什么时候写（项目 fact 的唯一触发）

给用户最终回复之前自检一句：**这一轮有没有跑失败的命令？有没有排查超过 2 轮？有没有被用户纠正做法？**

有 → 先落一条 fact，再回复。

⚠️ **这类结论不要写进全局 `am` 记忆。** `add` 技能只收跨项目通用的东西（工具链、系统、机器环境的坑）。
只对本项目成立的结论一律进 `fact/`。判据：**换一个项目还成立吗？犹豫就是不成立。**

### 两条硬规矩

1. **判断写在前缀上。** 试过一次不通 → `q-`；换个办法仍不通、或证据已经扎实 → 改名 `x-`。不记次数，看证据强度。
2. **只有 `confidence: observed` 且手段已穷尽的才能标 `x-`。** 推断、只试一次、凭印象的只能是 `q-`。误杀活路比重复踩更亏。
'@

$markerRe = '(?m)^##\s*(项目记忆|本项目的 fact)：`fact/`'
if (-not (Test-Path $agentsPath)) {
    Write-Utf8 $agentsPath ("# 项目工作约定`n" + $section + "`n")
    $created.Add('AGENTS.md')
}
else {
    $existing = [IO.File]::ReadAllText($agentsPath, [Text.Encoding]::UTF8)
    if ($existing -match $markerRe) {
        $skipped.Add('AGENTS.md（已有 fact 约定段）')
    }
    else {
        Write-Utf8 $agentsPath ($existing.TrimEnd() + "`n" + $section + "`n")
        $created.Add('AGENTS.md（追加约定段）')
    }
}

# ---------------------------------------------------------------- 4. 报告
Write-Host ""
Write-Host "fact-init -> $root" -ForegroundColor Cyan
foreach ($c in $created) { Write-Host "  + $c" -ForegroundColor Green }
foreach ($s in $skipped) { Write-Host "  = $s (已存在，跳过)" -ForegroundColor DarkGray }

if (-not (Test-Path (Join-Path $root '.git'))) {
    Write-Host "  提示：这不是 git 仓库。fact/ 建议进 git 一起走。" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "下一步：开工前 ls fact/（现在还是空的，踩到第一个坑再落文件）" -ForegroundColor DarkCyan
if ($existing -notmatch 'AGENT-MEMORY:BEGIN') {
    Write-Host "       需要全局记忆指引就再跑：am install -repo `"$root`"" -ForegroundColor DarkGray
}

---
name: add
description: "把值得全局共享的内容写进全局记忆库（~/.agents/memory，全机所有 agent 可见）。进全局满足任一：① 过 Write Gate 五问（中文）任一条为是；② 这台电脑的环境配置（工具路径、PowerShell/Node 版本、系统/命令怪癖）自动记录；③ 用户明确要求进全局（-user-request）。只对单个项目成立且不过五问的结论写项目 fact/。"
user-invocable: true
summary: 把跨项目通用结论写进全局记忆库；项目专属结论写项目 fact/
confidence: observed
detail: 加载即判定 Write Gate 五问或环境配置事实，am add 必须带 -source；项目结论写 fact/pending-*.md 由 am review 晋升
evidence: memory/bin/am.mjs；memory/BRIEF.md
---

# add — 写全局记忆库

记忆库根 `%USERPROFILE%\.agents\memory`，CLI 是 `am`；项目事实在 `<project>/fact/`，CLI 是 `fact.ps1`。

## 0. 准入规则（硬规则）

进全局库满足**任一**即可：

1. **过 Write Gate 五问**（任一条为「是」）：
   - 会改变下次行为吗？（偏好、边界、做法模式）
   - 是不是别人正依赖的承诺？（截止时间、交付物、后续事项）
   - 是不是值得记住理由的决策？（为什么选 X 不选 Y）
   - 是不是以后还会再出现的稳定事实？（不会明天就变）
   - 你是不是明确说过「记住这个」？
   五条都否 → 不写全局。
2. **这台电脑的环境配置自动记录**：工具路径、PowerShell/Node 等版本、系统/命令怪癖——发现即写全局，不用先问用户（`-source "env: ..."`）。
3. **用户明确要求进全局的条目**：加 `-user-request`，跳过五问与项目路径/STATUS 限制（密钥仍自动脱敏，来源缺失时自动记 `user request`）。

通用硬规则：
- `-source "<where>"` 必填（来源：命令、文件、会话依据）；默认只收 `observed`，`-user-request` 才允许 `inferred`。
- 写入前自动脱敏：密钥/token/密码/邮箱/内网 IP → `<REDACTED:*>`，`<private>` 段直接丢弃。
- 登记过的项目路径、STATUS 形状文本（doing/next/blocked）→ 拒收；`-user-request` 放行。
- 项目 `fact/`：`pending-*.md` 由 `am review` 自动晋升 observed+完整+通过检查的条目并归档 `fact/.promoted/`；只在单个项目成立的结论写 x-/q-/v- 留本地。

## 1. 写前查重

```powershell
am search "<关键错误片段或标题关键词>"
```

命中且结论仍成立 → 不新增（照做后 `am used <id>`）；过时 → 新增并带 `-supersedes <旧 id>`；同主题多条 → `am merge "<标题>" --ids id1,id2 ...`。

## 2. 写全局条目

```powershell
am add <lesson|decision|fact|howto|deadend> "<一句话标题，说清现象/结论>" `
  -symptom "能搜到的真实报错/现象" `
  -trigger "什么条件下出现" `
  -root "根因或决策理由" `
  -fix "正确做法，可直接照做" `
  -verify "怎么确认：具体命令与预期输出" `
  -failed "试过不行的方法，一条一行" `
  -rejected "否决掉的选项及理由" `
  -tags a,b,c `
  -source "命令/路径/会话依据"
```

铁律：
1. `-failed` / `-rejected` 写清为什么别的路不行，否则下个会话会重走。
2. `-symptom` 抄真实报错原文，不翻译、不抽象。
3. `-root` 写根因不写现象。
4. 环境配置类（路径/版本）用 `type=fact`，发现即可自动写。
5. 用户明确要求进全局、但不过五问或带项目路径/STATUS 的，加 `-user-request`。

## 3. 写项目结论

```powershell
fact new <slug>
```

填 `fact/_TEMPLATE.md` 四字段（summary / confidence / detail / evidence；规则看 `fact/_spec.json`），`fact check` ERR=0。待审草稿 `pending-<slug>.md` 由 `am review` 自动晋升；长期留本地用 `x-`/`q-`/`v-`。

## 4. 写完自检

```powershell
am stats
am search "<刚写的标题关键词>" --limit 1
am doctor
fact check
```

## 5. 收尾

- 会话结束 → 覆盖写项目 `fact/STATUS.md`（doing/next/blocked）→ `am handoff -note "..." -failed "..." -next "..."`。
- 只追加不改历史：结论变了新增并 `-supersedes`。
- 一次会话通常 1–3 条真正有价值，超了就是标准太低。
---
summary: 安全测试 skill：单入口结构
confidence: observed
detail: skill 根（~/.agents/skills，rank 500，全局所有会话可见）里安全测试只留两个入口，其余 101 个专题不注册：
evidence: README-hackskills.md
---

# 安全测试 skill：单入口结构

skill 根（`~/.agents/skills`，rank 500，全局所有会话可见）里安全测试只留**两个入口**，其余 101 个专题不注册：

| skill 名 | 作用 | 挂载 |
|---|---|---|
| `hack` | P0 路由入口：判阶段 → 按信号分流到专题 | junction → `D:\hermes\work2\skills\hack` |
| `web-pentest` | 流程编排：静态审计 → 最小探测 → 流量 → 五份交付文档 | junction → `D:\hermes\work2\web-pentest` |

专题库（101 个手法文档）留在源目录、**不进 skill 目录**：`D:\hermes\work2\skills\<topic>\`。

## 怎么用

```
skill("hack")                                        # 或 /hack —— 拿路由表
read D:\hermes\work2\skills\sqli-sql-injection\SKILL.md          # 按路由表跳专题
read D:\hermes\work2\skills\sqli-sql-injection\SQLMAP_ADVANCED.md # 再读 companion
skill("web-pentest")                                 # 或 /web-pentest —— 走流程
```

关键差别：专题文档**不再能用 `skill` 工具加载**（不在注册表里），一律用 `read` 读绝对路径。`hack` 的 Core Skill Map 已全部改写为绝对路径（30 条，0 失效），照表读即可。

## 其它相关技能包：已归一，不单独注册

`D:\hermes\work2` 下还有四个体量不小的安全包，全部**故意不注册为 skill**（两个本身就是嵌套结构，DSH 也不会扫描），统一从上面两个入口按绝对路径 read：

| 包 | 路径 | 规模 |
|---|---|---|
| SRC 挖洞 + 白盒 0day | `D:\hermes\work2\clown-src-6k-skill\skills\skill\SKILL.md` | 主文件 + `知识库\` **49 篇**（401-403、authbypass、cache-poisoning、cloud-ide-codex-rce-chain…） |
| Android 加固静态还原 | `D:\hermes\work2\360加固静态解密还原\android-packer-static-recovery\SKILL.md` | 主文件 + `references\` 三篇必读 + 一键脚本 + 校验清单，共 148 文件 |
| 逆向教学 | `D:\hermes\work2\教学文档\教学\` | **40 篇**阶梯教程（二进制识别 → Ghidra → 关键函数 → 反编译加密函数 → 逆向 API 通信） |
| 语料与样本 | `D:\hermes\work2\prompt\*.jsonl`、`cap\`、`tencent_captcha_protocol\` | 7 份目标抓包语料（最大 13.6MB）、43 个验证码样本、腾讯验证码协议脚本 |

**统一索引**：`D:\hermes\work2\SECURITY_KB.md`（101 篇专题全表 + 上述四块资产的绝对路径与用途）。`hack` 与 `web-pentest` 的 SKILL.md 都已加指针指向它。

触发示例：

```
skill("hack") → 读 D:\hermes\work2\clown-src-6k-skill\skills\skill\SKILL.md   # 挖 SRC / 白盒审计
skill("hack") → 读 D:\hermes\work2\360加固静态解密还原\android-packer-static-recovery\SKILL.md  # APK 加固还原
```

## 源目录布局

```
D:\hermes\work2\
├── skills\
│   ├── hack\                     ← 唯一注册的专题入口
│   └── <101 个 topic>\            ← 不注册，走 read 绝对路径
└── web-pentest\                  ← 唯一注册的流程入口
    ├── SKILL.md / README.md
    ├── agents\ (8 个角色)
    ├── references\ (16 篇规范)
    ├── templates\ (7 个输出模板)
    └── tools\ (extract_page_js.py / archive_business_js.py)
```

## 目录成本

skill 根当前 **12 条**（hack、web-pentest + 10 个原有本机 skill），catalog ≈ 3.0k 字符 ≈ 0.9k tokens/会话。相比注册 113 条时的 ~7.5k tokens 省掉约 88%。

## 恢复某个专题为独立 skill

```powershell
New-Item -ItemType Junction -Path "$env:USERPROFILE\.agents\skills\xss-cross-site-scripting" -Target 'D:\hermes\work2\skills\xss-cross-site-scripting'
```

批量恢复全部 101 个：

```powershell
Get-ChildItem D:\hermes\work2\skills -Directory |
  Where-Object { $_.Name -ne 'hack' } |
  ForEach-Object { New-Item -ItemType Junction -Path "$env:USERPROFILE\.agents\skills\$($_.Name)" -Target $_.FullName }
```

## 移除入口

```powershell
Get-ChildItem "$env:USERPROFILE\.agents\skills" -Directory |
  Where-Object { $_.LinkType -and $_.Target -like 'D:\hermes\work2\*' } |
  ForEach-Object { [System.IO.Directory]::Delete($_.FullName) }
```

只删链接，源资产不动。`.dsh/skills`(100) 与 `<project>/.agents/skills`(200) 层若出现同名 skill，会静默顶替本层。

## 本机差异

- `python3` 不可用（商店 0 字节存根），用 `python`（`D:\tools\miniconda\envs\3-10\python.exe`）。
- `web-pentest` 工具名映射：`Task`→`subagent`/`subagent_fork`、`Bash`→`pwsh`，其余同名。

---
summary: 全局记忆索引（按类型列 id、标题、标签、命中数）
confidence: observed
detail: 由 am index 从 entries/*.md 生成，勿手改；详情用 am search / am show。
evidence: am index 自动生成
---

# Agent Memory Index

entries: 15 | generated: 2026-12-29T09:14:26Z | machine: %COMPUTERNAME% | root: %USERPROFILE%\.agents\memory

## lesson (13)
- L-20261225-101535-2baa | cbm 建图 abort 的真因是项目根 .cbmignore 没覆盖"运行时自己写"的目录，不是 async 的锅；本机 13 个项目只有 2 个有该文件且是互相复制的 [superseded -> L-20261229-145233-2c4e,L-20261229-145233-1dee,L-20261229-145234-781d] | #cbm,index,hygiene
- L-20261225-101535-cc46 | cbm MCP 工具 schema：5199 → scout 2371 tok | #cbm,tool,schema
- L-20261228-092702-273d | pws.ps1 搜索层：Bing cn/Baidu 结构化结果 + 去重分级 [hit:1] | #pwc,web,search
- L-20261228-112041-5f43 | 外部取证流：AGENTS 路由 + 双 SKILL 描述自动触发 | #research,workflow
- L-20261229-114110-3e7e | Blender 5.3 无头建模的五个坑：OIDN 降噪在 CPU 上 OOM、metaball 熔合过度、SMOOTH 强平滑会吃掉细腿、primitive_cone 宽端在 -Z、AgX 会把产品色去饱和 [superseded -> L-20261229-145234-9637,L-20261229-145234-bcca,L-20261229-145234-cc1d] | #blender,headless,pipeline
- L-20261229-145233-1dee | sqlite WAL 1.7GB → checkpoint(TRUNCATE) | #cbm,sqlite,wal
- L-20261229-145233-2c4e | cbm 建图 abort：.cbmignore 漏运行时目录 → 补清单 | #cbm,index,hygiene
- L-20261229-145234-781d | cbm auto_watch 只跟当前会话项目，其余只是快照 | #cbm,watch
- L-20261229-145234-9637 | Blender 建模：metaball/SMOOTH/cone/bevel/发壳 | #blender,modeling,mesh
- L-20261229-145234-bcca | Blender 无头渲染：OIDN CPU OOM；透明地面污染 alpha | #blender,render,cycles
- L-20261229-145234-cc1d | Blender 配色：AgX 去饱和 → Standard+look=None | #blender,color,agx
- L-20261229-145446-43e9 | github-search 降输出：台账去首词兜底、命中截 120 字 | #github,search,output
- L-20261229-145446-d572 | github-search 陌生领域：in:name≤2 词 | #github,search,patch

## fact (2)
- F-20261228-153703-7e53 | pwc 扩展只驱动 ChromeShared，不带日常登录态 [hit:2] | #pwc,chrome,profile,login,cookie
- F-20261229-165717-d7e4 | PS7 JSON 时间转 DateTime；中文 ps1 需 BOM [hit:2] | #powershell,json,encoding,datetime

## how to use
- 命中报错先: am search "<错误片段>"；库里没有就 am add lesson 然后再动手。
- 条目在 entries/，一条一文件，append-only；跨机同步: am export / am import <file>。
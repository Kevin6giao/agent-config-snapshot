---
name: hack
description: >-
  Entry P0 primary router for HackSkills. Use when the task involves web
  application testing, API security assessment, recon, vulnerability triage,
  exploit path planning, or choosing the right next category skill before any
  deep topic skill.
summary: HackSkills P0 主路由：Web/API 安全测试任务先选下一层技能
confidence: observed
detail: 按任务类型路由到 web-pentest、reverse-engineer-anything 等深技能
evidence: 本 skill 正文
---

# HACKING SKILLS / HackSkills

## Overview

This is a top-level routing skill for **bug bounty, web security, API security, and authorized penetration testing**.

Its core role is not to replace all specialized techniques, but to help the agent:

1. First determine the testing phase (Recon / Validation / Privilege Escalation / Chain building)
2. Then select the correct vulnerability category
3. Avoid relying only on baseline model memory; prefer structured methodology
4. Prioritize boundary conditions AI often misses but that matter in real engagements

## Trust Model

- This knowledge base emphasizes content safety and auditability.
- Use this only within **authorized targets**, **legitimate research**, **defensive validation**, and **bug-bounty-approved rules**.
- Do not use these techniques for unauthorized attacks.

## When to Use This Skill

Use this skill first in the following scenarios:

- You just received a new bug bounty target and do not know where to start
- You need to decide whether to load XSS / SQLi / SSRF / IDOR / JWT / API tracks first
- You want the agent to perform Web/API security testing with a more stable methodology
- You need to route scattered findings to the right attack surface
- You want AI to miss fewer critical test points in security work

## Operating Model

### Step 1: Start with Recon and context validation

Collect first:

- Target type: classic web, REST API, mobile backend, admin panel, payment flow, file upload, GraphQL
- Identity and permission model: anonymous, regular user, admin, multi-tenant
- Input locations: URL, query parameters, JSON, headers, cookies, filenames, imported files, templates, reflection points
- Output locations: HTML, attributes, JS, PDF, email, logs, background tasks, mobile endpoints

### Step 2: Route by observed behavior

| Signal | Priority direction |
|---|---|
| Input reflects into HTML / JS | XSS / SSTI |
| Server actively fetches URL / hostname | SSRF |
| Accepts XML / Office / SVG | XXE |
| Path, filename, or download endpoint is controllable | Path Traversal / LFI |
| Many object IDs appear in APIs | IDOR / BOLA / BFLA |
| Login, reset password, 2FA, sessions | Auth Bypass / JWT / OAuth |
| Multi-step transactions, coupons, pricing, inventory | Business Logic |
| MongoDB / JSON query syntax exposure | NoSQL Injection |
| CLI tools, image processing, importers | Command Injection |
| HTTP parsing anomalies / front-back framing mismatch | Request Smuggling |
| Node.js JSON handling / controllable `__proto__` | Prototype Pollution |
| PHP weak comparison / 0e hash / loose conditions | Type Juggling |
| Repeated parameter names / WAF-app parsing mismatch | HTTP Parameter Pollution |
| One-time operations (coupon/inventory/reset) | Race Condition |
| XML/XSLT template processing | XSLT Injection |
| Accessible .git/.svn/.env paths | Insecure SCM |
| CSV/Excel export features | CSV Formula Injection |
| WebSocket protocol upgrades | WebSocket Security |
| Internal package names / supply-chain inventory | Dependency Confusion |

### Step 3: Use the most likely-hit testing order

1. Recon / Methodology
2. API Security / Auth / IDOR
3. XSS / SQLi / SSRF / SSTI / XXE
4. Business Logic / Race Condition
5. Chained exploits and privilege-escalation paths

## Core Skill Map

**专题库位置**：本 skill 是唯一注册到 DSH 的入口；102 个专题文档不挂在 skill 根里，全部位于 `D:\hermes\work2\skills\<topic>\`。下表是绝对路径，直接用 read 工具读取对应文件即可，不需要（也无法）用 `skill` 工具加载。

**完整资产索引**：`D:\hermes\work2\SECURITY_KB.md` —— 101 篇专题全表，外加 SRC 挖洞 + 白盒 0day 包（`clown-src-6k-skill\skills\skill\`，49 篇知识库）、Android 加固静态还原包（`360加固静态解密还原\android-packer-static-recovery\`）、逆向教学 40 篇（`教学文档\教学\`）、语料与样本（`prompt\*.jsonl`、`cap\`、`tencent_captcha_protocol\`）。这些包都**不单独注册 skill**，统一从这两个入口按绝对路径 read。

- [Recon and Methodology](D:/hermes/work2/skills/recon-and-methodology/SKILL.md)
- [XSS Cross Site Scripting](D:/hermes/work2/skills/xss-cross-site-scripting/SKILL.md)
- [SQLi SQL Injection](D:/hermes/work2/skills/sqli-sql-injection/SKILL.md)
- [SSRF Server Side Request Forgery](D:/hermes/work2/skills/ssrf-server-side-request-forgery/SKILL.md)
- [XXE XML External Entity](D:/hermes/work2/skills/xxe-xml-external-entity/SKILL.md)
- [SSTI Server Side Template Injection](D:/hermes/work2/skills/ssti-server-side-template-injection/SKILL.md)
- [IDOR Broken Object Authorization](D:/hermes/work2/skills/idor-broken-object-authorization/SKILL.md)
- [CMDi Command Injection](D:/hermes/work2/skills/cmdi-command-injection/SKILL.md)
- [Path Traversal LFI](D:/hermes/work2/skills/path-traversal-lfi/SKILL.md)
- [CSRF Cross Site Request Forgery](D:/hermes/work2/skills/csrf-cross-site-request-forgery/SKILL.md)
- [API Security Router](D:/hermes/work2/skills/api-sec/SKILL.md)
- [JWT OAuth Token Attacks](D:/hermes/work2/skills/jwt-oauth-token-attacks/SKILL.md)
- [OAuth OIDC Misconfiguration](D:/hermes/work2/skills/oauth-oidc-misconfiguration/SKILL.md)
- [CORS Cross Origin Misconfiguration](D:/hermes/work2/skills/cors-cross-origin-misconfiguration/SKILL.md)
- [SAML SSO Assertion Attacks](D:/hermes/work2/skills/saml-sso-assertion-attacks/SKILL.md)
- [Authentication Bypass](D:/hermes/work2/skills/authbypass-authentication-flaws/SKILL.md)
- [Business Logic Vulnerabilities](D:/hermes/work2/skills/business-logic-vulnerabilities/SKILL.md)
- [Upload Insecure Files](D:/hermes/work2/skills/upload-insecure-files/SKILL.md)
- [NoSQL Injection](D:/hermes/work2/skills/nosql-injection/SKILL.md)
- [Request Smuggling](D:/hermes/work2/skills/request-smuggling/SKILL.md)
- [Prototype Pollution](D:/hermes/work2/skills/prototype-pollution/SKILL.md)
- [Type Juggling (PHP)](D:/hermes/work2/skills/type-juggling/SKILL.md)
- [HTTP Parameter Pollution](D:/hermes/work2/skills/http-parameter-pollution/SKILL.md)
- [Race Condition](D:/hermes/work2/skills/race-condition/SKILL.md)
- [XSLT Injection](D:/hermes/work2/skills/xslt-injection/SKILL.md)
- [Insecure Source Code Management](D:/hermes/work2/skills/insecure-source-code-management/SKILL.md)
- [CSV Formula Injection](D:/hermes/work2/skills/csv-formula-injection/SKILL.md)
- [WebSocket Security](D:/hermes/work2/skills/websocket-security/SKILL.md)
- [Dependency Confusion](D:/hermes/work2/skills/dependency-confusion/SKILL.md)
- [Ghost Bits Cast Attack](D:/hermes/work2/skills/ghost-bits-cast-attack/SKILL.md)

Previously separate mini skills such as payload-selection and brute-selection were merged back into their main skills to avoid router overload and selection noise.

## High-Value Expert Intuitions

These are points many baseline models miss, but they are frequently effective in real bug bounty work:

1. **The same filtering logic is often reused across multiple pages**: if one point is bypassable, similar pages usually are too.
2. **Parameter names are an attack surface too**: WAFs often inspect values but not names.
3. **Second-order vulnerabilities are common**: safe at storage time does not mean safe when later read into a dangerous context.
4. **BOLA is fundamentally 'authenticated but unauthorized'**: replaying with account A/B switching is critical.
5. **Older API versions are most likely to miss patches**: fixing v2 does not mean v1 was retired.
6. **Business-logic vulnerabilities often bring highest impact**: scanners miss them and they persist longer.
7. **Race conditions should prioritize one-time actions**: coupon redemption, claims, resets, invites, trials, inventory deduction.
8. **For JWT attacks, check key and algorithm context first**: do not blindly spray payloads; verify `alg`, `kid`, JWKS, and key source first.

## Suggested Prompts

Use this skill as a router to make the agent clarify phase and goal first:

- "First, plan the testing route for this target using bug bounty methodology.
- "This is a REST API; prioritize BOLA, BFLA, Mass Assignment, and JWT angles.
- "This parameter triggers server-side requests; list key validation points from an SSRF perspective.
- "This feature is a payment/coupon/inventory flow; prioritize business logic and race-condition analysis.
- "I only see login and password-reset flows; analyze via Auth Bypass + OAuth/JWT + CSRF.

## Installation Notes

Recommended skill name:

- `hack`

Recommended search keywords:

- `HackSkills`
- `HACKING SKILLS`
- `bug bounty`
- `bug bounty hunter`

## Guidelines

- Prioritize routing by target type and observed behavior, not random payload enumeration.
- When payloads are needed, prefer quick-start / first-pass samples in the corresponding main skill instead of adding another intermediate router.
- Prioritize reusable filters, shared components, and cross-page reproduction paths.
- Confirm authentication, authorization, and version boundaries before deeper exploitation.
- Preserve explainable, auditable, reproducible testing processes.
- When full repository context is available, return to topic documents for finer exploitation details.

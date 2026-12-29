#!/usr/bin/env node
/**
 * am.mjs - Global Agent Memory CLI (cross-project / cross-agent / cross-machine)
 * Zero dependency. Node >= 18. ASCII-only source to stay encoding-safe on Windows.
 */
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { execFileSync } from 'node:child_process';

const HOME = process.env.USERPROFILE || os.homedir();

const ROOT = process.env.AM_ROOT ? path.resolve(process.env.AM_ROOT) : path.join(HOME, '.agents', 'memory');
const DIR_ENTRIES = path.join(ROOT, 'entries');
const DIR_STATE = path.join(ROOT, 'state');
const DIR_EXPORT = path.join(ROOT, 'export');
const DIR_SCRATCH = path.join(DIR_STATE, 'scratch');
const FILE_INDEX = path.join(ROOT, 'INDEX.md');
const FILE_MEMORY = path.join(ROOT, 'MEMORY.md');
const FILE_BRIEF = path.join(ROOT, 'BRIEF.md');
const FILE_USAGE = path.join(DIR_STATE, 'usage.json');
const FILE_CONFIG = path.join(DIR_STATE, 'config.json');
const FILE_SEARCHLOG = path.join(DIR_STATE, 'search-log.jsonl');
const DEFAULT_HALF_LIFE_DAYS = 30;
const MACHINE = String(process.env.COMPUTERNAME || os.hostname() || 'unknown').toUpperCase();

const BOM = '\uFEFF';
const TYPES = ['lesson', 'decision', 'fact', 'howto', 'deadend'];
const PREFIX = { lesson: 'L', decision: 'D', fact: 'F', howto: 'H', deadend: 'X' };

function ensureDirs() {
  for (const d of [ROOT, DIR_ENTRIES, DIR_STATE, DIR_EXPORT]) fs.mkdirSync(d, { recursive: true });
}
function readText(p, fallback) {
  try { return fs.readFileSync(p, 'utf8').replace(/^\uFEFF/, ''); } catch { return fallback; }
}
function writeText(p, s) {
  fs.mkdirSync(path.dirname(p), { recursive: true });
  fs.writeFileSync(p, BOM + s.replace(/\r\n/g, '\n'), 'utf8');
}
function nowIso() { return new Date().toISOString().replace(/\.\d+Z$/, 'Z'); }
function stamp() {
  const d = new Date();
  const p = (n, w = 2) => String(n).padStart(w, '0');
  return String(d.getFullYear()) + p(d.getMonth() + 1) + p(d.getDate()) + '-' +
         p(d.getHours()) + p(d.getMinutes()) + p(d.getSeconds());
}
function rid() { return Math.random().toString(16).slice(2, 6); }

function entryBodyFromFields(fields) {
  const out = [];
  const sum = String((fields && fields.summary) || '').replace(/\s+/g, ' ').trim();
  out.push('## 结论\n' + sum);
  const d = String((fields && fields.detail) || '');
  const labels = ['症状', '触发条件', '根因', '正确做法', '试过但不行', '被否决的选项'];
  const idx = [];
  for (const l of labels) { const i = d.indexOf(l + '：'); if (i >= 0) idx.push({ l, i }); }
  idx.sort((a, b) => a.i - b.i);
  if (idx.length) {
    for (let k = 0; k < idx.length; k++) {
      const start = idx[k].i + idx[k].l.length + 1;
      const end = k + 1 < idx.length ? idx[k + 1].i : d.length;
      const seg = d.slice(start, end).trim().replace(/[。；;]\s*$/, '');
      out.push('## ' + idx[k].l + '\n' + seg);
    }
  } else if (d.trim()) out.push('## 详情\n' + d.trim());
  const ev = String((fields && fields.evidence) || '').trim();
  if (ev) out.push('## 验证\n' + ev);
  return out.join('\n\n') + '\n';
}
function parseEntryText(file, raw) {
  const text = raw.replace(/^\uFEFF/, '');
  const m = /^---\r?\n([\s\S]*?)\r?\n---\r?\n?([\s\S]*)$/.exec(text);
  const meta = {};
  let body = text;
  if (m) {
    body = m[2] || '';
    for (const line of m[1].split(/\r?\n/)) {
      const i = line.indexOf(':');
      if (i > 0) meta[line.slice(0, i).trim()] = line.slice(i + 1).trim();
    }
  }
  const fields = { summary: meta.summary || '', detail: meta.detail || '', evidence: meta.evidence || '' };
  const titleMatch = /^#\s+(.+)$/m.exec(body);
  const title = meta.title || (fields.summary ? shortTitle(fields.summary, 40) : (titleMatch ? titleMatch[1].trim() : path.basename(file, '.md')));
  if (fields.summary || fields.detail || fields.evidence) body = entryBodyFromFields(fields);
  return {
    file, id: meta.id || path.basename(file, '.md'),
    type: meta.type || 'lesson',
    scope: meta.scope || 'global',
    tags: (meta.tags || '').split(',').map(s => s.trim()).filter(Boolean),
    created: meta.created || '',
    machine: meta.machine || '',
    status: meta.status || 'active',
    supersededBy: meta.superseded_by || '',
    supersedes: meta.supersedes || '',
    source: meta.source || '',
    confidence: meta.confidence || '',
    fields,
    title, body
  };
}
function listEntries() {
  ensureDirs();
  const out = [];
  for (const f of fs.readdirSync(DIR_ENTRIES)) {
    if (!f.endsWith('.md')) continue;
    try { out.push(parseEntryText(path.join(DIR_ENTRIES, f), fs.readFileSync(path.join(DIR_ENTRIES, f), 'utf8'))); } catch {}
  }
  out.sort((a, b) => String(a.created).localeCompare(String(b.created)));
  return out;
}
function loadUsage() { try { return JSON.parse(readText(FILE_USAGE, '{}')) || {}; } catch { return {}; } }
function saveUsage(u) { writeText(FILE_USAGE, JSON.stringify(u, null, 1)); }
function bump(id, n = 1) {
  const u = loadUsage();
  const cur = u[id] || { hits: 0, last: '' };
  cur.hits += n; cur.last = nowIso();
  u[id] = cur; saveUsage(u);
}
function loadConfig() { try { return JSON.parse(readText(FILE_CONFIG, '{}')) || {}; } catch { return {}; } }
function halfLifeDays() {
  const n = Number(loadConfig().half_life_days);
  return Number.isFinite(n) && n > 0 ? n : DEFAULT_HALF_LIFE_DAYS;
}
function splitIds(v) {
  if (v === undefined || v === null || v === true || v === false) return [];
  return String(v).split(/[,\s]+/).map(s => s.trim()).filter(Boolean);
}
function logSearch(query, hits) {
  ensureDirs();
  const row = { ts: nowIso(), query: String(query || '').slice(0, 200), ids: hits.slice(0, 10).map(h => h.e.id) };
  try { fs.appendFileSync(FILE_SEARCHLOG, JSON.stringify(row) + '\n', 'utf8'); } catch {}
}
const SYNONYMS_DEFAULT = {
  '报错': ['error', 'exception'], '错误': ['error', '报错', 'exception'], '异常': ['error', 'exception', '报错'],
  '失败': ['fail', 'error'], '超时': ['timeout'], '权限': ['permission', 'denied'], '端口': ['port'],
  '路径': ['path'], '目录': ['dir', 'directory'], '环境变量': ['env', 'environment'], '配置': ['config'],
  '依赖': ['dependency'], '安装': ['install'], '构建': ['build'], '测试': ['test'], '登录': ['login'],
  '授权': ['auth', 'authorize'], '证书': ['cert', 'certificate'], '代理': ['proxy'], '缓存': ['cache'],
  '进程': ['process'], '文件': ['file'], '乱码': ['garbled', 'encoding'], '编码': ['encoding'],
  '失败路径': ['failed', 'deadend'], '命令不存在': ['command not found', 'not found']
};
function synonymsMap() {
  const out = {};
  for (const [k, v] of Object.entries(SYNONYMS_DEFAULT)) out[k.toLowerCase()] = v.map(x => String(x).toLowerCase());
  const extra = loadConfig().synonyms;
  if (extra && typeof extra === 'object') {
    for (const [k, v] of Object.entries(extra)) {
      if (!Array.isArray(v)) continue;
      const key = String(k).toLowerCase();
      out[key] = [...new Set([...(out[key] || []), ...v.map(x => String(x).toLowerCase())])];
    }
  }
  return out;
}
function parseQuery(q) {
  const phrase = String(q || '').toLowerCase().trim();
  const pieces = phrase.split(/[\s,，。；;:：!！?？()（）\[\]【】{}<>"'`|/\\]+/).filter(Boolean);
  const primary = new Set(pieces);
  const syn = synonymsMap();
  for (const t of [...primary]) {
    for (const [k, vs] of Object.entries(syn)) {
      if (t === k || vs.includes(t)) {
        primary.add(k);
        for (const v of vs) primary.add(v);
      }
    }
  }
  const soft = new Set();
  for (const t of [...primary]) {
    for (const w of t.match(/[a-z0-9_]+/g) || []) if (w.length >= 3) primary.add(w);
    for (const seg of t.match(/[\u4e00-\u9fff]+/g) || []) {
      for (let i = 0; i + 1 < seg.length; i++) soft.add(seg.slice(i, i + 2));
    }
  }
  for (const s of primary) soft.delete(s);
  return { phrase, primary: [...primary].filter(Boolean), soft: [...soft] };
}
// Retrieval v3.1: IDF-weighted field matches + body length norm, then a blend of the
// normalized keyword score and the normalized usage signal (see searchEntries).
// Config knob: state/config.json usage_weight (0..1, default 0.25; 0 = relevance only).
function queryContext(entries) {
  const docs = (entries || listEntries()).map(e => ({
    e,
    title: e.title.toLowerCase(),
    tags: e.tags.join(' ').toLowerCase(),
    body: e.body.toLowerCase()
  }));
  return { N: docs.length, docs, idf: new Map() };
}
function idfOf(ctx, term) {
  if (ctx.idf.has(term)) return ctx.idf.get(term);
  let df = 0;
  for (const d of ctx.docs) if (d.title.includes(term) || d.tags.includes(term) || d.body.includes(term)) df++;
  const v = Math.max(0.1, Math.log((ctx.N + 1) / (df + 0.5)));
  ctx.idf.set(term, v);
  return v;
}
function bodyNorm(body) { return 1 / (1 + 0.2 * Math.log2(1 + body.length / 200)); }
function scoreEntry(e, query, ctx) {
  const q = typeof query === 'string' ? parseQuery(query) : query;
  ctx = ctx || queryContext(listEntries());
  const title = e.title.toLowerCase();
  const tags = e.tags.join(' ').toLowerCase();
  const body = e.body.toLowerCase();
  const bn = bodyNorm(body);
  let s = 0;
  for (const t of q.primary) {
    const w = idfOf(ctx, t);
    if (title.includes(t)) s += 10 * w;
    if (tags.includes(t)) s += 5 * w;
    if (body.includes(t)) s += bn * w;
  }
  for (const t of q.soft) {
    const w = idfOf(ctx, t);
    if (title.includes(t)) s += 2 * w;
    if (tags.includes(t)) s += w;
    if (body.includes(t)) s += 0.5 * bn * w;
  }
  if (q.phrase && q.phrase.length >= 2 && body.includes(q.phrase)) s += 15;
  return s;
}
function usageScore(e, usage) {
  const u = usage[e.id] || {};
  const hits = Number(u.hits) || 0;
  const used = Number(u.used) || 0;
  const t = Date.parse(u.usedLast || u.last || e.created || '');
  const ageDays = Number.isNaN(t) ? 1e9 : Math.max(0, (Date.now() - t) / 86400000);
  const w = Math.pow(0.5, ageDays / halfLifeDays());
  return (used * 200 + hits * 50) * w + (Date.parse(e.created || 0) || 0) / 1e10;
}
function fusionConfig() {
  const c = loadConfig();
  const w = Number(c.usage_weight != null ? c.usage_weight : c.rrf_usage_weight);
  return { UW: Number.isFinite(w) && w >= 0 && w <= 1 ? w : 0.25 };
}
function usageSignal(e, usage) {
  const u = usage[e.id] || {};
  const used = Number(u.used) || 0;
  const hits = Number(u.hits) || 0;
  if (!used && !hits) return 0;
  const t = Date.parse(u.usedLast || u.last || e.created || '');
  const ageDays = Number.isNaN(t) ? 1e9 : Math.max(0, (Date.now() - t) / 86400000);
  return (used * 200 + hits * 50) * Math.pow(0.5, ageDays / halfLifeDays());
}
// Fusion: relevance normalized by the top hit is blended with the usage signal
// normalized by the top usage. Relevance ties are ordered by usage, a heavily adopted
// entry close to the top relevance can overtake it, a weak body-only hit cannot.
// (RRF with K=10 was tried first: in a 10-50 entry store the rank-gap term swamps the
// usage term, so usage could neither break ties nor lift anything.)
function searchEntries(raw, limit, includeAll) {
  const q = parseQuery(raw);
  const usage = loadUsage();
  const pool = listEntries().filter(e => includeAll || e.status === 'active');
  const ctx = queryContext(pool);
  const cfg = fusionConfig();
  const scored = pool.map(e => ({ e, s: scoreEntry(e, q, ctx), u: 0 })).filter(x => x.s > 0);
  if (!scored.length) return [];
  scored.sort((a, b) => (b.s - a.s) || String(b.e.created).localeCompare(String(a.e.created)));
  for (const x of scored) x.u = usageSignal(x.e, usage);
  const maxS = scored[0].s;
  const maxU = Math.max(0, ...scored.map(x => x.u));
  const fused = scored.map(x => ({
    e: x.e,
    s: x.s,
    final: (1 - cfg.UW) * (x.s / maxS) + (maxU > 0 ? cfg.UW * (x.u / maxU) : 0)
  }));
  fused.sort((a, b) => (b.final - a.final) || (b.s - a.s) || String(b.e.created).localeCompare(String(a.e.created)));
  return fused.slice(0, limit).map(x => ({ e: x.e, s: x.s }));
}
function section(body, name) {
  const re = new RegExp('^##\\s+' + name + '\\s*$', 'm');
  const m = re.exec(body);
  if (!m) return '';
  const rest = body.slice(m.index + m[0].length);
  const next = /^##\s+/m.exec(rest);
  return (next ? rest.slice(0, next.index) : rest).trim();
}
function firstLine(s) {
  return String(s || '').split(/\r?\n/).map(x => x.trim()).filter(Boolean).join(' | ');
}
function clip(s, n) {
  s = String(s || '').replace(/\s+/g, ' ').trim();
  if (s.length <= n) return s;
  const head = s.slice(0, n);
  // Break on a clause boundary near the end instead of cutting mid-token/mid-bracket.
  for (const sep of [' | ', '\uFF1B', '; ', '\u3002', '\uFF0C', ', ', ' ']) {
    const i = head.lastIndexOf(sep);
    if (i >= Math.floor(n * 0.5)) return head.slice(0, i).trim() + ' ...';
  }
  return head.trim() + ' ...';
}
function compact(e) {
  // 渐进式披露 L1：热区只留 id + 标题（语义核心）。
  // 症状/解法/tags 保留在 entries/*.md，由 am search 按需拉取（L2/L3）。
  // 依据: 2026-11-27 实测热区 10001B -> 6766B(方案A) -> ~4700B(方案A++)；
  //       标题占 2502B 且不可省，症状 1995B 属"确认相关后才需要看"。
  const p = PREFIX[e.type] || 'L';
  return '- [' + p + '] ' + e.id + ' ' + clip(e.title, 24);
}
function rebuildIndex() {
  const list = listEntries();
  const usage = loadUsage();
  const groups = {};
  for (const e of list) (groups[e.type] = groups[e.type] || []).push(e);
  const lines = [];
  lines.push('---');
  lines.push('summary: 全局记忆索引（按类型列 id、标题、标签、命中数）');
  lines.push('confidence: observed');
  lines.push('detail: 由 am index 从 entries/*.md 生成，勿手改；详情用 am search / am show。');
  lines.push('evidence: am index 自动生成');
  lines.push('---');
  lines.push('');
  lines.push('# Agent Memory Index');
  lines.push('');
  lines.push('entries: ' + list.length + ' | generated: ' + nowIso() + ' | machine: ' + MACHINE + ' | root: ' + ROOT);
  lines.push('');
  for (const t of TYPES) {
    const g = groups[t];
    if (!g || !g.length) continue;
    lines.push('## ' + t + ' (' + g.length + ')');
    for (const e of g) {
      const h = (usage[e.id] && usage[e.id].hits) || 0;
      const st = e.status !== 'active' ? ' [' + e.status + (e.supersededBy ? ' -> ' + e.supersededBy : '') + ']' : '';
      lines.push('- ' + e.id + ' | ' + e.title + st + (h ? ' [hit:' + h + ']' : '') + ' | #' + e.tags.join(','));
    }
    lines.push('');
  }
  lines.push('## how to use');
  lines.push('- 命中报错先: am search "<错误片段>"；库里没有就 am add lesson 然后再动手。');
  lines.push('- 条目在 entries/，一条一文件，append-only；跨机同步: am export / am import <file>。');
  writeText(FILE_INDEX, lines.join('\n'));
  return list;
}
function budgetOf(key, dflt) {
  const n = Number(loadConfig()[key]);
  return Number.isFinite(n) && n > 0 ? Math.floor(n) : dflt;
}
function sectionSpans(lines) {
  const spans = [];
  let cur = null;
  for (let i = 0; i < lines.length; i++) {
    const m = /^## (\d+)\./.exec(lines[i]);
    if (m) { if (cur) { cur.end = i; spans.push(cur); } cur = { num: m[1], start: i + 1, end: lines.length }; }
  }
  if (cur) spans.push(cur);
  return spans;
}
// Drop trailing bullet blocks (bullet line + indented continuation lines) from
// non-protected sections until the joined text fits the budget. Protected section
// numbers (rules, decisions, handoff, discipline) are never touched.
function fitBudget(lines, budget, opts) {
  opts = opts || {};
  const protect = new Set((opts.protect || []).map(String));
  const arr = lines.slice();
  let trimmed = 0;
  const len = () => arr.join('\n').length;
  if (len() <= budget) return { lines: arr, trimmed: 0 };
  while (len() > budget) {
    let removed = false;
    const spans = sectionSpans(arr);
    for (let s = spans.length - 1; s >= 0 && !removed; s--) {
      const sp = spans[s];
      if (protect.has(sp.num)) continue;
      for (let i = sp.end - 1; i >= sp.start; i--) {
        if (!/^- /.test(arr[i])) continue;
        let j = i + 1;
        while (j < sp.end && /^  /.test(arr[j])) j++;
        arr.splice(i, j - i);
        trimmed++; removed = true; break;
      }
    }
    if (!removed) break;
  }
  if (trimmed) arr.push('', '_budget: trimmed ' + trimmed + ' block(s) to fit ' + budget + ' chars_');
  return { lines: arr, trimmed };
}
function rebuildMemory(projectDir) {
  const list = listEntries();
  const usage = loadUsage();
  const score = e => usageScore(e, usage);
  const active = list.filter(e => e.status === 'active');
  const lessons = active.filter(e => e.type === 'lesson' || e.type === 'deadend');
  const frequent = lessons.filter(e => (usage[e.id] && usage[e.id].hits) || 0).sort((a, b) => score(b) - score(a)).slice(0, 6);
  const seen = new Set(frequent.map(e => e.id));
  const hot = active.filter(e => !seen.has(e.id) && e.type !== 'decision').sort((a, b) => score(b) - score(a)).slice(0, 8);
  // 决策（用户定的规矩）必须「永久钉在首页」：全量注入，不做 slice 淘汰。
  // 依据: 2026-12-03 用户要求。此前 slice(-5) 是 FIFO —— 新决策会把最早的一条顶出热区，
  //       已实际导致 D-20261119-102021-4264（扫码/人工授权前先问用户）静默掉线。
  // 去重: 决策只出现在第 3 段，不再重复出现在第 2 段（2026-12-03 修，此前 98da/d633 各出现两次）。
  const decisions = active.filter(e => e.type === 'decision');
  const facts = active.filter(e => e.type === 'fact').slice(-5);
  const handoffFile = path.join(DIR_STATE, MACHINE, 'handoff.md');

  const L = [];
  L.push('---');
  L.push('summary: 全局记忆热区（冷启动规则、高频坑、热区、决策、环境事实、交接）');
  L.push('confidence: observed');
  L.push('detail: 由 am index 从 entries/*.md 与 handoff 生成，勿手改；会话首条命令 am start 注入。');
  L.push('evidence: am index 自动生成');
  L.push('---');
  L.push('');
  L.push('# GLOBAL AGENT MEMORY - hot zone');
  L.push('');
  L.push('root: ' + ROOT + ' | entries: ' + list.length + ' | machine: ' + MACHINE + ' | updated: ' + nowIso());
  L.push('commands: am search "<kw>" | am add lesson "<title>" -symptom ... -fix ... | am handoff -note ...');
  L.push('');
  L.push('## 0. 冷启动序列（新会话必做；global memory + project fact 联动）');
  L.push('1. 第一条命令：`am start`（自动跑 review 晋升 pending + 重建 + 输出本热区 + 项目 fact 块）；不要再让人工读文件或人工评审。');
  L.push('2. `am start` 报没有项目 fact/ → 项目根跑一次 `fact init`，再跑 `am start`。');
  L.push('3. 报错先 `am search "<原文错误片段>"` + `fact search "<关键词>"`（排名；或 `fact grep <正则>`）；命中并按此解决后记 `am used <id>`（全局）/ `fact used <slug>`（项目）。');
  L.push('4. 写：进全局库满足任一：① 过 Write Gate 五问（任一为是）：会改变下次行为吗（偏好/边界/做法模式）／是不是别人正依赖的承诺（截止/交付/跟进）／是不是值得记住理由的决策（为什么选 X 不选 Y）／是不是以后还会再出现的稳定事实（不会明天就变）／你是不是明确说过「记住这个」；② 这台电脑的环境配置（工具路径、PowerShell/Node 版本、系统/命令怪癖），发现即自动记（am add fact ... -source "env: ..."）；③ 用户明确要求进全局的条目，加 -user-request。-source 必填、默认 observed；取代 -supersedes，同主题 am merge。密钥/token/密码/邮箱/内网 IP 写入前自动擦成 `<REDACTED:*>`、`<private>` 段丢弃；登记项目路径与 STATUS 文本拒收（-user-request 放行）。项目结论写 `fact/`，pending-<slug>.md 由 am review 自动晋升 observed+完整+通过检查的条目并归档 fact/.promoted/。');
  L.push('5. 收尾：覆盖写项目 `fact/STATUS.md`（doing/next/blocked）→ `am handoff -note ... -failed ... -next ...`。');
  L.push('');
  if (frequent.length) {
    L.push('## 1. 高频坑（踩过多次，动手前先看）');
    for (const e of frequent) L.push(compact(e));
    L.push('');
  }
  if (hot.length) {
    L.push('## 2. 热区（最近/最常命中）');
    for (const e of hot) L.push(compact(e));
    L.push('');
  }
  if (decisions.length) {
    L.push('## 3. 已定决策（不要再推翻）');
    for (const e of decisions) L.push(compact(e));
    L.push('');
  }
  if (facts.length) {
    L.push('## 4. 环境事实');
    for (const e of facts) L.push('- [F] ' + e.title + ' | ' + clip(firstLine(section(e.body, '结论')), 110));
    L.push('');
  }
  const ho = readText(handoffFile, '');
  if (ho.trim()) {
    L.push('## 5. 上一会话交接（' + MACHINE + '）');
    const hoBody = ho.trim().split(/\r?\n/).filter(l => !/^#\s+handoff/i.test(l)).join('\n').replace(/^##\s+/gm, '### ');
    L.push(hoBody.trim());
    L.push('');
  }
  L.push('## 6. 使用纪律');
  L.push('- 报错第一动作：am search "<错误片段>"，命中就照做，别再试错。');
  L.push('- 大输出（>60 行或 >4KB）不贴上下文：写入文件 → am stash <file> --note "<这是什么>" → 上下文只留它打印的 [scratch] 一行；读回 am stash show <name> [--lines N]；收尾 am stash --gc 7。');
  L.push('- 沿用了哪条：am used <id>（记为已采纳；热区按 used/hits 时间衰减排序）。');
  L.push('- 结论过时：am add ... -supersedes <旧id>（旧条目保留并标 superseded，退出热区）。');
  L.push('- 同主题多条：am merge "<标题>" --ids id1,id2 ...（合并成一条观察条目，旧条目标 superseded）。');
  L.push('- 踩坑/环境事实：满足五问任一、或电脑环境配置自动记、或用户明确要求（-user-request）才进全局；只在单个项目成立且不过五问的写项目 fact/。');
  L.push('- 收工前：am handoff -note "..." -failed "..." -next "..."。');
  writeText(FILE_MEMORY, fitBudget(L, budgetOf('memory_budget_chars', 8000), { protect: ['0', '3', '5', '6'] }).lines.join('\n'));
  rebuildBrief(list);
  return list;
}

// BRIEF.md：可直接 read 的「规矩正文」，与 MEMORY.md 的分工如下。
// MEMORY.md 是热区索引（id + 标题），省 token 但要人判断相关性；
// BRIEF.md 把决策/坑/事实的要点抄成正文，会话开场读一个文件就够，不必先跑命令。
// 依据: 2026-12-03 —— 指令可见 ≠ 内容可见：AGENTS.md 里写着「run am brief」，
//       而实际会话里从没跑过，规矩等于不存在；把内容落成文件直接 read 才可靠。
function briefPoint(e, max) {
  const picked = section(e.body, '结论') || section(e.body, '正确做法');
  // 回退到正文时必须丢掉所有标题行与引用行：lesson 的 body 常以 "## 报错清单" 这类
  // 二级标题开头，直接取首行会把 markdown 结构写进 BRIEF，读起来像半截文档。
  const src = (picked || e.body)
    .replace(/^\uFEFF/, '')
    .split(/\r?\n/)
    .map(l => l.trim())
    .filter(l => l && !l.startsWith('#') && !l.startsWith('>') && !/^[-*_]{3,}$/.test(l))
    .join(' ')
    .replace(/\*\*/g, '')
    .replace(/`/g, '');
  return clip(src, max);
}
function rebuildBrief(list) {
  const all = list || listEntries();
  const active = all.filter(e => e.status === 'active');
  const decisions = active.filter(e => e.type === 'decision');
  const pitfalls = active.filter(e => e.type === 'lesson' || e.type === 'deadend' || e.type === 'hotspot');
  const facts = active.filter(e => e.type === 'fact');

  const B = [];
  B.push('---');
  B.push('summary: 全局记忆规矩正文（冷启动必读：序列、硬规矩、坑、环境事实、纪律）');
  B.push('confidence: observed');
  B.push('detail: 由 am index 从 entries/*.md 生成，勿手改；每节要点来自对应条目。');
  B.push('evidence: am index 自动生成');
  B.push('---');
  B.push('');
  B.push('# AGENT MEMORY BRIEF — 开场必读');
  B.push('');
  B.push('generated: ' + nowIso() + ' | entries: ' + all.length + ' | machine: ' + MACHINE + ' | root: ' + ROOT);
  B.push('');
  B.push('本文件是**规矩正文**，不是索引：会话第一条消息前跑 `am start`（等价读完本文件 + 项目 fact + 自动 review）。');
  B.push('要细节：`am search "<关键词或 id>"`。完整热区与上一会话交接见 MEMORY.md。');
  B.push('');
  B.push('## 0. 冷启动序列（每次新会话先做；不依赖人工记忆）');
  B.push('1. 第一命令 `am start`：自动 review（把 observed 且四字段齐全的 pending 晋升进全局库）+ 重建 + 输出热区 + 项目 fact 块。');
  B.push('2. `am start` 报无项目 fact/ → 项目根 `fact init` 一次 → 再 `am start`；读 STATUS / PENDING / FACTS。');
  B.push('3. 报错先 `am search "<原文错误片段>"` 与 `fact search "<关键词>"`（排名；或 `fact grep <正则>`）；命中并将要采用时记 `am used <id>` / `fact used <slug>`。');
  B.push('4. 写：进全局库满足任一：① Write Gate 五问任一为是——会改变下次行为吗（偏好/边界/做法模式）／是不是别人正依赖的承诺（截止/交付/跟进）／是不是值得记住理由的决策（为什么选 X 不选 Y）／是不是以后还会再出现的稳定事实（不会明天就变）／你是不是明确说过「记住这个」；② 电脑环境配置（工具路径、PowerShell/Node 版本、系统/命令怪癖）自动记；③ 用户明确要求进全局的条目加 -user-request。-source 必填、默认 observed；取代 -supersedes、同主题 am merge；密钥/邮箱/内网 IP 写入前擦成 `<REDACTED:*>`、`<private>` 段丢弃；登记项目路径与 STATUS 文本拒收（-user-request 放行）。项目结论写 fact/，pending-<slug>.md 由 am review 自动晋升并归档 fact/.promoted/。');
  B.push('5. 收尾：项目 `fact/STATUS.md` 覆盖写（doing/next/blocked）→ `am handoff -note ... -failed ... -next ...`。');
  B.push('');
  if (decisions.length) {
    B.push('## 1. 硬规矩（用户拍板，违反=返工）');
    for (const e of decisions) {
      B.push('- **[' + e.id + '] ' + e.title + '**');
      const p = briefPoint(e, 200);
      if (p) B.push('  ' + p);
    }
    B.push('');
  }
  if (pitfalls.length) {
    B.push('## 2. 动手前必看的坑（踩过一次就别再踩）');
    for (const e of pitfalls) {
      B.push('- **[' + e.id + '] ' + e.title + '**');
      const p = briefPoint(e, 150);
      if (p) B.push('  ' + p);
    }
    B.push('');
  }
  if (facts.length) {
    B.push('## 3. 环境事实');
    for (const e of facts) {
      B.push('- **[' + e.id + '] ' + e.title + '**');
      const p = briefPoint(e, 120);
      if (p) B.push('  ' + p);
    }
    B.push('');
  }
  B.push('## 4. 纪律');
  B.push('- 报错第一动作 `am search "<错误片段>"`；命中就照做，别再试错；沿用后 `am used <id>`。');
  B.push('- 结论过时：新增一条并带 `-supersedes <旧id>`（旧条目保留、标 superseded、退出热区）；同主题多条用 `am merge "<标题>" --ids id1,id2 ...`。');
  B.push('- 踩坑/环境事实：满足五问任一、电脑环境配置自动记、或用户明确要求（-user-request）才进全局；只在单个项目成立的写项目 fact/。');
  B.push('- 收工：`am handoff -note "..." -failed "..." -next "..."`。');
  B.push('- 大输出（>60 行或 >4KB）不贴上下文：`am stash <file> --note "<是什么>"` → 只留它打印的 `[scratch]` 一行；读回 `am stash show <name> [--lines N]`；`am stash --gc 7` 清理。');
  {
    const eb = entryBudget();
    B.push('- 条目预算（超限拒写，一条一主题）：标题≤' + eb.title + '；症状≤' + eb.symptom + '；根因≤' + eb.root + '；做法≤' + eb.fix + '；验证≤' + eb.verify + '；依据≤' + eb.evidence + '；失败≤' + eb.failed + '。验证与依据不得同文。');
  }
  writeText(FILE_BRIEF, fitBudget(B, budgetOf('brief_budget_chars', 6000), { protect: ['0', '1', '4'] }).lines.join('\n'));
}
function parseFlags(argv) {
  const pos = []; const flags = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (/^--?[A-Za-z]/.test(a)) {
      const k = a.replace(/^--?/, '');
      const nxt = argv[i + 1];
      if (nxt === undefined || /^--?[A-Za-z]/.test(nxt)) flags[k] = true;
      else { flags[k] = nxt; i++; }
    } else pos.push(a);
  }
  return { pos, flags };
}
function setMetaField(text, key, value) {
  const m = /^---\r?\n([\s\S]*?)\r?\n---(?:\r?\n|$)/.exec(text);
  if (!m) return text;
  const eol = /\r\n/.test(m[1]) ? '\r\n' : '\n';
  let fm = m[1];
  const re = new RegExp('^' + key + ':[^\\r\\n]*$', 'm');
  if (re.test(fm)) fm = fm.replace(re, key + ': ' + value);
  else fm = fm + eol + key + ': ' + value;
  return '---' + eol + fm + eol + '---' + eol + text.slice(m[0].length);
}
function markSuperseded(oldId, newId) {
  const file = path.join(DIR_ENTRIES, oldId + '.md');
  if (!fs.existsSync(file)) throw new Error('no such entry: ' + oldId);
  let text = readText(file, '');
  text = setMetaField(text, 'status', 'superseded');
  text = setMetaField(text, 'superseded_by', newId);
  writeText(file, text);
}
const GLOBAL_POLICY_SECRET_RES = [
  ['private-key', /-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----|-----BEGIN [A-Z ]*PRIVATE KEY-----/],
  ['github-token', /(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}/],
  ['gitlab-token', /glpat-[A-Za-z0-9_-]{16,}/],
  ['aws-key', /AKIA[0-9A-Z]{16}/],
  ['api-key', /sk-[A-Za-z0-9_-]{20,}/],
  ['slack-token', /xox[baprs]-[A-Za-z0-9-]{10,}/],
  ['bearer', /Bearer\s+[A-Za-z0-9._-]{16,}/],
  ['email', /[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+/],
  ['internal-ip', /(?<![\d.])(?:10\.\d{1,3}\.\d{1,3}\.\d{1,3}|192\.168\.\d{1,3}\.\d{1,3}|172\.(?:1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3})(?![\d.])/]
];
const CREDENTIAL_KEY_RE = /(?:password|passwd|pwd|secret|api[_-]?key|access[_-]?key|auth[_-]?token|token|credential|密码|口令|私钥|令牌|授权码)/i;
const SAFE_TOKEN_METRIC_RE = /^(?:max|min|avg|input|output|prompt|completion|total|context|cached|budget|estimated|start|session|injection|brief|recall|lease|per)_(?:[a-z0-9]+_)*tokens?$/;
function isSafeTokenMetricKey(key) {
  const k = String(key || '').toLowerCase().replace(/[-\s]+/g, '_');
  return k === 'tokens' || SAFE_TOKEN_METRIC_RE.test(k) || /_per_token$/.test(k);
}
function looksLikePlaceholderValue(v) {
  return /^[<{$@]/.test(v) || /…|\.\.\./.test(v) || v.length < 6;
}
// Global store is readable by every agent on this machine.
// Allow: machine-wide env facts (tool paths/versions, OS/shell quirks), cross-project pitfalls, global decisions.
// Before storage (scope-recall style): drop <private> spans, replace tokens/credentials/emails/internal IPs with <REDACTED:*>;
// block paths of registered projects and STATUS-shaped session text; project-local facts stay in fact/.
function findSecretKinds(text) {
  const s = String(text || '');
  const kinds = [];
  for (const [name, re] of GLOBAL_POLICY_SECRET_RES) {
    const re1 = new RegExp(re.source, re.flags.replace(/g/g, ''));
    if (re1.test(s)) kinds.push(name);
  }
  const assignRe = /((?:[A-Za-z_][A-Za-z0-9_-]*|密码|口令|私钥|令牌|授权码))\s*[:=：]\s*([^\s"'`,;，；]{6,})/g;
  let m;
  while ((m = assignRe.exec(s))) {
    if (!CREDENTIAL_KEY_RE.test(m[1])) continue;
    if (isSafeTokenMetricKey(m[1])) continue;
    if (looksLikePlaceholderValue(m[2])) continue;
    kinds.push('credential-assignment'); break;
  }
  return [...new Set(kinds)];
}
function scrubSecrets(text) {
  let s = String(text == null ? '' : text);
  const hits = [];
  if (/<\/?private\s*>/i.test(s)) {
    let out = '', pos = 0, depth = 0;
    const re = /<\/?private\s*>/ig; let mt;
    while ((mt = re.exec(s))) {
      if (depth === 0) out += s.slice(pos, mt.index);
      if (mt[0][1] !== '/') depth++;
      else if (depth > 0) depth--;
      pos = re.lastIndex;
    }
    if (depth === 0) out += s.slice(pos);
    s = out; hits.push('private-span');
  }
  for (const [name, re] of GLOBAL_POLICY_SECRET_RES) {
    const g = new RegExp(re.source, re.flags.replace(/g/g, '') + 'g');
    s = s.replace(g, () => { hits.push(name); return '<REDACTED:' + name + '>'; });
  }
  const assignRe = /((?:[A-Za-z_][A-Za-z0-9_-]*|密码|口令|私钥|令牌|授权码))\s*[:=：]\s*([^\s"'`,;，；]{6,})/g;
  s = s.replace(assignRe, (whole, key, val) => {
    if (!CREDENTIAL_KEY_RE.test(key) || isSafeTokenMetricKey(key) || looksLikePlaceholderValue(val)) return whole;
    hits.push('credential-assignment');
    return whole.slice(0, whole.length - val.length) + '<REDACTED>';
  });
  return { text: s, hits: [...new Set(hits)] };
}
function globalPolicyCheck(title, text, opts) {
  opts = opts || {};
  const all = String(title || '') + '\n' + String(text || '');
  const reasons = [];
  if (!opts.allowSecretScrub) {
    const kinds = findSecretKinds(all);
    if (kinds.length) reasons.push('contains secret-like content (' + kinds.join(', ') + ') — scrub before storing');
  }
  if (!opts.force) {
    const flat = all.toLowerCase().replace(/\//g, '\\');
    for (const root of loadProjects()) {
      const r = String(root).toLowerCase().replace(/\//g, '\\').replace(/\\+$/, '');
      if (r && flat.includes(r)) { reasons.push('references a registered project path (' + root + ') — keep project-local conclusions in that project fact/'); break; }
    }
    if (/(?:^|\n)\s*(?:doing|next|blocked)\s*[:：]/i.test(all)) reasons.push('looks like session STATUS (doing/next/blocked) — STATUS stays in fact/STATUS.md');
  }
  return { ok: reasons.length === 0, reasons };
}
function createEntry(type, title, flags, extraSection, extraMeta) {
  ensureDirs();
  type = String(type || 'lesson').toLowerCase();
  if (!TYPES.includes(type)) throw new Error('unknown type: ' + type + ' (allowed: ' + TYPES.join(',') + ')');
  if (!title) throw new Error('title is required');
  {
    const eb = entryBudget();
    const over = [];
    if (title.length > eb.title) over.push('title ' + title.length + '>' + eb.title);
    for (const k of ['symptom', 'root', 'fix', 'verify', 'evidence', 'trigger', 'conclusion']) {
      const v = flags[k];
      if (typeof v === 'string' && v.length > eb[k]) over.push(k + ' ' + v.length + '>' + eb[k]);
    }
    if (typeof flags.failed === 'string' && flags.failed.length > eb.failed) over.push('failed ' + flags.failed.length + '>' + eb.failed);
    if (typeof flags.wrong === 'string' && flags.wrong.length > eb.failed) over.push('wrong ' + flags.wrong.length + '>' + eb.failed);
    if (over.length) throw new Error('entry over budget (' + over.join(', ') + ') — one topic per entry: split it or shorten the field');
    const nv = String(flags.verify || '').replace(/\s+/g, ' ').trim();
    const ne = String(flags.evidence || '').replace(/\s+/g, ' ').trim();
    if (nv && ne && nv === ne) throw new Error('verify and evidence are identical — keep the reproducible command in verify, put the source path or URL in evidence (or drop one)');
  }
  const userReq = flags['user-request'] === true || /^(1|true|yes|y)$/i.test(String(flags['user-request'] || ''));
  const known = new Set(listEntries().map(e => e.id));
  const supIds = splitIds(flags.supersedes);
  for (const sid of supIds) if (!known.has(sid)) throw new Error('cannot supersede, no such entry: ' + sid);
  const id = (PREFIX[type] || 'L') + '-' + stamp() + '-' + rid();
  const B = [];
  B.push('# ' + title);
  const sec = (name, val) => { if (val && val !== true) { B.push(''); B.push('## ' + name); B.push(String(val).trim()); } };
  sec('症状', flags.symptom);
  sec('触发条件', flags.trigger);
  sec('根因', flags.root);
  sec('正确做法', flags.fix);
  sec('验证', flags.verify);
  sec('结论', flags.conclusion);
  sec('依据', flags.evidence);
  sec('失败路径（试过但不行的）', flags.failed || flags.wrong);
  sec('被否决的选项', flags.rejected);
  if (extraSection) { B.push(''); B.push(String(extraSection).trim()); }
  const hard = globalPolicyCheck(title, B.join('\n'), { allowSecretScrub: true, force: userReq });
  if (!hard.ok) throw new Error('global-policy BLOCKED: ' + hard.reasons.join('; ') + (userReq ? '' : ' (user explicitly requiring global storage: add -user-request)'));
  const sourceVal = (flags.source && flags.source !== true) ? String(flags.source).replace(/\r?\n/g, ' ').trim() : (userReq ? 'user request' : '');
  if (!sourceVal) throw new Error('provenance required: pass -source "<where>" (file, command or session evidence); a conclusion without provenance stays out of the global store');
  const confidence = String(flags.confidence || 'observed').trim().toLowerCase();
  if (!['observed', 'inferred'].includes(confidence)) throw new Error('confidence must be observed|inferred');
  if (confidence !== 'observed' && !userReq) throw new Error('global store accepts observed conclusions only (confidence=' + confidence + '); keep unverified ones in project fact/ until observed (or user explicitly requiring global storage with -user-request)');
  const tags = String(flags.tags || '').split(',').map(s => s.trim()).filter(Boolean);
  const fm = [
    '---',
    'id: ' + id,
    'type: ' + type,
    'scope: ' + (flags.scope || 'global'),
    'tags: ' + tags.join(','),
    'created: ' + nowIso(),
    'machine: ' + MACHINE,
    'title: ' + title,
    'status: active',
    'confidence: ' + confidence
  ];
  if (supIds.length) fm.push('supersedes: ' + supIds.join(','));
  fm.push('source: ' + sourceVal);
  if (userReq) fm.push('requested: user');
  if (extraMeta) for (const [k, v] of Object.entries(extraMeta)) if (v !== '' && v !== undefined) fm.push(k + ': ' + v);
  const canon = (v) => String(v).replace(/\s+/g, ' ').trim();
  const summaryVal = canon((flags.conclusion && flags.conclusion !== true) ? flags.conclusion : title);
  const dparts = [];
  const addD = (label, v) => { if (v && v !== true) { const s = canon(v).replace(/[。；;]\s*$/, ''); if (s) dparts.push(label + '：' + s); } };
  addD('症状', flags.symptom); addD('触发条件', flags.trigger); addD('根因', flags.root); addD('正确做法', flags.fix);
  addD('试过但不行', flags.failed || flags.wrong); addD('被否决的选项', flags.rejected);
  if (extraSection) addD('说明', extraSection);
  const detailVal = dparts.length ? (dparts.join('。') + '。') : canon(title);
  const eparts = [];
  if (flags.verify && flags.verify !== true) eparts.push('验证：' + canon(flags.verify).replace(/[。；;]\s*$/, ''));
  if (flags.evidence && flags.evidence !== true) eparts.push('依据：' + canon(flags.evidence).replace(/[。；;]\s*$/, ''));
  const evidenceVal = eparts.join('；');
  fm.push('summary: ' + summaryVal);
  fm.push('detail: ' + detailVal);
  fm.push('evidence: ' + evidenceVal);
  fm.push('---', '');
  let textOut = BOM + fm.join('\n') + '\n';
  const sc = scrubSecrets(textOut);
  if (sc.hits.length) console.log('SCRUBBED before storing (' + sc.hits.join(', ') + ') — replaced with <REDACTED:*>');
  const residual = findSecretKinds(sc.text);
  if (residual.length) throw new Error('global-policy BLOCKED: residual secret-like content after scrub (' + residual.join(', ') + ')');
  const file = path.join(DIR_ENTRIES, id + '.md');
  fs.writeFileSync(file, sc.text, 'utf8');
  for (const sid of supIds) markSuperseded(sid, id);
  return { id, file };
}
function cmdAdd(pos, flags) {
  const type = (pos[0] || 'lesson').toLowerCase();
  const title = pos.slice(1).join(' ').trim();
  if (!title) throw new Error('usage: am add <type> "<title>" -source "<where>" [-user-request] [-symptom ... -root ... -fix ... -verify ... -tags a,b] [-supersedes id1,id2]');
  if (flags.supersedes === true) throw new Error('-supersedes needs ids: -supersedes id1,id2');
  // conflict / duplicate probe: same-topic active entries that would coexist with the new one
  {
    const q = parseQuery(title);
    const active = listEntries().filter(e => e.status === 'active');
    const ctx = queryContext(active);
    const sc = active.map(e => ({ e, s: scoreEntry(e, q, ctx) }))
      .filter(x => x.s > 0).sort((a, b) => b.s - a.s);
    const mx = sc.length ? sc[0].s : 0;
    const peers = sc.filter((x, i) => i === 0 || x.s >= 0.5 * mx).slice(0, 3);
    if (peers.length) {
      console.log('WARN possible duplicate/conflict (add -supersedes <id> or am merge):');
      for (const p of peers) console.log('  ' + p.e.id + ' [' + p.e.type + '] ' + p.e.title + '  score=' + p.s);
    }
  }
  const made = createEntry(type, title, flags);
  rebuildIndex(); rebuildMemory();
  const supIds = splitIds(flags.supersedes);
  console.log('added ' + made.id + ' -> ' + made.file + (supIds.length ? ' (supersedes ' + supIds.join(',') + ')' : ''));
  return 0;
}
function cmdMerge(pos, flags) {
  const title = pos.join(' ').trim();
  const ids = splitIds(flags.ids);
  if (!title) throw new Error('usage: am merge "<title>" --ids id1,id2 [add flags]');
  if (ids.length < 2) throw new Error('merge needs at least 2 ids: --ids id1,id2');
  if (new Set(ids).size !== ids.length) throw new Error('duplicate ids in --ids');
  const map = new Map(listEntries().map(e => [e.id, e]));
  for (const id of ids) if (!map.has(id)) throw new Error('no such entry: ' + id);
  const type = typeof flags.type === 'string' ? flags.type : map.get(ids[0]).type;
  const source = '## 合并来源\n' + ids.map(id => '- ' + id + ' ' + map.get(id).title).join('\n');
  const mergedFlags = Object.assign({}, flags, { supersedes: ids.join(','), source: (flags.source && flags.source !== true) ? flags.source : 'merge:' + ids.join(',') });
  const made = createEntry(type, title, mergedFlags, source, { merged_from: ids.join(',') });
  rebuildIndex(); rebuildMemory();
  console.log('merged ' + ids.join(', ') + ' -> ' + made.id + ' -> ' + made.file);
  return 0;
}
function cmdSupersede(pos, flags) {
  const oldId = String(pos[0] || '').trim();
  const newId = flags.by && flags.by !== true ? String(flags.by).trim() : '';
  if (!oldId || !newId) throw new Error('usage: am supersede <old-id> --by <new-id>');
  if (oldId === newId) throw new Error('old and new are the same entry');
  const known = new Set(listEntries().map(e => e.id));
  if (!known.has(oldId)) throw new Error('no such entry: ' + oldId);
  if (!known.has(newId)) throw new Error('no such entry: ' + newId);
  markSuperseded(oldId, newId);
  const nf = path.join(DIR_ENTRIES, newId + '.md');
  let nt = readText(nf, '');
  const ne = parseEntryText(nf, nt);
  const sup = splitIds(ne.supersedes);
  if (!sup.includes(oldId)) { nt = setMetaField(nt, 'supersedes', [...sup, oldId].join(',')); writeText(nf, nt); }
  rebuildIndex(); rebuildMemory();
  console.log('superseded ' + oldId + ' -> ' + newId);
  return 0;
}
function cmdSearch(pos, flags) {
  const q = pos.join(' ').trim();
  if (!q) throw new Error('usage: am search "<query>" [--limit 5] [--all]');
  const rawLimit = Number(flags.limit);
  const limit = Number.isFinite(rawLimit) && rawLimit > 0 ? Math.floor(rawLimit) : 6;
  const allHits = searchEntries(q, Infinity, !!flags.all);
  logSearch(q, allHits);
  if (!allHits.length) { console.log('NO HIT for: ' + q + '  (库里没有 -> 踩完坑先按 add 技能 4.5 写 fact/pending-<slug>.md 待审草稿，别直接 am add)'); return 1; }
  const shown = allHits.slice(0, limit);
  for (const h of shown) bump(h.e.id);
  console.log('== ' + allHits.length + ' hit(s), showing ' + shown.length + ' ==');
  for (const h of shown) { console.log(''); console.log(renderEntry(h.e)); }
  console.log('\n# 沿用了哪条就记：am used <id>   结论过时：am add ... -supersedes <id>');
  return 0;
}
function recordUsed(id) {
  const list = listEntries();
  const e = list.find(x => x.id === id);
  if (!e) throw new Error('no such entry: ' + id);
  const u = loadUsage();
  const cur = u[id] || { hits: 0, last: '' };
  cur.used = (Number(cur.used) || 0) + 1;
  cur.usedLast = nowIso();
  u[id] = cur;
  saveUsage(u);
  rebuildMemory();
  return 'used: ' + id + ' (used=' + cur.used + ')';
}
function cmdUsed(pos) {
  const id = String(pos[0] || '').trim();
  if (!id) throw new Error('usage: am used <id>');
  console.log(recordUsed(id));
  return 0;
}
function cmdSearches(pos, flags) {
  const lines = readText(FILE_SEARCHLOG, '').split(/\r?\n/).filter(Boolean);
  const n = Number(pos[0] || flags.limit);
  const take = Number.isFinite(n) && n > 0 ? Math.floor(n) : 10;
  if (!lines.length) { console.log('no searches logged yet'); return 0; }
  for (const l of lines.slice(-take)) {
    try {
      const x = JSON.parse(l);
      console.log(x.ts + '  ' + JSON.stringify(x.query) + '  -> ' + (x.ids && x.ids.length ? x.ids.join(',') : '(no hit)'));
    } catch {}
  }
  return 0;
}
function parseSearchLog() {
  const lines = readText(FILE_SEARCHLOG, '').split(/\r?\n/).filter(Boolean);
  const rows = [];
  for (const l of lines) { try { rows.push(JSON.parse(l)); } catch {} }
  return rows;
}
function computeGaps(days, minCount, limit) {
  const since = Date.now() - days * 86400000;
  const map = new Map();
  for (const r of parseSearchLog()) {
    const ts = String(r.ts || '');
    const t = Date.parse(ts);
    if (!Number.isNaN(t) && t < since) continue;
    if (r.ids && r.ids.length) continue;
    const raw = String(r.query || '').trim();
    if (!raw) continue;
    const key = raw.toLowerCase().replace(/\s+/g, ' ');
    const cur = map.get(key) || { query: raw, count: 0, first: ts, last: ts };
    cur.count++;
    if (ts) { if (ts < cur.first) cur.first = ts; if (ts > cur.last) cur.last = ts; }
    map.set(key, cur);
  }
  return [...map.values()]
    .filter(x => x.count >= minCount)
    .sort((a, b) => (b.count - a.count) || String(b.last).localeCompare(String(a.last)))
    .slice(0, limit);
}
function gapsSection(days, minCount, topN) {
  const gaps = computeGaps(days, minCount, topN);
  if (!gaps.length) return '';
  const L = ['## 9. memory gaps (zero-hit searches, candidates only - write as fact/pending-<slug>.md if worth it)'];
  for (const g of gaps) L.push('- ' + g.count + 'x  ' + String(g.last).slice(0, 10) + '  ' + JSON.stringify(g.query));
  return L.join('\n');
}
function cmdGaps(pos, flags) {
  const days = Number(pos[0] || flags.days);
  const d = Number.isFinite(days) && days > 0 ? days : 30;
  const m = Number(flags.min);
  const minCount = Number.isFinite(m) && m > 0 ? Math.floor(m) : 2;
  const gaps = computeGaps(d, minCount, 20);
  if (!gaps.length) { console.log('gaps: none in last ' + d + 'd (min ' + minCount + ' zero-hit query)'); return 0; }
  console.log('gaps (last ' + d + 'd, min ' + minCount + ' zero-hit query; candidates only - write via fact/pending-<slug>.md):');
  for (const g of gaps) console.log('  ' + g.count + 'x  last ' + String(g.last).slice(0, 10) + '  ' + JSON.stringify(g.query));
  return 0;
}
// ---- scratch: offload big tool output out of the context window (symbolic short-term) ----
function scratchList() {
  if (!fs.existsSync(DIR_SCRATCH)) return [];
  const rows = [];
  for (const f of fs.readdirSync(DIR_SCRATCH)) {
    if (!/\.txt$/.test(f)) continue;
    const p = path.join(DIR_SCRATCH, f);
    let st;
    try { st = fs.statSync(p); } catch { continue; }
    if (!st.isFile()) continue;
    const txt = readText(p, '');
    const m = /^#\s*stash note:\s*(.*)$/m.exec(txt);
    const body = txt.replace(/^#\s*stash note:.*(?:\r?\n)?/, '').split(/\r?\n/);
    if (body.length && body[body.length - 1] === '') body.pop();
    const first = body.map(l => l.trim()).find(l => l) || '';
    rows.push({ name: f, path: p, t: st.mtimeMs, size: st.size, lines: body.length, note: m ? m[1].trim() : '', first: first.slice(0, 110) });
  }
  return rows.sort((a, b) => b.t - a.t);
}
function scratchRel(r) { return path.relative(ROOT, r.path).replace(/\\/g, '/'); }
function scratchLine(r) {
  return '[scratch] ' + scratchRel(r) + ' | ' + r.lines + ' lines | ' + r.size + ' B | ' + (r.note || '-') + ' | ' + (r.first || '-');
}
function scratchSection(n) {
  const rows = scratchList().slice(0, n || 3);
  if (!rows.length) return '';
  const L = ['## 10. scratch - offloaded tool output on this machine (read: am stash show <name> [--lines N]; clean: am stash --gc)'];
  for (const r of rows) L.push('- ' + scratchLine(r) + '  [' + r.name + ']');
  return L.join('\n');
}
function scratchNameFor(src) {
  const base = (src === '-' ? 'stdin' : path.basename(src)).toLowerCase()
    .replace(/[^a-z0-9._-]+/g, '-').replace(/^[-.]+|[-.]+$/g, '').slice(0, 40) || 'out';
  const ts = stamp();
  let n = ts + '-' + base + '.txt';
  let i = 2;
  while (fs.existsSync(path.join(DIR_SCRATCH, n))) { n = ts + '-' + base + '-' + i + '.txt'; i++; }
  return n;
}
function stashShow(name, flags) {
  const key = String(name || '');
  if (!key) { console.error('usage: am stash show <name> [--lines N] [--tail]'); return 1; }
  const rows = scratchList();
  const hit = rows.find(r => r.name === key) || rows.find(r => r.name === key + '.txt') || rows.find(r => r.name.startsWith(key));
  if (!hit) { console.error('stash: no such scratch: ' + key + ' (am stash lists them)'); return 1; }
  const txt = readText(hit.path, '').replace(/^#\s*stash note:.*(?:\r?\n)?/, '');
  const lines = txt.split(/\r?\n/);
  if (lines.length && lines[lines.length - 1] === '') lines.pop();
  const nRaw = Number(flags.lines);
  const n = Number.isFinite(nRaw) && nRaw > 0 ? Math.floor(nRaw) : 120;
  const out = flags.tail ? lines.slice(Math.max(0, lines.length - n)) : lines.slice(0, n);
  console.log(out.join('\n'));
  if (!flags.tail && lines.length > n) console.log('... ' + (lines.length - n) + ' more lines (am stash show ' + hit.name + ' --lines N | --tail)');
  return 0;
}
function cmdStash(pos, flags) {
  const first = String(pos[0] || '');
  const sub = first.toLowerCase();
  if (flags.gc || sub === 'gc') {
    const raw = sub === 'gc' ? pos[1] : (flags.gc !== true ? flags.gc : undefined);
    const num = Number(raw);
    const days = (raw !== undefined && Number.isFinite(num) && num >= 0) ? num : 7;
    let n = 0;
    for (const r of scratchList()) { if (Date.now() - r.t >= days * 86400000) { try { fs.unlinkSync(r.path); n++; } catch {} } }
    console.log('scratch gc: removed ' + n + ' (>=' + days + 'd old); left ' + scratchList().length);
    return 0;
  }
  if (sub === 'show' || sub === 'cat') return stashShow(pos[1], flags);
  if (!first || sub === 'list' || sub === 'ls') {
    const rows = scratchList();
    if (!rows.length) { console.log('scratch: none'); return 0; }
    for (const r of rows.slice(0, 20)) console.log(scratchLine(r) + '  [' + r.name + ']');
    if (rows.length > 20) console.log('... ' + (rows.length - 20) + ' more; am stash --gc [days] to clean');
    return 0;
  }
  let text = '';
  if (first === '-' || first === '--stdin') {
    try { text = fs.readFileSync(0, 'utf8'); } catch { text = ''; }
  } else {
    const src = path.resolve(first);
    if (!fs.existsSync(src)) { console.error('stash: not found: ' + first); return 1; }
    if (fs.statSync(src).isDirectory()) { console.error('stash: directory not supported: ' + first); return 1; }
    text = readText(src, '');
  }
  const note = flags.note && flags.note !== true ? String(flags.note).replace(/\s+/g, ' ').slice(0, 140) : '';
  fs.mkdirSync(DIR_SCRATCH, { recursive: true });
  const name = scratchNameFor(first);
  const body = text.replace(/\r\n/g, '\n');
  writeText(path.join(DIR_SCRATCH, name), '# stash note: ' + note + '\n' + body);
  const row = scratchList().find(r => r.name === name);
  console.log(scratchLine(row || { name, path: path.join(DIR_SCRATCH, name), lines: body.split('\n').length, size: body.length, note, first: body.split('\n')[0].slice(0, 110) }) + '  [' + name + ']');
  return 0;
}

// ---- session-start payload: NEXT line + hot zone + project fact + scratch + gaps, total budget ----
function factStatusNext(root) {
  if (!root) return '';
  const txt = readText(path.join(root, 'fact', 'STATUS.md'), '').replace(/\r/g, '');
  const m = /^next:[ ]*(.+)$/m.exec(txt);
  let v = m ? m[1].trim() : '';
  if (!v || v.includes('待填') || v === '无' || /^none$/i.test(v)) v = '';
  return v;
}
function handoffNext() {
  const txt = readText(path.join(DIR_STATE, MACHINE, 'handoff.md'), '').replace(/\r/g, '');
  const m = /^## next action\s*\n([\s\S]*?)(?=\n## |$)/im.exec(txt);
  if (!m) return '';
  const first = m[1].split('\n').map(s => s.trim()).find(s => s) || '';
  if (!first || /^\(none\)$/i.test(first) || /^none$/i.test(first)) return '';
  return first;
}
function nextActionLine(projectDir) {
  const root = findFactRoot(projectDir);
  const v = (root ? factStatusNext(root) : '') || handoffNext();
  return v ? 'NEXT: ' + clip(v, 240) : '';
}
function joinedParts(parts) { return parts.map(p => p.t).join('\n\n'); }
function trimPart(parts, key, budget, note) {
  const s = joinedParts(parts);
  if (s.length <= budget) return s;
  const i = parts.findIndex(p => p.k === key);
  if (i < 0) return s;
  const others = s.length - parts[i].t.length;
  const room = budget - others - note.length;
  if (room < 80) { parts.splice(i, 1); return joinedParts(parts); }
  parts[i].t = parts[i].t.slice(0, room) + note;
  return joinedParts(parts);
}
// Drop order when over start_budget_chars: gaps -> scratch -> fact tail -> memory tail. NEXT is never trimmed.
function buildStart(projectDir) {
  const parts = [];
  const nx = nextActionLine(projectDir);
  if (nx) parts.push({ k: 'next', t: nx });
  parts.push({ k: 'memory', t: readText(FILE_MEMORY, '').trim() });
  const pf = projectFactBlock(projectDir);
  if (pf) parts.push({ k: 'fact', t: pf });
  const sc = scratchSection(3);
  if (sc) parts.push({ k: 'scratch', t: sc });
  const gp = gapsSection(30, 2, 3);
  if (gp) parts.push({ k: 'gaps', t: gp });
  const budget = budgetOf('start_budget_chars', 12000);
  let s = joinedParts(parts);
  for (const k of ['gaps', 'scratch']) {
    if (s.length <= budget) break;
    const i = parts.findIndex(p => p.k === k);
    if (i >= 0) { parts.splice(i, 1); s = joinedParts(parts); }
  }
  if (s.length > budget) s = trimPart(parts, 'fact', budget, '\n_fact block truncated to fit start_budget_chars_');
  if (s.length > budget) s = trimPart(parts, 'memory', budget, '\n_memory truncated to fit start_budget_chars_');
  return s;
}
function renderEntry(e) {
  const out = ['--- id: ' + e.id + ' | ' + e.type + ' | ' + e.created + (e.status !== 'active' ? ' | ' + e.status : '') + ' ---'];
  if (e.fields && (e.fields.summary || e.fields.detail || e.fields.evidence)) {
    out.push('summary: ' + e.fields.summary);
    out.push('confidence: ' + e.confidence);
    out.push('detail: ' + e.fields.detail);
    out.push('evidence: ' + e.fields.evidence);
  } else out.push(e.body.trim());
  return out.join('\n');
}
function cmdBrief(pos, flags) {
  const projectDir = flags.project && flags.project !== true ? String(flags.project) : process.cwd();
  rebuildMemory();
  const mem = readText(FILE_MEMORY, '');
  console.log(mem.trim());
  const terms = path.basename(projectDir).toLowerCase().split(/[^a-z0-9]+/).filter(x => x.length > 2);
  if (terms.length) {
    const query = parseQuery(terms.join(' '));
    const act = listEntries().filter(e => e.status === 'active');
    const ctx = queryContext(act);
    const hits = act.map(e => ({ e, s: scoreEntry(e, query, ctx) })).filter(x => x.s > 0)
      .sort((a, b) => b.s - a.s).slice(0, 5).map(x => x.e);
    if (hits.length) {
      console.log('');
      console.log('## 7. 与本项目名相关的历史条目 (' + path.basename(projectDir) + ')');
      for (const e of hits) console.log(compact(e));
    }
  }
  return 0;
}
function ensureUtf8Bom(file) {
  const b = fs.readFileSync(file);
  if (b.length >= 3 && b[0] === 0xEF && b[1] === 0xBB && b[2] === 0xBF) return;
  fs.writeFileSync(file, BOM + b.toString('utf8'), 'utf8');
}
function findFactRoot(start) {
  let d = path.resolve(start || process.cwd());
  while (d) {
    if (fs.existsSync(path.join(d, 'fact'))) return d;
    const up = path.dirname(d);
    if (up === d) break;
    d = up;
  }
  return '';
}
function projectFactBlock(cwd) {
  const root = findFactRoot(cwd);
  if (!root) return '';
  const factDir = path.join(root, 'fact');
  const cli = path.join(ROOT, 'bin', 'fact.ps1');
  if (!fs.existsSync(cli)) return '## 8. project fact\n- fact/ exists at ' + factDir + '; CLI missing: ' + cli;
  try { ensureUtf8Bom(cli); } catch {}
  const q = (s) => String(s).replace(/'/g, "''");
  const psCmd = '[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false); & \'' + q(cli) + '\' -Project \'' + q(root) + '\'';
  try {
    const out = execFileSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', psCmd], { encoding: 'utf8', timeout: 20000, windowsHide: true });
    if (out && out.trim()) return '## 8. project fact (cwd: ' + root + ')\n' + out.trim();
  } catch (e) {
    return '## 8. project fact (cwd: ' + root + ')\n- fact CLI failed: ' + String((e && (e.stderr || e.message)) || e).split(/\r?\n/)[0];
  }
  return '';
}
function cmdHook(pos, flags) {
  const ev = pos[0] || 'session-start';
  if (ev === 'session-start' && !flags['no-review']) {
    try {
      const root = findFactRoot(process.cwd());
      if (root) addProject(root);
      reviewAll(root || process.cwd(), true);
    } catch {}
  }
  rebuildMemory();
  let ctx = readText(FILE_MEMORY, '').trim();
  if (ev === 'session-start') {
    ctx = buildStart(process.cwd());
  } else {
    const handoffFile = path.join(DIR_STATE, MACHINE, 'handoff.md');
    if (fs.existsSync(handoffFile)) {
      const ho = readText(handoffFile, '').trim();
      // MEMORY.md already embeds the handoff under "## 5." with one heading level added, so a
      // raw includes() never matches and the whole handoff got injected twice per session.
      const flat = (s) => s.replace(/^#+\s*/gm, '').replace(/\s+/g, ' ').trim();
      const hoKey = flat(ho.replace(/^#\s+handoff[^\n]*/i, '')).slice(0, 300);
      if (ho && hoKey && !flat(ctx).includes(hoKey)) ctx += '\n\n' + ho;
    }
  }
  if (flags.plain) { console.log(ctx); return 0; }
  console.log(JSON.stringify({ hookSpecificOutput: { hookEventName: 'SessionStart', additionalContext: ctx } }));
  return 0;
}
function cmdHandoff(pos, flags) {
  ensureDirs();
  const dir = path.join(DIR_STATE, MACHINE);
  fs.mkdirSync(dir, { recursive: true });
  const L = [];
  L.push('# handoff - ' + MACHINE);
  L.push('');
  L.push('updated: ' + nowIso());
  L.push('cwd: ' + process.cwd());
  L.push('');
  const g = (k) => (flags[k] && flags[k] !== true ? String(flags[k]) : '');
  L.push('## state');
  L.push(g('note') || '(none)');
  L.push('');
  L.push('## failed / dead ends');
  L.push(g('failed') || '(none)');
  L.push('');
  L.push('## next action');
  L.push(g('next') || '(none)');
  writeText(path.join(dir, 'handoff.md'), L.join('\n'));
  console.log('handoff written: ' + path.join(dir, 'handoff.md'));
  const fresh = scratchList().filter(r => Date.now() - r.t < 7 * 86400000).length;
  if (fresh) console.log('scratch: ' + fresh + ' recent file(s) in state/scratch (per machine, not exported); clean: am stash --gc');
  rebuildMemory();
  return 0;
}
function cmdExport() {
  const list = listEntries();
  ensureDirs();
  const L = [];
  L.push('<!-- AGENT-MEMORY-BUNDLE v1 -->');
  L.push('# agent memory bundle');
  L.push('exported: ' + nowIso());
  L.push('machine: ' + MACHINE);
  L.push('entries: ' + list.length);
  L.push('');
  L.push('> 用法：把本文件传到另一台机器，执行 am import <本文件>。按 id 去重，只增不改。');
  for (const e of list) {
    L.push('');
    L.push('<!-- ENTRY:' + e.id + ' -->');
    L.push(readText(e.file, '').trim());
  }
  const out = path.join(DIR_EXPORT, 'agent-memory.bundle.md');
  writeText(out, L.join('\n'));
  console.log('exported ' + list.length + ' entries -> ' + out);
  return 0;
}
function cmdImport(pos) {
  const f = pos[0];
  if (!f) throw new Error('usage: am import <bundle.md>');
  const raw = readText(f, '');
  if (!raw) throw new Error('cannot read: ' + f);
  const parts = raw.split(/<!--\s*ENTRY:([^\s]+)\s*-->/).slice(1);
  const have = new Set(listEntries().map(e => e.id));
  let added = 0, skipped = 0;
  for (let i = 0; i < parts.length; i += 2) {
    const id = parts[i].trim();
    const body = (parts[i + 1] || '').trim();
    if (have.has(id)) { skipped++; continue; }
    ensureDirs();
    fs.writeFileSync(path.join(DIR_ENTRIES, id + '.md'), BOM + body + '\n', 'utf8');
    have.add(id); added++;
  }
  rebuildIndex(); rebuildMemory();
  console.log('imported: ' + added + ' new, ' + skipped + ' duplicate(s) skipped');
  return 0;
}
function cmdStats() {
  const list = listEntries();
  const usage = loadUsage();
  const byType = {};
  for (const e of list) byType[e.type] = (byType[e.type] || 0) + 1;
  console.log('root      : ' + ROOT);
  console.log('machine   : ' + MACHINE);
  console.log('entries   : ' + list.length);
  console.log('by type   : ' + JSON.stringify(byType));
  console.log('top hits  :');
  const top = list.map(e => [e.id, e.title, (usage[e.id] && usage[e.id].hits) || 0])
                  .filter(x => x[2] > 0).sort((a, b) => b[2] - a[2]).slice(0, 8);
  if (!top.length) console.log('  (no usage yet)');
  for (const t of top) console.log('  ' + t[2] + 'x  ' + t[0] + '  ' + t[1]);
  const topUsed = list.map(e => [e.id, e.title, (usage[e.id] && usage[e.id].used) || 0])
                      .filter(x => x[2] > 0).sort((a, b) => b[2] - a[2]).slice(0, 8);
  console.log('top used  :');
  if (!topUsed.length) console.log('  (no adopted hits yet - run am used <id> after following a search hit)');
  for (const t of topUsed) console.log('  ' + t[2] + 'x  ' + t[0] + '  ' + t[1]);
  const logLines = readText(FILE_SEARCHLOG, '').split(/\r?\n/).filter(Boolean);
  console.log('searches  : ' + logLines.length + ' logged in ' + FILE_SEARCHLOG);
  console.log('files     : INDEX.md=' + fs.existsSync(FILE_INDEX) + ' MEMORY.md=' + fs.existsSync(FILE_MEMORY) + ' BRIEF.md=' + fs.existsSync(FILE_BRIEF));
  return 0;
}
function cmdDoctor(pos, flags) {
  const fix = !!flags.fix;
  const list = listEntries();
  const ids = new Set(list.map(e => e.id));
  const byId = new Map(list.map(e => [e.id, e]));
  const usage = loadUsage();
  const now = Date.now();
  const rows = [];

  const orphans = Object.keys(usage).filter(k => !ids.has(k));
  if (orphans.length) rows.push({ level: 'ERROR', kind: 'orphan-usage', detail: orphans.join(', '), fixable: true });

  const byTitle = {};
  for (const e of list) {
    if (e.status !== 'active') continue;
    const k = e.title.toLowerCase().replace(/\s+/g, ' ');
    (byTitle[k] = byTitle[k] || []).push(e.id);
  }
  for (const [t, v] of Object.entries(byTitle)) {
    if (v.length > 1) rows.push({ level: 'ERROR', kind: 'duplicate-title', detail: v.join(' = ') + '  (' + t.slice(0, 60) + ')', fixable: false });
  }

  for (const e of list) {
    if (e.supersededBy && !ids.has(e.supersededBy)) {
      rows.push({ level: 'ERROR', kind: 'broken-superseded-by', detail: e.id + ' -> ' + e.supersededBy, fixable: false });
    }
    if (e.supersededBy && e.status === 'active') {
      rows.push({ level: 'WARN', kind: 'status-mismatch', detail: e.id + ' has superseded_by but status active', fixable: false });
    }
    for (const sid of splitIds(e.supersedes)) {
      if (!ids.has(sid)) rows.push({ level: 'ERROR', kind: 'broken-supersedes', detail: e.id + ' <- ' + sid, fixable: false });
      else if (sid === e.id) rows.push({ level: 'ERROR', kind: 'self-supersede', detail: e.id, fixable: false });
      else {
        const old = byId.get(sid);
        if (old && (old.status !== 'superseded' || old.supersededBy !== e.id)) {
          rows.push({ level: 'WARN', kind: 'supersede-one-way', detail: e.id + ' supersedes ' + sid + ' but ' + sid + ' points to ' + (old.supersededBy || '(none)'), fixable: true });
        }
      }
    }
    if (e.status === 'superseded' && !e.supersededBy) {
      rows.push({ level: 'ERROR', kind: 'superseded-without-target', detail: e.id, fixable: false });
    }
    if (e.supersededBy && ids.has(e.supersededBy)) {
      const nw = byId.get(e.supersededBy);
      if (nw && !splitIds(nw.supersedes).includes(e.id)) {
        rows.push({ level: 'WARN', kind: 'supersede-one-way', detail: e.id + ' superseded_by ' + e.supersededBy + ' but new entry does not list it', fixable: true });
      }
    }
    if (e.status === 'active') {
      const pv = globalPolicyCheck(e.title, e.body);
      for (const r of pv.reasons) rows.push({ level: 'WARN', kind: 'global-policy', detail: e.id + ' — ' + r, fixable: false });
    }
  }

  for (const e of list) {
    const miss = [];
    if (!e.created) miss.push('created');
    if (!e.tags.length) miss.push('tags');
    if (e.status === 'active' && !e.source) rows.push({ level: 'WARN', kind: 'no-source', detail: e.id + ' -> provenance missing (pass -source when re-adding)', fixable: false });
    if (e.status === 'active' && !e.confidence) rows.push({ level: 'WARN', kind: 'no-confidence', detail: e.id, fixable: false });
    if (e.status === 'active' && e.confidence && e.confidence !== 'observed') rows.push({ level: 'WARN', kind: 'non-observed', detail: e.id + ' confidence=' + e.confidence, fixable: false });
    const t = Date.parse(e.created || '');
    if (e.created && Number.isNaN(t)) miss.push('created-unparsable');
    else if (e.created && t > now + 3600e3) rows.push({ level: 'WARN', kind: 'future-created', detail: e.id + ' ' + e.created, fixable: false });
    if (miss.length) rows.push({ level: 'ERROR', kind: 'missing-meta', detail: e.id + ' -> ' + miss.join(','), fixable: false });
  }

  for (const g of [[FILE_INDEX, 'INDEX.md'], [FILE_MEMORY, 'MEMORY.md'], [FILE_BRIEF, 'BRIEF.md']]) {
    if (!fs.existsSync(g[0])) { rows.push({ level: 'WARN', kind: 'generated-missing', detail: g[1], fixable: false }); continue; }
    const m = /entries:\s*(\d+)/.exec(readText(g[0], ''));
    if (m && Number(m[1]) !== list.length) {
      rows.push({ level: 'WARN', kind: 'stale-' + g[1].replace('.md', '').toLowerCase(), detail: 'says ' + m[1] + ' entries, dir has ' + list.length, fixable: true });
    }
  }

  const byType = list.reduce((a, e) => (a[e.type] = (a[e.type] || 0) + 1, a), {});
  console.log('am doctor');
  console.log('  root     : ' + ROOT);
  console.log('  entries  : ' + list.length + ' ' + JSON.stringify(byType));
  console.log('  usage    : ' + Object.keys(usage).length + ' key(s), orphan ' + orphans.length);
  const hard = rows.filter(r => r.level === 'ERROR' && !(fix && r.fixable));
  console.log('  issues   : ' + rows.length + ' (' + hard.length + ' need a human)');
  for (const r of rows) {
    const tail = fix && r.fixable ? '  -> FIXED' : (r.fixable ? '  (re-run with --fix)' : '');
    console.log('  ' + r.level + ' [' + r.kind + '] ' + r.detail + tail);
  }
  if (fix && orphans.length) {
    for (const k of orphans) delete usage[k];
    saveUsage(usage);
    console.log('  fixed    : dropped ' + orphans.length + ' orphan usage key(s)');
  }
  if (fix) {
    let linked = 0;
    for (const e of list) {
      for (const sid of splitIds(e.supersedes)) {
        const old = byId.get(sid);
        if (!old || sid === e.id) continue;
        if (old.status !== 'superseded' || old.supersededBy !== e.id) { markSuperseded(sid, e.id); linked++; }
      }
      if (e.supersededBy && ids.has(e.supersededBy)) {
        const nf = path.join(DIR_ENTRIES, e.supersededBy + '.md');
        let nt = readText(nf, '');
        const ne = parseEntryText(nf, nt);
        const sup = splitIds(ne.supersedes);
        if (!sup.includes(e.id)) { nt = setMetaField(nt, 'supersedes', [...sup, e.id].join(',')); writeText(nf, nt); linked++; }
      }
    }
    if (linked) console.log('  fixed    : reconciled ' + linked + ' supersede link(s)');
  }
  rebuildIndex(); rebuildMemory();
  return hard.length ? 1 : 0;
}

// ---------- project registry + auto review + eval ----------
const FILE_PROJECTS = path.join(DIR_STATE, 'projects.txt');
const FILE_REVIEWLOG = path.join(DIR_STATE, 'review-log.jsonl');
const FILE_EVALCASES = path.join(ROOT, 'eval', 'cases.json');
const FILE_EVALLOG = path.join(DIR_STATE, 'eval-log.jsonl');

function loadProjects() {
  const raw = readText(FILE_PROJECTS, '');
  return [...new Set(raw.split(/\r?\n/).map(s => s.trim()).filter(Boolean).map(s => s.replace(/[\\/]+$/, '')))];
}
function saveProjects(list) {
  ensureDirs();
  writeText(FILE_PROJECTS, [...new Set(list)].join('\n') + '\n');
}
function addProject(dir) {
  if (!dir) return;
  try { dir = path.resolve(dir).replace(/[\\/]+$/, ''); } catch {}
  const list = loadProjects();
  if (!list.includes(dir)) { list.push(dir); saveProjects(list); }
}

function parseFactFields(raw) {
  const text = String(raw || '').replace(/^\uFEFF/, '');
  const m = /^---\r?\n([\s\S]*?)\r?\n---/.exec(text);
  const f = {};
  if (m) for (const line of m[1].split(/\r?\n/)) {
    const i = line.indexOf(':');
    if (i > 0) f[line.slice(0, i).trim()] = line.slice(i + 1).trim();
  }
  return f;
}

const FACT_MARKERS = ['触发条件', '根因', '正确做法', '试过但不行'];
const FACT_SKIP_TAGS = new Set(['breaks', 'the', 'and', 'after', 'before', 'when', 'with', 'not']);

function factTagsFromSlug(slug) {
  const tags = slug.split('-').filter(x => x && x.length > 1 && !FACT_SKIP_TAGS.has(x)).slice(0, 3);
  return tags.length ? tags.join(',') : slug;
}

function normTitle(s) { return String(s || '').toLowerCase().replace(/[\s，。；：、,.;:!?！？"'`（）()]/g, ''); }

// Entry size budget. One topic per entry; over-budget writes are refused by createEntry.
const ENTRY_BUDGET_DEFAULT = { title: 40, symptom: 60, root: 150, fix: 200, verify: 300, evidence: 300, failed: 150, trigger: 120, conclusion: 300 };
function entryBudget() {
  const c = loadConfig();
  return Object.assign({}, ENTRY_BUDGET_DEFAULT, (c && c.entry_budget) || {});
}
function shortTitle(s, max) {
  const t = String(s || '').replace(/\s+/g, ' ').trim();
  if (t.length <= max) return t;
  let cut = -1;
  for (const sep of ['：', '；', '。', '，', '、', '; ', ', ']) {
    const i = t.lastIndexOf(sep, max - 1);
    if (i >= Math.floor(max * 0.4) && i > cut) cut = i;
  }
  return (cut > 0 ? t.slice(0, cut) : t.slice(0, max)).trim();
}

function reviewProject(root) {
  const out = { project: root, promoted: [], skipped: [], errors: [] };
  const factDir = path.join(root, 'fact');
  if (!fs.existsSync(factDir)) { out.errors.push('no fact/ dir'); return out; }
  const pending = fs.readdirSync(factDir).filter(f => /^pending-.*\.md$/.test(f));
  const activeTitles = new Set(listEntries().filter(e => e.status === 'active').map(e => normTitle(e.title)));
  const fhyg = factHygiene(root);
  const promotedHere = [];
  let changed = false;
  for (const file of pending) {
    const full = path.join(factDir, file);
    const f = parseFactFields(readText(full, ''));
    const slug = file.replace(/^pending-/, '').replace(/\.md$/, '');
    const missing = [];
    for (const k of ['summary', 'confidence', 'detail', 'evidence']) if (!f[k]) missing.push(k);
    const bad = [];
    if (missing.length) bad.push('missing ' + missing.join(','));
    if (Object.values(f).some(v => String(v).includes('〔待填〕'))) bad.push('placeholder');
    if (!['observed', 'inferred'].includes(f.confidence)) bad.push('confidence=' + f.confidence);
    if (f.confidence !== 'observed') bad.push('needs observed (confidence=' + f.confidence + ')');
    for (const mk of FACT_MARKERS) if (!String(f.detail || '').includes(mk)) bad.push('detail missing ' + mk);
    const pv = globalPolicyCheck(f.summary, [f.detail, f.evidence].join('\n'), { allowSecretScrub: true });
    if (!pv.ok) for (const r of pv.reasons) bad.push('global-policy: ' + r);
    const titleTxt = shortTitle(f.summary, entryBudget().title);
    if (normTitle(titleTxt) && activeTitles.has(normTitle(titleTxt))) bad.push('duplicate of active global entry');
    const evtxt = String(f.evidence || '');
    if (evtxt && !/→|->|\$|https?:\/\/|evidence\/|sha256=/.test(evtxt)) bad.push('evidence lacks verifiable command → output shape');
    const ftxt = [f.summary, f.detail, f.evidence].join('\n');
    if (FACT_INJECTION_RES.some(re => re.test(ftxt))) bad.push('instruction-like content (memory injection pattern)');
    try {
      const sibs = fs.readdirSync(factDir).filter(x => /^(pending|x|q|v)-.*\.md$/.test(x) && x !== file);
      for (const sib of sibs) {
        if (sib.startsWith('pending-') && sib.localeCompare(file) > 0) continue;
        const sf = parseFactFields(readText(path.join(factDir, sib), ''));
        const sim = factSimilarity(
          { summary: String(f.summary || ''), slug: file.replace(/\.md$/, '') },
          { summary: String(sf.summary || ''), slug: sib.replace(/\.md$/, '') }
        );
        if (sim >= fhyg.dedupe) { bad.push('similar to ' + sib + ' (' + sim.toFixed(2) + ')'); break; }
      }
    } catch {}
    for (const ph of promotedHere) {
      const sim = factSimilarity(
        { summary: String(f.summary || ''), slug: file.replace(/\.md$/, '') },
        ph
      );
      if (sim >= fhyg.dedupe) { bad.push('similar to promoted ' + ph.slug + ' (' + sim.toFixed(2) + ')'); break; }
    }
    if (bad.length) { out.skipped.push({ file, reasons: bad }); continue; }
    const d = String(f.detail);
    const pos = FACT_MARKERS.map(mk => d.indexOf(mk));
    const pick = (i) => {
      const start = pos[i] + FACT_MARKERS[i].length;
      const end = i + 1 < FACT_MARKERS.length ? pos[i + 1] : d.length;
      return d.slice(start, end).trim().replace(/^[：:]\s*/, '').replace(/^(是|为)\s*/, '');
    };
    try {
      const made = createEntry('lesson', titleTxt, {
        conclusion: f.summary,
        symptom: pick(0), root: pick(1), fix: pick(2), failed: pick(3),
        verify: f.evidence,
        tags: factTagsFromSlug(slug),
        source: 'fact/' + file,
        confidence: 'observed'
      });
      activeTitles.add(normTitle(titleTxt));
      promotedHere.push({ summary: String(f.summary || ''), slug: file.replace(/\.md$/, '') });
      const arch = path.join(factDir, '.promoted');
      fs.mkdirSync(arch, { recursive: true });
      fs.renameSync(full, path.join(arch, file));
      out.promoted.push({ id: made.id, file });
      changed = true;
    } catch (e) {
      out.errors.push(file + ': ' + String(e && e.message || e));
    }
  }
  if (changed) {
    try {
      execFileSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', path.join(ROOT, 'bin', 'fact.ps1'), '-Project', root, 'index'], { stdio: 'ignore', timeout: 20000, windowsHide: true });
    } catch {}
  }
  return out;
}

function reviewAll(extraProject, quiet) {
  if (extraProject) {
    const r0 = findFactRoot(extraProject);
    if (r0) addProject(r0);
  }
  const cwdRoot = findFactRoot(process.cwd());
  if (cwdRoot) addProject(cwdRoot);
  const projects = loadProjects().filter(p => fs.existsSync(path.join(p, 'fact')));
  const results = [];
  for (const p of projects) results.push(reviewProject(p));
  const promoted = results.flatMap(r => r.promoted.map(x => ({ ...x, project: r.project })));
  const skipped = results.flatMap(r => r.skipped.map(x => ({ ...x, project: r.project })));
  if (promoted.length) { rebuildIndex(); rebuildMemory(); }
  const row = { ts: nowIso(), projects: projects.length, promoted: promoted.length, held: skipped.length, promoted_ids: promoted.map(x => x.id) };
  try { fs.appendFileSync(FILE_REVIEWLOG, JSON.stringify(row) + '\n', 'utf8'); } catch {}
  if (!quiet) {
    console.log('review: projects=' + projects.length + ' promoted=' + promoted.length + ' held=' + skipped.length);
    for (const p of promoted) console.log('  PROMOTED ' + p.id + ' <- ' + p.project + ' fact/' + p.file);
    for (const s of skipped) console.log('  HELD ' + s.project + ' fact/' + s.file + '  (' + s.reasons.join('; ') + ')');
  }
  return results;
}

function cmdReview(pos, flags) {
  const extra = flags.project && flags.project !== true ? String(flags.project) : (pos[0] || '');
  reviewAll(extra || '', !!flags.quiet);
  return 0;
}

function cmdStart(pos, flags) {
  const projectDir = flags.project && flags.project !== true ? String(flags.project) : (pos[0] || process.cwd());
  const root = findFactRoot(projectDir);
  if (root) addProject(root);
  reviewAll(root || projectDir, true);
  rebuildMemory();
  console.log(buildStart(projectDir));
  return 0;
}

function cmdEval() {
  ensureDirs();
  const active = listEntries().filter(e => e.status === 'active');
  let cases = null;
  try { cases = JSON.parse(readText(FILE_EVALCASES, '')); } catch {}
  if (!Array.isArray(cases)) cases = [];
  // Always append derived cases (each active entry queried by its own title), so eval
  // covers the store as it grows instead of relying on a stale fixture file.
  if (active.length) cases = cases.concat(active.slice(0, 100).map(e => ({ query: e.title, must_hit: e.id })));
  if (!cases.length) {
    cases.push({ query: 'zzzx_no_such_topic_qqq', must_miss: true });
    writeText(FILE_EVALCASES, JSON.stringify(cases, null, 1) + '\n');
  }
  let pass = 0, fail = 0;
  const failures = [];
  for (const c of cases) {
    const hits = searchEntries(String(c.query || ''), 5, false);
    let ok = true;
    if (c.must_hit) ok = hits.some(h => h.e.id === c.must_hit || h.e.title === c.must_hit || h.e.title.toLowerCase().includes(String(c.must_hit).toLowerCase()));
    if (c.must_miss) ok = hits.length === 0;
    if (ok) pass++; else { fail++; failures.push(c.query + (c.must_hit ? ' (missed ' + c.must_hit + ')' : ' (should not hit)')); }
  }
  const briefChars = readText(FILE_BRIEF, '').length;
  const row = { ts: nowIso(), cases: cases.length, pass, fail, brief_chars: briefChars };
  try { fs.appendFileSync(FILE_EVALLOG, JSON.stringify(row) + '\n', 'utf8'); } catch {}
  console.log('eval: cases=' + cases.length + ' pass=' + pass + ' fail=' + fail + ' brief_chars=' + briefChars);
  for (const f of failures) console.log('  FAIL ' + f);
  return fail ? 1 : 0;
}

// ---------- MCP stdio server ----------
const MCP_TOOLS = [
  { name: 'am_start', description: 'Session start for DSH. Runs auto review/promote of pending drafts, rebuilds indexes, returns NEXT line + global hot zone + project fact block + recent scratch pointers + memory gaps. CALL THIS FIRST in every new session.', inputSchema: { type: 'object', properties: { project: { type: 'string' } } } },
  { name: 'am_brief', description: 'Load global agent memory hot zone: high-frequency pitfalls, decisions, env facts, last handoff.', inputSchema: { type: 'object', properties: { project: { type: 'string' } } } },
  { name: 'am_review', description: 'Scan registered projects fact/pending-*.md and auto-promote observed+complete drafts into global memory (archive to fact/.promoted/).', inputSchema: { type: 'object', properties: { project: { type: 'string' } } } },
  { name: 'am_search', description: 'Search active entries in the global memory store. Call before debugging any error; a hit means the fix is already known. After actually following one hit, call am_used with its id.', inputSchema: { type: 'object', properties: { query: { type: 'string' }, limit: { type: 'number' } }, required: ['query'] } },
  { name: 'am_used', description: 'Mark an entry as actually adopted after a search hit; used counts outweigh shown counts and drive the hot-zone decay ranking.', inputSchema: { type: 'object', properties: { id: { type: 'string' } }, required: ['id'] } },
  { name: 'am_add', description: 'Record an entry into the global store (machine-wide, every agent reads it). Admitted if any one of: (1) passes the Write Gate five questions: changes next behavior (preference/boundary/pattern) / commitment someone relies on (deadline/deliverable/follow-up) / decision worth remembering reasoning (X over Y) / stable fact that recurs (not different tomorrow) / user explicitly said "remember this"; (2) this computer env config (tool paths, PowerShell/Node versions, OS/command quirks) — auto-record; (3) user explicitly demanded global storage: pass user_request=true. source is REQUIRED (-source); confidence defaults observed, only observed unless user_request; secrets/PII scrubbed to <REDACTED:*>, <private> spans dropped; registered project paths and STATUS text rejected unless user_request. Include failed paths; replaces old entries via supersedes / am merge.', inputSchema: { type: 'object', properties: { type: { type: 'string' }, title: { type: 'string' }, symptom: { type: 'string' }, trigger: { type: 'string' }, root: { type: 'string' }, fix: { type: 'string' }, verify: { type: 'string' }, failed: { type: 'string' }, tags: { type: 'string' }, supersedes: { type: 'string' }, source: { type: 'string' }, confidence: { type: 'string', enum: ['observed', 'inferred'] }, user_request: { type: 'boolean' }, scope: { type: 'string' } }, required: ['title', 'source'] } },
  { name: 'am_handoff', description: 'Write end-of-session handoff so the next session (any agent, any machine) resumes instead of re-deriving.', inputSchema: { type: 'object', properties: { note: { type: 'string' }, failed: { type: 'string' }, next: { type: 'string' } } } },
];
function mcpCall(name, args) {
  args = args || {};
  if (name === 'am_start') {
    const dir = String(args.project || process.cwd());
    const root = findFactRoot(dir);
    if (root) addProject(root);
    reviewAll(root || dir, true);
    rebuildMemory();
    return buildStart(dir);
  }
  if (name === 'am_review') {
    const dir = String(args.project || '');
    const root = dir ? findFactRoot(dir) : '';
    if (root) addProject(root);
    reviewAll(root || dir, false);
    return 'review done';
  }
  if (name === 'am_brief') {
    rebuildMemory();
    return readText(FILE_MEMORY, '').trim();
  }
  if (name === 'am_search') {
    const q = String(args.query || '');
    const limit = Number(args.limit) > 0 ? Math.floor(Number(args.limit)) : 5;
    const hits = searchEntries(q, limit, false);
    logSearch(q, hits);
    if (!hits.length) return 'NO HIT for: ' + q;
    hits.forEach(h => bump(h.e.id));
    return hits.map(h => renderEntry(h.e)).join('\n\n---\n\n') +
      '\n\n# if you follow one, call am_used with its id';
  }
  if (name === 'am_used') {
    return recordUsed(String(args.id || ''));
  }
  if (name === 'am_add') {
    const fakePos = [String(args.type || 'lesson'), String(args.title || '')];
    const flags = {};
    for (const k of ['symptom', 'trigger', 'root', 'fix', 'verify', 'failed', 'tags', 'supersedes', 'source', 'scope', 'evidence', 'rejected', 'confidence']) if (args[k]) flags[k] = args[k];
    if (args.user_request) flags['user-request'] = true;
    cmdAdd(fakePos, flags);
    return 'recorded: ' + args.title;
  }
  if (name === 'am_handoff') {
    cmdHandoff([], args);
    return 'handoff written';
  }
  throw new Error('unknown tool: ' + name);
}
function cmdMcp() {
  ensureDirs();
  let buf = '';
  process.stdin.setEncoding('utf8');
  const send = (o) => process.stdout.write(JSON.stringify(o) + '\n');
  process.stdin.on('data', (chunk) => {
    buf += chunk;
    let idx;
    while ((idx = buf.indexOf('\n')) >= 0) {
      const line = buf.slice(0, idx).trim();
      buf = buf.slice(idx + 1);
      if (!line) continue;
      let msg; try { msg = JSON.parse(line); } catch { continue; }
      try {
        if (msg.method === 'initialize') {
          send({ jsonrpc: '2.0', id: msg.id, result: { protocolVersion: '2024-11-05', capabilities: { tools: {} }, serverInfo: { name: 'agent-memory', version: '3.0.0' } } });
        } else if (msg.method === 'tools/list') {
          send({ jsonrpc: '2.0', id: msg.id, result: { tools: MCP_TOOLS } });
        } else if (msg.method === 'tools/call') {
          const logs = [];
          const origLog = console.log;
          console.log = (...a) => logs.push(a.map(String).join(' '));
          let text = '';
          try { text = String(mcpCall(msg.params.name, msg.params.arguments)); }
          finally { console.log = origLog; }
          if (logs.length) text += (text ? '\n' : '') + logs.join('\n');
          send({ jsonrpc: '2.0', id: msg.id, result: { content: [{ type: 'text', text }] } });
        } else if (msg.method && msg.id !== undefined) {
          send({ jsonrpc: '2.0', id: msg.id, error: { code: -32601, message: 'method not found: ' + msg.method } });
        }
      } catch (e) {
        if (msg.id !== undefined) send({ jsonrpc: '2.0', id: msg.id, error: { code: -32603, message: String(e && e.message || e) } });
      }
    }
  });
  return null;
}

// ---------- pointer block installer ----------
const POINTER_BEGIN = '<!-- AGENT-MEMORY:BEGIN -->';
const POINTER_END = '<!-- AGENT-MEMORY:END -->';
function pointerBlock() {
  return [
    POINTER_BEGIN,
    '## Agent memory + project fact - cold-start contract (LLM-readable; order is mandatory)',
    '- STORES: global ' + ROOT + ' (BRIEF.md=rules, MEMORY.md=hot zone, entries/=detail, state/=usage+search-log+scratch) | project <project>/fact/ (4 fields per fact/_TEMPLATE.md; rules in fact/_spec.json).',
    '- GLOBAL POLICY（全局库全机所有 agent 可读；入全局满足任一即可）: (1) 过 Write Gate 五问（任一为是）: 会改变下次行为吗？（偏好、边界、做法模式） / 是不是别人正依赖的承诺？（截止时间、交付物、后续事项） / 是不是值得记住理由的决策？（为什么选 X 不选 Y） / 是不是以后还会再出现的稳定事实？（不会明天就变） / 你是不是明确说过「记住这个」？——都不满足不写。(2) 这台电脑的环境配置自动记录: 工具路径、PowerShell/Node 等版本、系统/命令怪癖（agent 发现即写，无需问用户）。(3) 用户明确要求进全局的条目: 加 `-user-request`（跳过五问/路径/STATUS 限制，仍脱敏）。硬规则: `-source "<where>"` 必填、默认只收 observed（-user-request 可 inferred）；密钥/token/密码/邮箱/内网 IP 自动擦成 `<REDACTED:*>`、`<private>` 段丢弃；登记项目路径与 STATUS 形状文本拒收；`am review` 自动晋升 observed+完整 pending 草稿并归档 fact/.promoted/。',
    '- SESSION START (mandatory order; no human gate):',
    '  1) run `am start` — auto review/promote pending, rebuild, print NEXT line + global hot zone + project fact block + last scratch pointers + memory gaps. If it reports no project fact/: run `fact init` once at the project root, then `am start`.',
    '  2) before debugging: run `am search "<raw error snippet>"` and `fact search "<keyword>"` (ranked) or `fact grep "<regex>"`. Hit adopted -> `am used <id>` / `fact used <slug>`; detail -> `fact show <slug>`.',
    '- SHORT-TERM (context offload): tool output >60 lines or >4KB never goes into context — write it to a file, run `am stash <file> --note "<what this is>"` (or pipe stdin to `am stash -`), keep only the printed `[scratch] ...` line in context; read back with `am stash show <name> [--lines N]` (`--tail` for the end); `am stash` lists them; `am stash --gc 7` cleans. Scratch lives in state/scratch (per machine, never exported), so point at it instead of re-reading the output.',
    '- WRITE (agent completes end-to-end; do not ask the user to review or promote; global store is machine-wide so only universal, non-secret content may enter):',
    '  - project-only conclusion: `fact new <slug>` -> fill summary/confidence/detail/evidence per fact/_TEMPLATE.md -> `fact check` ERR=0 (similar entries are WARN). Leave it as pending-<slug>.md; `am review` auto-promotes observed+complete ones after evidence-shape, injection and dedupe gates; promotes to global memory and archives under fact/.promoted/.',
    '  - global entry (Write Gate 五问任一为是 / 这台电脑环境配置自动记 / 用户明确要求加 `-user-request`): `am add <type> "<title>" -symptom "..." -root "..." -fix "..." -verify "..." -failed "..." -source "<where>" -tags a,b` (`-source` required; observed default); replaced entry with `-supersedes <old-id>`; duplicates: `am merge "<title>" --ids id1,id2 ...`.',
    '- SESSION END (order): overwrite project fact/STATUS.md (`fact status new` shell; doing/next/blocked) -> `am handoff -note "..." -failed "..." -next "..."`. Stale scratch files: `am stash --gc 7`.',
    '- MAINTAIN (automatic): session start runs review; Windows task AgentMemory-Review runs `am review`; `am doctor --fix`; `am eval`; `am searches [N]`; `am gaps [days] [--min N]` (repeated zero-hit queries = candidates for fact/pending-<slug>.md, never auto-written); `fact check`; `fact index`; `fact stale` (stale list); `fact consolidate` (merge / reverify proposals, read-only); `fact eval` (hit@k over derived + fixture queries). Cross-machine: `am export` -> `am import <file>` (id-deduped).',
    '- MCP (DSH): `mcp__am__am_start` / `am_brief` / `am_search` / `am_used` / `am_add` / `am_review` / `am_handoff`.',
    POINTER_END
  ].join('\n');
}
function cmdInstall(pos, flags) {
  const repo = flags.repo && flags.repo !== true ? String(flags.repo) : process.cwd();
  const targets = [];
  const agentsMd = path.join(repo, 'AGENTS.md');
  targets.push(agentsMd);
  const claudeMd = path.join(repo, 'CLAUDE.md');
  if (fs.existsSync(claudeMd)) targets.push(claudeMd);
  const traeDir = path.join(repo, '.trae', 'rules');
  if (fs.existsSync(path.join(repo, '.trae'))) { fs.mkdirSync(traeDir, { recursive: true }); targets.push(path.join(traeDir, 'project_rules.md')); }
  for (const t of targets) {
    let cur = readText(t, '');
    const block = pointerBlock();
    if (cur.includes(POINTER_BEGIN) && cur.includes(POINTER_END)) {
      cur = cur.replace(new RegExp(POINTER_BEGIN + '[\\s\\S]*?' + POINTER_END), block);
    } else {
      cur = cur.trim();
      cur = cur ? cur + '\n\n' + block + '\n' : block + '\n';
    }
    writeText(t, cur);
    console.log('pointer written: ' + t);
  }
  return 0;
}
function cmdPath(flags) {
  console.log('root=' + ROOT);
  console.log('memory=' + FILE_MEMORY);
  console.log('index=' + FILE_INDEX);
  console.log('entries=' + DIR_ENTRIES);
  console.log('handoff=' + path.join(DIR_STATE, MACHINE, 'handoff.md'));
  console.log('mcp=node "' + path.join(ROOT, 'bin', 'am.mjs') + '" mcp');
  return 0;
}

// ---------- project fact bootstrap (idempotent) ----------
const DIR_TEMPLATE = path.join(ROOT, 'template');
const FILE_FACT_BLOCK = path.join(DIR_TEMPLATE, 'AGENTS.fact.md');
const FACT_BEGIN = '<!-- FACT:BEGIN -->';
const FACT_END = '<!-- FACT:END -->';
const FACT_FILES = ['_spec.json', '_TEMPLATE.md', 'README.md'];

function upsertManaged(file, begin, end, body) {
  const cur = readText(file, '');
  const block = String(body).trim();
  if (!block) return false;
  const i = cur.indexOf(begin);
  const j = cur.indexOf(end);
  let next;
  if (i >= 0 && j > i) next = cur.slice(0, i) + block + cur.slice(j + end.length);
  else {
    const base = cur.trim();
    next = base ? base + '\n\n' + block : block;
  }
  next = next.trim();
  if (next === cur.trim()) return false;
  writeText(file, next + '\n');
  return true;
}

function cmdInit(pos, flags) {
  ensureDirs();
  const target = path.resolve(pos[0] && pos[0] !== true ? String(pos[0]) : process.cwd());
  let st = null;
  try { st = fs.statSync(target); } catch {}
  if (!st || !st.isDirectory()) throw new Error('not a directory: ' + target);
  const say = (s) => console.log(s);
  const force = !!(flags.force || flags.f);
  say('== am init ==');
  say('target : ' + target);

  const factDir = path.join(target, 'fact');
  if (fs.existsSync(factDir)) say('fact   : kept    ' + factDir);
  else { fs.mkdirSync(factDir, { recursive: true }); say('fact   : created ' + factDir); }

  for (const name of FACT_FILES) {
    const src = path.join(DIR_TEMPLATE, 'fact', name);
    const dst = path.join(factDir, name);
    const body = readText(src, '');
    if (!body) { say('file   : NO TEMPLATE ' + src); continue; }
    const exists = fs.existsSync(dst);
    if (exists && !force) { say('file   : kept    ' + dst); continue; }
    writeText(dst, body);
    say('file   : ' + (exists ? 'wrote   ' : 'created ') + dst);
  }

  const agentsMd = path.join(target, 'AGENTS.md');
  const hadAgents = fs.existsSync(agentsMd);
  let changed = false;
  const factBlock = readText(FILE_FACT_BLOCK, '');
  if (!factBlock) say('agents : NO TEMPLATE ' + FILE_FACT_BLOCK);
  else changed = upsertManaged(agentsMd, FACT_BEGIN, FACT_END, factBlock) || changed;
  changed = upsertManaged(agentsMd, POINTER_BEGIN, POINTER_END, pointerBlock()) || changed;
  say('agents : ' + (changed ? (hadAgents ? 'updated ' : 'created ') : 'kept    ') + agentsMd);

  say('');
  say('done. prefix rules: x- blocked / q- uncertain / v- workable / pending- draft for review');
  return 0;
}

function cmdNudge() {
  let input = '';
  try { input = fs.readFileSync(0, 'utf8'); } catch {}
  let payload = {};
  try { payload = JSON.parse(input); } catch {}
  const sid = String(payload.session_id || 'nosession').replace(/[^A-Za-z0-9_.-]/g, '_');
  const tp = payload.transcript_path || '';
  const markDir = path.join(DIR_STATE, MACHINE);
  fs.mkdirSync(markDir, { recursive: true });
  const mark = path.join(markDir, 'nudged-' + sid + '.txt');
  if (fs.existsSync(mark)) return 0;
  let errCount = 0;
  let alreadyAdded = false;
  if (tp && fs.existsSync(tp)) {
    const lines = readText(tp, '').split(/\r?\n/);
    for (const l of lines) {
      if (l.indexOf('"is_error":true') >= 0 || l.indexOf('"is_error": true') >= 0) errCount++;
      if (l.indexOf('am add') >= 0 || l.indexOf('am.mjs\" add') >= 0 || l.indexOf('fact/pending') >= 0 || l.indexOf('fact\\pending') >= 0 || l.indexOf('fact new') >= 0 || l.indexOf('fact check') >= 0) alreadyAdded = true;
    }
  }
  if (errCount === 0 || alreadyAdded) return 0;
  const reason = '本次会话里有 ' + errCount + ' 次工具调用报错。收尾前先检查：这些错误里有值得跨会话复用的坑吗？有就 fact search <词> 查重 → fact new <slug> 按 fact/_TEMPLATE.md 四字段写 → fact check → 留 pending-<slug>.md，am review 自动晋升 observed+完整条目；无关紧要或一次性的直接结束。';
  console.log(JSON.stringify({ decision: 'block', reason }));
  fs.writeFileSync(mark, nowIso(), 'utf8');
  return 0;
}
function cmdPack(pos, flags) {
  const outDir = (flags.out && flags.out !== true) ? String(flags.out) : path.join(HOME, 'Desktop');
  fs.mkdirSync(outDir, { recursive: true });
  const src = path.join(HOME, '.agents');
  const stage = path.join(os.tmpdir(), 'agents-pack-' + Date.now());
  fs.rmSync(stage, { recursive: true, force: true });
  fs.mkdirSync(stage, { recursive: true });

  const skip = (p) => {
    const rel = path.relative(src, p).replace(/\\/g, '/');
    if (rel === '') return true;
    if (rel.startsWith('.git')) return false;
    if (rel.startsWith('memory/state')) return false;
    if (rel.includes('node_modules')) return false;
    if (/_patch-.*\.cjs$/.test(rel)) return false;
    return true;
  };
  // dereference: never carry junctions/symlinks across machines - materialize the real content
  fs.cpSync(src, stage, { recursive: true, filter: skip, dereference: true });

  const readme = [
    'AGENT MEMORY - \u642c\u8fc1\u8bf4\u660e\uff08\u62c9\u5230\u53e6\u4e00\u53f0\u7535\u8111\uff09',
    '',
    '\u4e09\u6b65\uff1a',
    '1) \u628a\u672c\u5305\u5185\u5bb9\u89e3\u538b\u5230  %USERPROFILE%\\.agents   \uff08\u6ca1\u6709\u5c31\u65b0\u5efa\uff1b\u5df2\u6709\u5c31\u8986\u76d6\u5408\u5e76\uff09',
    '2) \u53cc\u51fb  .agents\\bootstrap.cmd   \uff08\u4e00\u952e\u63a5\u7ebf\uff1aPATH + \u6240\u6709 agent \u6307\u9488 + Claude hook + MCP\uff09',
    '3) \u91cd\u65b0\u5f00\u4e00\u4e2a\u7ec8\u7aef\uff0c\u8dd1  am brief   \u9a8c\u8bc1',
    '',
    '\u9a8c\u8bc1\u6210\u529f\u7684\u6807\u5fd7\uff1a',
    '- am stats \u80fd\u5217\u51fa\u6761\u76ee\u6570\uff08\u5e94\u4e0e\u6e90\u673a\u5668\u4e00\u81f4\uff09',
    '- \u65b0\u5f00 Claude Code \u4f1a\u8bdd\uff0c\u4e0a\u4e0b\u6587\u91cc\u51fa\u73b0 GLOBAL AGENT MEMORY - hot zone',
    '- am path \u8f93\u51fa\u7684 root \u662f\u65b0\u673a\u5668\u7684\u7528\u6237\u76ee\u5f55',
    '',
    '\u5305\u542b\uff1amemory/\uff08\u8bb0\u5fc6\u5e93\u4e0e CLI\uff09\u3001skills/\u3001AGENTS.md\u3001.gitignore',
    '\u4e0d\u5305\u542b\uff1amemory/state/\uff08\u672c\u673a\u8fd0\u884c\u65f6\u72b6\u6001\uff09\u3001.git/',
    '',
    '\u540e\u7eed\u8ddf\u8fdb\uff1a\u4e24\u53f0\u673a\u5668\u5404\u81ea am export\uff0c\u4e92\u76f8 am import <bundle>\uff0c\u6309 id \u53bb\u91cd\u5e76\u5408\u3002'
  ].join('\n');
  fs.writeFileSync(path.join(stage, '00-先读我.txt'), readme, 'utf8');

  const bootCmd = '@echo off\r\nnode "%~dp0memory\\bin\\am.mjs" bootstrap %*\r\necho.\r\npause\r\n';
  fs.writeFileSync(path.join(stage, 'bootstrap.cmd'), bootCmd, 'ascii');

  const d = new Date();
  const p2 = (n) => String(n).padStart(2, '0');
  const zipName = 'agent-memory-' + MACHINE + '-' + d.getFullYear() + p2(d.getMonth() + 1) + p2(d.getDate()) + '.zip';
  const zipPath = path.join(outDir, zipName);
  try { fs.rmSync(zipPath, { force: true }); } catch {}
  execFileSync('powershell', ['-NoProfile', '-NonInteractive', '-Command',
    'Compress-Archive -Path \'' + stage + '\\*\' -DestinationPath \'' + zipPath + '\' -Force'],
    { stdio: 'inherit' });
  fs.rmSync(stage, { recursive: true, force: true });

  const size = fs.statSync(zipPath).size;
  const n = listEntries().length;
  console.log('packed  : ' + zipPath);
  console.log('size    : ' + (size / 1024 / 1024).toFixed(2) + ' MB');
  console.log('entries : ' + n);
  console.log('');
  console.log('\u53e6\u4e00\u53f0\u7535\u8111\uff1a\u89e3\u538b\u5230 %USERPROFILE%\\.agents  ->  \u53cc\u51fb bootstrap.cmd  ->  am brief');
  return 0;
}
function cmdBootstrap(pos, flags) {
  ensureDirs();
  const say = (s) => console.log(s);
  const BIN = path.join(ROOT, 'bin');
  say('== am bootstrap ==');
  say('node   : ' + process.version);
  say('home   : ' + HOME);
  say('root   : ' + ROOT);
  say('');

  // 1) user PATH (idempotent, user scope) - skipped with --no-path (dry runs / sandbox tests)
  if (flags['no-path'] || flags['noPath']) { say('path    : SKIPPED (--no-path)'); } else try {
    const ps = "$p=[Environment]::GetEnvironmentVariable('Path','User'); if($p -notlike '*" + BIN + "*'){[Environment]::SetEnvironmentVariable('Path', ($p.TrimEnd(';') + ';" + BIN + "'), 'User'); 'ADDED'} else { 'PRESENT' }";
    const r = execFileSync('powershell', ['-NoProfile', '-NonInteractive', '-Command', ps], { encoding: 'utf8' }).trim();
    say('path    : ' + r + '  -> ' + BIN);
  } catch (e) { say('path    : FAILED ' + e.message); }

  // 2) pointer blocks into every harness that exists
  const ptrTargets = [path.join(HOME, '.agents', 'AGENTS.md')];
  if (fs.existsSync(path.join(HOME, '.claude'))) ptrTargets.push(path.join(HOME, '.claude', 'CLAUDE.md'));
  if (fs.existsSync(path.join(HOME, '.codex'))) ptrTargets.push(path.join(HOME, '.codex', 'AGENTS.md'));
  if (fs.existsSync(path.join(HOME, '.pi'))) ptrTargets.push(path.join(HOME, '.pi', 'agent', 'AGENTS.md'));
  for (const t of ptrTargets) {
    try {
      let cur = readText(t, '');
      const block = pointerBlock();
      if (cur.includes(POINTER_BEGIN) && cur.includes(POINTER_END)) cur = cur.replace(new RegExp(POINTER_BEGIN + '[\\s\\S]*?' + POINTER_END), block);
      else { cur = cur.trim(); cur = cur ? cur + '\n\n' + block + '\n' : block + '\n'; }
      writeText(t, cur);
      say('pointer : ' + t);
    } catch (e) { say('pointer : FAILED ' + t + ' ' + e.message); }
  }

  // 3) Claude Code SessionStart hook
  const claudeSettings = path.join(HOME, '.claude', 'settings.json');
  if (fs.existsSync(claudeSettings)) {
    try {
      const cfg = JSON.parse(readText(claudeSettings, '{}'));
      cfg.hooks = cfg.hooks || {};
      const AM = 'cmd.exe /d /v:off /s /c \'""%USERPROFILE%\\.agents\\memory\\bin\\am-session-brief.cmd""\'';
      const groups = Array.isArray(cfg.hooks.SessionStart) ? cfg.hooks.SessionStart : [];
      for (const m of ['startup', 'resume', 'clear', 'compact']) {
        let g = groups.find(x => (x.matcher || '') === m);
        if (!g) { g = { hooks: [], matcher: m }; groups.push(g); }
        g.hooks = Array.isArray(g.hooks) ? g.hooks : [];
        if (!JSON.stringify(g.hooks).includes('am-session-brief')) g.hooks.push({ command: AM, timeout: 10, type: 'command' });
      }
      cfg.hooks.SessionStart = groups;
      const stopGroup = Array.isArray(cfg.hooks.Stop) ? cfg.hooks.Stop : [];
      const AM_STOP = 'cmd.exe /d /v:off /s /c \'""node --no-warnings "%USERPROFILE%\\.agents\\memory\\bin\\am.mjs" nudge""\'';
      const isNudge = (h) => typeof h.command === 'string' && /am\.mjs"?\s+nudge/.test(h.command);
      let seenNudge = false;
      for (const g of stopGroup) {
        if (!Array.isArray(g.hooks)) g.hooks = [];
        g.hooks = g.hooks.map(h => {
          if (!isNudge(h)) return h;
          seenNudge = true;
          return Object.assign({}, h, { command: AM_STOP });
        });
      }
      if (!seenNudge) stopGroup.push({ hooks: [{ command: AM_STOP, timeout: 10, type: 'command' }] });
      cfg.hooks.Stop = stopGroup;
      fs.writeFileSync(claudeSettings, JSON.stringify(cfg, null, 2), 'utf8');
      say('hook    : ' + claudeSettings + ' (SessionStart x4 + Stop nudge)');
    } catch (e) { say('hook    : FAILED ' + e.message); }
  }

  // 4) MCP wiring
  const entry = path.join(BIN, 'am.mjs');
  const server = { command: 'node', args: [entry, 'mcp'], type: 'stdio' };
  const mcpJson = path.join(HOME, '.mcp.json');
  try {
    let j = {}; try { j = JSON.parse(readText(mcpJson, '{}')); } catch {}
    j.mcpServers = j.mcpServers || {};
    j.mcpServers['agent-memory'] = server;
    fs.writeFileSync(mcpJson, JSON.stringify(j, null, 2), 'utf8');
    say('mcp     : ' + mcpJson);
  } catch (e) { say('mcp     : FAILED ' + mcpJson); }
  const claudeJson = path.join(HOME, '.claude.json');
  if (fs.existsSync(claudeJson)) {
    try {
      let j = {}; try { j = JSON.parse(readText(claudeJson, '{}')); } catch {}
      j.mcpServers = j.mcpServers || {};
      j.mcpServers['agent-memory'] = server;
      fs.writeFileSync(claudeJson, JSON.stringify(j, null, 2), 'utf8');
      say('mcp     : ' + claudeJson);
    } catch (e) { say('mcp     : FAILED ' + claudeJson); }
  }
  const codexCfg = path.join(HOME, '.codex', 'config.toml');
  if (fs.existsSync(codexCfg)) {
    try {
      let t = readText(codexCfg, '');
      if (!t.includes('[mcp_servers.agent_memory]')) {
        t += '\n[mcp_servers.agent_memory]\ncommand = "node"\nargs = [ "' + entry.replace(/\\/g, '\\\\') + '", "mcp" ]\nstartup_timeout_sec = 20\n';
        fs.writeFileSync(codexCfg, t, 'utf8');
        say('mcp     : ' + codexCfg);
      } else say('mcp     : ' + codexCfg + ' (already wired)');
    } catch (e) { say('mcp     : FAILED ' + codexCfg); }
  }

  // 5) project-level pointers
  if (flags.repo && flags.repo !== true) { try { cmdInstall([], flags); } catch (e) { say('repo    : FAILED ' + e.message); } }

  // 6) rebuild + verify
  rebuildIndex(); rebuildMemory();
  say('');
  say('entries : ' + listEntries().length);
  say('hotzone : ' + FILE_MEMORY + ' (' + Math.round(fs.statSync(FILE_MEMORY).size / 1024) + ' KB)');
  say('');
  say('bootstrap done. Next: open a NEW shell, then run  am brief');
  return 0;
}
// ---------- project fact (Node side): search / usage / hygiene / eval ----------
function factRootOf(proj) {
  return findFactRoot(proj || process.cwd()) || '';
}
function loadFactSpec(root) {
  let t = readText(path.join(root, 'fact', '_spec.json'), '');
  if (!t) t = readText(path.join(ROOT, 'template', 'fact', '_spec.json'), '');
  try { return JSON.parse(t) || {}; } catch { return {}; }
}
function factHygiene(root) {
  const s = loadFactSpec(root);
  const h = (s && s.hygiene) || {};
  const num = (v, d) => (Number.isFinite(Number(v)) && Number(v) > 0 ? Number(v) : d);
  return { dedupe: num(h.dedupe_similarity, 0.5), staleDays: num(h.stale_days, 14), evalK: num(h.eval_k, 3) };
}
function listFactDocs(proj) {
  const root = factRootOf(proj);
  if (!root) return { root: '', dir: '', docs: [] };
  const dir = path.join(root, 'fact');
  const docs = [];
  let names = [];
  try { names = fs.readdirSync(dir); } catch { names = []; }
  for (const f of names) {
    if (!/^(pending|x|q|v)-[a-z0-9][a-z0-9-]*\.md$/.test(f)) continue;
    const flds = parseFactFields(readText(path.join(dir, f), ''));
    docs.push({
      file: f, slug: f.replace(/\.md$/, ''), prefix: f.split('-')[0],
      summary: flds.summary || '', confidence: flds.confidence || '',
      detail: flds.detail || '', evidence: flds.evidence || ''
    });
  }
  return { root, dir, docs };
}
function loadFactUsage(root) {
  try { return JSON.parse(readText(path.join(root, 'fact', 'usage.json'), '{}') || '{}') || {}; } catch { return {}; }
}
function saveFactUsage(root, u) { writeText(path.join(root, 'fact', 'usage.json'), JSON.stringify(u, null, 1)); }
function factUsageSignal(u) {
  const hits = Number(u && u.hits) || 0;
  const used = Number(u && u.used) || 0;
  if (!hits && !used) return 0;
  const t = Date.parse((u && (u.usedLast || u.last)) || '');
  const age = Number.isNaN(t) ? 1e9 : Math.max(0, (Date.now() - t) / 86400000);
  return (used * 200 + hits * 50) * Math.pow(0.5, age / halfLifeDays());
}
function factSearchRaw(docs, raw, usage) {
  const q = parseQuery(raw);
  if (!q.primary.length && !q.soft.length) return [];
  const lower = docs.map(d => ({ d, s: (d.summary + ' ' + d.slug).toLowerCase(), b: (d.detail + ' ' + d.evidence).toLowerCase() }));
  const N = Math.max(1, docs.length);
  const dfCache = new Map();
  const df = (t) => {
    if (dfCache.has(t)) return dfCache.get(t);
    let n = 0; for (const x of lower) if (x.s.includes(t) || x.b.includes(t)) n++;
    dfCache.set(t, n); return n;
  };
  const idf = (t) => Math.max(0.1, Math.log((N + 1) / (df(t) + 0.5)));
  const scored = [];
  for (const x of lower) {
    let s = 0;
    const bn = bodyNorm(x.b);
    for (const t of q.primary) { const w = idf(t); if (x.s.includes(t)) s += 10 * w; if (x.b.includes(t)) s += bn * w; }
    for (const t of q.soft) { const w = idf(t); if (x.s.includes(t)) s += 2 * w; if (x.b.includes(t)) s += 0.5 * bn * w; }
    if (q.phrase && q.phrase.length >= 2) { if (x.s.includes(q.phrase)) s += 15; if (x.b.includes(q.phrase)) s += 15; }
    if (s > 0) scored.push({ d: x.d, s });
  }
  if (!scored.length) return [];
  scored.sort((a, b) => (b.s - a.s) || a.d.file.localeCompare(b.d.file));
  const maxS = scored[0].s;
  const maxU = Math.max(0, ...scored.map(x => factUsageSignal(usage[x.d.file] || {})));
  const UW = fusionConfig().UW;
  const fused = scored.map(x => {
    const u = factUsageSignal(usage[x.d.file] || {});
    return { d: x.d, s: x.s, u, final: (1 - UW) * (x.s / maxS) + (maxU > 0 ? UW * (u / maxU) : 0) };
  });
  fused.sort((a, b) => (b.final - a.final) || (b.s - a.s) || a.d.file.localeCompare(b.d.file));
  return fused;
}
function cmdFactSearch(pos, flags) {
  const proj = flags.project && flags.project !== true ? String(flags.project) : process.cwd();
  const { root, docs } = listFactDocs(proj);
  if (!root) { console.log('no fact/ found from: ' + proj); return 1; }
  const q = pos.join(' ').trim();
  if (!q) { console.log('usage: fact search <query> [--limit N] [--json]'); return 1; }
  const rawLimit = Number(flags.limit);
  const limit = Number.isFinite(rawLimit) && rawLimit > 0 ? Math.floor(rawLimit) : 8;
  const usage = loadFactUsage(root);
  const all = factSearchRaw(docs, q, usage);
  if (!all.length) {
    console.log('no hit in fact/: ' + q + '  (换更短的词；或 fact grep <正则>；或查全局 am search "<同一个词>")');
    return 1;
  }
  const shown = all.slice(0, limit);
  if (!flags.json) for (const x of shown) {
    const u = usage[x.d.file] || {};
    u.hits = (Number(u.hits) || 0) + 1; u.last = nowIso(); usage[x.d.file] = u;
  }
  if (!flags.json) saveFactUsage(root, usage);
  if (flags.json) {
    console.log(JSON.stringify(shown.map(x => ({
      file: x.d.file, slug: x.d.slug, prefix: x.d.prefix, confidence: x.d.confidence,
      summary: x.d.summary, score: Number(x.s.toFixed(2)), usage: Number((x.u || 0).toFixed(2)), final: Number(x.final.toFixed(4))
    })), null, 1));
    return 0;
  }
  console.log(all.length + ' hit(s), showing ' + shown.length + '  (ranked: relevance + usage)');
  for (const x of shown) {
    const u = usage[x.d.file] || {};
    console.log('');
    console.log(x.d.slug + '  [' + x.d.confidence + ']  score=' + x.s.toFixed(1) + '  hits=' + (Number(u.hits) || 0) + ' used=' + (Number(u.used) || 0));
    console.log('  ' + (x.d.summary || '(no summary)'));
    if (x.d.detail) console.log('  detail: ' + clip(x.d.detail, 160));
  }
  console.log('\nused: fact used <slug>   full: fact show <slug>');
  return 0;
}
function cmdFactUsed(pos, flags) {
  const proj = flags.project && flags.project !== true ? String(flags.project) : process.cwd();
  const { root, docs } = listFactDocs(proj);
  if (!root) { console.log('no fact/ found from: ' + proj); return 1; }
  const key = pos.join(' ').trim();
  if (!key) { console.log('usage: fact used <slug>'); return 1; }
  let hit = docs.find(d => d.file === key || d.slug === key || d.slug === 'pending-' + key);
  if (!hit) { const cands = docs.filter(d => d.slug.includes(key)); if (cands.length === 1) hit = cands[0]; else if (cands.length > 1) { console.log('ambiguous: ' + cands.map(d => d.slug).join(' , ')); return 1; } }
  if (!hit) { console.log('not found: ' + key); return 1; }
  const u = loadFactUsage(root);
  const cur = u[hit.file] || {};
  cur.used = (Number(cur.used) || 0) + 1; cur.usedLast = nowIso(); u[hit.file] = cur;
  saveFactUsage(root, u);
  console.log('used: ' + hit.slug + ' (used=' + cur.used + ')');
  return 0;
}
function factTokens(s) {
  const t = String(s || '').toLowerCase();
  const out = new Set();
  for (const w of t.match(/[a-z0-9][a-z0-9_-]{2,}/g) || []) out.add(w);
  for (const seg of t.match(/[\u4e00-\u9fff]+/g) || []) for (let i = 0; i + 1 < seg.length; i++) out.add(seg.slice(i, i + 2));
  return out;
}
function factSimilarity(a, b) {
  const ta = factTokens((a.summary || '') + ' ' + (a.slug || ''));
  const tb = factTokens((b.summary || '') + ' ' + (b.slug || ''));
  if (!ta.size || !tb.size) return 0;
  let inter = 0; for (const x of ta) if (tb.has(x)) inter++;
  if (!inter) return 0;
  const uni = ta.size + tb.size - inter;
  const j = inter / uni;
  const contain = inter / Math.min(ta.size, tb.size);
  return j * 0.8 + contain * 0.2;
}
function factSimilarPairs(docs, thr) {
  const out = [];
  for (let i = 0; i < docs.length; i++) for (let j = i + 1; j < docs.length; j++) {
    const s = factSimilarity(docs[i], docs[j]);
    if (s >= thr) out.push({ a: docs[i], b: docs[j], s });
  }
  out.sort((x, y) => y.s - x.s);
  return out;
}
function cmdFactDupes(pos, flags) {
  const proj = flags.project && flags.project !== true ? String(flags.project) : process.cwd();
  const { root, docs } = listFactDocs(proj);
  if (!root) return 0;
  const thr = factHygiene(root).dedupe;
  for (const p of factSimilarPairs(docs, thr)) {
    console.log('WARN 相似条目：' + p.a.slug + ' ↔ ' + p.b.slug + '（' + p.s.toFixed(2) + '）→ fact show ' + p.a.slug + ' ; fact show ' + p.b.slug + ' ; 合并增量或改名重复的一条');
  }
  return 0;
}
function factStaleList(root, docs, days) {
  const usage = loadFactUsage(root);
  const now = Date.now();
  const out = [];
  for (const d of docs) {
    if (d.prefix === 'pending') continue;
    const u = usage[d.file] || {};
    const hits = Number(u.hits) || 0, used = Number(u.used) || 0;
    const ts = Date.parse((u.usedLast || u.last) || '');
    let mt = 0; try { mt = fs.statSync(path.join(root, 'fact', d.file)).mtimeMs; } catch {}
    const ageDays = (now - (Number.isNaN(ts) ? mt : ts)) / 86400000;
    if (!hits && !used && ageDays >= days) out.push({ d, hits, used, ageDays });
  }
  out.sort((a, b) => b.ageDays - a.ageDays);
  return out;
}
function cmdFactStale(pos, flags) {
  const proj = flags.project && flags.project !== true ? String(flags.project) : process.cwd();
  const { root, docs } = listFactDocs(proj);
  if (!root) { console.log('no fact/ found from: ' + proj); return 1; }
  const h = factHygiene(root);
  const days = Number(flags.days) > 0 ? Number(flags.days) : h.staleDays;
  const out = factStaleList(root, docs, days);
  if (flags.json) {
    console.log(JSON.stringify(out.map(x => ({ slug: x.d.slug, file: x.d.file, age_days: Math.floor(x.ageDays), hits: x.hits, used: x.used, summary: x.d.summary })), null, 1));
    return 0;
  }
  if (!out.length) { console.log('stale: 0 (days=' + days + ')'); return 0; }
  console.log('stale: ' + out.length + ' 条（≥' + days + 'd 无命中、无 used）。复验：fact show <slug>；仍成立记 fact used <slug>；过时就改名 q- 或更新 detail/evidence');
  for (const x of out) console.log('  ' + x.d.slug + '  ' + Math.floor(x.ageDays) + 'd  hits=' + x.hits + ' used=' + x.used + '  ' + clip(x.d.summary || '', 90));
  return 0;
}
function cmdFactConsolidate(pos, flags) {
  const proj = flags.project && flags.project !== true ? String(flags.project) : process.cwd();
  const { root, docs } = listFactDocs(proj);
  if (!root) { console.log('no fact/ found from: ' + proj); return 1; }
  const h = factHygiene(root);
  const pairs = factSimilarPairs(docs, h.dedupe);
  const stale = factStaleList(root, docs, h.staleDays);
  if (flags.json) {
    console.log(JSON.stringify({
      similar: pairs.map(p => ({ a: p.a.slug, b: p.b.slug, score: Number(p.s.toFixed(2)) })),
      stale: stale.map(x => ({ slug: x.d.slug, age_days: Math.floor(x.ageDays) }))
    }, null, 1));
    return 0;
  }
  console.log('fact consolidate（只出提案，不改文件）');
  if (!pairs.length && !stale.length) { console.log('  无：无相似条目、无陈旧条目'); return 0; }
  if (pairs.length) {
    console.log('相似 ' + pairs.length + ' 对：读两条，把增量并入保留的一条；重复条目确认无遗漏后再移除，结论变化按 试过但不行 写进 detail');
    for (const p of pairs) console.log('  ' + p.a.slug + ' ↔ ' + p.b.slug + '  sim=' + p.s.toFixed(2));
  }
  if (stale.length) {
    console.log('陈旧 ' + stale.length + ' 条：fact show <slug> 复验，仍成立就 fact used <slug>，过时改名 q- 或更新内容');
    for (const x of stale) console.log('  ' + x.d.slug + '  ' + Math.floor(x.ageDays) + 'd  ' + clip(x.d.summary || '', 80));
  }
  return 0;
}
function cmdFactEval(pos, flags) {
  const proj = flags.project && flags.project !== true ? String(flags.project) : process.cwd();
  const { root, docs } = listFactDocs(proj);
  if (!root) { console.log('no fact/ found from: ' + proj); return 1; }
  const h = factHygiene(root);
  const k = Number(flags.k) > 0 ? Math.floor(Number(flags.k)) : h.evalK;
  let cases = [];
  const fixture = path.join(root, 'fact', 'eval', 'cases.json');
  try { const j = JSON.parse(readText(fixture, '')); if (Array.isArray(j)) cases = j.slice(); } catch {}
  const derived = docs.filter(d => d.summary).map(d => ({ query: d.summary, must_hit: d.slug }));
  cases = cases.concat(derived);
  const usage = loadFactUsage(root);
  let pass = 0; const fails = [];
  for (const c of cases) {
    const hits = factSearchRaw(docs, String(c.query || ''), usage).slice(0, k).map(x => x.d);
    let ok = false;
    if (c.must_miss) ok = hits.length === 0;
    else if (c.must_hit) ok = hits.some(d => d.slug === c.must_hit || d.file === c.must_hit || d.slug.endsWith(String(c.must_hit)) || d.slug.includes(String(c.must_hit)));
    else ok = hits.length > 0;
    if (ok) pass++; else fails.push(String(c.query || '') + '  (expect ' + (c.must_miss ? 'miss' : (c.must_hit || 'any')) + ', got ' + hits.slice(0, 3).map(d => d.slug).join(',') + ')');
  }
  const total = cases.length;
  if (flags.json) {
    console.log(JSON.stringify({ cases: total, pass, fail: total - pass, k, failures: fails }, null, 1));
    return total - pass > 0 ? 1 : 0;
  }
  console.log('fact eval: cases=' + total + ' pass=' + pass + ' fail=' + (total - pass) + ' hit@' + k + '=' + (total ? (pass / total).toFixed(3) : 'n/a'));
  for (const f of fails) console.log('  FAIL ' + f);
  if (!total) console.log('  no cases: fact/ 为空；可写 fact/eval/cases.json = [{query,must_hit}] 固定回归用例');
  return total - pass > 0 ? 1 : 0;
}
const FACT_INJECTION_RES = [
  /ignore\s+(?:all\s+)?(?:the\s+)?(?:previous|prior|above)\s+instructions/i,
  /disregard\s+(?:all\s+)?(?:the\s+)?(?:previous|above)\s+instructions/i,
  /<\s*\/?\s*system\s*>/i,
  /\bsystem\s+prompt\b/i,
  /\bdeveloper\s+mode\b/i,
  /\byou\s+are\s+now\b/i,
  /(?<![a-z])override\s+(?:all\s+)?(?:the\s+)?instructions?\b/i
];

const HELP = [
  'am - Global Agent Memory CLI',
  '',
  '  am brief [--project DIR]              hot zone + project-related entries',
  '  am start [--project DIR]              session start: auto review/promote + rebuild + NEXT line + hot zone + project fact block + scratch pointers + gaps (total capped by start_budget_chars)',
  '  am review [--project DIR] [--quiet]   auto-promote observed+complete pending-*.md from registered projects (archive to fact/.promoted/)',
  '  am eval                               run retrieval fixture eval; writes eval/cases.json on first run + state/eval-log.jsonl',
  '  am search "<query>" [--limit N]        search active entries (title/tags/body + CJK bigrams + synonyms; IDF-weighted, body length normalized, relevance blended with usage); logs query, bumps shown count; --all includes superseded',
  '  am used <id>                          mark a search hit as actually adopted (used outweighs shown in the decay ranking)',
  '  am add <type> "<title>" [flags]        append entry (lesson|decision|fact|howto|deadend); -source required; observed by default',
  '        -symptom -trigger -root -fix -verify -failed -tags a,b -scope -confidence observed|inferred -evidence -rejected -supersedes id1,id2 -source "where" -user-request',
  '        (global store = machine-wide: passes Write Gate five questions / this PC env config auto / user explicitly requires with -user-request; secrets/emails/internal IPs auto-scrubbed to <REDACTED:*>, <private> spans dropped; registered project paths/STATUS text rejected unless -user-request)',
  '  am merge "<title>" --ids id1,id2 [add flags]  consolidate same-topic entries; old entries marked superseded, new entry links merged_from',
  '  am supersede <old-id> --by <new-id>     mark an existing entry as superseded by another existing entry',
  '  am searches [N]                        recent search log (state/search-log.jsonl)',
  '  am gaps [days] [--min N]               zero-hit queries from the search log (candidates for fact/pending-<slug>.md; never auto-written)',
  '  am stash <file|-> [--note "..."]       context offload: copy big tool output into state/scratch, print one [scratch] pointer line (use - to read stdin)',
  '  am stash [list | show <name> [--lines N] [--tail] | --gc [days]]  list / read back / delete scratch files',
  '  am handoff -note "..." -failed "..." -next "..."',
  '  am index                               rebuild INDEX.md + MEMORY.md + BRIEF.md (trimmed to memory_budget_chars / brief_budget_chars)',
  '  config: state/config.json (optional)   half_life_days=30  usage_weight=0.25  memory_budget_chars=8000  brief_budget_chars=6000  start_budget_chars=12000',
  '  am stats',
  '  am doctor [--fix]                      audit: orphan usage keys, duplicate titles, broken supersede links, missing meta, global-policy violations',
  '  am export | am import <bundle.md>      cross-machine, id-deduped',
  '  am install [--repo DIR]                write pointer block into AGENTS.md / CLAUDE.md / .trae/rules',
  '  am init [DIR] [--force]                scaffold <DIR>/fact (template + README) and AGENTS.md fact block, idempotent',
  '  am hook session-start [--plain]        emit SessionStart hook payload (JSON) or plain text',
  '  am mcp                                 stdio MCP server (am_start/am_brief/am_search/am_used/am_add/am_review/am_handoff)',
  '  am fact-search "<q>" [--project DIR] [--limit N] [--json]   fact ranked search (IDF + synonyms + usage)',
  '  am fact-used <slug> [--project DIR]                          mark a fact entry actually used',
  '  am fact-dupes [--project DIR]                                print similar fact pairs (WARN lines)',
  '  am fact-stale [--project DIR] [--days N] [--json]            stale fact entries',
  '  am fact-consolidate [--project DIR] [--json]                 merge / stale proposals (read-only)',
  '  am fact-eval [--project DIR] [--k N] [--json]                derived + fixture eval, hit@k',
  '  am path',
  ''
].join('\n');

function main() {
  const argv = process.argv.slice(2);
  const cmd = (argv[0] || 'help').toLowerCase();
  const { pos, flags } = parseFlags(argv.slice(1));
  try {
    switch (cmd) {
      case 'brief': return cmdBrief(pos, flags);
      case 'start': return cmdStart(pos, flags);
      case 'review': return cmdReview(pos, flags);
      case 'eval': return cmdEval();
      case 'search': return cmdSearch(pos, flags);
      case 'used': return cmdUsed(pos);
      case 'searches': return cmdSearches(pos, flags);
      case 'gaps': return cmdGaps(pos, flags);
      case 'stash': return cmdStash(pos, flags);
      case 'add': return cmdAdd(pos, flags);
      case 'merge': return cmdMerge(pos, flags);
      case 'supersede': return cmdSupersede(pos, flags);
      case 'handoff': return cmdHandoff(pos, flags);
      case 'index': rebuildIndex(); rebuildMemory(); console.log('index rebuilt: ' + listEntries().length + ' entries'); return 0;
      case 'stats': return cmdStats();
      case 'doctor': return cmdDoctor(pos, flags);
      case 'export': return cmdExport();
      case 'import': return cmdImport(pos);
      case 'install': return cmdInstall(pos, flags);
      case 'init': return cmdInit(pos, flags);
      case 'bootstrap': return cmdBootstrap(pos, flags);
      case 'pack': return cmdPack(pos, flags);
      case 'nudge': return cmdNudge();
      case 'hook': return cmdHook(pos, flags);
      case 'path': return cmdPath(flags);
      case 'mcp': return cmdMcp();
      case 'fact-search': return cmdFactSearch(pos, flags);
      case 'fact-used': return cmdFactUsed(pos, flags);
      case 'fact-dupes': return cmdFactDupes(pos, flags);
      case 'fact-stale': return cmdFactStale(pos, flags);
      case 'fact-consolidate': return cmdFactConsolidate(pos, flags);
      case 'fact-eval': return cmdFactEval(pos, flags);
      case 'help': case '--help': case '-h': console.log(HELP); return 0;
      default: console.log(HELP); return 1;
    }
  } catch (e) {
    console.error('am: ' + String(e && e.message || e));
    return 1;
  }
}
const rc = main();
if (rc !== null && typeof rc === 'number') process.exit(rc);

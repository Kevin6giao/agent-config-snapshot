// Self-test for am retrieval v3.1 (IDF / length norm / RRF), am gaps, brief budget,
// and fact brief budget + external evidence refs. Uses an isolated AM_ROOT; the real
// memory store is not touched. Run: node "%USERPROFILE%\.agents\memory\eval\retrieval.test.mjs"
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const HOME = process.env.USERPROFILE || os.homedir();
const ROOT = path.join(HOME, '.agents', 'memory');
const AM = path.join(ROOT, 'bin', 'am.mjs');
const FACT = path.join(ROOT, 'bin', 'fact.ps1');
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'am-eval-'));
const entries = path.join(tmp, 'entries');
fs.mkdirSync(entries, { recursive: true });
fs.mkdirSync(path.join(tmp, 'state'), { recursive: true });
const projectsFile = path.join(ROOT, 'state', 'projects.txt');
const projectsBackup = fs.existsSync(projectsFile) ? fs.readFileSync(projectsFile, 'utf8') : null;

let failed = 0;
function ok(name, cond, extra) {
  if (cond) console.log('PASS ' + name);
  else { failed++; console.log('FAIL ' + name + (extra ? ' :: ' + String(extra).split('\n')[0].slice(0, 200) : '')); }
}
function writeEntry(id, title, body, created) {
  const text = ['---', 'id: ' + id, 'type: lesson', 'tags: t', 'created: ' + (created || '2026-12-01T00:00:00Z'),
    'machine: T', 'title: ' + title, 'status: active', 'confidence: observed', 'source: test', '---', '',
    '# ' + title, '', body, ''].join('\n');
  fs.writeFileSync(path.join(entries, id + '.md'), text, 'utf8');
}
function am(args) {
  const r = spawnSync(process.execPath, [AM, ...args], { env: { ...process.env, AM_ROOT: tmp }, cwd: tmp, encoding: 'utf8' });
  return { code: r.status, out: r.stdout || '', err: r.stderr || '' };
}
function ids(out) { return [...out.matchAll(/^--- id: (\S+)/gm)].map(m => m[1]); }
function clearAll() {
  for (const f of fs.readdirSync(entries)) fs.unlinkSync(path.join(entries, f));
  for (const f of ['usage.json', 'config.json', 'search-log.jsonl']) {
    const p = path.join(tmp, 'state', f);
    if (fs.existsSync(p)) fs.unlinkSync(p);
  }
  const scratchDir = path.join(tmp, 'state', 'scratch');
  if (fs.existsSync(scratchDir)) fs.rmSync(scratchDir, { recursive: true, force: true });
  for (const f of ['MEMORY.md', 'BRIEF.md', 'INDEX.md']) {
    const p = path.join(tmp, f);
    if (fs.existsSync(p)) fs.unlinkSync(p);
  }
}
const fact = (function () {
  const b = fs.readFileSync(FACT);
  if (!(b.length >= 3 && b[0] === 0xEF && b[1] === 0xBB && b[2] === 0xBF)) {
    fs.writeFileSync(FACT, Buffer.concat([Buffer.from([0xEF, 0xBB, 0xBF]), b]));
  }
  // Windows PowerShell 5.1 needs the BOM to read the UTF-8 script (fact.cmd adds it at run time).
  return function fact(proj, verb, arg) {
    const esc = s => String(s).replace(/'/g, "''");
    const cmd = "[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false); & '" + esc(FACT) +
      "' -Project '" + esc(proj) + "' '" + esc(verb) + "'" + (arg ? " '" + esc(arg) + "'" : '');
    const r = spawnSync('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-Command', cmd], { encoding: 'utf8' });
    return { code: r.status, out: r.stdout || '', err: r.stderr || '' };
  };
})();

// ---- 1. IDF: a rare term must beat a common term that also sits in a title
clearAll();
writeEntry('L-2026-12-01-aaa1', 'zztoken-idf-probe', 'x', '2026-12-01T00:00:00Z');
for (let i = 0; i < 5; i++) writeEntry('L-2026-12-20-f00' + i, '错误 common topic ' + i, 'x', '2026-12-20T00:00:00Z');
let r = am(['search', '错误 zztoken-idf-probe', '--limit', '3']);
ok('idf: rare term beats common title hit', ids(r.out)[0] === 'L-2026-12-01-aaa1', ids(r.out).join(','));

// ---- 2. length norm: equal term in a short body beats the same term in a huge body
clearAll();
writeEntry('L-2026-12-01-shrt', 'short probe', 'deployrollback happened now', '2026-12-01T00:00:00Z');
writeEntry('L-2026-12-20-long', 'long probe', 'deployrollback ' + 'x'.repeat(4000), '2026-12-20T00:00:00Z');
r = am(['search', 'deployrollback', '--limit', '3']);
ok('length norm: short body ranks above long body', ids(r.out)[0] === 'L-2026-12-01-shrt', ids(r.out).join(','));

// ---- 3. usage blend: a close (slightly longer) keyword match that is heavily adopted
//         beats the top keyword match; usage_weight 0 restores pure relevance order
clearAll();
writeEntry('L-2026-12-01-aaaa', 'short entry a', 'cachebug', '2026-12-01T00:00:00Z');
writeEntry('L-2026-12-20-bbbb', 'entry b', 'cachebug ' + 'x'.repeat(300), '2026-12-20T00:00:00Z');
fs.writeFileSync(path.join(tmp, 'state', 'usage.json'),
  JSON.stringify({ 'L-2026-12-20-bbbb': { used: 5, usedLast: '2026-12-28T00:00:00Z', hits: 0 } }), 'utf8');
r = am(['search', 'cachebug', '--limit', '3']);
ok('usage blend: adopted close match beats top match', ids(r.out)[0] === 'L-2026-12-20-bbbb', ids(r.out).join(','));
fs.writeFileSync(path.join(tmp, 'state', 'config.json'), JSON.stringify({ usage_weight: 0 }), 'utf8');
r = am(['search', 'cachebug', '--limit', '3']);
ok('usage blend: weight 0 restores pure relevance order', ids(r.out)[0] === 'L-2026-12-01-aaaa', ids(r.out).join(','));
fs.unlinkSync(path.join(tmp, 'state', 'config.json'));

// ---- 4. gaps: repeated zero-hit query is surfaced; min threshold respected
clearAll();
am(['search', 'zzq_nohit_token_7731']);
am(['search', 'zzq_nohit_token_7731']);
r = am(['gaps']);
ok('gaps: repeated zero-hit query surfaces', /2x/.test(r.out) && r.out.includes('zzq_nohit_token_7731'), r.out);
r = am(['gaps', '--min', '3']);
ok('gaps: min threshold hides it', !r.out.includes('zzq_nohit_token_7731'), r.out);

// ---- 5. brief/memory budget: trims entries, keeps decisions, stays inside budget
clearAll();
am(['index']);
const baseM = fs.readFileSync(path.join(tmp, 'MEMORY.md'), 'utf8').length;
const baseB = fs.readFileSync(path.join(tmp, 'BRIEF.md'), 'utf8').length;
const budgetM = baseM + 400, budgetB = baseB + 400;
fs.writeFileSync(path.join(tmp, 'state', 'config.json'),
  JSON.stringify({ memory_budget_chars: budgetM, brief_budget_chars: budgetB }), 'utf8');
for (let i = 0; i < 12; i++) writeEntry('L-2026-12-02-x' + String(i).padStart(3, '0'), 'lesson title ' + i + ' ' + 'lorem ipsum '.repeat(5), 'body ' + i);
writeEntry('D-2026-12-02-d000', 'user hard rule pinned', 'body');
am(['index']);
const mem = fs.readFileSync(path.join(tmp, 'MEMORY.md'), 'utf8');
const brf = fs.readFileSync(path.join(tmp, 'BRIEF.md'), 'utf8');
ok('budget: MEMORY.md within budget + note', mem.length <= budgetM + 140 && mem.includes('_budget: trimmed'), 'len=' + mem.length + ' budget=' + budgetM);
ok('budget: MEMORY.md keeps pinned decision', mem.includes('user hard rule pinned'));
ok('budget: BRIEF.md within budget + note', brf.length <= budgetB + 140 && brf.includes('_budget: trimmed'), 'len=' + brf.length + ' budget=' + budgetB);
ok('budget: BRIEF.md keeps decisions section', brf.includes('user hard rule pinned'));

// ---- 6. fact: evidence file ref is expanded by show; sha mismatch is flagged; brief budget trims
clearAll();
const proj = path.join(tmp, 'proj');
fs.mkdirSync(proj, { recursive: true });
r = fact(proj, 'init');
ok('fact init created spec', fs.existsSync(path.join(proj, 'fact', '_spec.json')), r.out);
const evSrc = path.join(tmp, 'run-output.txt');
fs.writeFileSync(evSrc, Array.from({ length: 60 }, (_, i) => 'line ' + (i + 1)).join('\n') + '\n', 'utf8');
r = fact(proj, 'evidence', evSrc);
const em = /^evidence: (.+)$/m.exec(r.out);
ok('fact evidence prints ref line', !!em, r.out);
const evValue = em ? em[1].trim().replace(/\r/g, '') : '';
const detail = '触发条件是临时测试。根因是验证外置。正确做法是引用文件。试过但不行：无。';
fs.writeFileSync(path.join(proj, 'fact', 'v-evid-ref.md'),
  ['---', 'summary: evidence ref works in a temp project', 'confidence: observed', 'detail: ' + detail, 'evidence: ' + evValue, '---', ''].join('\r\n'), 'utf8');
r = fact(proj, 'check');
ok('fact check: ref valid, err=0', /err=0/.test(r.out), r.out);
r = fact(proj, 'show', 'v-evid-ref');
ok('fact show expands evidence file', r.out.includes('evidence file:') && r.out.includes('line 1'), r.out);
fs.appendFileSync(evSrc, 'tampered\n');
const evCopy = path.join(proj, 'fact', 'evidence', 'run-output.txt');
fs.appendFileSync(evCopy, 'tampered\n');
r = fact(proj, 'check');
ok('fact check flags sha256 mismatch', /sha256/.test(r.out), r.out);
for (let i = 0; i < 6; i++) {
  fs.writeFileSync(path.join(proj, 'fact', 'v-budget-' + i + '.md'),
    ['---', 'summary: budget fact ' + i + ' ' + 'summary text '.repeat(12), 'confidence: observed', 'detail: ' + detail,
      'evidence: $ echo ' + i + ' -> ok', '---', ''].join('\r\n'), 'utf8');
}
const specPath = path.join(proj, 'fact', '_spec.json');
const spec = JSON.parse(fs.readFileSync(specPath, 'utf8'));
spec.brief_budget_chars = 800;
fs.writeFileSync(specPath, JSON.stringify(spec, null, 2), 'utf8');
r = fact(proj, 'brief');
ok('fact brief: budget trims listed facts', (r.out.match(/v-budget-/g) || []).length < 6 && r.out.length <= 1000, 'len=' + r.out.length);

// ---- 7. stash: create, pointer line, list, show, gc
clearAll();
const bigLog = path.join(tmp, 'big-build.log');
fs.writeFileSync(bigLog, Array.from({ length: 400 }, (_, i) => 'log line ' + i).join('\n') + '\n', 'utf8');
r = am(['stash', bigLog, '--note', 'big build log']);
ok('stash: prints one [scratch] pointer line', /^\[scratch\] state\/scratch\/[0-9]{8}-[0-9]{6}-big-build\.log\.txt \| 400 lines \| \d+ B \| big build log \| log line 0/m.test(r.out), r.out);
const sn = /\[(.*?)\]\s*$/.exec(r.out.trim());
r = am(['stash']);
ok('stash list: shows the note and line count', r.out.includes('big build log') && r.out.includes('400 lines'), r.out);
r = am(['stash', 'show', sn ? sn[1] : 'missing', '--lines', '5']);
ok('stash show: prints head + remainder hint', r.out.includes('log line 0') && /399 more lines|\d+ more lines/.test(r.out), r.out);
r = am(['stash', 'show', sn ? sn[1] : 'missing', '--tail', '--lines', '2']);
ok('stash show --tail: prints last lines', r.out.includes('log line 399'), r.out);
r = am(['stash', '--gc', '0']);
ok('stash gc: removes files', /removed 1/.test(r.out), r.out);
ok('stash gc: scratch dir empty', fs.readdirSync(path.join(tmp, 'state', 'scratch')).length === 0);

// ---- 8. start payload: NEXT from project STATUS, scratch pointer, total budget
clearAll();
const proj2 = path.join(tmp, 'proj2');
fs.mkdirSync(path.join(proj2, 'fact'), { recursive: true });
fs.writeFileSync(path.join(proj2, 'fact', 'STATUS.md'),
  ['---', 'updated: 2026-12-28 09:00', 'doing: testing start payload', 'next: rerun the smoke test', 'blocked: 无', '---', ''].join('\n'), 'utf8');
const big2 = path.join(tmp, 'big2.log');
fs.writeFileSync(big2, Array.from({ length: 200 }, (_, i) => 'row ' + i).join('\n') + '\n', 'utf8');
am(['stash', big2, '--note', 'start scratch']);
r = am(['start', '--project', proj2]);
ok('start: first line is NEXT from project STATUS', r.out.startsWith('NEXT: rerun the smoke test'), r.out.slice(0, 200));
ok('start: carries scratch section', r.out.includes('## 10. scratch') && r.out.includes('start scratch'), r.out.slice(-400));
fs.writeFileSync(path.join(tmp, 'state', 'config.json'), JSON.stringify({ start_budget_chars: 1500 }), 'utf8');
r = am(['start', '--project', proj2]);
ok('start: total output respects start_budget_chars', r.out.replace(/\r?\n$/, '').length <= 1500, 'len=' + r.out.length);
ok('start: NEXT survives trimming', r.out.startsWith('NEXT: rerun the smoke test'));
ok('start: reports what was trimmed', /_memory truncated|_fact block truncated/.test(r.out), r.out.slice(-200));

// ---- cleanup
try { fs.rmSync(tmp, { recursive: true, force: true }); } catch {}
if (projectsBackup !== null) fs.writeFileSync(projectsFile, projectsBackup, 'utf8');
else if (fs.existsSync(projectsFile)) {
  const left = fs.readFileSync(projectsFile, 'utf8').split(/\r?\n/).filter(l => l.trim() && !l.includes('am-eval-'));
  fs.writeFileSync(projectsFile, left.join('\n') + '\n', 'utf8');
}
console.log(failed ? ('\nFAILED: ' + failed) : '\nALL PASS');
process.exit(failed ? 1 : 0);
/**
 * opencode-go DSML 归一化代理
 *
 * 背景：opencode.ai 的 go 网关在某些请求下把 DeepSeek 原生工具调用标记
 * （形如 `<|DSML| calls><|DSML| invoke name="bash">…`）当普通正文返回，
 * 而不是 OpenAI 的 `tool_calls` 数组。DSH 的 openai-completions 适配器只读
 * `delta.tool_calls`，于是工具调用丢失、界面显示一串标记文本。
 *
 * 本代理夹在 DSH 与 opencode.ai 之间：
 *   - 请求原样转发（Authorization / x-opencode-session 等头都保留）
 *   - 响应里若 content 含 DSML 而 tool_calls 为空，就把标记解析成 tool_calls，
 *     并把标记从正文里剔除
 *   - 流式（SSE）与非流式都处理；流式采用「收齐后重放」，会牺牲逐字输出
 *
 * 传输层用 curl.exe：本机出网必须走系统代理（Clash 127.0.0.1:7890），
 * Node 22 的 fetch 不读 Windows 系统代理，curl 读起来最省事。
 *
 * 用法：
 *   node %USERPROFILE%\.dsh\opencode-go-normalizer.mjs
 * 然后在 cordis.patch.yml 里给 provider `opencode-go` 加上
 *   baseURL: http://127.0.0.1:8799/v1
 */

import http from 'node:http';
import fs from 'node:fs';
import { execFile } from 'node:child_process';
import { randomUUID } from 'node:crypto';

const PORT = Number(process.env.OCG_PROXY_PORT || 8799);
const UPSTREAM = 'https://opencode.ai/inference/go/v1';
// 本机系统代理；没有代理的机器把它设成空串即可直连
const OUTBOUND_PROXY = process.env.OCG_PROXY === undefined ? 'http://127.0.0.1:7890' : process.env.OCG_PROXY;

// ── DSML 解析 ────────────────────────────────────────────────────────────────
// 兼容半角 `|` 与全角 `｜`；一个 invoke 里可以有多个 parameter。
const INVOKE_RE = /<[|｜]DSML[|｜]\s*invoke\s+name="([^"]+)"\s*>([\s\S]*?)<\/[|｜]DSML[|｜]\s*invoke\s*>/g;
const PARAM_RE = /<[|｜]DSML[|｜]\s*parameter\s+name="([^"]+)"(?:\s+string="(true|false)")?\s*>([\s\S]*?)<\/[|｜]DSML[|｜]\s*parameter\s*>/g;
const ANY_DSML_RE = /<[|｜]DSML[|｜][\s\S]*?<\/[|｜]DSML[|｜]\s*calls\s*>|<[|｜]DSML[|｜][^\n]*/g;

/** 从正文里提取 DSML 工具调用；返回 { calls, rest }，rest 是剔掉标记后的正文 */
export function parseDsml(text) {
  const calls = [];
  for (const m of text.matchAll(INVOKE_RE)) {
    const args = {};
    for (const p of m[2].matchAll(PARAM_RE)) {
      const [, key, isString, raw] = p;
      let value = raw;
      if (isString !== 'true') {
        try { value = JSON.parse(raw); } catch { /* 非法 JSON 就保留字符串 */ }
      }
      args[key] = value;
    }
    calls.push({ name: m[1], arguments: JSON.stringify(args) });
  }
  return { calls, rest: text.replace(ANY_DSML_RE, '').trim() };
}

function syntheticCall(name, args, i) {
  return {
    index: i,
    id: `call_dsml_${randomUUID().slice(0, 8)}_${i}`,
    type: 'function',
    function: { name, arguments: args },
  };
}

// ── 工具名归一化 ────────────────────────────────────────────────────────────
// 退化时模型常写 bash / shell / sh（Linux 习惯），但 Windows 上 DSH 注册的是 pwsh；
// 有的还会写 find / cat / patch。按「本次请求真实 tools 表」做别名收敛，
// 避免还原出来的调用撞 UNKNOWN_TOOL。
const TOOL_ALIAS_GROUPS = [
  ['pwsh', 'powershell', 'bash', 'sh', 'shell', 'zsh', 'cmd', 'cmd.exe', 'run_command'],
  ['glob', 'ls', 'list_files', 'find_files'],
  ['grep', 'rg', 'search_files'],
  ['read', 'cat', 'read_file', 'open_file'],
  ['write', 'create_file', 'save_file'],
  ['edit', 'apply_patch', 'str_replace', 'str_replace_editor', 'patch'],
  ['todo_write', 'todowrite', 'todo'],
  ['skill', 'load_skill', 'use_skill'],
  ['web_search', 'search_web'],
  ['web_fetch', 'fetch', 'fetch_url'],
];

/** 把模型写的工具名收敛到本次请求真实存在的那个名字；找不到就原样返回 */
export function normalizeToolName(name, allowed) {
  if (!name || !Array.isArray(allowed) || allowed.length === 0) return name;
  const byLower = new Map(allowed.map((x) => [String(x).toLowerCase(), x]));
  const lower = String(name).trim().toLowerCase().replace(/^tool:/, '');
  if (byLower.has(lower)) return byLower.get(lower);
  // tool_bash / functions.bash / mcp__xxx 之类的前缀剥掉再试
  const stripped = lower.replace(/^(tool_|tools_|function_|functions_|mcp__[^.]*\.?)/, '');
  if (byLower.has(stripped)) return byLower.get(stripped);
  for (const group of TOOL_ALIAS_GROUPS) {
    if (!group.includes(lower) && !group.includes(stripped)) continue;
    for (const cand of group) {
      if (byLower.has(cand)) return byLower.get(cand);
    }
  }
  return name;
}

/** 非流式响应：有 DSML 就改写成 tool_calls */
function fixNonStreaming(json, allowed) {
  const choice = json?.choices?.[0];
  if (!choice || choice.message?.tool_calls?.length) return json;
  const content = choice.message?.content;
  if (typeof content !== 'string' || !content.includes('DSML')) return json;
  const { calls, rest } = parseDsml(content);
  if (!calls.length) return json;
  choice.message.content = rest;
  choice.message.tool_calls = calls.map((c, i) => {
    const { index, ...call } = syntheticCall(normalizeToolName(c.name, allowed), c.arguments, i);
    return call;
  });
  choice.finish_reason = 'tool_calls';
  console.log(`[dsml] 非流式拦截: ${calls.map((c) => `${c.name}->${normalizeToolName(c.name, allowed)}`).join(', ')}`);
  return json;
}

/** 流式响应：把整段 SSE 缓冲解析后按需重放 */
function fixSse(raw, allowed) {
  const events = [];
  for (const line of raw.split('\n')) {
    const trimmed = line.trim();
    if (!trimmed.startsWith('data:')) continue;
    const payload = trimmed.slice(5).trim();
    if (!payload || payload === '[DONE]') continue;
    try { events.push(JSON.parse(payload)); } catch { /* 跳过坏帧 */ }
  }
  if (!events.length) return raw;

  let content = '';
  let reasoning = '';
  let finish = null;
  let model = '';
  let usage = null;
  let hasToolCalls = false;
  for (const ev of events) {
    model ||= ev.model || '';
    if (ev.usage) usage = ev.usage;
    const ch = ev.choices?.[0];
    if (!ch) continue;
    if (ch.finish_reason) finish = ch.finish_reason;
    if (ch.delta?.tool_calls?.length) hasToolCalls = true;
    if (ch.delta?.reasoning_content) reasoning += ch.delta.reasoning_content;
    if (ch.delta?.content) content += ch.delta.content;
  }
  // 已有结构化调用，或正文里根本没有 DSML：原样回放
  if (hasToolCalls || !content.includes('DSML')) return raw;

  const { calls, rest } = parseDsml(content);
  if (!calls.length) return raw;

  const id = `chatcmpl-dsml-${randomUUID().slice(0, 8)}`;
  const emit = (delta, finishReason = null) =>
    `data: ${JSON.stringify({
      id, object: 'chat.completion.chunk', model,
      choices: [{ index: 0, delta, finish_reason: finishReason }],
    })}\n\n`;

  const frames = [emit({ role: 'assistant' })];
  if (reasoning) frames.push(emit({ reasoning_content: reasoning }));
  if (rest) frames.push(emit({ content: rest }));
  calls.forEach((c, i) => frames.push(emit({ tool_calls: [syntheticCall(normalizeToolName(c.name, allowed), c.arguments, i)] })));
  frames.push(emit({}, 'tool_calls'));
  if (usage) {
    frames.push(`data: ${JSON.stringify({ id, object: 'chat.completion.chunk', model, choices: [], usage })}\n\n`);
  }
  frames.push('data: [DONE]\n\n');
  console.log(`[dsml] 拦截退化调用: ${calls.map((c) => `${c.name}->${normalizeToolName(c.name, allowed)}`).join(', ')} (原 finish=${finish})`);
  return frames.join('');
}

// ── 传输：curl 转发 ─────────────────────────────────────────────────────────
function curlUpstream(pathWithQuery, method, headers, body) {
  const args = ['-s', '-N', '--max-time', '600', '-X', method, UPSTREAM + pathWithQuery];
  if (OUTBOUND_PROXY) args.push('--proxy', OUTBOUND_PROXY);
  // 上游强制要求会话头，缺了就补一个，避免整条请求被网关拒掉
  const headersWithSession = {
    ...headers,
    'x-opencode-session': headers['x-opencode-session'] || randomUUID(),
  };
  for (const key of ['authorization', 'content-type', 'accept', 'x-opencode-session']) {
    if (headersWithSession[key]) args.push('-H', `${key}: ${headersWithSession[key]}`);
  }
  // 有 body 就用 `--data-binary @-` 从 stdin 读，避免命令行长度和引号转义问题
  if (body.length) args.push('--data-binary', '@-');
  const stdin = body.length ? body : null;
  return new Promise((resolve, reject) => {
    const child = execFile('curl.exe', args, { maxBuffer: 256 * 1024 * 1024 }, (err, stdout, stderr) => {
      if (err) return reject(new Error(`${err.message}${stderr ? ': ' + stderr : ''}`));
      resolve(stdout);
    });
    if (stdin) child.stdin.end(stdin);
    else child.stdin.end();
  });
}

const server = http.createServer(async (req, res) => {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  const body = Buffer.concat(chunks);

  // 抓包日志：记录每条请求的工具表规模与名字，用于判断「tools 是否为空 / 名字对不对」
  let allowedTools = [];
  try {
    const j = JSON.parse(body.toString('utf8'));
    allowedTools = Array.isArray(j.tools) ? j.tools.map((t) => t.function?.name || t.name) : [];
    const line = `${new Date().toISOString()} model=${j.model} stream=${j.stream} msgs=${j.messages?.length ?? 0} tools=${allowedTools.length} [${allowedTools.join(',')}]\n`;
    fs.appendFileSync('%USERPROFILE%/.dsh/ocg-requests.log', line);
    console.log(`[dsml] 请求 ${j.model} tools=${allowedTools.length}`);
  } catch (e) {
    console.error('[dsml] 请求记录失败:', e?.message || e);
  }

  try {
    const raw = await curlUpstream(req.url.replace(/^\/v1/, ''), req.method, req.headers, body);
    // SSE 流以 `data:` 开头；JSON 响应才走非流式改写
    const isSse = raw.trimStart().startsWith('data:');

    if (isSse) {
      res.writeHead(200, {
        'content-type': 'text/event-stream; charset=utf-8',
        'cache-control': 'no-store',
        connection: 'keep-alive',
      });
      res.end(fixSse(raw, allowedTools));
      return;
    }
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify(fixNonStreaming(JSON.parse(raw), allowedTools)));
  } catch (e) {
    console.error('[dsml] 转发失败:', e?.message || e);
    res.writeHead(502, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ error: { message: String(e?.message || e), type: 'proxy_error' } }));
  }
});

// ── 自检：node opencode-go-normalizer.mjs --self-test ──────────────────────
// 用真实退化样本回归解析与工具名归一化（改正则/别名表后先跑这个）
if (process.argv.includes('--self-test')) {
  const sample = `<|DSML| calls>
<|DSML| invoke name="bash">
<|DSML| parameter name="command" string="true">Get-ChildItem D:\\hermes</|DSML| parameter>
</|DSML| invoke>
<|DSML| invoke name="grep">
<|DSML| parameter name="pattern" string="true">DSML</|DSML| parameter>
<|DSML| parameter name="path" string="true">%USERPROFILE%\\.dsh</|DSML| parameter>
</|DSML| invoke>
</|DSML| calls>`;

  const { calls } = parseDsml(sample);
  const allowed = ['pwsh', 'read', 'glob', 'grep', 'skill'];
  const checks = [
    ['解析出 2 个调用', calls.length === 2],
    ['bash 参数解析', JSON.parse(calls[0].arguments).command.includes('Get-ChildItem')],
    ['bash -> pwsh', normalizeToolName('bash', allowed) === 'pwsh'],
    ['Bash -> pwsh（大小写）', normalizeToolName('Bash', allowed) === 'pwsh'],
    ['shell -> pwsh', normalizeToolName('shell', allowed) === 'pwsh'],
    ['grep 原样', normalizeToolName('grep', allowed) === 'grep'],
    ['未知名原样', normalizeToolName('unknown_x', allowed) === 'unknown_x'],
    ['空工具表不动', normalizeToolName('bash', []) === 'bash'],
  ];
  let failed = 0;
  for (const [label, ok] of checks) {
    console.log(`${ok ? 'ok  ' : 'FAIL'} ${label}`);
    if (!ok) failed++;
  }
  process.exit(failed ? 1 : 0);
}

server.listen(PORT, '127.0.0.1', () => {
  console.log(`[dsml] 监听 http://127.0.0.1:${PORT}/v1  ->  ${UPSTREAM}`);
  console.log(`[dsml] 出网代理: ${OUTBOUND_PROXY || '(直连)'}`);
});

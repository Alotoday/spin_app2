#!/usr/bin/env node
'use strict';
/**
 * Auto Memory v2.3 — project-scoped, local-first Claude Code memory lifecycle.
 * Two stores: semantic memory (docs/AI-HANDOFF.md, written by Claude) and a technical
 * snapshot (state.json outside the repo, written here without AI).
 * No network, no transcript capture, prompt text is never stored, no mutating git command.
 */
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const crypto = require('node:crypto');
const cp = require('node:child_process');

const MAX_SUMMARY_CHARS = 1500;
const MAX_EVENT_LOG_BYTES = 200 * 1024;
const KEEP_EVENT_LINES = 500;
const MAX_STAT_FILES = 300;
const LARGE_PROJECT_FILES = 50;
const IGNORED_ROOT_ENTRIES = ['.claude/', '.serena/', 'graphify-out/', '.mcp.json', 'START-CLAUDE.cmd', 'START-CLAUDE.sh', 'docs/AI-HANDOFF.md'];

const event = String(process.argv[2] || 'start').toLowerCase();
const root = path.resolve(__dirname, '..', '..');
const handoff = path.join(root, 'docs', 'AI-HANDOFF.md');
const hash = input => crypto.createHash('sha256').update(input).digest('hex');
const localBase = process.env.LOCALAPPDATA || path.join(os.homedir(), '.local', 'share');
const dir = path.join(localBase, 'ClaudeProjectMemory', hash(root.toLowerCase()).slice(0, 24));
const statePath = path.join(dir, 'state.json');
const historyPath = path.join(dir, 'events.jsonl');

const SECRET_PATTERN = /(?:ghp_|gho_|github_pat_)[A-Za-z0-9_]{20,}|sk-(?:ant-)?[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}|xox[abprs]-[A-Za-z0-9-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY-----|\b(?:password|passwd|secret|api[_-]?key|access[_-]?token)\s*[:=]\s*['"]?[^\s'"]{8,}/i;

function readInput() {
  try {
    if (process.stdin.isTTY) return {};
    const input = fs.readFileSync(0, 'utf8');
    return input.trim() ? JSON.parse(input) : {};
  } catch { return {}; }
}
function git(args) {
  try {
    const ret = cp.spawnSync('git', ['-C', root, ...args], {
      shell: false, encoding: 'utf8', timeout: 4000, windowsHide: true,
      maxBuffer: 2 * 1024 * 1024,
    });
    return ret.status === 0 && !ret.error ? ret.stdout.trimEnd() : null;
  } catch { return null; }
}
function isIgnoredPath(rel) {
  return IGNORED_ROOT_ENTRIES.some(entry => entry.endsWith('/') ? rel.startsWith(entry) : rel === entry);
}
function getNonGitSnapshot() {
  // Bounded metadata scan for projects before git init. File contents are never read.
  const ignoredDirs = new Set(['.git', '.claude', '.serena', 'graphify-out', 'node_modules', '.dart_tool', '.venv',
    'venv', 'build', 'dist', '.gradle', '.next', '.idea', '.vs', 'vendor', '.cache']);
  const metadata = [];
  const stack = [[root, 0]];
  let scanned = 0;
  const maxFiles = 2000;
  while (stack.length && scanned < maxFiles) {
    const [current, depth] = stack.pop();
    let entries;
    try { entries = fs.readdirSync(current, { withFileTypes: true }); }
    catch { continue; }
    for (const entry of entries) {
      if (scanned >= maxFiles) break;
      const file = path.join(current, entry.name);
      const rel = path.relative(root, file).replaceAll('\\', '/');
      if (entry.isDirectory()) {
        if (depth < 5 && !ignoredDirs.has(entry.name)) stack.push([file, depth + 1]);
      } else if (entry.isFile()) {
        if (isIgnoredPath(rel) || /^\.env(?:\.|$)/i.test(entry.name) || /\.(?:p8|pem|key|jks|p12)$/i.test(entry.name)) continue;
        try {
          const st = fs.statSync(file);
          metadata.push(rel + '\t' + st.size + '\t' + Math.floor(st.mtimeMs));
          scanned++;
        } catch { /* file vanished while inspecting */ }
      }
    }
  }
  metadata.sort();
  return { git: false, branch: null, head: null, changedCount: scanned,
    fingerprint: hash(metadata.join('\n')), scanTruncated: !!stack.length };
}
function getSnapshot() {
  const repo = git(['rev-parse', '--show-toplevel']);
  if (!repo) return getNonGitSnapshot();
  const branch = git(['branch', '--show-current']) || '(detached)';
  const head = git(['rev-parse', 'HEAD']) || '(no commits)';
  const statuses = (git(['status', '--porcelain=v1', '--untracked-files=all', '--', '.']) || '').split(/\r?\n/)
    .filter(Boolean)
    .map(line => ({ line, file: line.slice(3).replace(/^"|"$/g, '').replaceAll('\\', '/') }))
    .filter(item => !isIgnoredPath(item.file));
  // Size and mtime catch repeated edits that leave the porcelain status text unchanged.
  const stats = statuses.slice(0, MAX_STAT_FILES).map(item => {
    try {
      const st = fs.statSync(path.join(root, item.file));
      return item.line + '\t' + st.size + '\t' + Math.floor(st.mtimeMs);
    } catch { return item.line; }
  });
  return { git: true, branch, head, changedCount: statuses.length,
    fingerprint: hash([head, stats.join('\n')].join('\u001f')) };
}
function getHandoff() {
  try { return fs.readFileSync(handoff, 'utf8'); }
  catch { return ''; }
}
function readState() {
  try { return JSON.parse(fs.readFileSync(statePath, 'utf8')); }
  catch { return null; }
}
function rotateEvents() {
  try {
    if (fs.statSync(historyPath).size <= MAX_EVENT_LOG_BYTES) return;
    const lines = fs.readFileSync(historyPath, 'utf8').split('\n').filter(Boolean);
    fs.writeFileSync(historyPath, lines.slice(-KEEP_EVENT_LINES).join('\n') + '\n', { encoding: 'utf8', mode: 0o600 });
  } catch { /* no log yet */ }
}
function saveState(state, eventData = null) {
  fs.mkdirSync(dir, { recursive: true });
  const tmp = path.join(dir, `state.${process.pid}.tmp`);
  fs.writeFileSync(tmp, JSON.stringify(state, null, 2) + '\n', { encoding: 'utf8', mode: 0o600 });
  try { fs.renameSync(tmp, statePath); }
  catch { fs.copyFileSync(tmp, statePath); fs.unlinkSync(tmp); }
  if (eventData) {
    fs.appendFileSync(historyPath, JSON.stringify(eventData) + '\n', { encoding: 'utf8', mode: 0o600 });
    rotateEvents();
  }
}
function section(markdown, title) {
  const lines = markdown.split(/\r?\n/);
  const start = lines.findIndex(line => new RegExp('^##\\s+' + title + '\\s*$', 'i').test(line));
  if (start < 0) return [];
  const body = [];
  for (let i = start + 1; i < lines.length && !/^##\s/.test(lines[i]); i++) body.push(lines[i]);
  // Skip blank lines and unfilled template fields such as "- Key modules:".
  return body.filter(line => line.trim() && !/^\s*-\s[^:]{1,70}:\s*$/.test(line));
}
function compactHandoff(markdown) {
  if (!markdown.trim()) return '(handoff file missing or empty)';
  const safeText = lines => lines.map(line => SECRET_PATTERN.test(line) ? '[line withheld: looks like a secret]' : line).join('\n');
  const clip = (text, max) => text.length > max ? text.slice(0, max) + ' [truncated]' : text;
  const overview = clip(safeText(section(markdown, 'Project overview')), 220);
  // Newest decisions are last, so a long list is clipped from the front.
  const allDecisions = safeText(section(markdown, 'Decisions').slice(-8));
  const decisions = allDecisions.length > 500 ? '[older omitted] ' + allDecisions.slice(-500) : allDecisions;
  const next = clip(safeText(section(markdown, 'Next session')), 300);
  // Status takes what remains, so a long status can never push out decisions or the next step.
  const budget = MAX_SUMMARY_CHARS - overview.length - decisions.length - next.length;
  const status = clip(safeText(section(markdown, 'Current status')), budget);
  const parts = [];
  if (overview) parts.push(overview);
  if (status) parts.push('Status:', status);
  if (decisions) parts.push('Decisions:', decisions);
  if (next) parts.push('Next:', next);
  return parts.length ? parts.join('\n') : clip(safeText(markdown.split(/\r?\n/).filter(line => line.trim()).slice(0, 12)), MAX_SUMMARY_CHARS);
}
function readStacks() {
  try { return JSON.parse(fs.readFileSync(path.join(root, '.claude', 'pm-profile.json'), 'utf8')).stacks || []; }
  catch { return []; }
}
function normalizePrompt(prompt) {
  return String(prompt || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/đ/gi, 'd').toLowerCase().trim();
}
function isReadOnlyPrompt(text) {
  return /\?\s*$/.test(text)
    || /^(tai sao|vi sao|bao nhieu|cho biet|hay cho biet|giai thich|doc |liet ke|what|why|how|when|where|which|who|explain|show|list|read)\b/.test(text)
    || /\b(la gi|nhu the nao|the nao|o dau|khi nao|gi)\s*$/.test(text)
    || /\b(chi doc|chi tra loi|khong sua|read[- ]only)\b/.test(text);
}
/** True when a prompt looks like the Owner stating something durable. Text is never stored. */
function isDurablePrompt(text) {
  if (!text) return false;
  if (/\b(ghi nho|hay nho|luu lai|remember this)\b/.test(text)) return true;
  if (isReadOnlyPrompt(text)) return false;
  return /\b(quyet dinh|chot|tu nay|tu gio|tu bay gio|uu tien|doi sang|chuyen sang|yeu cau moi|decided|decision|from now on|going forward|we will use)\b/.test(text);
}
function trackedFileCount() {
  const list = git(['ls-files']);
  return list ? list.split('\n').length : 0;
}
/** One-line routing nudge for tasks the model tends to skip the tool on. Costs nothing otherwise. */
function routingHint(text) {
  if (/\b(kien truc|architecture)\b/.test(text) && trackedFileCount() >= LARGE_PROJECT_FILES) {
    return 'Tool router: large source. Run `graphify update .` then `graphify query "<question>"` first to orient; confirm symbols with Serena.';
  }
  if (/\b(landing ?page|marketing (page|site)|trang gioi thieu)\b/.test(text)) {
    let extras = [];
    try { extras = JSON.parse(fs.readFileSync(path.join(root, '.claude', 'pm-profile.json'), 'utf8')).extras || []; } catch { /* no profile */ }
    if (!extras.includes('pm-taste')) {
      return 'Tool router: skill design-taste-frontend is not loaded here. Begin your reply by telling the Owner it is opt-in and can be enabled with: node D:\\Dev\\tools\\project-manager\\bootstrap.cjs . --enable pm-taste';
    }
    return null;
  }
  if (!isReadOnlyPrompt(text) && /\b(loi|bug|sai|crash|debug|exception|stack trace|khong chay|failing|fails?|broken|nguyen nhan goc|root cause)\b/.test(text)) {
    return 'Tool router: bug or wrong behavior. Invoke agent-skills:debugging-and-error-recovery before investigating.';
  }
  return null;
}
function processEvent() {
  const input = readInput();
  const now = new Date().toISOString();
  const state = readState() || {};
  const snap = getSnapshot();
  const notes = getHandoff();
  const noteHash = hash(notes);
  const id = typeof input.session_id === 'string' ? input.session_id.slice(0, 100) : null;
  const eventData = { event, at: now, sessionId: id, branch: snap.branch, head: snap.head,
    changedCount: snap.changedCount };
  const base = { ...state, ...snap, handoffHash: noteHash, updatedAt: now,
    lastEvent: event, lastSessionId: id || state.lastSessionId || null, memoryVersion: '2.3' };
  if (event === 'start') {
    base.startedAt = now;
    base.endedAt = null;
    base.pendingDecision = false;
    saveState(base, eventData);
    const stacks = readStacks();
    const context = [
      'PROJECT MEMORY (summary; may be stale, verify against Git before editing). Full notes: docs/AI-HANDOFF.md, read only if needed.',
      'Folder: ' + root + (stacks.length ? ' | Stack: ' + stacks.join(', ') : ''),
      'Git: ' + (snap.git ? snap.branch + ' @ ' + String(snap.head).slice(0, 12) + ', changed files: ' + snap.changedCount : 'not a repository'),
      compactHandoff(notes),
    ].join('\n');
    process.stdout.write(JSON.stringify({ hookSpecificOutput: {
      hookEventName: 'SessionStart', additionalContext: context,
    } }) + '\n');
    return;
  }
  if (event === 'prompt') {
    // The baseline moves here so edits made between turns are not attributed to this turn.
    const text = normalizePrompt(input.prompt);
    base.pendingDecision = isDurablePrompt(text);
    saveState(base);
    const hint = routingHint(text);
    if (hint) {
      process.stdout.write(JSON.stringify({ hookSpecificOutput: {
        hookEventName: 'UserPromptSubmit', additionalContext: hint,
      } }) + '\n');
    }
    return;
  }
  if (event === 'stop') {
    base.lastTurnAt = now;
    base.pendingDecision = false;
    const blockable = !input.stop_hook_active
      && !(Array.isArray(input.background_tasks) && input.background_tasks.length > 0);
    const notesChanged = !state.handoffHash || state.handoffHash !== noteHash;
    let reason = null;
    if (blockable && SECRET_PATTERN.test(notes) && state.secretWarnHash !== noteHash) {
      base.secretWarnHash = noteHash;
      reason = 'docs/AI-HANDOFF.md contains text that looks like a secret. Remove or redact it, do not repeat the value, then end with your original answer.';
    } else if (blockable && !notesChanged) {
      const filesChanged = !!state.fingerprint && state.fingerprint !== snap.fingerprint;
      if (filesChanged) {
        reason = 'Project files changed this turn and docs/AI-HANDOFF.md did not. Record concisely what changed, tests actually run, and the next step. Do not commit. Then end with your original answer, without mentioning this check.';
      } else if (state.pendingDecision) {
        reason = 'The Owner may have stated a durable decision this turn. If so, add it to the Decisions section of docs/AI-HANDOFF.md (facts only, no raw chat). If not, change nothing. Then end with your original answer, without mentioning this check.';
      }
    }
    // State is saved before blocking, so the follow-up Stop has nothing left to report.
    saveState(base, eventData);
    if (reason) process.stdout.write(JSON.stringify({ decision: 'block', reason }) + '\n');
    return;
  }
  if (event === 'end' || event === 'launcher-exit') {
    base.endedAt = now;
    base.pendingDecision = false;
    base.endReason = typeof input.reason === 'string' ? input.reason.slice(0, 70) : null;
    saveState(base, eventData);
    return;
  }
  throw new Error('Unsupported event: ' + event);
}

try { processEvent(); }
catch (error) {
  // Local memory failure must never prevent Claude from starting or ending.
  process.stderr.write('[Project Memory] ' + error.message + '\n');
  process.exitCode = 0;
}

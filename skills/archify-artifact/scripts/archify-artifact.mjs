#!/usr/bin/env node
// Helper for the archify-artifact skill: pin archify, build a diagram, split the shared viewer out
// of a built page, record its review, and assemble a small per-diagram page that loads it.
// Run with no arguments for usage. Every command prints JSON on stdout.
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import vm from 'node:vm';
import { spawnSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';

// Keep in step with the archify layer in the stockroom's .devcontainer/registry.yml.
export const ARCHIFY = Object.freeze({
  version: '3.3.4',
  commit: '3dccf81688933b5a019b2487c806ccf2c54e840b',
  url: 'https://github.com/tt-a1i/archify',
  // The commit is tag v3.3.4 plus archify's stable update manifest; its archify/ folder is the same.
  tag: 'v3.3.4',
});

const JSON_FILES = Object.freeze({ notices: 'notices.json', i18n: 'i18n.json' });
const JSON_IDS = Object.freeze({ notices: 'archify-software-notices', i18n: 'archify-i18n-data' });
const FONT_CSS = 'https://fonts.googleapis.com/css2?family=JetBrains+Mono:wght@400..800&display=swap';
const REVIEWED = 'REVIEWED.md';

export const sha256 = (text) => createHash('sha256').update(text, 'utf8').digest('hex');
const bytes = (text) => Buffer.byteLength(text, 'utf8');

function fail(message) {
  const error = new Error(message);
  error.expected = true;
  throw error;
}

function count(html, needle) {
  let n = 0;
  for (let i = html.indexOf(needle); i >= 0; i = html.indexOf(needle, i + 1)) n++;
  return n;
}

function blockAt(html, start, openTag, closeTag, name) {
  const contentStart = start + openTag.length;
  const contentEnd = html.indexOf(closeTag, contentStart);
  if (contentEnd < 0) fail(`${name}: no ${closeTag} after ${openTag}`);
  return { name, start, contentStart, contentEnd, end: contentEnd + closeTag.length, content: html.slice(contentStart, contentEnd) };
}

function uniqueTag(html, pattern, name) {
  const matches = [...html.matchAll(pattern)];
  if (matches.length !== 1) fail(`${name}: expected one ${pattern}, found ${matches.length}`);
  return matches[0];
}

// The fixed blocks of an archify page: fonts, viewer CSS, the two JSON blocks, the viewer script and
// the feedback footer (optional). Positions are string offsets into html.
export function findBlocks(html) {
  const generator = html.match(/<meta name="generator" content="archify ([^"]+)">/);
  if (!generator) fail('not an archify page: no <meta name="generator" content="archify ...">');

  const fontsTag = '<style id="archify-fonts">';
  if (count(html, fontsTag) !== 1) fail(`fonts: expected one ${fontsTag}`);
  const fonts = blockAt(html, html.indexOf(fontsTag), fontsTag, '</style>', 'fonts');

  // The viewer stylesheet is the first bare <style> after the fonts; a diagram may add its own later.
  const cssStart = html.indexOf('<style>', fonts.end);
  if (cssStart < 0) fail('css: no <style> after the fonts block');
  const css = blockAt(html, cssStart, '<style>', '</style>', 'css');

  const json = {};
  for (const [name, id] of Object.entries(JSON_IDS)) {
    const m = uniqueTag(html, new RegExp(`<script\\b[^>]*\\bid="${id}"[^>]*>`, 'g'), name);
    json[name] = blockAt(html, m.index, m[0], '</script>', name);
  }

  // The viewer script is the last bare <script> and is followed only by </body></html>.
  const jsStart = html.lastIndexOf('<script>');
  const js = blockAt(html, jsStart, '<script>', '</script>', 'js');
  if (!/^\s*<\/body>\s*<\/html>\s*$/.test(html.slice(js.end))) fail('js: the last <script> is not at the end of <body>');
  if (js.start < css.end) fail('js: the viewer script comes before the stylesheet');

  const footerMatches = [...html.matchAll(/<footer class="page-feedback\b[^"]*"[^>]*>/g)];
  if (footerMatches.length > 1) fail('footer: more than one page-feedback footer');
  const footer = footerMatches.length
    ? blockAt(html, footerMatches[0].index, footerMatches[0][0], '</footer>', 'footer')
    : null;

  return { version: generator[1], fonts, css, notices: json.notices, i18n: json.i18n, js, footer };
}

function parses(code) {
  try {
    new vm.Script(code);
    return true;
  } catch {
    return false;
  }
}

// Split at the end of a top-level self-running block (`})();` at the script's own indent) nearest
// the middle, such that both halves compile on their own.
export function splitScript(code) {
  const indent = (code.match(/^[ \t]*(?=\S)/m) || [''])[0];
  const marker = `${indent}})();`;
  const cuts = [];
  let offset = 0;
  for (const line of code.split('\n')) {
    offset += line.length + 1;
    if (line === marker && offset < code.length) cuts.push(offset);
  }
  cuts.sort((a, b) => Math.abs(a - code.length / 2) - Math.abs(b - code.length / 2));
  for (const cut of cuts) {
    const parts = [code.slice(0, cut), code.slice(cut)];
    if (parts.every(parses)) return parts;
  }
  fail('js: no top-level self-running block end splits the script into two parts that compile');
}

// Offsets just after the newline that follows each `}` closing a top-level rule.
export function topLevelRuleEnds(css) {
  const ends = [];
  let depth = 0;
  for (let i = 0; i < css.length; i++) {
    const c = css[i];
    if (c === '/' && css[i + 1] === '*') {
      const close = css.indexOf('*/', i + 2);
      if (close < 0) fail('css: unterminated comment');
      i = close + 1;
    } else if (c === '"' || c === "'") {
      let j = i + 1;
      while (j < css.length && css[j] !== c) j += css[j] === '\\' ? 2 : 1;
      i = j;
    } else if (c === '{') {
      depth++;
    } else if (c === '}') {
      if (--depth < 0) fail('css: unbalanced }');
      const nl = css.indexOf('\n', i);
      if (depth === 0 && nl >= 0 && nl + 1 < css.length) ends.push(nl + 1);
    }
  }
  if (depth !== 0) fail('css: unbalanced {');
  return ends;
}

export function splitStylesheet(css, parts = css.length > 200_000 ? 3 : 2) {
  const ends = topLevelRuleEnds(css);
  const cuts = [];
  for (let k = 1; k < parts; k++) {
    const target = (css.length * k) / parts;
    const after = ends.filter((e) => e > (cuts.at(-1) ?? 0));
    if (!after.length) fail(`css: too few top-level rules for ${parts} parts`);
    cuts.push(after.reduce((best, e) => (Math.abs(e - target) < Math.abs(best - target) ? e : best)));
  }
  return [0, ...cuts].map((start, i) => css.slice(start, cuts[i] ?? css.length));
}

const cssNames = (n) => Array.from({ length: n }, (_, i) => `viewer-${i + 1}.css`);
const jsNames = ['viewer-1.js', 'viewer-2.js'];

// File name -> content for one page's viewer, plus the hash of each block those files rejoin to.
export function splitPage(html) {
  const b = findBlocks(html);
  const jsParts = splitScript(b.js.content);
  const cssParts = splitStylesheet(b.css.content);
  for (const name of Object.keys(JSON_FILES)) {
    try {
      JSON.parse(b[name].content);
    } catch {
      fail(`${name}: not valid JSON`);
    }
  }
  const files = {};
  jsNames.forEach((n, i) => (files[n] = jsParts[i]));
  cssNames(cssParts.length).forEach((n, i) => (files[n] = cssParts[i]));
  for (const [name, file] of Object.entries(JSON_FILES)) files[file] = b[name].content;
  return { version: b.version, blocks: blockSummary(b), files };
}

function blockSummary(b) {
  const out = {};
  for (const name of ['js', 'css', 'notices', 'i18n', 'fonts']) out[name] = { bytes: bytes(b[name].content), sha256: sha256(b[name].content) };
  return out;
}

// Which files rejoin, in order, to which block.
export function groups(fileNames) {
  return {
    js: jsNames,
    css: fileNames.filter((n) => /^viewer-\d+\.css$/.test(n)).sort(),
    notices: [JSON_FILES.notices],
    i18n: [JSON_FILES.i18n],
  };
}

const loaderScript = `<script>
    // archify-artifact loader: the reviewed viewer files sit next to this page. Add the two JSON
    // blocks with their original ids, then run viewer-1.js and, once it has loaded, viewer-2.js.
    (function () {
      var here = document.currentScript;
      function fail(what) {
        var p = document.createElement('p');
        p.setAttribute('role', 'alert');
        p.textContent = 'The diagram viewer could not load (' + what + ').';
        here.parentNode.insertBefore(p, here);
      }
      function data(file, id) {
        return fetch(file).then(function (response) {
          if (!response.ok) throw new Error(file);
          return response.text();
        }).then(function (text) {
          var node = document.createElement('script');
          node.type = 'application/json';
          node.id = id;
          node.textContent = text;
          here.parentNode.insertBefore(node, here);
        });
      }
      function load(src, next) {
        var node = document.createElement('script');
        node.src = src;
        node.onload = next || null;
        node.onerror = function () { fail(src); };
        here.parentNode.insertBefore(node, here);
      }
      Promise.all([
        data('${JSON_FILES.notices}', '${JSON_IDS.notices}'),
        data('${JSON_FILES.i18n}', '${JSON_IDS.i18n}')
      ]).then(function () {
        load('viewer-1.js', function () { load('viewer-2.js'); });
      }).catch(function (error) { fail(error.message); });
    })();
  </script>`;

const credit = '<footer class="archify-artifact-credit no-print" style="margin:16px;text-align:center;font:12px system-ui,sans-serif;opacity:.7">'
  + 'Diagram made with <a href="https://github.com/tt-a1i/archify" target="_blank" rel="noopener noreferrer">Archify</a>, Apache-2.0.</footer>';

// The per-diagram page: the viewer blocks replaced by links and the loader, fonts from Google
// Fonts, and the feedback footer (it carries the archify author's email) replaced by a credit.
export function assemblePage(html, cssFiles) {
  const b = findBlocks(html);
  const edits = [
    [b.fonts, `<style id="archify-fonts"></style>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link rel="stylesheet" href="${FONT_CSS}">`],
    [b.css, cssFiles.map((f) => `<link rel="stylesheet" href="${f}">`).join('\n  ')],
    [b.notices, ''],
    [b.i18n, ''],
    [b.js, loaderScript],
  ];
  if (b.footer) edits.push([b.footer, credit]);
  else edits.push([{ start: b.js.start, end: b.js.start }, `${credit}\n  `]);
  edits.sort((x, y) => y[0].start - x[0].start);
  let out = html;
  for (const [block, text] of edits) out = out.slice(0, block.start) + text + out.slice(block.end);
  const email = out.match(/mailto:|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}\b/);
  if (email) fail(`assembled page still contains an email address or mailto: link near "${out.slice(email.index - 40, email.index + 40)}"`);
  return out;
}

export function formatReviewed({ version, commit, date, reviewedBy, files, blocks }) {
  const rows = (entries) => entries.map(([name, v]) => `| ${name} | ${v.bytes} | ${v.sha256} |`).join('\n');
  return `# Reviewed archify viewer

- archify: ${version}
- commit: ${commit}
- reviewed: ${date}
- reviewed by: ${reviewedBy}
- result: pass. Every file read in full; none has network calls, dynamic code, document.write,
  injected scripts or remote iframes, cookies, outside navigation, decoded-and-run code, or
  (CSS) @import or remote url().

Re-review when archify changes: a new version means a new folder and a new review.

## Files

| file | bytes | sha256 |
|---|---:|---|
${rows(Object.entries(files))}

## Blocks

The original page blocks the files rejoin to, byte for byte (fonts are dropped, not published).

| block | bytes | sha256 |
|---|---:|---|
${rows(Object.entries(blocks).map(([n, v]) => [`block:${n}`, v]))}
`;
}

export function parseReviewed(text) {
  const version = text.match(/^- archify: (\S+)$/m)?.[1];
  const files = {};
  const blocks = {};
  for (const m of text.matchAll(/^\| (\S+) \| (\d+) \| ([0-9a-f]{64}) \|$/gm)) {
    const entry = { bytes: Number(m[2]), sha256: m[3] };
    if (m[1].startsWith('block:')) blocks[m[1].slice(6)] = entry;
    else files[m[1]] = entry;
  }
  if (!version || !Object.keys(files).length) fail('REVIEWED.md: no archify version or file table');
  return { version, files, blocks };
}

// Do the files in dir rejoin to this page's blocks? Returns the problems (empty when they do).
function rejoinProblems(dir, pageBlocks) {
  const names = fs.existsSync(dir) ? fs.readdirSync(dir) : [];
  const problems = [];
  for (const [block, files] of Object.entries(groups(names))) {
    if (!files.length || files.some((f) => !names.includes(f))) {
      problems.push(`${block}: files missing in ${dir}`);
      continue;
    }
    const joined = files.map((f) => fs.readFileSync(path.join(dir, f), 'utf8')).join('');
    if (sha256(joined) !== pageBlocks[block].sha256) problems.push(`${block}: ${files.join(' + ')} do not rejoin to this page's block`);
  }
  return problems;
}

// reviewed: REVIEWED.md matches this page and the files on disk. unreviewed: no REVIEWED.md.
// mismatch: REVIEWED.md exists but the version, a block or a file differs.
export function checkPage(html, dir) {
  const b = findBlocks(html);
  const pageBlocks = blockSummary(b);
  const reviewedPath = path.join(dir, REVIEWED);
  const rejoin = rejoinProblems(dir, pageBlocks);
  if (!fs.existsSync(reviewedPath)) return { status: 'unreviewed', version: b.version, problems: rejoin, rejoins: !rejoin.length };
  const reviewed = parseReviewed(fs.readFileSync(reviewedPath, 'utf8'));
  const problems = [...rejoin];
  if (reviewed.version !== b.version) problems.push(`version: page is archify ${b.version}, REVIEWED.md is ${reviewed.version}`);
  for (const name of Object.keys(groups([]))) {
    if (reviewed.blocks[name]?.sha256 !== pageBlocks[name].sha256) problems.push(`block ${name}: hash differs from REVIEWED.md`);
  }
  const names = Object.keys(reviewed.files);
  const expected = Object.values(groups(names)).flat();
  for (const f of expected) if (!reviewed.files[f]) problems.push(`${f}: not listed in REVIEWED.md`);
  for (const [f, entry] of Object.entries(reviewed.files)) {
    const p = path.join(dir, f);
    if (!fs.existsSync(p)) problems.push(`${f}: missing`);
    else if (sha256(fs.readFileSync(p, 'utf8')) !== entry.sha256) problems.push(`${f}: hash differs from REVIEWED.md`);
  }
  return { status: problems.length ? 'mismatch' : 'reviewed', version: b.version, problems, rejoins: !rejoin.length };
}

const SCAN = {
  js: [
    ['network', /\bfetch\s*\(|XMLHttpRequest|\bWebSocket\b|sendBeacon|\bEventSource\b/],
    ['dynamic code', /\beval\s*\(|new\s+Function\b|\bset(?:Timeout|Interval)\s*\(\s*['"`]|\bimport\s*\(/],
    ['document.write / injected element', /document\.write|createElement\s*\(\s*['"](?:script|iframe)['"]/],
    ['cookie / navigation', /\.cookie\b|window\.open\s*\(|location\.(?:href\s*=|assign|replace)/],
    ['decoding', /\batob\s*\(|fromCharCode|unescape\s*\(/],
    ['remote URL', /(?:https?:)?\/\/[a-z0-9.-]+\.[a-z]{2,}/i],
  ],
  css: [
    ['@import', /@import/],
    ['remote url()', /url\(\s*['"]?\s*(?:https?:)?\/\//i],
  ],
  json: [['remote URL', /https?:\/\//]],
};

// A grep-level pre-scan to point reviewers at lines worth a look. It is not the review.
export function scanFile(name, text) {
  const kind = name.endsWith('.js') ? 'js' : name.endsWith('.css') ? 'css' : 'json';
  const hits = [];
  text.split('\n').forEach((line, i) => {
    for (const [rule, re] of SCAN[kind]) {
      const m = line.match(re);
      if (m) hits.push({ file: name, line: i + 1, rule, text: line.slice(Math.max(0, m.index - 60), m.index + 100).trim() });
    }
  });
  return hits;
}

export function defaultHome() {
  const base = process.env.ARCHIFY_ARTIFACT_HOME
    || path.join(process.env.XDG_DATA_HOME || path.join(os.homedir(), '.local', 'share'), 'archify-artifact');
  return path.join(base, ARCHIFY.version);
}

function paths(home = defaultHome()) {
  return {
    home,
    source: path.join(home, 'SOURCE.txt'),
    checkout: path.join(home, 'archify'),
    cli: path.join(home, 'archify', 'archify', 'bin', 'archify.mjs'),
    viewer: path.join(home, 'viewer'),
    reviewed: path.join(home, 'viewer', REVIEWED),
  };
}

function git(cwd, ...args) {
  const r = spawnSync('git', args, { cwd, encoding: 'utf8' });
  if (r.status !== 0) fail(`git ${args.join(' ')}: ${r.stderr.trim()}`);
  return r.stdout.trim();
}

function install(p) {
  if (fs.existsSync(path.join(p.checkout, '.git'))) {
    const head = git(p.checkout, 'rev-parse', 'HEAD');
    if (head !== ARCHIFY.commit) fail(`${p.checkout} is at ${head}, not the pinned ${ARCHIFY.commit}; never update it in place: remove the folder and install again`);
  } else {
    fs.mkdirSync(p.checkout, { recursive: true });
    git(p.checkout, 'init', '-q');
    git(p.checkout, 'fetch', '-q', '--depth', '1', ARCHIFY.url, ARCHIFY.commit);
    git(p.checkout, 'checkout', '-q', '--detach', 'FETCH_HEAD');
  }
  const pkg = JSON.parse(fs.readFileSync(path.join(p.checkout, 'archify', 'package.json'), 'utf8'));
  if (pkg.version !== ARCHIFY.version) fail(`archify/package.json says ${pkg.version}, pinned ${ARCHIFY.version}`);
  if (!fs.existsSync(p.source)) {
    fs.writeFileSync(p.source, `repository: ${ARCHIFY.url}\nversion: ${ARCHIFY.version}\ntag: ${ARCHIFY.tag}\ncommit: ${ARCHIFY.commit}\nlicence: Apache-2.0\nfetched: ${new Date().toISOString()}\n`);
  }
  return { ...p, version: ARCHIFY.version, commit: ARCHIFY.commit };
}

function build(p, [type, spec, out], viaTemp) {
  if (!type || !spec || !out) fail('usage: build <type> <spec.json> <out.html> [--via-temp]');
  if (!fs.existsSync(p.cli)) fail(`archify is not installed at ${p.cli}; run install first`);
  const target = path.resolve(out);
  let workOut = target;
  let tempDir = null;
  if (viaTemp) {
    tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'archify-artifact-'));
    workOut = path.join(tempDir, path.basename(target));
  }
  const args = [p.cli, 'finalize', type, path.resolve(spec), workOut, '--quality', 'showcase', '--no-update-notice', '--json'];
  const r = spawnSync(process.execPath, args, { encoding: 'utf8', env: { ...process.env, ARCHIFY_UPDATE_CHECK_DISABLED: '1' } });
  process.stdout.write(r.stdout);
  process.stderr.write(r.stderr);
  if (tempDir) {
    const stem = path.basename(target, '.html');
    fs.mkdirSync(path.dirname(target), { recursive: true });
    for (const f of fs.readdirSync(tempDir)) if (f.startsWith(stem)) fs.copyFileSync(path.join(tempDir, f), path.join(path.dirname(target), f));
    fs.rmSync(tempDir, { recursive: true, force: true });
  }
  return r.status ?? 1;
}

function writeSplit(page, dir) {
  const html = fs.readFileSync(page, 'utf8');
  const split = splitPage(html);
  if (split.version !== ARCHIFY.version) fail(`page is archify ${split.version}; pinned ${ARCHIFY.version}`);
  if (fs.existsSync(path.join(dir, REVIEWED))) {
    const c = checkPage(html, dir);
    if (c.status !== 'reviewed') fail(`${dir} holds a review that does not match this page (${c.problems.join('; ')}); move it aside before splitting again`);
    return { dir, status: 'reviewed', note: 'the reviewed files already match this page; nothing written' };
  }
  fs.mkdirSync(dir, { recursive: true });
  for (const f of fs.readdirSync(dir)) if (/^viewer-\d+\.(js|css)$|^(notices|i18n)\.json$/.test(f)) fs.rmSync(path.join(dir, f));
  for (const [name, text] of Object.entries(split.files)) fs.writeFileSync(path.join(dir, name), text);
  const problems = rejoinProblems(dir, split.blocks);
  if (problems.length) fail(`rejoin failed: ${problems.join('; ')}`);
  return { dir, version: split.version, rejoins: true, blocks: split.blocks, files: fileSummary(dir, Object.keys(split.files)) };
}

function fileSummary(dir, names) {
  const out = {};
  for (const n of names) {
    const text = fs.readFileSync(path.join(dir, n), 'utf8');
    out[n] = { bytes: bytes(text), lines: text.split('\n').length, sha256: sha256(text) };
  }
  return out;
}

function record(p, dir, page, reviewedBy) {
  if (!page || !reviewedBy) fail('usage: record <built-page.html> --reviewed-by "<who read which file>" [--viewer <dir>]');
  const html = fs.readFileSync(page, 'utf8');
  const split = splitPage(html);
  if (split.version !== ARCHIFY.version) fail(`page is archify ${split.version}; pinned ${ARCHIFY.version}`);
  const problems = rejoinProblems(dir, split.blocks);
  if (problems.length) fail(`the files in ${dir} do not match this page: ${problems.join('; ')}`);
  const names = Object.values(groups(fs.readdirSync(dir))).flat();
  const files = fileSummary(dir, names);
  const text = formatReviewed({
    version: ARCHIFY.version, commit: ARCHIFY.commit, date: new Date().toISOString().slice(0, 10),
    reviewedBy, files, blocks: split.blocks,
  });
  fs.writeFileSync(path.join(dir, REVIEWED), text);
  return { reviewed: path.join(dir, REVIEWED), files };
}

function assemble(dir, page, outDir, name, allowUnreviewed) {
  if (!page || !outDir) fail('usage: assemble <built-page.html> <out-dir> [--name diagram.html] [--allow-unreviewed] [--viewer <dir>]');
  const html = fs.readFileSync(page, 'utf8');
  const check = checkPage(html, dir);
  if (check.status !== 'reviewed' && !(allowUnreviewed && check.rejoins)) {
    fail(`viewer ${check.status}: ${check.problems.join('; ') || 'no REVIEWED.md'}; review first (or split, then --allow-unreviewed for a local-only page)`);
  }
  const names = Object.values(groups(fs.readdirSync(dir))).flat();
  const out = assemblePage(html, groups(names).css);
  fs.mkdirSync(outDir, { recursive: true });
  fs.writeFileSync(path.join(outDir, name), out);
  for (const f of names) fs.copyFileSync(path.join(dir, f), path.join(outDir, f));
  return {
    status: check.status, problems: check.problems, outDir, page: name,
    pageBytes: bytes(out), pageLines: out.split('\n').length, viewerFiles: names,
  };
}

const USAGE = `usage: archify-artifact.mjs <command> [args] [--home <dir>] [--viewer <dir>]
  install                                     fetch the pinned archify (${ARCHIFY.version}) and write SOURCE.txt
  paths                                       print the tools folder, CLI, viewer folder, review state
  build <type> <spec.json> <out.html> [--via-temp]
                                              finalize --quality showcase --no-update-notice --json
  split <built-page.html>                     write the viewer files and check they rejoin byte for byte
  scan                                        grep pre-scan of the viewer files (not a review)
  record <built-page.html> --reviewed-by <text>
                                              write REVIEWED.md after every file passed review
  check <page.html>                           reviewed | unreviewed | mismatch for this page
  assemble <built-page.html> <out-dir> [--name diagram.html] [--allow-unreviewed]
                                              write the per-diagram page and copy the viewer files`;

function main(argv) {
  const positional = [];
  const opts = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--via-temp' || a === '--allow-unreviewed') opts[a.slice(2)] = true;
    else if (['--home', '--viewer', '--name', '--reviewed-by'].includes(a)) opts[a.slice(2)] = argv[++i];
    else positional.push(a);
  }
  const [command, ...args] = positional;
  const p = paths(opts.home ? path.resolve(opts.home) : undefined);
  const dir = opts.viewer ? path.resolve(opts.viewer) : p.viewer;
  let result;
  switch (command) {
    case 'install': result = install(p); break;
    case 'paths': result = { ...p, viewer: dir, pinned: ARCHIFY, installed: fs.existsSync(p.cli), reviewed: fs.existsSync(path.join(dir, REVIEWED)) }; break;
    case 'build': return build(p, args, opts['via-temp']);
    case 'split': if (!args[0]) fail('usage: split <built-page.html>'); result = writeSplit(args[0], dir); break;
    case 'scan': {
      const names = fs.readdirSync(dir).filter((f) => /\.(js|css|json)$/.test(f)).sort();
      result = { note: 'pre-scan only; every file must still be read in full', hits: names.flatMap((n) => scanFile(n, fs.readFileSync(path.join(dir, n), 'utf8'))) };
      break;
    }
    case 'record': result = record(p, dir, args[0], opts['reviewed-by']); break;
    case 'check': if (!args[0]) fail('usage: check <page.html>'); result = checkPage(fs.readFileSync(args[0], 'utf8'), dir); break;
    case 'assemble': result = assemble(dir, args[0], args[1], opts.name || path.basename(args[0] || ''), opts['allow-unreviewed']); break;
    default: process.stderr.write(`${USAGE}\n`); return command ? 2 : 0;
  }
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  return command === 'check' && result.status !== 'reviewed' ? 1 : 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  try {
    process.exitCode = main(process.argv.slice(2));
  } catch (error) {
    process.stderr.write(`archify-artifact: ${error.expected || error.code === 'ENOENT' ? error.message : error.stack}\n`);
    process.exitCode = 1;
  }
}

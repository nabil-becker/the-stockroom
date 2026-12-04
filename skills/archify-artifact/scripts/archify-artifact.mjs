#!/usr/bin/env node
// Helper for the archify-artifact skill: pin archify, build a diagram or explainer, split the shared
// parts out of a built page, record their review, and assemble a small page that loads them.
// Run with no arguments for usage. Every command prints JSON on stdout.
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import vm from 'node:vm';
import zlib from 'node:zlib';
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

const JSON_IDS = Object.freeze({ notices: 'archify-software-notices', i18n: 'archify-i18n-data' });
const FONT_CSS = 'https://fonts.googleapis.com/css2?family=JetBrains+Mono:wght@400..800&display=swap';
const REVIEWED = 'REVIEWED.md';
const WRAP = 1000;

export const sha256 = (text) => createHash('sha256').update(text, 'utf8').digest('hex');
const bytes = (text) => Buffer.byteLength(text, 'utf8');
const summary = (text) => ({ bytes: bytes(text), sha256: sha256(text) });

function fail(message) {
  const error = new Error(message);
  error.expected = true;
  throw error;
}

// Reviewed blocks and the files they are split into. theme.js is reviewed but never published: the
// theme script stays inline in every page. Fonts are dropped, so they have a hash and no file.
const numbered = (names, stem, ext) => names
  .filter((n) => new RegExp(`^${stem}-\\d+\\.${ext}$`).test(n))
  .sort((a, b) => Number(a.match(/\d+/)[0]) - Number(b.match(/\d+/)[0]));
const FILES = {
  theme: () => ['theme.js'],
  js: () => ['viewer-1.js', 'viewer-2.js'],
  css: (names) => numbered(names, 'viewer', 'css'),
  notices: () => ['notices.json'],
  i18n: () => ['i18n.json'],
  'explainer-css': (names) => numbered(names, 'explainer', 'css'),
  'explainer-js': () => ['explainer.js'],
};
const UNPUBLISHED = new Set(['theme.js']);
export const filesFor = (block, names) => (FILES[block] ? FILES[block](names) : []);

// <script> and <style> elements in document order, read as the HTML parser does: the content ends
// at the first matching close tag.
export function rawElements(html) {
  const out = [];
  const open = /<(script|style)(\s[^>]*)?>/g;
  for (let m = open.exec(html); m; m = open.exec(html)) {
    const close = `</${m[1]}>`;
    const contentStart = m.index + m[0].length;
    const contentEnd = html.indexOf(close, contentStart);
    if (contentEnd < 0) fail(`no ${close} after offset ${m.index}`);
    const attrs = (m[2] || '').trim();
    out.push({
      tag: m[1], attrs, id: attrs.match(/\bid="([^"]+)"/)?.[1] ?? null,
      start: m.index, contentStart, contentEnd, end: contentEnd + close.length, content: html.slice(contentStart, contentEnd),
    });
    open.lastIndex = contentEnd + close.length;
  }
  return out;
}

const byId = (els, id, name) => {
  const found = els.filter((e) => e.id === id);
  if (found.length !== 1) fail(`${name}: expected one element with id="${id}", found ${found.length}`);
  return { ...found[0], name };
};

function lastScript(html, els) {
  const js = els.at(-1);
  if (!js || js.tag !== 'script' || js.attrs !== '') fail('js: the page does not end with a bare <script>');
  if (!/^\s*<\/body>\s*<\/html>\s*$/.test(html.slice(js.end))) fail('js: the last <script> is not at the end of <body>');
  return { ...js, name: 'js' };
}

// Index of needle outside every <script>/<style>; -1 when absent; fails when it occurs twice.
function uniqueOutside(html, els, needle, name) {
  const hits = [];
  for (let i = html.indexOf(needle); i >= 0; i = html.indexOf(needle, i + 1)) {
    if (!els.some((e) => i >= e.contentStart && i < e.contentEnd)) hits.push(i);
  }
  if (hits.length > 1) fail(`${name}: found ${hits.length} times`);
  return hits.length ? hits[0] : -1;
}

// The element opened at start, up to its balanced close tag.
function elementFrom(html, start, tag, name) {
  const re = new RegExp(`<(/?)${tag}\\b[^>]*>`, 'g');
  re.lastIndex = start;
  let depth = 0;
  for (let m = re.exec(html); m; m = re.exec(html)) {
    depth += m[1] ? -1 : 1;
    if (depth === 0) return { name, start, end: m.index + m[0].length };
  }
  fail(`${name}: no closing </${tag}>`);
}

export const pageKind = (html) => (/<html\b[^>]*\bdata-archify-artifact="explainer"/.test(html) ? 'explainer' : 'diagram');

// The fixed blocks of an archify diagram page: theme script, fonts, viewer CSS, the two JSON
// blocks, the viewer script and the feedback footer (optional). Offsets index into html.
export function findBlocks(html) {
  const generator = html.match(/<meta name="generator" content="archify ([^"]+)">/);
  if (!generator) fail('not an archify diagram page: no <meta name="generator" content="archify ...">');
  const els = rawElements(html);
  const fonts = byId(els, 'archify-fonts', 'fonts');
  const theme = els.find((e) => e.tag === 'script' && e.attrs === '');
  if (!theme || theme.start > fonts.start) fail('theme: no bare <script> before the fonts block');
  const css = els.find((e) => e.tag === 'style' && e.attrs === '' && e.start > fonts.end);
  if (!css) fail('css: no <style> after the fonts block');
  const js = lastScript(html, els);
  if (js.start < css.end) fail('js: the viewer script comes before the stylesheet');
  const at = uniqueOutside(html.slice(0, js.start), els, '<footer class="page-feedback', 'footer');
  return {
    kind: 'diagram', version: generator[1],
    theme: { ...theme, name: 'theme' }, fonts, css: { ...css, name: 'css' },
    notices: byId(els, JSON_IDS.notices, 'notices'), i18n: byId(els, JSON_IDS.i18n, 'i18n'), js,
    footer: at < 0 ? null : elementFrom(html, at, 'footer', 'footer'),
  };
}

// An explainer page: its own stylesheet and script, the notices, the colophon parts that carry the
// archify author's email or ask for a star, and each diagram page stored gzipped in the prepared JSON.
export function findExplainer(html) {
  if (pageKind(html) !== 'explainer') fail('not an archify explainer page');
  const els = rawElements(html);
  const headEnd = html.indexOf('</head>');
  const css = els.find((e) => e.tag === 'style' && e.attrs === '' && e.start < headEnd);
  if (!css) fail('explainer-css: no <style> in <head>');
  const js = lastScript(html, els);
  const prepared = byId(els, 'archify-explainer-prepared', 'prepared');
  const find = (needle, tag, name) => {
    const at = uniqueOutside(html, els, needle, name);
    return at < 0 ? null : elementFrom(html, at, tag, name);
  };
  const classAt = uniqueOutside(html, els, 'class="colophon colophon-has-feedback"', 'colophon');
  const footerClose = html.lastIndexOf('</footer>', js.start);

  const diagrams = JSON.parse(prepared.content)?.preparedDiagrams?.diagrams || {};
  const packed = Object.entries(diagrams).filter(([, d]) => typeof d?.htmlGzip === 'string');
  const raw = [...prepared.content.matchAll(/"htmlGzip":"([A-Za-z0-9+/=]*)"/g)];
  if (raw.length !== packed.length) fail(`prepared: ${packed.length} packed diagrams but ${raw.length} htmlGzip strings`);
  const children = packed.map(([id, d], i) => {
    if (raw[i][1] !== d.htmlGzip) fail(`prepared: htmlGzip strings are not in diagram order at ${id}`);
    const child = zlib.gunzipSync(Buffer.from(d.htmlGzip, 'base64')).toString('utf8');
    if (typeof d.sha256 === 'string' && sha256(child) !== d.sha256) fail(`prepared: ${id} does not unzip to the page archify recorded`);
    const start = prepared.contentStart + raw[i].index;
    return { id, start, end: start + raw[i][0].length, html: child, blocks: findBlocks(child) };
  });
  return {
    kind: 'explainer', version: children[0]?.blocks.version ?? null,
    css: { ...css, name: 'explainer-css' }, js: { ...js, name: 'explainer-js' },
    notices: byId(els, JSON_IDS.notices, 'notices'), prepared, children,
    star: find('<span class="colophon-star-wrap">', 'span', 'star prompt'),
    feedback: find('<div class="colophon-feedback">', 'div', 'feedback menu'),
    feedbackClass: classAt < 0 ? null : { start: classAt, end: classAt + 'class="colophon colophon-has-feedback"'.length },
    footerClose: footerClose < 0 ? null : footerClose,
  };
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

function checkJson(block) {
  try {
    JSON.parse(block.content);
  } catch {
    fail(`${block.name}: not valid JSON`);
  }
}

function splitDiagram(b) {
  checkJson(b.notices);
  checkJson(b.i18n);
  const files = { 'theme.js': b.theme.content };
  splitScript(b.js.content).forEach((t, i) => (files[`viewer-${i + 1}.js`] = t));
  splitStylesheet(b.css.content).forEach((t, i) => (files[`viewer-${i + 1}.css`] = t));
  files['notices.json'] = b.notices.content;
  files['i18n.json'] = b.i18n.content;
  const blocks = {};
  for (const name of ['theme', 'fonts', 'css', 'notices', 'i18n', 'js']) blocks[name] = summary(b[name].content);
  return { files, blocks };
}

// File name -> content for every shared part of one page, plus the hash of each block. An
// explainer's diagram pages are unzipped; the first one supplies the viewer parts.
export function splitPage(html) {
  if (pageKind(html) === 'diagram') {
    const b = findBlocks(html);
    return { kind: 'diagram', version: b.version, ...splitDiagram(b) };
  }
  const e = findExplainer(html);
  const out = e.children.length ? splitDiagram(e.children[0].blocks) : { files: {}, blocks: {} };
  checkJson(e.notices);
  if (out.blocks.notices && out.blocks.notices.sha256 !== sha256(e.notices.content)) fail('notices: the explainer and its diagram carry different notices');
  if (!parses(e.js.content)) fail('explainer-js: does not compile');
  splitStylesheet(e.css.content, 2).forEach((t, i) => (out.files[`explainer-${i + 1}.css`] = t));
  out.files['explainer.js'] = e.js.content;
  out.blocks['explainer-css'] = summary(e.css.content);
  out.blocks['explainer-js'] = summary(e.js.content);
  return { kind: 'explainer', version: e.version, ...out };
}

const link = (f) => `<link rel="stylesheet" href="${f}">`;
const scriptSrc = (f) => `<script src="${f}"></script>`;
// JSON inside <script type="application/json">, escaped the way archify writes it.
export const jsonForScript = (value) => JSON.stringify(value)
  .replace(/[<>&\u2028\u2029]/g, (c) => `\\u${c.charCodeAt(0).toString(16).padStart(4, '0')}`);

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
        data('notices.json', '${JSON_IDS.notices}'),
        data('i18n.json', '${JSON_IDS.i18n}')
      ]).then(function () {
        load('viewer-1.js', function () { load('viewer-2.js'); });
      }).catch(function (error) { fail(error.message); });
    })();
  </script>`;

const credit = '<footer class="archify-artifact-credit no-print" style="margin:16px;text-align:center;font:12px system-ui,sans-serif;opacity:.7">'
  + 'Made with <a href="https://github.com/tt-a1i/archify" target="_blank" rel="noopener noreferrer">Archify</a>, Apache-2.0.</footer>';

function applyEdits(html, edits) {
  const sorted = [...edits].sort((x, y) => y[0].start - x[0].start);
  sorted.forEach(([block], i) => {
    if (i && block.end > sorted[i - 1][0].start) fail(`overlapping edits at ${block.name || block.start}`);
  });
  let out = html;
  for (const [block, text] of sorted) out = out.slice(0, block.start) + text + out.slice(block.end);
  return out;
}

function noEmail(out) {
  const email = out.match(/mailto:|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}\b/);
  if (email) fail(`assembled page still contains an email address or mailto: link near "${out.slice(email.index - 40, email.index + 40)}"`);
  return out;
}

// A diagram page with its shared parts replaced: fonts from Google Fonts, the CSS as links, the
// viewer as two scripts, and the feedback footer (it carries the archify author's email) replaced
// by a credit. With inlineJson the two JSON blocks stay and the viewer loads by plain <script src>;
// otherwise a loader fetches notices.json and i18n.json first.
export function assemblePage(html, { cssFiles, inlineJson = false }) {
  const b = typeof html === 'string' ? findBlocks(html) : html;
  const source = typeof html === 'string' ? html : html.source;
  const edits = [
    [b.fonts, `<style id="archify-fonts"></style>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link rel="stylesheet" href="${FONT_CSS}">`],
    [b.css, cssFiles.map(link).join('\n  ')],
    [b.js, inlineJson ? `${scriptSrc('viewer-1.js')}\n  ${scriptSrc('viewer-2.js')}` : loaderScript],
  ];
  if (!inlineJson) edits.push([b.notices, ''], [b.i18n, '']);
  if (b.footer) edits.push([b.footer, credit]);
  else edits.push([{ start: b.js.start, end: b.js.start }, `${credit}\n  `]);
  return noEmail(applyEdits(source, edits));
}

// An explainer with its own CSS and script as files, the star prompt and feedback menu removed, a
// credit added, and each gzipped diagram page replaced by the plain, stripped page.
export function assembleExplainer(html, { cssFiles, explainerCssFiles }) {
  const e = findExplainer(html);
  const stripped = {};
  const edits = [
    [e.css, explainerCssFiles.map(link).join('\n')],
    [e.js, scriptSrc('explainer.js')],
  ];
  for (const part of [e.star, e.feedback]) if (part) edits.push([part, '']);
  if (e.feedbackClass) edits.push([e.feedbackClass, 'class="colophon"']);
  const at = e.footerClose ?? e.js.start;
  edits.push([{ start: at, end: at }, credit]);
  for (const c of e.children) {
    stripped[c.id] = assemblePage({ ...c.blocks, source: c.html }, { cssFiles, inlineJson: true });
    edits.push([c, `"html":${jsonForScript(stripped[c.id])}`]);
  }
  const out = noEmail(applyEdits(html, edits));
  verifyRelink(e, out, stripped);
  return out;
}

// The assembled prepared JSON must equal the original with only htmlGzip swapped for html, in place.
export function verifyRelink(e, out, stripped) {
  const original = JSON.parse(e.prepared.content);
  const after = JSON.parse(rawElements(out).find((x) => x.id === 'archify-explainer-prepared').content);
  const diagrams = original.preparedDiagrams?.diagrams || {};
  for (const [id, html] of Object.entries(stripped)) {
    diagrams[id] = Object.fromEntries(Object.entries(diagrams[id]).map(([k, v]) => (k === 'htmlGzip' ? ['html', html] : [k, v])));
  }
  if (JSON.stringify(after) !== JSON.stringify(original)) fail('relink: the assembled prepared JSON differs from the original beyond the swapped diagram pages');
  for (const html of Object.values(stripped)) {
    const srcs = [...html.matchAll(/<script src="([^"]+)"><\/script>/g)].map((m) => m[1]);
    if (srcs.join() !== 'viewer-1.js,viewer-2.js') fail('relink: a diagram page does not load viewer-1.js then viewer-2.js');
  }
  return true;
}

export function formatReviewed({ version, commit, reviews, files, blocks }) {
  const rows = (entries) => entries.map(([name, v]) => `| ${name} | ${v.bytes} | ${v.sha256} |`).join('\n');
  return `# Reviewed archify parts

- archify: ${version}
- commit: ${commit}
- result: pass. Every file read in full; none has network calls, dynamic code, document.write,
  injected scripts or remote iframes, cookies, outside navigation, decoded-and-run code, or
  (CSS) @import or remote url().

A new archify version means a new folder and a new review.

## Reviews

${reviews.map((r) => `- ${r}`).join('\n')}

## Files

theme.js is the inline theme script; it is reviewed here and stays inline in every page.

| file | bytes | sha256 |
|---|---:|---|
${rows(Object.entries(files))}

## Blocks

The page blocks the files rejoin to, byte for byte. Fonts are dropped, not published.

| block | bytes | sha256 |
|---|---:|---|
${rows(Object.entries(blocks).map(([n, v]) => [`block:${n}`, v]))}
`;
}

export function parseReviewed(text) {
  const version = text.match(/^- archify: (\S+)$/m)?.[1];
  const commit = text.match(/^- commit: (\S+)$/m)?.[1];
  const reviews = [...(text.split('## Reviews')[1]?.split('## ')[0] ?? '').matchAll(/^- (.+)$/gm)].map((m) => m[1]);
  const files = {};
  const blocks = {};
  for (const m of text.matchAll(/^\| (\S+) \| (\d+) \| ([0-9a-f]{64}) \|$/gm)) {
    const entry = { bytes: Number(m[2]), sha256: m[3] };
    if (m[1].startsWith('block:')) blocks[m[1].slice(6)] = entry;
    else files[m[1]] = entry;
  }
  if (!version || !Object.keys(files).length) fail('REVIEWED.md: no archify version or file table');
  return { version, commit, reviews, files, blocks };
}

const readIf = (p) => (fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : null);

// Do the files in dir rejoin to this block? Returns a problem or null.
function rejoinProblem(dir, block, expected) {
  const names = fs.existsSync(dir) ? fs.readdirSync(dir) : [];
  const files = filesFor(block, names);
  if (!files.length || files.some((f) => !names.includes(f))) return `${block}: files missing in ${dir}`;
  const joined = files.map((f) => fs.readFileSync(path.join(dir, f), 'utf8')).join('');
  return sha256(joined) === expected.sha256 ? null : `${block}: ${files.join(' + ')} do not rejoin to this page's block`;
}

// The blocks a page reuses from the reviewed folder, with the hash each must have. JSON blocks
// count only when they are stripped (loader mode); inline JSON is read with the page.
export function requiredBlocks(html, { inlineJson = false } = {}) {
  const fromDiagram = (b, where, inline) => {
    const names = ['theme', 'fonts', 'css', 'js', ...(inline ? [] : ['notices', 'i18n'])];
    return names.map((block) => ({ where, block, ...summary(b[block].content) }));
  };
  if (pageKind(html) === 'diagram') {
    const b = findBlocks(html);
    return { kind: 'diagram', version: b.version, blocks: fromDiagram(b, 'page', inlineJson) };
  }
  const e = findExplainer(html);
  return {
    kind: 'explainer', version: e.version,
    blocks: [
      { where: 'page', block: 'explainer-css', ...summary(e.css.content) },
      { where: 'page', block: 'explainer-js', ...summary(e.js.content) },
      ...e.children.flatMap((c) => fromDiagram(c.blocks, `diagram:${c.id}`, true)),
    ],
  };
}

// reviewed: every block the page reuses matches REVIEWED.md and the files on disk. unreviewed: no
// REVIEWED.md, or it lacks a block this page needs. mismatch: a version, block or file differs.
export function checkPage(html, dir, opts = {}) {
  const need = requiredBlocks(html, opts);
  const reviewed = readIf(path.join(dir, REVIEWED));
  const r = reviewed ? parseReviewed(reviewed) : null;
  const problems = [];
  const missing = new Set();
  const rejoin = new Set();
  if (r && need.version && r.version !== need.version) problems.push(`version: page is archify ${need.version}, REVIEWED.md is ${r.version}`);
  for (const n of need.blocks) {
    const p = n.block === 'fonts' ? null : rejoinProblem(dir, n.block, n);
    if (p) rejoin.add(`${n.where} ${p}`);
    if (!r?.blocks[n.block]) missing.add(n.block);
    else if (r.blocks[n.block].sha256 !== n.sha256) problems.push(`${n.where} block ${n.block}: hash differs from REVIEWED.md`);
  }
  if (r) {
    for (const block of new Set(need.blocks.map((n) => n.block))) {
      if (!r.blocks[block]) continue;
      for (const f of filesFor(block, Object.keys(r.files))) {
        const text = readIf(path.join(dir, f));
        if (text === null) problems.push(`${f}: missing`);
        else if (sha256(text) !== r.files[f].sha256) problems.push(`${f}: hash differs from REVIEWED.md`);
      }
    }
  }
  const status = problems.length ? 'mismatch' : missing.size ? 'unreviewed' : 'reviewed';
  return {
    status, kind: need.kind, version: need.version, missing: [...missing], problems,
    rejoins: !rejoin.size, rejoinProblems: [...rejoin],
    theme: [...new Set(need.blocks.filter((n) => n.block === 'theme').map((n) => n.sha256))],
  };
}

const SCAN = {
  js: [
    ['network', /\bfetch\s*\(|XMLHttpRequest|\bWebSocket\b|sendBeacon|\bEventSource\b/],
    ['dynamic code', /\beval\s*\(|new\s+Function\b|\bset(?:Timeout|Interval)\s*\(\s*['"`]|\bimport\s*\(/],
    ['document.write / injected element', /document\.write|createElement\s*\(\s*['"](?:script|iframe)['"]|\.srcdoc\s*=/],
    ['cookie / navigation', /\.cookie\b|window\.open\s*\(|location\.(?:href\s*=|assign|replace)/],
    ['decoding', /\batob\s*\(|fromCharCode|unescape\s*\(|DecompressionStream/],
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

function run(cmd, args, opts = {}) {
  return spawnSync(cmd, args, { encoding: 'utf8', maxBuffer: 256 * 1024 * 1024, ...opts });
}

function git(cwd, ...args) {
  const r = run('git', args, { cwd });
  if (r.status !== 0) fail(`git ${args.join(' ')}: ${(r.stderr || '').trim()}`);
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

function build(p, [type, input, out], viaTemp) {
  if (!type || !input || !out) fail('usage: build <type|explainer> <spec.json|candidate.archify.md> <out.html> [--via-temp]');
  if (!fs.existsSync(p.cli)) fail(`archify is not installed at ${p.cli}; run install first`);
  const target = path.resolve(out);
  let workOut = target;
  let tempDir = null;
  if (viaTemp) {
    tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'archify-artifact-'));
    workOut = path.join(tempDir, path.basename(target));
  }
  const args = [p.cli, 'finalize', type, path.resolve(input), workOut, '--quality', 'showcase', '--no-update-notice', '--json'];
  const r = run(process.execPath, args, { env: { ...process.env, ARCHIFY_UPDATE_CHECK_DISABLED: '1' } });
  process.stdout.write(r.stdout || '');
  process.stderr.write(r.stderr || '');
  if (tempDir) {
    const stem = path.basename(target, '.html');
    fs.mkdirSync(path.dirname(target), { recursive: true });
    for (const f of fs.readdirSync(tempDir)) if (f.startsWith(stem)) fs.copyFileSync(path.join(tempDir, f), path.join(path.dirname(target), f));
    fs.rmSync(tempDir, { recursive: true, force: true });
  }
  return r.status ?? 1;
}

function fileSummary(dir, names) {
  const out = {};
  for (const n of names) {
    const text = fs.readFileSync(path.join(dir, n), 'utf8');
    out[n] = { ...summary(text), lines: text.split('\n').length };
  }
  return out;
}

function pinned(split) {
  if (split.version && split.version !== ARCHIFY.version) fail(`page is archify ${split.version}; pinned ${ARCHIFY.version}`);
}

// Write the files of every block not yet reviewed. Reviewed blocks that match are left alone; a
// reviewed block that differs stops the split (a JSON block that differs is only skipped: keep it
// inline with --inline-json).
function writeSplit(page, dir) {
  const split = splitPage(fs.readFileSync(page, 'utf8'));
  pinned(split);
  const text = readIf(path.join(dir, REVIEWED));
  const r = text ? parseReviewed(text) : null;
  if (r && r.version !== ARCHIFY.version) fail(`${dir} holds a review of archify ${r.version}; use a folder for ${ARCHIFY.version}`);
  fs.mkdirSync(dir, { recursive: true });
  const names = Object.keys(split.files);
  const written = [];
  const kept = [];
  const skipped = [];
  for (const [block, entry] of Object.entries(split.blocks)) {
    const files = filesFor(block, names);
    if (r?.blocks[block]) {
      if (r.blocks[block].sha256 === entry.sha256) kept.push(...files);
      else if (block === 'notices' || block === 'i18n') skipped.push(`${block}: differs from REVIEWED.md (another locale?); keep it inline with --inline-json`);
      else if (block !== 'fonts') fail(`${block}: differs from REVIEWED.md; this is not the reviewed build: move ${dir} aside and review again`);
      continue;
    }
    for (const f of filesFor(block, fs.readdirSync(dir))) fs.rmSync(path.join(dir, f), { force: true });
    for (const f of files) fs.writeFileSync(path.join(dir, f), split.files[f]);
    if (files.length) {
      const problem = rejoinProblem(dir, block, entry);
      if (problem) fail(`rejoin failed: ${problem}`);
    }
    written.push(...files);
  }
  return {
    dir, kind: split.kind, version: split.version, rejoins: true,
    toReview: fileSummary(dir, written), alreadyReviewed: kept, skipped,
  };
}

// Fold every line at 1000 columns into reading/<file>.txt and confirm the copy with cmp.
function wrap(files, outDir) {
  if (!files.length) fail('usage: wrap <file>... [--out <dir>]');
  fs.mkdirSync(outDir, { recursive: true });
  const out = {};
  for (const f of files) {
    const target = path.join(outDir, `${path.basename(f)}.txt`);
    const folded = spawnSync('fold', ['-w', String(WRAP), f], { maxBuffer: 256 * 1024 * 1024 });
    if (folded.status !== 0) fail(`fold ${f}: ${folded.stderr}`);
    fs.writeFileSync(target, folded.stdout);
    const same = run('sh', ['-c', `fold -w ${WRAP} "$1" | cmp - "$2"`, 'sh', f, target]);
    if (same.status !== 0) fail(`cmp: ${target} is not fold -w ${WRAP} of ${f}`);
    out[f] = { reading: target, lines: folded.stdout.toString('utf8').split('\n').length - 1, check: `fold -w ${WRAP} ${f} | cmp - ${target}` };
  }
  return out;
}

function record(dir, page, reviewedBy) {
  if (!page || !reviewedBy) fail('usage: record <built-page.html> --reviewed-by "<who read which file>" [--viewer <dir>]');
  const split = splitPage(fs.readFileSync(page, 'utf8'));
  pinned(split);
  const text = readIf(path.join(dir, REVIEWED));
  const prior = text ? parseReviewed(text) : { files: {}, blocks: {}, reviews: [] };
  const blocks = { ...prior.blocks };
  const names = [];
  for (const [block, entry] of Object.entries(split.blocks)) {
    if (prior.blocks[block]) {
      if (prior.blocks[block].sha256 !== entry.sha256 && !['notices', 'i18n', 'fonts'].includes(block)) fail(`${block}: differs from REVIEWED.md`);
      continue;
    }
    if (block !== 'fonts') {
      const problem = rejoinProblem(dir, block, entry);
      if (problem) fail(`the files in ${dir} do not match this page: ${problem}`);
      names.push(...filesFor(block, fs.readdirSync(dir)));
    }
    blocks[block] = entry;
  }
  if (!names.length) return { reviewed: path.join(dir, REVIEWED), note: 'every block of this page was already recorded' };
  const files = { ...prior.files, ...Object.fromEntries(Object.entries(fileSummary(dir, names)).map(([n, v]) => [n, { bytes: v.bytes, sha256: v.sha256 }])) };
  const reviews = [...prior.reviews, `${new Date().toISOString().slice(0, 10)}: ${names.join(', ')}: ${reviewedBy}`];
  fs.writeFileSync(path.join(dir, REVIEWED), formatReviewed({ version: ARCHIFY.version, commit: ARCHIFY.commit, reviews, files, blocks }));
  return { reviewed: path.join(dir, REVIEWED), recorded: names };
}

function assemble(dir, page, outDir, { name, allowUnreviewed, inlineJson }) {
  if (!page || !outDir) fail('usage: assemble <built-page.html> <out-dir> [--name page.html] [--inline-json] [--allow-unreviewed] [--viewer <dir>]');
  const html = fs.readFileSync(page, 'utf8');
  const kind = pageKind(html);
  const inline = kind === 'explainer' || inlineJson;
  const check = checkPage(html, dir, { inlineJson: inline });
  if (check.status !== 'reviewed' && !(allowUnreviewed && check.status === 'unreviewed' && check.rejoins)) {
    fail(`shared parts ${check.status}: ${[...check.problems, ...check.rejoinProblems].join('; ') || `not reviewed: ${check.missing.join(', ')}`}; review first (or split, then --allow-unreviewed for a local-only page)`);
  }
  const names = fs.readdirSync(dir);
  const blocks = [...new Set(requiredBlocks(html, { inlineJson: inline }).blocks.map((n) => n.block))];
  const publish = blocks.flatMap((b) => filesFor(b, names)).filter((f) => !UNPUBLISHED.has(f));
  const cssFiles = filesFor('css', names);
  const out = kind === 'explainer'
    ? assembleExplainer(html, { cssFiles, explainerCssFiles: filesFor('explainer-css', names) })
    : assemblePage(html, { cssFiles, inlineJson: inline });
  fs.mkdirSync(outDir, { recursive: true });
  fs.writeFileSync(path.join(outDir, name), out);
  for (const f of publish) fs.copyFileSync(path.join(dir, f), path.join(outDir, f));
  return {
    status: check.status, kind, problems: check.problems, outDir, page: name,
    pageBytes: bytes(out), pageLines: out.split('\n').length, sharedFiles: publish,
    brief: { themeSha256: check.theme, reviewedFiles: check.status === 'reviewed' ? publish : [] },
  };
}

const USAGE = `usage: archify-artifact.mjs <command> [args] [--home <dir>] [--viewer <dir>]
  install                                     fetch the pinned archify (${ARCHIFY.version}) and write SOURCE.txt
  paths                                       print the tools folder, CLI, viewer folder, review state
  build <type|explainer> <input> <out.html> [--via-temp]
                                              finalize --quality showcase --no-update-notice --json
  split <built-page.html>                     write the shared files not yet reviewed; check the rejoin
  wrap <file>... [--out <dir>]                fold -w ${WRAP} copies for reading, confirmed with cmp
  scan                                        grep pre-scan of the shared files (not a review)
  record <built-page.html> --reviewed-by <text>
                                              add the reviewed files to REVIEWED.md
  check <page.html> [--inline-json]           reviewed | unreviewed | mismatch for this page
  assemble <built-page.html> <out-dir> [--name page.html] [--inline-json] [--allow-unreviewed]
                                              write the small page and copy the shared files it loads`;

function main(argv) {
  const positional = [];
  const opts = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (['--via-temp', '--allow-unreviewed', '--inline-json'].includes(a)) opts[a.slice(2)] = true;
    else if (['--home', '--viewer', '--name', '--reviewed-by', '--out'].includes(a)) opts[a.slice(2)] = argv[++i];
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
    case 'wrap': result = wrap(args, path.resolve(opts.out || 'reading')); break;
    case 'scan': {
      const names = fs.readdirSync(dir).filter((f) => /\.(js|css|json)$/.test(f)).sort();
      result = { note: 'pre-scan only; every file must still be read in full', hits: names.flatMap((n) => scanFile(n, fs.readFileSync(path.join(dir, n), 'utf8'))) };
      break;
    }
    case 'record': result = record(dir, args[0], opts['reviewed-by']); break;
    case 'check': if (!args[0]) fail('usage: check <page.html>'); result = checkPage(fs.readFileSync(args[0], 'utf8'), dir, { inlineJson: opts['inline-json'] }); break;
    case 'assemble': result = assemble(dir, args[0], args[1], { name: opts.name || path.basename(args[0] || ''), allowUnreviewed: opts['allow-unreviewed'], inlineJson: opts['inline-json'] }); break;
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

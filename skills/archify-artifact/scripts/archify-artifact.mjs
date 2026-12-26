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
import { nodeCheck, patchExplainer } from './patch-explainer.mjs';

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
const PATCH = 'explainer-js.patch';
const WRAP = 1000;
// A bare <style> under this size that is not one of the known blocks stays inline, hashed.
const SMALL_STYLE = 16 * 1024;

export const sha256 = (text) => createHash('sha256').update(text, 'utf8').digest('hex');
const bytes = (text) => Buffer.byteLength(text, 'utf8');
const summary = (text) => ({ bytes: bytes(text), sha256: sha256(text) });
const short = (text) => sha256(text).slice(0, 12);

function fail(message) {
  const error = new Error(message);
  error.expected = true;
  throw error;
}

// Reviewed blocks and their files. Blocks: theme (inline theme script), fonts (dropped), css and
// js (the viewer), notices, style:<hash> (a small inline style), explainer-style:<hash> (an
// explainer stylesheet) and explainer-js (archify's explainer script; its file is the patched
// one). theme.js, style-*.css and the patch are reviewed but never published.
const numbered = (names, stem, ext) => names
  .filter((n) => new RegExp(`^${stem}-\\d+\\.${ext}$`).test(n))
  .sort((a, b) => Number(a.match(/\d+/)[0]) - Number(b.match(/\d+/)[0]));
const unpublished = (f) => f === 'theme.js' || f === PATCH || /^style-[0-9a-f]+\.css$/.test(f);

// The files of a block among names; hashOf(name) resolves explainer-style blocks by content.
export function filesFor(block, names, hashOf = () => null) {
  if (block === 'theme') return ['theme.js'];
  if (block === 'css') return numbered(names, 'viewer', 'css');
  if (block === 'js') return ['viewer-1.js', 'viewer-2.js'];
  if (block === 'notices') return ['notices.json'];
  if (block === 'explainer-js') return ['explainer.js'];
  if (block.startsWith('style:')) return [`style-${block.slice(6)}.css`];
  if (block.startsWith('explainer-style:')) {
    return numbered(names, 'explainer', 'css').filter((n) => hashOf(n)?.startsWith(block.slice(16))).slice(0, 1);
  }
  return [];
}
const viewerFiles = (names) => [...filesFor('css', names), ...filesFor('js', names)];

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

function smallStyle(e, where) {
  if (bytes(e.content) >= SMALL_STYLE) fail(`${where}: an unknown <style> of ${bytes(e.content)} bytes at offset ${e.start}`);
  return { ...e, name: `style:${short(e.content)}` };
}

// The fixed blocks of an archify diagram page: theme script, fonts, viewer CSS, the two JSON
// blocks, small inline styles, the viewer script and the feedback footer (optional).
export function findBlocks(html) {
  const generator = html.match(/<meta name="generator" content="archify ([^"]+)">/);
  if (!generator) fail('not an archify diagram page: no <meta name="generator" content="archify ...">');
  const els = rawElements(html);
  const fonts = byId(els, 'archify-fonts', 'fonts');
  const theme = els.find((e) => e.tag === 'script' && e.attrs === '');
  if (!theme || theme.start > fonts.start) fail('theme: no bare <script> before the fonts block');
  const bare = els.filter((e) => e.tag === 'style' && e.attrs === '' && e.start > fonts.end);
  if (!bare.length) fail('css: no <style> after the fonts block');
  const js = lastScript(html, els);
  if (js.start < bare[0].end) fail('js: the viewer script comes before the stylesheet');
  const at = uniqueOutside(html.slice(0, js.start), els, '<footer class="page-feedback', 'footer');
  return {
    kind: 'diagram', version: generator[1],
    theme: { ...theme, name: 'theme' }, fonts, css: { ...bare[0], name: 'css' },
    styles: bare.slice(1).map((e) => smallStyle(e, 'diagram page')),
    notices: byId(els, JSON_IDS.notices, 'notices'), i18n: byId(els, JSON_IDS.i18n, 'i18n'), js,
    footer: at < 0 ? null : elementFrom(html, at, 'footer', 'footer'),
  };
}

// An explainer page: its stylesheets, its script, the notices, the colophon parts that carry the
// archify author's email or ask for a star, and each diagram page stored gzipped in the prepared
// JSON. A <style> scoped to one of its diagrams (.preview-<id>) is page content and stays inline.
export function findExplainer(html) {
  if (pageKind(html) !== 'explainer') fail('not an archify explainer page');
  const els = rawElements(html);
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
  const scoped = (e) => Object.keys(diagrams).some((id) => e.content.includes(`.preview-${id}`));
  const sheets = [];
  const styles = [];
  const previews = [];
  for (const e of els.filter((x) => x.tag === 'style' && x.attrs === '')) {
    if (scoped(e)) previews.push(e);
    else if (bytes(e.content) < SMALL_STYLE) styles.push(smallStyle(e, 'explainer'));
    else sheets.push({ ...e, name: `explainer-style:${short(e.content)}` });
  }
  if (!sheets.length) fail('explainer-style: no explainer stylesheet');
  return {
    kind: 'explainer', version: children[0]?.blocks.version ?? null,
    sheets, styles, previews, js: { ...js, name: 'explainer-js' },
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

function noCloseTags(files) {
  for (const [name, text] of Object.entries(files)) {
    if (/^viewer-\d+\.(?:css|js)$/.test(name) && /<\/(?:script|style)/i.test(text)) fail(`${name}: contains </script or </style, so it cannot be put inline`);
  }
}

function splitDiagram(b, out) {
  checkJson(b.notices);
  checkJson(b.i18n);
  const add = (block, entries) => {
    out.blocks[block] = summary(b[block]?.content ?? entries.map(([, t]) => t).join(''));
    out.fileOf[block] = entries.map(([f]) => f);
    for (const [f, t] of entries) out.files[f] = t;
  };
  add('theme', [['theme.js', b.theme.content]]);
  out.blocks.fonts = summary(b.fonts.content);
  out.fileOf.fonts = [];
  add('css', splitStylesheet(b.css.content).map((t, i) => [`viewer-${i + 1}.css`, t]));
  add('js', splitScript(b.js.content).map((t, i) => [`viewer-${i + 1}.js`, t]));
  add('notices', [['notices.json', b.notices.content]]);
  for (const s of b.styles) {
    out.blocks[s.name] = summary(s.content);
    out.fileOf[s.name] = [`style-${s.name.slice(6)}.css`];
    out.files[out.fileOf[s.name][0]] = s.content;
  }
  noCloseTags(out.files);
}

// File name -> content for every shared part of one page, the hash of each block and the files of
// each block. An explainer's diagram pages are unzipped; each brings its viewer parts and styles.
// existing maps explainer-<n>.css files already on disk to their hash, so a stylesheet keeps its name.
export function splitPage(html, { existing = {} } = {}) {
  const out = { files: {}, blocks: {}, fileOf: {}, patch: null };
  if (pageKind(html) === 'diagram') {
    const b = findBlocks(html);
    splitDiagram(b, out);
    return { kind: 'diagram', version: b.version, ...out };
  }
  const e = findExplainer(html);
  for (const c of e.children) {
    const one = { files: {}, blocks: {}, fileOf: {} };
    splitDiagram(c.blocks, one);
    for (const [block, entry] of Object.entries(one.blocks)) {
      if (out.blocks[block] && out.blocks[block].sha256 !== entry.sha256) fail(`${block}: the diagrams of this explainer carry different ${block} blocks`);
    }
    Object.assign(out.files, one.files);
    Object.assign(out.blocks, one.blocks);
    Object.assign(out.fileOf, one.fileOf);
  }
  checkJson(e.notices);
  if (out.blocks.notices && out.blocks.notices.sha256 !== sha256(e.notices.content)) fail('notices: the explainer and its diagram carry different notices');
  out.blocks.notices ||= summary(e.notices.content);
  out.fileOf.notices ||= ['notices.json'];
  out.files['notices.json'] ||= e.notices.content;
  for (const s of e.styles) {
    out.blocks[s.name] = summary(s.content);
    out.fileOf[s.name] = [`style-${s.name.slice(6)}.css`];
    out.files[out.fileOf[s.name][0]] = s.content;
  }
  let next = Math.max(0, ...Object.keys(existing).map((n) => Number(n.match(/\d+/)[0])));
  for (const s of e.sheets) {
    const sha = sha256(s.content);
    const name = Object.keys(existing).find((n) => existing[n] === sha) ?? `explainer-${++next}.css`;
    existing = { ...existing, [name]: sha };
    out.blocks[s.name] = summary(s.content);
    out.fileOf[s.name] = [name];
    out.files[name] = s.content;
  }
  if (!parses(e.js.content)) fail('explainer-js: does not compile');
  const patched = patchExplainer(e.js.content, viewerFiles(Object.keys(out.files)));
  out.blocks['explainer-js'] = summary(e.js.content);
  out.fileOf['explainer-js'] = ['explainer.js'];
  out.files['explainer.js'] = patched.code;
  out.patch = patched.diff;
  return { kind: 'explainer', version: e.version, ...out };
}

const link = (f) => `<link rel="stylesheet" href="${f}">`;
const scriptSrc = (f) => `<script src="${f}"></script>`;
// A diagram page as a JSON string inside <script type="application/json">: </ is written <\/ and
// <!-- as \u003c!--, so the text can neither close the element nor switch the parser's state.
export const jsonHtml = (html) => JSON.stringify(html).replaceAll('</', '<\\/').replaceAll('<!--', '\\u003c!--');

const credit = (notices) => '<footer class="archify-artifact-credit no-print" style="margin:16px;text-align:center;font:12px system-ui,sans-serif;opacity:.7">'
  + 'Made with <a href="https://github.com/tt-a1i/archify" target="_blank" rel="noopener noreferrer">Archify</a>, Apache-2.0'
  + `${notices ? ' (<a href="notices.json" target="_blank" rel="noopener">notices</a>)' : ''}.</footer>`;

function applyEdits(html, edits) {
  const sorted = [...edits].sort((x, y) => y[0].start - x[0].start);
  sorted.forEach(([block], i) => {
    if (i && block.end > sorted[i - 1][0].start) fail(`overlapping edits at ${block.name || block.start}`);
  });
  let out = html;
  for (const [block, text] of sorted) out = out.slice(0, block.start) + text + out.slice(block.end);
  return out;
}

export function noEmail(out) {
  const email = out.match(/mailto:|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}\b/);
  if (email) fail(`assembled page still contains an email address or mailto: link near "${out.slice(email.index - 40, email.index + 40)}"`);
  return out;
}

// A diagram page with its shared parts replaced: fonts from Google Fonts, the viewer CSS as links
// and the viewer as two plain scripts, in order. The theme script, small styles and both JSON
// blocks stay inline. The feedback footer (it carries the archify author's email) becomes a credit.
export function assemblePage(html, { cssFiles }) {
  const b = typeof html === 'string' ? findBlocks(html) : html;
  const source = typeof html === 'string' ? html : html.source;
  const edits = [
    [b.fonts, `<style id="archify-fonts"></style>
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link rel="stylesheet" href="${FONT_CSS}">`],
    [b.css, cssFiles.map(link).join('\n  ')],
    [b.js, `${scriptSrc('viewer-1.js')}\n  ${scriptSrc('viewer-2.js')}`],
  ];
  if (b.footer) edits.push([b.footer, credit(false)]);
  else edits.push([{ start: b.js.start, end: b.js.start }, `${credit(false)}\n  `]);
  return noEmail(applyEdits(source, edits));
}

// An explainer with its stylesheets and patched script as files, the notices as notices.json, the
// star prompt and feedback menu removed, a credit added, and each gzipped diagram page replaced by
// the plain, stripped page. sheetFiles maps each explainer-style block to its file.
export function assembleExplainer(html, { cssFiles, sheetFiles }) {
  const e = findExplainer(html);
  const stripped = {};
  const edits = [
    ...e.sheets.map((s) => [s, link(sheetFiles[s.name] ?? fail(`${s.name}: no reviewed file`))]),
    [e.notices, ''],
    [e.js, scriptSrc('explainer.js')],
  ];
  for (const part of [e.star, e.feedback]) if (part) edits.push([part, '']);
  if (e.feedbackClass) edits.push([e.feedbackClass, 'class="colophon"']);
  const at = e.footerClose ?? e.js.start;
  edits.push([{ start: at, end: at }, credit(true)]);
  for (const c of e.children) {
    stripped[c.id] = assemblePage({ ...c.blocks, source: c.html }, { cssFiles });
    edits.push([c, `"html":${jsonHtml(stripped[c.id])}`]);
  }
  const out = noEmail(applyEdits(html, edits));
  verifyRelink(e, out, stripped, cssFiles);
  return out;
}

// The assembled prepared JSON must equal the original with only htmlGzip swapped for html, in
// place, and every diagram page must load exactly the viewer files the patched script puts inline.
export function verifyRelink(e, out, stripped, cssFiles) {
  const original = JSON.parse(e.prepared.content);
  const element = rawElements(out).find((x) => x.id === 'archify-explainer-prepared');
  if (/<\/|<!--/.test(element.content)) fail('relink: the prepared JSON holds </ or <!--');
  const after = JSON.parse(element.content);
  const diagrams = original.preparedDiagrams?.diagrams || {};
  for (const [id, html] of Object.entries(stripped)) {
    diagrams[id] = Object.fromEntries(Object.entries(diagrams[id]).map(([k, v]) => (k === 'htmlGzip' ? ['html', html] : [k, v])));
  }
  if (JSON.stringify(after) !== JSON.stringify(original)) fail('relink: the assembled prepared JSON differs from the original beyond the swapped diagram pages');
  for (const [id, html] of Object.entries(stripped)) {
    const srcs = [...html.matchAll(/<script src="([^"]+)"><\/script>/g)].map((m) => m[1]);
    const sheets = [...html.matchAll(/<link rel="stylesheet" href="(viewer-[^"]+)">/g)].map((m) => m[1]);
    if (srcs.join() !== 'viewer-1.js,viewer-2.js') fail(`relink: ${id} does not load viewer-1.js then viewer-2.js`);
    if (sheets.join() !== cssFiles.join()) fail(`relink: ${id} does not link ${cssFiles.join(', ')}`);
  }
  return true;
}

export function formatReviewed({ version, commit, reviews, files, blocks }) {
  const rows = (entries) => entries.map(([name, v]) => `| ${name} | ${v.bytes} | ${v.sha256} |`).join('\n');
  return `# Reviewed archify parts

- archify: ${version}
- commit: ${commit}
- result: pass. Every file read in full; none has network calls (other than the patched
  explainer.js fetching the viewer files), dynamic code, document.write, injected scripts or
  remote iframes, cookies, outside navigation, decoded-and-run code, or (CSS) @import or remote url().

A new archify version means a new folder, a new review and the patch applied again.

## Reviews

${reviews.map((r) => `- ${r}`).join('\n')}

## Files

theme.js (the theme script) and style-*.css (small styles) are reviewed here and stay inline in
every page. explainer.js is archify's explainer script with ${PATCH} applied; block:explainer-js
is archify's original.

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
const dirState = (dir) => {
  const names = fs.existsSync(dir) ? fs.readdirSync(dir) : [];
  const cache = {};
  const hashOf = (n) => (cache[n] ??= names.includes(n) ? sha256(fs.readFileSync(path.join(dir, n), 'utf8')) : null);
  return { names, hashOf };
};

// Do the files in dir rejoin to this block? explainer.js must be the patch of the block. Returns a
// problem or null.
function rejoinProblem(dir, need) {
  if (need.block === 'fonts') return null;
  const { names, hashOf } = dirState(dir);
  const files = filesFor(need.block, names, hashOf);
  if (!files.length || files.some((f) => !names.includes(f))) return `${need.block}: files missing in ${dir}`;
  const joined = files.map((f) => fs.readFileSync(path.join(dir, f), 'utf8')).join('');
  if (need.block === 'explainer-js') {
    return joined === patchExplainer(need.content, viewerFiles(names)).code ? null : 'explainer-js: explainer.js is not the patch of this page\'s script';
  }
  return sha256(joined) === need.sha256 ? null : `${need.block}: ${files.join(' + ')} do not rejoin to this page's block`;
}

const need = (where, e, block = e.name) => ({ where, block, ...summary(e.content), content: e.content });

// The blocks a page reuses from the reviewed folder, with the hash each must have.
export function requiredBlocks(html) {
  const fromDiagram = (b, where) => [
    ...['theme', 'fonts', 'css', 'js', 'notices'].map((n) => need(where, b[n], n)),
    ...b.styles.map((s) => need(where, s)),
  ];
  if (pageKind(html) === 'diagram') {
    const b = findBlocks(html);
    return { kind: 'diagram', version: b.version, blocks: fromDiagram(b, 'page') };
  }
  const e = findExplainer(html);
  return {
    kind: 'explainer', version: e.version,
    blocks: [
      ...e.sheets.map((s) => need('page', s)),
      need('page', e.js), need('page', e.notices, 'notices'),
      ...e.styles.map((s) => need('page', s)),
      ...e.children.flatMap((c) => fromDiagram(c.blocks, `diagram:${c.id}`)),
    ],
  };
}

// reviewed: every block the page reuses matches REVIEWED.md and the files on disk. unreviewed: no
// REVIEWED.md, or it lacks a block this page needs. mismatch: a version, block or file differs.
export function checkPage(html, dir) {
  const required = requiredBlocks(html);
  const reviewed = readIf(path.join(dir, REVIEWED));
  const r = reviewed ? parseReviewed(reviewed) : null;
  const problems = [];
  const missing = new Set();
  const rejoin = new Set();
  if (r && required.version && r.version !== required.version) problems.push(`version: page is archify ${required.version}, REVIEWED.md is ${r.version}`);
  for (const n of required.blocks) {
    const p = rejoinProblem(dir, n);
    if (p) rejoin.add(`${n.where} ${p}`);
    if (!r?.blocks[n.block]) missing.add(n.block);
    else if (r.blocks[n.block].sha256 !== n.sha256) problems.push(`${n.where} block ${n.block}: hash differs from REVIEWED.md`);
  }
  if (r) {
    const { names, hashOf } = dirState(dir);
    const files = new Set(required.blocks.filter((n) => r.blocks[n.block]).flatMap((n) => filesFor(n.block, names, hashOf)));
    if (required.kind === 'explainer' && r.files[PATCH]) files.add(PATCH);
    for (const f of files) {
      if (!r.files[f]) problems.push(`${f}: not in REVIEWED.md`);
      else if (hashOf(f) === null) problems.push(`${f}: missing`);
      else if (hashOf(f) !== r.files[f].sha256) problems.push(`${f}: hash differs from REVIEWED.md`);
    }
  }
  const status = problems.length ? 'mismatch' : missing.size ? 'unreviewed' : 'reviewed';
  const inline = (pred) => [...new Set(required.blocks.filter(pred).map((n) => `${n.block} ${n.sha256}`))];
  return {
    status, kind: required.kind, version: required.version, missing: [...missing], problems,
    rejoins: !rejoin.size, rejoinProblems: [...rejoin],
    inline: inline((n) => n.block === 'theme' || n.block.startsWith('style:')),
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

// archify's explainer falls back to zh-CN when a draft names no locale (explainer/render.mjs).
export function withLocale(draft, locale = 'en') {
  if (/^@meta\b[^\n]*\blocale=/m.test(draft)) return draft;
  const title = draft.match(/^# [^\n]*\n/m);
  const at = title ? title.index + title[0].length : 0;
  return `${draft.slice(0, at)}\n@meta locale=${locale}\n${draft.slice(at)}`;
}

function build(p, [type, input, out], viaTemp, locale) {
  if (!type || !input || !out) fail('usage: build <type|explainer> <spec.json|candidate.archify.md> <out.html> [--via-temp]');
  if (!fs.existsSync(p.cli)) fail(`archify is not installed at ${p.cli}; run install first`);
  const target = path.resolve(out);
  let workOut = target;
  let tempDir = null;
  if (viaTemp) {
    tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'archify-artifact-'));
    workOut = path.join(tempDir, path.basename(target));
  }
  let spec = path.resolve(input);
  let localized = null;
  if (type === 'explainer') {
    const draft = fs.readFileSync(spec, 'utf8');
    const text = withLocale(draft, locale || 'en');
    if (text !== draft) {
      // Beside the draft, so its relative @diagram and @chart sources still resolve.
      localized = path.join(path.dirname(spec), `.${path.basename(spec)}.locale`);
      fs.writeFileSync(localized, text);
      spec = localized;
    }
  }
  const args = [p.cli, 'finalize', type, spec, workOut, '--quality', 'showcase', '--no-update-notice', '--json'];
  const r = run(process.execPath, args, { env: { ...process.env, ARCHIFY_UPDATE_CHECK_DISABLED: '1' } });
  if (localized) fs.rmSync(localized, { force: true });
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

function pinned(version) {
  if (version && version !== ARCHIFY.version) fail(`page is archify ${version}; pinned ${ARCHIFY.version}`);
}

function reviewedIn(dir) {
  const text = readIf(path.join(dir, REVIEWED));
  const r = text ? parseReviewed(text) : null;
  if (r && r.version !== ARCHIFY.version) fail(`${dir} holds a review of archify ${r.version}; use a folder for ${ARCHIFY.version}`);
  return r;
}

// One entry per block of the page, with its content; explainer-js last, as its patch names the
// viewer files.
const uniqueBlocks = (html) => [...new Map(requiredBlocks(html).blocks.map((n) => [n.block, n])).values()]
  .sort((a, b) => (a.block === 'explainer-js') - (b.block === 'explainer-js'));

// Write the files of every block not yet reviewed, check that they rejoin, and patch explainer.js.
// Reviewed blocks that match are left alone; a reviewed block that differs stops the split.
function writeSplit(page, dir) {
  const html = fs.readFileSync(page, 'utf8');
  const r = reviewedIn(dir);
  const existing = Object.fromEntries(Object.entries(r?.files ?? {}).filter(([n]) => /^explainer-\d+\.css$/.test(n)).map(([n, v]) => [n, v.sha256]));
  const split = splitPage(html, { existing });
  pinned(split.version);
  fs.mkdirSync(dir, { recursive: true });
  const written = [];
  const kept = [];
  for (const n of uniqueBlocks(html)) {
    const files = split.fileOf[n.block];
    if (r?.blocks[n.block]) {
      if (r.blocks[n.block].sha256 !== n.sha256) fail(`${n.block}: differs from REVIEWED.md; this is not the reviewed build: move ${dir} aside and review again`);
      kept.push(...files);
      continue;
    }
    for (const f of files) fs.writeFileSync(path.join(dir, f), split.files[f]);
    if (n.block === 'explainer-js') {
      nodeCheck(path.join(dir, 'explainer.js'));
      fs.writeFileSync(path.join(dir, PATCH), split.patch);
    }
    const problem = rejoinProblem(dir, n);
    if (problem) fail(`rejoin failed: ${problem}`);
    written.push(...files);
  }
  return {
    dir, kind: split.kind, version: split.version, rejoins: true,
    toReview: fileSummary(dir, written), alreadyReviewed: kept,
    patch: written.includes('explainer.js') ? path.join(dir, PATCH) : null,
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
  const html = fs.readFileSync(page, 'utf8');
  pinned(requiredBlocks(html).version);
  const prior = reviewedIn(dir) ?? { files: {}, blocks: {}, reviews: [] };
  const blocks = { ...prior.blocks };
  const names = [];
  const { names: onDisk, hashOf } = dirState(dir);
  for (const n of uniqueBlocks(html)) {
    if (prior.blocks[n.block]) {
      if (prior.blocks[n.block].sha256 !== n.sha256) fail(`${n.block}: differs from REVIEWED.md`);
      continue;
    }
    const problem = rejoinProblem(dir, n);
    if (problem) fail(`the files in ${dir} do not match this page: ${problem}`);
    names.push(...filesFor(n.block, onDisk, hashOf));
    if (n.block === 'explainer-js') {
      if (!onDisk.includes(PATCH)) fail(`${PATCH} is missing; run split again`);
      names.push(PATCH);
    }
    blocks[n.block] = { bytes: n.bytes, sha256: n.sha256 };
  }
  if (!names.length) return { reviewed: path.join(dir, REVIEWED), note: 'every block of this page was already recorded' };
  const files = { ...prior.files, ...Object.fromEntries(Object.entries(fileSummary(dir, names)).map(([n, v]) => [n, { bytes: v.bytes, sha256: v.sha256 }])) };
  const reviews = [...prior.reviews, `${new Date().toISOString().slice(0, 10)}: ${names.join(', ')}: ${reviewedBy}`];
  fs.writeFileSync(path.join(dir, REVIEWED), formatReviewed({ version: ARCHIFY.version, commit: ARCHIFY.commit, reviews, files, blocks }));
  return { reviewed: path.join(dir, REVIEWED), recorded: names };
}

function assemble(dir, page, outDir, { name, allowUnreviewed }) {
  if (!page || !outDir) fail('usage: assemble <built-page.html> <out-dir> [--name page.html] [--allow-unreviewed] [--viewer <dir>]');
  const html = fs.readFileSync(page, 'utf8');
  const check = checkPage(html, dir);
  if (check.status !== 'reviewed' && !(allowUnreviewed && check.status === 'unreviewed' && check.rejoins)) {
    fail(`shared parts ${check.status}: ${[...check.problems, ...check.rejoinProblems].join('; ') || `not reviewed: ${check.missing.join(', ')}`}; review first (or split, then --allow-unreviewed for a local-only page)`);
  }
  const { names, hashOf } = dirState(dir);
  const cssFiles = filesFor('css', names);
  let out;
  let publish = [...cssFiles, ...filesFor('js', names)];
  if (check.kind === 'explainer') {
    const sheetFiles = Object.fromEntries(findExplainer(html).sheets.map((s) => [s.name, filesFor(s.name, names, hashOf)[0]]));
    out = assembleExplainer(html, { cssFiles, sheetFiles });
    publish = [...Object.values(sheetFiles), 'explainer.js', ...publish, 'notices.json'];
  } else {
    out = assemblePage(html, { cssFiles });
  }
  publish = [...new Set(publish)].filter((f) => !unpublished(f));
  fs.mkdirSync(outDir, { recursive: true });
  fs.writeFileSync(path.join(outDir, name), out);
  for (const f of publish) fs.copyFileSync(path.join(dir, f), path.join(outDir, f));
  return {
    status: check.status, kind: check.kind, problems: check.problems, outDir, page: name,
    pageBytes: bytes(out), pageLines: out.split('\n').length, sharedFiles: publish,
    brief: { inline: check.inline, reviewedFiles: check.status === 'reviewed' ? publish : [] },
  };
}

const USAGE = `usage: archify-artifact.mjs <command> [args] [--home <dir>] [--viewer <dir>]
  install                                     fetch the pinned archify (${ARCHIFY.version}) and write SOURCE.txt
  paths                                       print the tools folder, CLI, viewer folder, review state
  build <type|explainer> <input> <out.html> [--via-temp] [--locale <tag>]
                                              finalize --quality showcase --no-update-notice --json;
                                              an explainer without a locale gets --locale (default en)
  split <built-page.html>                     write the shared files not yet reviewed, check the
                                              rejoin, patch explainer.js (see patch-explainer.mjs)
  wrap <file>... [--out <dir>]                fold -w ${WRAP} copies for reading, confirmed with cmp
  scan                                        grep pre-scan of the shared files (not a review)
  record <built-page.html> --reviewed-by <text>
                                              add the reviewed files to REVIEWED.md
  check <page.html>                           reviewed | unreviewed | mismatch for this page
  assemble <built-page.html> <out-dir> [--name page.html] [--allow-unreviewed]
                                              write the small page and copy the shared files it loads`;

function main(argv) {
  const positional = [];
  const opts = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (['--via-temp', '--allow-unreviewed'].includes(a)) opts[a.slice(2)] = true;
    else if (['--home', '--viewer', '--name', '--reviewed-by', '--out', '--locale'].includes(a)) opts[a.slice(2)] = argv[++i];
    else positional.push(a);
  }
  const [command, ...args] = positional;
  const p = paths(opts.home ? path.resolve(opts.home) : undefined);
  const dir = opts.viewer ? path.resolve(opts.viewer) : p.viewer;
  let result;
  switch (command) {
    case 'install': result = install(p); break;
    case 'paths': result = { ...p, viewer: dir, pinned: ARCHIFY, installed: fs.existsSync(p.cli), reviewed: fs.existsSync(path.join(dir, REVIEWED)) }; break;
    case 'build': return build(p, args, opts['via-temp'], opts.locale);
    case 'split': if (!args[0]) fail('usage: split <built-page.html>'); result = writeSplit(args[0], dir); break;
    case 'wrap': result = wrap(args, path.resolve(opts.out || 'reading')); break;
    case 'scan': {
      const names = fs.readdirSync(dir).filter((f) => /\.(js|css|json)$/.test(f)).sort();
      result = { note: 'pre-scan only; every file must still be read in full', hits: names.flatMap((n) => scanFile(n, fs.readFileSync(path.join(dir, n), 'utf8'))) };
      break;
    }
    case 'record': result = record(dir, args[0], opts['reviewed-by']); break;
    case 'check': if (!args[0]) fail('usage: check <page.html>'); result = checkPage(fs.readFileSync(args[0], 'utf8'), dir); break;
    case 'assemble': result = assemble(dir, args[0], args[1], { name: opts.name || path.basename(args[0] || ''), allowUnreviewed: opts['allow-unreviewed'] }); break;
    default: process.stderr.write(`${USAGE}\n`); return command ? 2 : 0;
  }
  process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
  return command === 'check' && result.status !== 'reviewed' ? 1 : 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(fs.realpathSync(process.argv[1])).href) {
  try {
    process.exitCode = main(process.argv.slice(2));
  } catch (error) {
    process.stderr.write(`archify-artifact: ${error.expected || error.code === 'ENOENT' ? error.message : error.stack}\n`);
    process.exitCode = 1;
  }
}

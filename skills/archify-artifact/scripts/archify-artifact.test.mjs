// node --test skills/archify-artifact/scripts/archify-artifact.test.mjs
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';
import zlib from 'node:zlib';
import {
  ARCHIFY, assembleExplainer, assemblePage, findBlocks, formatReviewed, parseReviewed, rawElements, sha256,
  splitPage, splitScript, withLocale,
} from './archify-artifact.mjs';
import { ANCHOR, patchExplainer, replacement } from './patch-explainer.mjs';

const css = `
    :root { --a: 1; }
    @media (max-width: 10px) { .x { content: "}"; } }
    /* } not a rule end */
    .y { color: red; }
    .z { color: blue; }
`;
// The second `})();` line sits inside a template literal: cutting there would break both halves.
const js = `
    var Archify = {};
    (function () {
      Archify.a = 1;
    })();
    var t = \`
    })();
    \`;
    (function () {
      Archify.b = 2;
    })();
    const late = 3;
    (function () {
      Archify.c = late;
    })();
`;
const smallStyle = '.legend { color: green; }';

function page({ footer = true } = {}) {
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta name="generator" content="archify 9.9.9">
  <script>(function () {})();</script>
  <style id="archify-fonts">@font-face { font-family: 'JetBrains Mono'; }</style>
  <style>${css}</style>
<script type="application/json" id="archify-software-notices">"NOTICE"</script>
</head>
<body>
<script id="archify-i18n-data" type="application/json">{"locale":"en"}</script>
<style>${smallStyle}</style>
<svg><text>diagram</text></svg><!-- note -->
${footer ? '<footer class="page-feedback no-print"><a href="mailto:someone@example.org">mail</a></footer>' : ''}
  <script>${js}</script>
</body>
</html>
`;
}

function rejoins(split) {
  for (const [block, entry] of Object.entries(split.blocks)) {
    if (block === 'fonts' || block === 'explainer-js') continue;
    const files = split.fileOf[block];
    assert.ok(files.length, block);
    assert.equal(sha256(files.map((f) => split.files[f]).join('')), entry.sha256, block);
  }
}

const readerCss = Array.from({ length: 1200 }, (_, i) => `.r${i} { color: red; }\n`).join('');
const readerJs = `(() => {\n  'use strict';\n${ANCHOR}  const html = '<script>x</' + 'script>';\n})();\n`;

// An explainer whose one diagram page is stored gzipped, as archify writes it.
function explainer() {
  const child = page();
  const prepared = {
    kind: 'archify-explainer-prepared',
    preparedDiagrams: { diagrams: { flow: { diagramType: 'workflow', htmlGzip: zlib.gzipSync(child).toString('base64'), sha256: sha256(child), svg: '<svg/>' } } },
  };
  const json = JSON.stringify(prepared).replace(/</g, '\\u003c');
  return `<!doctype html>
<html lang="en" data-archify-artifact="explainer"><head><style>${readerCss}</style><script type="application/json" id="archify-software-notices">"NOTICE"</script>
<style>.preview-flow .c-node { fill: red; }</style><style>${smallStyle}</style></head><body>
<main><button data-open-diagram="flow">Explore</button></main>
<script type="application/json" id="archify-explainer-prepared">${json}</script>
<footer><div class="colophon colophon-has-feedback"><a class="colophon-brand" href="https://github.com/tt-a1i/archify">Archify</a><span class="colophon-star-wrap"><a class="colophon-star"><span>Star</span></a></span><div class="colophon-aside"><div class="colophon-feedback"><details><div><a href="mailto:someone@example.org">mail</a></div></details></div></div></div></footer>
<script>${readerJs}</script></body></html>`;
}

const viewer = ['viewer-1.css', 'viewer-2.css', 'viewer-1.js', 'viewer-2.js'];

test('split parts rejoin byte for byte to the page blocks', () => {
  const split = splitPage(page());
  rejoins(split);
  assert.equal(split.version, '9.9.9');
  assert.equal(split.files['notices.json'], '"NOTICE"');
  assert.equal(split.files['theme.js'], '(function () {})();');
  assert.equal(split.files[`style-${sha256(smallStyle).slice(0, 12)}.css`], smallStyle);
  assert.ok(!split.files['i18n.json']);
});

test('the script splits at a top-level block end whose halves both compile', () => {
  const [a, b] = splitScript(js);
  assert.equal(a + b, js);
  assert.match(a, /^ {4}\}\)\(\);\n$/m);
  assert.doesNotMatch(b, /^ {4}`;/);
  assert.throws(() => splitScript('    var t = `\n    })();\n    `;\n    var u = 1;\n'), /no top-level/);
});

test('the stylesheet splits only after top-level rules', () => {
  const parts = splitPage(page()).files;
  assert.ok(parts['viewer-2.css']);
  assert.ok(!parts['viewer-3.css']);
  assert.match(parts['viewer-1.css'], /\}\n$/);
  assert.doesNotMatch(parts['viewer-1.css'], /not a rule end \*\/\n$/);
});

test('the assembled page links the viewer, keeps JSON and small styles inline, drops the email', () => {
  const out = assemblePage(page(), { cssFiles: ['viewer-1.css', 'viewer-2.css'] });
  assert.doesNotMatch(out, /mailto:|example\.org|page-feedback|fetch\(/);
  assert.match(out, /<style id="archify-fonts"><\/style>/);
  assert.match(out, /<link rel="stylesheet" href="viewer-1.css">\n {2}<link rel="stylesheet" href="viewer-2.css">/);
  assert.match(out, /fonts\.googleapis\.com\/css2\?family=JetBrains\+Mono/);
  assert.match(out, /<script src="viewer-1\.js"><\/script>\n {2}<script src="viewer-2\.js"><\/script>/);
  assert.match(out, /archify-artifact-credit[^\n]*Apache-2\.0/);
  assert.ok(out.includes(`<style>${smallStyle}</style>`) && out.includes('"NOTICE"') && out.includes('"locale"'));
  assert.doesNotMatch(out, /Archify\.a = 1/);
  assert.match(out, /<script>\(function \(\) \{\}\)\(\);<\/script>/);
});

test('a page without the feedback footer still gets the credit', () => {
  const out = assemblePage(page({ footer: false }), { cssFiles: ['viewer-1.css'] });
  assert.match(out, /archify-artifact-credit/);
  assert.equal(findBlocks(page({ footer: false })).footer, null);
});

test('an explainer splits per stylesheet, keeps diagram-scoped styles, and patches its script', () => {
  const split = splitPage(explainer());
  rejoins(split);
  assert.equal(split.kind, 'explainer');
  assert.equal(split.files['explainer-1.css'], readerCss);
  assert.ok(!Object.values(split.files).some((t) => t.includes('.preview-flow')));
  assert.equal(split.files['explainer.js'], patchExplainer(readerJs, viewer).code);
  assert.match(split.patch, /^@@ -3,6 \+3,32 @@$/m);
  const again = splitPage(explainer(), { existing: { 'explainer-1.css': 'x', 'explainer-4.css': sha256(readerCss) } });
  assert.deepEqual(again.fileOf[`explainer-style:${sha256(readerCss).slice(0, 12)}`], ['explainer-4.css']);
});

test('an assembled explainer carries the plain diagram page, escaped, and no email', () => {
  const sheet = `explainer-style:${sha256(readerCss).slice(0, 12)}`;
  const out = assembleExplainer(explainer(), { cssFiles: ['viewer-1.css', 'viewer-2.css'], sheetFiles: { [sheet]: 'explainer-1.css' } });
  assert.doesNotMatch(out, /mailto:|example\.org|colophon-star|colophon-feedback|colophon-has-feedback|\.r0 \{|"NOTICE"/);
  assert.match(out, /<link rel="stylesheet" href="explainer-1\.css">/);
  assert.ok(out.includes('<style>.preview-flow .c-node { fill: red; }</style>') && out.includes(`<style>${smallStyle}</style>`));
  assert.match(out, /<script src="explainer\.js"><\/script><\/body>/);
  assert.match(out, /href="notices\.json"[^\n]*<\/footer><\/footer>/);
  const element = rawElements(out).find((e) => e.id === 'archify-explainer-prepared');
  assert.doesNotMatch(element.content, /<\/|<!--|htmlGzip/);
  assert.match(element.content, /<\\\/script>/);
  const flow = JSON.parse(element.content).preparedDiagrams.diagrams.flow;
  assert.deepEqual(Object.keys(flow), ['diagramType', 'html', 'sha256', 'svg']);
  assert.match(flow.html, /<script src="viewer-1\.js"><\/script>/);
  assert.match(flow.html, /"NOTICE"/);
  assert.doesNotMatch(flow.html, /Archify\.a = 1|mailto:/);
});

test('the explainer patch is idempotent and refuses unknown scripts', () => {
  const once = patchExplainer(readerJs, viewer);
  assert.ok(once.changed);
  assert.doesNotMatch(once.code, /atob|DecompressionStream|htmlGzip/);
  const twice = patchExplainer(once.code, viewer);
  assert.equal(twice.changed, false);
  assert.equal(twice.code, once.code);
  assert.equal(twice.diff, once.diff);
  assert.throws(() => patchExplainer('(() => {})();'), /anchor found 0 times/);
  assert.throws(() => patchExplainer(readerJs + readerJs), /anchor found 2 times/);
  assert.throws(() => patchExplainer(once.code, ['viewer-1.js']), /different archify-artifact patch/);
});

test('the patched script puts the viewer inline, keeping $ patterns literal, and refuses gzip', async () => {
  const files = { 'viewer-1.css': 'a { b: c; }', 'viewer-1.js': 'var x = "$&$1";' };
  const context = { fetch: async (name) => ({ ok: name in files, text: async () => files[name] }) };
  vm.runInNewContext(`${replacement(Object.keys(files))}this.nativeHtml = nativeHtml;`, context);
  const html = '<head><link rel="stylesheet" href="viewer-1.css"></head><body><script src="viewer-1.js"></script></body>';
  assert.equal(await context.nativeHtml({ html }), '<head><style>a { b: c; }</style></head><body><script>var x = "$&$1";</script></body>');
  await assert.rejects(context.nativeHtml({ htmlGzip: 'H4sI' }), /no plain html/);
  await assert.rejects(context.nativeHtml({ html: '<body></body>' }), /viewer-1.css/);
  files['viewer-1.js'] = 'x = "</script>"';
  const fresh = { fetch: context.fetch };
  vm.runInNewContext(`${replacement(Object.keys(files))}this.nativeHtml = nativeHtml;`, fresh);
  await assert.rejects(fresh.nativeHtml({ html }), /viewer-1.js/);
});

test('REVIEWED.md round-trips its version, files and blocks', () => {
  const split = splitPage(explainer());
  const files = Object.fromEntries(Object.entries(split.files).map(([n, t]) => [n, { bytes: Buffer.byteLength(t), sha256: sha256(t) }]));
  const text = formatReviewed({ version: '9.9.9', commit: 'c', reviews: ['d: r'], files, blocks: split.blocks });
  const parsed = parseReviewed(text);
  assert.equal(parsed.version, '9.9.9');
  assert.deepEqual(parsed.reviews, ['d: r']);
  assert.deepEqual(parsed.files, files);
  assert.deepEqual(parsed.blocks, split.blocks);
});

test('the pin matches the archify layer of the stockroom registry', () => {
  const registry = new URL('../../../.devcontainer/registry.yml', import.meta.url);
  if (!fs.existsSync(registry)) return;
  const text = fs.readFileSync(registry, 'utf8');
  assert.match(text, new RegExp(`url: "?${ARCHIFY.url}"?\\s+commit: ${ARCHIFY.commit}`));
  const skill = fs.readFileSync(new URL('../references/pin-and-build.md', import.meta.url), 'utf8');
  assert.ok(skill.includes(ARCHIFY.commit) && skill.includes(ARCHIFY.version));
});

test('an explainer draft without a locale gets English after its title', () => {
  const draft = '# Title {#t}\n\nBody.\n';
  assert.equal(withLocale(draft), '# Title {#t}\n\n@meta locale=en\n\nBody.\n');
  assert.equal(withLocale(draft, 'es'), '# Title {#t}\n\n@meta locale=es\n\nBody.\n');
});

test('a draft that sets its own locale is left alone', () => {
  const draft = '# Title\n\n@meta locale=zh-CN style=clean\n';
  assert.equal(withLocale(draft), draft);
});

test('run through a symlink, the helper still runs', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'archify-link-'));
  try {
    const link = path.join(dir, 'archify-artifact.mjs');
    fs.symlinkSync(fileURLToPath(new URL('./archify-artifact.mjs', import.meta.url)), link);
    const run = spawnSync(process.execPath, [link], { encoding: 'utf8' });
    assert.match(run.stderr, /usage/i);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

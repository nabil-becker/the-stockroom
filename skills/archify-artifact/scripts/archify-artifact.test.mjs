// node --test skills/archify-artifact/scripts/archify-artifact.test.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import {
  ARCHIFY, assemblePage, findBlocks, formatReviewed, groups, parseReviewed, sha256, splitPage, splitScript,
} from './archify-artifact.mjs';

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

function page({ footer = true, extraStyle = '' } = {}) {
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
<svg><text>diagram</text></svg>${extraStyle}
${footer ? '<footer class="page-feedback no-print"><a href="mailto:someone@example.org">mail</a></footer>' : ''}
  <script>${js}</script>
</body>
</html>
`;
}

test('split parts rejoin byte for byte to the page blocks', () => {
  const split = splitPage(page());
  const g = groups(Object.keys(split.files));
  for (const [block, files] of Object.entries(g)) {
    assert.equal(sha256(files.map((f) => split.files[f]).join('')), split.blocks[block].sha256, block);
  }
  assert.equal(split.version, '9.9.9');
  assert.equal(split.files['notices.json'], '"NOTICE"');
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

test('the assembled page loads the viewer files and drops the footer email', () => {
  const extraStyle = '\n<style>.diagram-own { color: green; }</style>';
  const out = assemblePage(page({ extraStyle }), ['viewer-1.css', 'viewer-2.css']);
  assert.doesNotMatch(out, /mailto:|example\.org|page-feedback/);
  assert.match(out, /<style id="archify-fonts"><\/style>/);
  assert.match(out, /<link rel="stylesheet" href="viewer-1.css">\n {2}<link rel="stylesheet" href="viewer-2.css">/);
  assert.match(out, /fonts\.googleapis\.com\/css2\?family=JetBrains\+Mono/);
  assert.match(out, /load\('viewer-1\.js', function \(\) \{ load\('viewer-2\.js'\); \}\)/);
  assert.match(out, /data\('notices\.json', 'archify-software-notices'\)/);
  assert.match(out, /archify-artifact-credit[^\n]*Apache-2\.0/);
  assert.match(out, /diagram-own/);
  assert.doesNotMatch(out, /Archify\.a = 1|"NOTICE"|"locale"/);
  assert.match(out, /<script>\(function \(\) \{\}\)\(\);<\/script>/);
});

test('a page without the feedback footer still gets the credit', () => {
  const out = assemblePage(page({ footer: false }), ['viewer-1.css']);
  assert.match(out, /archify-artifact-credit/);
  assert.equal(findBlocks(page({ footer: false })).footer, null);
});

test('REVIEWED.md round-trips its version, files and blocks', () => {
  const split = splitPage(page());
  const files = Object.fromEntries(Object.entries(split.files).map(([n, t]) => [n, { bytes: Buffer.byteLength(t), sha256: sha256(t) }]));
  const text = formatReviewed({ version: '9.9.9', commit: 'c', date: 'd', reviewedBy: 'r', files, blocks: split.blocks });
  const parsed = parseReviewed(text);
  assert.equal(parsed.version, '9.9.9');
  assert.deepEqual(parsed.files, files);
  assert.equal(parsed.blocks.js.sha256, split.blocks.js.sha256);
});

test('the pin matches the archify layer of the stockroom registry', () => {
  const registry = new URL('../../../.devcontainer/registry.yml', import.meta.url);
  if (!fs.existsSync(registry)) return;
  const text = fs.readFileSync(registry, 'utf8');
  assert.match(text, new RegExp(`url: "?${ARCHIFY.url}"?\\s+commit: ${ARCHIFY.commit}`));
  const skill = fs.readFileSync(new URL('../references/pin-and-build.md', import.meta.url), 'utf8');
  assert.ok(skill.includes(ARCHIFY.commit) && skill.includes(ARCHIFY.version));
});

// node --test skills/archify-artifact/scripts/archify-artifact.test.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import test from 'node:test';
import zlib from 'node:zlib';
import {
  ARCHIFY, assembleExplainer, assemblePage, filesFor, findBlocks, formatReviewed, parseReviewed, rawElements, sha256,
  splitPage, splitScript,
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

function rejoins(split) {
  const names = Object.keys(split.files);
  for (const [block, entry] of Object.entries(split.blocks)) {
    if (block === 'fonts') continue;
    const files = filesFor(block, names);
    assert.ok(files.length, block);
    assert.equal(sha256(files.map((f) => split.files[f]).join('')), entry.sha256, block);
  }
}

// An explainer whose one diagram page is stored gzipped, as archify writes it.
function explainer() {
  const child = page();
  const prepared = {
    kind: 'archify-explainer-prepared',
    preparedDiagrams: { diagrams: { flow: { diagramType: 'workflow', htmlGzip: zlib.gzipSync(child).toString('base64'), sha256: sha256(child), svg: '<svg/>' } } },
  };
  const json = JSON.stringify(prepared).replace(/</g, '\\u003c');
  return `<!doctype html>
<html lang="en" data-archify-artifact="explainer"><head><style>.panel { color: red; }
.answer { color: blue; }
</style><script type="application/json" id="archify-software-notices">"NOTICE"</script></head><body>
<main><button data-open-diagram="flow">Explore</button></main>
<script type="application/json" id="archify-explainer-prepared">${json}</script>
<footer><div class="colophon colophon-has-feedback"><a class="colophon-brand" href="https://github.com/tt-a1i/archify">Archify</a><span class="colophon-star-wrap"><a class="colophon-star"><span>Star</span></a></span><div class="colophon-aside"><div class="colophon-feedback"><details><div><a href="mailto:someone@example.org">mail</a></div></details></div></div></div></footer>
<script>(() => { const html = '<script>x</' + 'script>'; })();
</script></body></html>`;
}

test('split parts rejoin byte for byte to the page blocks', () => {
  const split = splitPage(page());
  rejoins(split);
  assert.equal(split.version, '9.9.9');
  assert.equal(split.files['notices.json'], '"NOTICE"');
  assert.equal(split.files['theme.js'], '(function () {})();');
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
  const out = assemblePage(page({ extraStyle }), { cssFiles: ['viewer-1.css', 'viewer-2.css'] });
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
  const out = assemblePage(page({ footer: false }), { cssFiles: ['viewer-1.css'] });
  assert.match(out, /archify-artifact-credit/);
  assert.equal(findBlocks(page({ footer: false })).footer, null);
});

test('with inline JSON the viewer loads by plain script tags, in order', () => {
  const out = assemblePage(page(), { cssFiles: ['viewer-1.css'], inlineJson: true });
  assert.match(out, /<script src="viewer-1\.js"><\/script>\n {2}<script src="viewer-2\.js"><\/script>/);
  assert.match(out, /"NOTICE"/);
  assert.doesNotMatch(out, /fetch\(/);
});

test('an explainer splits into its own files plus the viewer files of its diagram', () => {
  const split = splitPage(explainer());
  rejoins(split);
  assert.equal(split.kind, 'explainer');
  assert.equal(split.version, '9.9.9');
  assert.ok(split.files['explainer-1.css'] && split.files['explainer-2.css'] && split.files['viewer-1.js']);
  assert.match(split.files['explainer.js'], /'<script>x<\/' \+ 'script>'/);
});

test('an assembled explainer carries the plain diagram page and no email', () => {
  const out = assembleExplainer(explainer(), { cssFiles: ['viewer-1.css', 'viewer-2.css'], explainerCssFiles: ['explainer-1.css', 'explainer-2.css'] });
  assert.doesNotMatch(out, /mailto:|example\.org|colophon-star|colophon-feedback|colophon-has-feedback|\.panel \{/);
  assert.match(out, /<link rel="stylesheet" href="explainer-1\.css">\n<link rel="stylesheet" href="explainer-2\.css">/);
  assert.match(out, /<script src="explainer\.js"><\/script><\/body>/);
  assert.match(out, /archify-artifact-credit[^\n]*Apache-2\.0\.<\/footer><\/footer>/);
  const prepared = JSON.parse(rawElements(out).find((e) => e.id === 'archify-explainer-prepared').content);
  const flow = prepared.preparedDiagrams.diagrams.flow;
  assert.deepEqual(Object.keys(flow), ['diagramType', 'html', 'sha256', 'svg']);
  assert.match(flow.html, /<script src="viewer-1\.js"><\/script>/);
  assert.match(flow.html, /"NOTICE"/);
  assert.doesNotMatch(flow.html, /Archify\.a = 1|mailto:/);
});

test('REVIEWED.md round-trips its version, files and blocks', () => {
  const split = splitPage(page());
  const files = Object.fromEntries(Object.entries(split.files).map(([n, t]) => [n, { bytes: Buffer.byteLength(t), sha256: sha256(t) }]));
  const text = formatReviewed({ version: '9.9.9', commit: 'c', reviews: ['d: r'], files, blocks: split.blocks });
  const parsed = parseReviewed(text);
  assert.equal(parsed.version, '9.9.9');
  assert.deepEqual(parsed.reviews, ['d: r']);
  assert.equal(parsed.blocks.theme.sha256, sha256('(function () {})();'));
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

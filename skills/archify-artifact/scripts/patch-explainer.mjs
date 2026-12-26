#!/usr/bin/env node
// The archify-artifact patch to archify's explainer script (reader.js, archify 3.3.4).
//   node patch-explainer.mjs <in.js> <out.js> [--viewer-files viewer-1.css,...,viewer-2.js]
// Deterministic and idempotent: a patched input comes out unchanged. It refuses when the anchor
// is not found exactly once, then runs node --check on the result.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';

export const DEFAULT_VIEWER_FILES = Object.freeze(['viewer-1.css', 'viewer-2.css', 'viewer-3.css', 'viewer-1.js', 'viewer-2.js']);

// archify's nativeHtml: the plain html branch, then the gzip branch.
export const ANCHOR = `  // The page stores each native Viewer gzip-compressed; inflate it once, on first open.
  function nativeHtml(diagram) {
    if (typeof diagram.html === 'string') return Promise.resolve(diagram.html);
    const bytes = Uint8Array.from(atob(diagram.htmlGzip),character=>character.charCodeAt(0));
    return diagram.inflating ||= new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))).text();
  }
`;

const MARK = 'archify-artifact patch';

export function replacement(viewerFiles = DEFAULT_VIEWER_FILES) {
  if (!viewerFiles.length || viewerFiles.some((f) => !/^viewer-\d+\.(?:css|js)$/.test(f))) {
    throw new Error(`viewer files must be named viewer-<n>.css or viewer-<n>.js: ${viewerFiles.join(', ')}`);
  }
  return `  // ${MARK} 1 of 2: the interactive window is a sandboxed srcdoc frame, which cannot load this
  // artifact's files. Fetch the reviewed viewer files once each, by relative name, and put them
  // inline before the page goes into the frame.
  const viewerFiles = ${JSON.stringify(viewerFiles)};
  const viewerText = {};
  function viewerFile(name) {
    return viewerText[name] ||= fetch(name).then(response=>{
      if (!response.ok) throw new Error(name);
      return response.text();
    }).then(text=>{
      if (/<\\/(?:script|style)/i.test(text)) throw new Error(name);
      return text;
    });
  }
  function inlineViewer(html) {
    return Promise.all(viewerFiles.map(viewerFile)).then(texts=>{
      viewerFiles.forEach((name,index)=>{
        const css = name.endsWith('.css');
        const tag = css ? '<link rel="stylesheet" href="' + name + '">' : '<script src="' + name + '"><\\/script>';
        if (!html.includes(tag)) throw new Error(name);
        // A replacement function, so $ in the viewer code is never read as a pattern.
        html = html.replace(tag,()=>(css ? '<style>' : '<script>') + texts[index] + (css ? '<\\/style>' : '<\\/script>'));
      });
      return html;
    });
  }
  // ${MARK} 2 of 2: archify's branch that unzipped a compressed page is removed. Every
  // diagram carries its page as plain html; one without it is refused.
  function nativeHtml(diagram) {
    if (typeof diagram.html !== 'string') return Promise.reject(new Error('no plain html'));
    return inlineViewer(diagram.html);
  }
`;
}

const count = (text, needle) => text.split(needle).length - 1;
const lineOf = (text, offset) => text.slice(0, offset).split('\n').length;

// A unified diff of the one replaced region, without context lines.
function diffOf(before, at, removed, added) {
  const lines = (t) => t.replace(/\n$/, '').split('\n');
  const [r, a] = [lines(removed), lines(added)];
  const line = lineOf(before, at);
  return `--- a/explainer.js\n+++ b/explainer.js\n@@ -${line},${r.length} +${line},${a.length} @@\n`
    + `${r.map((l) => `-${l}`).join('\n')}\n${a.map((l) => `+${l}`).join('\n')}\n`;
}

// Returns { code, diff, changed }. Throws when the input is neither archify's script nor this patch.
export function patchExplainer(code, viewerFiles = DEFAULT_VIEWER_FILES) {
  const patched = replacement(viewerFiles);
  const anchors = count(code, ANCHOR);
  const marks = count(code, MARK);
  if (anchors === 0 && marks === 2 && count(code, patched) === 1) {
    const at = code.indexOf(patched);
    const original = code.slice(0, at) + ANCHOR + code.slice(at + patched.length);
    return { code, diff: diffOf(original, at, ANCHOR, patched), changed: false };
  }
  if (marks) throw new Error('explainer.js carries a different archify-artifact patch; start again from archify\'s script');
  if (anchors !== 1) throw new Error(`nativeHtml anchor found ${anchors} times, expected once: not the archify 3.3.4 explainer script`);
  const at = code.indexOf(ANCHOR);
  const out = code.slice(0, at) + patched + code.slice(at + ANCHOR.length);
  if (/\batob\s*\(|DecompressionStream|htmlGzip/.test(out)) throw new Error('gzip decoding is still present after the patch');
  return { code: out, diff: diffOf(code, at, ANCHOR, patched), changed: true };
}

export function nodeCheck(file) {
  const r = spawnSync(process.execPath, ['--check', file], { encoding: 'utf8' });
  if (r.status !== 0) throw new Error(`node --check ${file}: ${r.stderr.trim()}`);
}

function main(argv) {
  const at = argv.indexOf('--viewer-files');
  const files = at < 0 ? DEFAULT_VIEWER_FILES : argv.splice(at, 2)[1].split(',');
  const [input, output] = argv;
  if (!input || !output) {
    process.stderr.write('usage: patch-explainer.mjs <in.js> <out.js> [--viewer-files viewer-1.css,...]\n');
    return 2;
  }
  const result = patchExplainer(fs.readFileSync(input, 'utf8'), files);
  fs.writeFileSync(output, result.code);
  nodeCheck(output);
  process.stdout.write(`${JSON.stringify({ output: path.resolve(output), changed: result.changed, checked: 'node --check' })}\n`);
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(fs.realpathSync(process.argv[1])).href) {
  try {
    process.exitCode = main(process.argv.slice(2));
  } catch (error) {
    process.stderr.write(`patch-explainer: ${error.message}\n`);
    process.exitCode = 1;
  }
}

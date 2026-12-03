'use strict';
// node harness/run_one.cjs <appDir> <corpus.json> <itemId> [vm|main]
// Loads <appDir>/robma/index.html with its own scripts, types the item into the study box, and prints the page's
// result object, headline, model table and the R script the page's download button produces (JSON on stdout).
const fs = require('node:fs');
const path = require('node:path');
const { loadPage, runText, downloadR } = require('./page.cjs');

const [appDir, corpusFile, id, mode] = process.argv.slice(2);   // mode: vm (pre-registered) | main (amendment A3)
const corpus = JSON.parse(fs.readFileSync(corpusFile, 'utf8'));
const item = corpus.datasets.find(d => d.id === id) || corpus.probes.find(d => d.id === id);
if (!item) throw new Error('unknown item ' + id);
const text = item.text !== undefined ? item.text
  : '# label, yi (effect), SE\n' + item.yi.map((y, i) => 'Study ' + (i + 1) + ', ' + String(y) + ', ' + String(item.sei[i])).join('\n');
const page = loadPage(path.join(appDir, 'robma', 'index.html'), mode || 'vm');
const t0 = process.hrtime.bigint();
const out = runText(page, text);
out.elapsed_ms = Number(process.hrtime.bigint() - t0) / 1e6;
out.rscript = out.last ? downloadR(page) : null;
out.loaded = page.loaded;
out.input = text;
// non-finite numbers are written as strings so that they survive JSON
process.stdout.write(JSON.stringify(out, (k, v) => (typeof v === 'number' && !Number.isFinite(v)) ? String(v) : v));

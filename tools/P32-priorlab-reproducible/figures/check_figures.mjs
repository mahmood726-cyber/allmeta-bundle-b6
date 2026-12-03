// check_figures.mjs — the text the page displayed in Edge for Figures 1-2 (figures/capture-log.json) against the SHELF
// reference for the same judgements (data/reference.json, configuration G_MYPAN_pC). Displayed values are rounded by the
// page (parameters 4 significant digits, sums of squares 4 significant digits in exponent form, feedback 3 significant
// digits); each must equal the reference rounded the same way.   node figures/check_figures.mjs [--plant]
import fs from 'node:fs';
const plant = process.argv.includes('--plant');
const log = JSON.parse(fs.readFileSync('figures/capture-log.json', 'utf8'));
const ref = JSON.parse(fs.readFileSync('data/reference.json', 'utf8')).single.find(s => s.id === 'G_MYPAN_pC');
const corpus = JSON.parse(fs.readFileSync('data/corpus.json', 'utf8')).single.find(s => s.id === 'G_MYPAN_pC');
const LABEL = { normal: 'Normal', t: 'Student-t', gamma: 'Gamma', lognormal: 'Log-normal', logt: 'Log Student-t', beta: 'Beta',
  mirrorgamma: 'Mirror gamma', mirrorlognormal: 'Mirror log-normal', mirrorlogt: 'Mirror log Student-t' };
const NAMES = { normal: ['mean', 'sd'], t: ['location', 'scale'], gamma: ['shape', 'rate'], lognormal: ['mean.log.X', 'sd.log.X'],
  logt: ['location.log.X', 'scale.log.X'], beta: ['shape1', 'shape2'], mirrorgamma: ['shape', 'rate'],
  mirrorlognormal: ['mean.log.X', 'sd.log.X'], mirrorlogt: ['location.log.X', 'scale.log.X'] };
const sig = (x, d) => String(+Number(x).toPrecision(d));
let n = 0, ok = 0; const bad = [];
const check = (what, shown, want) => { n++; if (plant && n === 7) shown = shown + '0'; if (shown === want) ok++; else bad.push(`${what}: shown ${shown}, reference ${want}`); };
if (!/Valid judgements \(4 probabilities\)/.test(log.validation)) bad.push('validation message: ' + log.validation);
const fitted = Object.keys(LABEL).filter(f => ref.families[f].fitted);
check('number of fitted families', String(log.fitTable.length), String(fitted.length));
const rows = Object.fromEntries(log.fitTable.map(r => [r[0], r]));
for (const f of fitted) {
  const r = rows[LABEL[f]]; if (!r) { n++; bad.push('missing row ' + f); continue; }
  const p = ref.families[f].params;
  let want = `${NAMES[f][0]}=${sig(p[0], 4)}, ${NAMES[f][1]}=${sig(p[1], 4)}`; if (/logt|^t$/.test(f)) want += ', df=3';
  check(f + ' parameters', r[1], want);
  check(f + ' sum of squares', r[2], Number(ref.families[f].ssq).toExponential(3));
  check(f + ' best flag', r[3], f === ref.best ? 'Best' : '');
}
// feedback: quantiles at 0.05 and 0.95; probabilities at the elicited values
const [qt, pt] = log.feedback;
const qrow = Object.fromEntries(qt.slice(1).map(r => [r[0], r.slice(1)]));
const prow = Object.fromEntries(pt.slice(1).map(r => [r[0], r.slice(1)]));
const fq = corpus.fq, i05 = fq.indexOf(0.05), i95 = fq.indexOf(0.95);
for (const f of fitted) {
  const q = ref.families[f].q, p = ref.families[f].p;
  check(f + ' q(0.05)', qrow[LABEL[f]][0], sig(q[i05], 3));
  check(f + ' q(0.95)', qrow[LABEL[f]][1], sig(q[i95], 3));
  corpus.vals.forEach((v, k) => check(`${f} P(X<=${v})`, prow[LABEL[f]][k], sig(p[k], 3)));
}
console.log(`Edge: ${log.edge}`);
console.log(`${ok}/${n} displayed values equal the SHELF reference${bad.length ? '' : ''}`);
bad.slice(0, 10).forEach(b => console.log('  MISMATCH ' + b));
console.log(bad.length ? 'FIGURE CHECKS FAIL' : 'FIGURE CHECKS PASS');
process.exitCode = bad.length ? 1 : 0;

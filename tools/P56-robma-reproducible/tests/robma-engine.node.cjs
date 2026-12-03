// Node regression tests for shared/robma.js (P56 validation lane, 3 Nov 2026).   node hub/shared/tests/robma-engine.node.cjs
// Reference values: R 4.6.0 closed form (mu) + integrate() over tau on the log scale, rel.tol 1e-12, the page's priors
// (mu ~ N(0,1), tau ~ Half-N(0,1)); cross-checked against metaBMA 0.6.9. Data: synthetic sets of the P56 corpus.
'use strict';
const assert = require('node:assert');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const ENGINE = path.join(__dirname, '..', '..', '..', 'shared', 'robma.js');
const CASES = {
  E03_precise_k30: { yi: [0.1553, 0.1376, 0.1828, 0.2403, 0.1122, -0.0996, 0.1024, 0.2623, 0.2731, 0.1955, 0.2943, 0.1583, 0.2875, 0.3933, 0.2223, 0.4358, 0.3276, 0.0481, 0.2709, 0.2374, 0.1025, 0.217, 0.249, 0.1169, 0.2548, 0.2269, -0.0237, 0.1835, 0.2422, 0.0434],
    sei: [0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05, 0.05],
    logml: {"H0FE": -241.89437378952, "H1FE": -18.4675566179863, "H0RE": -0.656795567796257, "H1RE": 15.6822814118805}, logBFe: 16.3390769796768, logBFh: 34.14983811004, muMA: 0.194902461262624 },
  S03_mu0_none_k30: { yi: [-0.0181, -0.0497, 0.1077, 0.1115, -0.0935, -0.1705, -0.1768, -0.1234, 0.394, 0.0074, -0.1055, 0.2629, -0.1159, -0.0059, 0.1956, 0.1781, -0.3004, 0.0364, -0.1979, -0.0604, -0.0865, 0.044, -0.0317, -0.2666, 0.2758, 0.0091, -0.2666, -0.1996, 0.1324, -0.0009],
    sei: [0.1644, 0.1275, 0.1857, 0.1715, 0.1678, 0.2626, 0.1313, 0.1768, 0.2209, 0.1466, 0.1355, 0.133, 0.1857, 0.1826, 0.1943, 0.1525, 0.1361, 0.1183, 0.1367, 0.2357, 0.202, 0.1245, 0.2157, 0.1562, 0.1179, 0.1857, 0.254, 0.1421, 0.1162, 0.1325],
    logml: {"H0FE": 9.61281618379179, "H1FE": 6.08798725368413, "H0RE": 7.77570122541657, "H1RE": 4.40575877262018}, logBFe: -3.50207302547716, logBFh: -1.83233284398638, muMA: -0.000251683823683448 },
  E08_one_precise: { yi: [0.25, 0.4, 0.1, 0.3, 0.5, 0.22],
    sei: [0.2, 0.25, 0.3, 0.2, 0.25, 0.005],
    logml: {"H0FE": -966.261682036802, "H1FE": 0.599694203622676, "H0RE": -3.07395287427522, "H1RE": -1.49517503445937}, logBFe: 3.78972763191652, logBFh: -1.90737194300832, muMA: 0.218858159296018 }
};
const TOL = 1e-6;   // relative to max(1, |R|), log scale for likelihoods and Bayes factors
const near = (a, r, what) => assert.ok(Number.isFinite(a) && Math.abs(a - r) <= TOL * Math.max(1, Math.abs(r)), what + ': got ' + a + ', R ' + r);
// run one analysis in a child process so that a non-terminating integral fails the test instead of hanging it
function analyse(c) {
  const code = 'const R = require(' + JSON.stringify(ENGINE) + '); const r = R.analysis(' + JSON.stringify(c.yi) + ', ' + JSON.stringify(c.sei) + ');' +
    'process.stdout.write(JSON.stringify(r, (k, v) => typeof v === "number" && !Number.isFinite(v) ? String(v) : v));';
  const p = spawnSync(process.execPath, ['-e', code], { encoding: 'utf8', timeout: 20000 });
  if (p.error) throw new Error('analysis did not finish within 20 s (' + (p.error.code || p.error) + ')');
  if (p.status !== 0) throw new Error(p.stderr);
  return JSON.parse(p.stdout);
}
const logOf = (r, m) => (r.logMarginal && Number.isFinite(r.logMarginal[m])) ? r.logMarginal[m] : Math.log(r.marginal[m]);
const tests = [];
const t = (name, fn) => tests.push([name, fn]);

t('E03: 30 precise studies - tau integrals find the peak (H0RE, H1RE, inclusion BFs)', () => {
  const c = CASES.E03_precise_k30, r = analyse(c);
  for (const m of ['H1FE', 'H0RE', 'H1RE']) near(logOf(r, m), c.logml[m], 'log marginal ' + m);
  near(Math.log(r.bfEffect), c.logBFe, 'log BF effect'); near(Math.log(r.bfHetero), c.logBFh, 'log BF heterogeneity');
  near(r.muMA, c.muMA, 'model-averaged mu');
});
t('S03: k = 30 typical SMD standard errors - finishes and matches R', () => {
  const c = CASES.S03_mu0_none_k30, r = analyse(c);
  for (const m of ['H0FE', 'H1FE', 'H0RE', 'H1RE']) near(logOf(r, m), c.logml[m], 'log marginal ' + m);
  near(Math.log(r.bfEffect), c.logBFe, 'log BF effect'); near(r.muMA, c.muMA, 'model-averaged mu');
});
t('E08: H0FE likelihood below the double range is reported on the log scale', () => {
  const c = CASES.E08_one_precise, r = analyse(c);
  assert.ok(r.logMarginal, 'logMarginal exported');
  for (const m of ['H0FE', 'H1FE', 'H0RE', 'H1RE']) near(r.logMarginal[m], c.logml[m], 'log marginal ' + m);
});
t('quadrature helper: off-centre narrow peak (normal, mean 0.3, SD 0.01, on [-9, 9]) integrates to 1', () => {
  const R = require(ENGINE);
  const phi = x => Math.exp(-0.5 * ((x - 0.3) / 0.01) ** 2) / (0.01 * Math.sqrt(2 * Math.PI));
  const v = R._adaptiveSimpson(phi, -9, 9);
  assert.ok(Math.abs(v - 1) <= 1e-9, 'got ' + v);
});
t('R script: call is valid for RoBMA >= 4 (yi, sei, measure) and carries the page priors', () => {
  const R = require(ENGINE);
  const code = R.buildRCode([0.1, 0.3], [0.2, 0.25]);
  assert.match(code, /RoBMA\(yi = y, sei = se, measure = "[A-Z]+"/);
  assert.match(code, /prior_effect = prior\("normal", list\(0, 1\)\)/);
  assert.match(code, /prior_heterogeneity = prior\("normal", list\(0, 1\), truncation = list\(0, Inf\)\)/);
  assert.match(code, /^y  <- c\(0\.1, 0\.3\)$/m); assert.match(code, /^se <- c\(0\.2, 0\.25\)$/m);
});

let failed = 0;
for (const [name, fn] of tests) {
  try { fn(); console.log('PASS ' + name); } catch (e) { failed++; console.log('FAIL ' + name + '\n     ' + String(e.message).split('\n')[0]); }
}
console.log((tests.length - failed) + '/' + tests.length + ' passed');
process.exit(failed ? 1 : 0);

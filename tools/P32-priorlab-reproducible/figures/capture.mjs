// capture.mjs — Figures 1 and 2 from the REAL page (app/fixed/priorlab.html, unmodified) in headless Microsoft Edge, driven
// over the Chrome DevTools Protocol (Node 22+ built-in WebSocket). Inputs are typed into the page's own form fields
// (input events) and the Distribution Fit tab is opened by a click, as a user would. Writes figures/*.png and
// figures/capture-log.json (displayed text + Edge version) for figures/check_figures.mjs.
//   node figures/capture.mjs [<path to msedge.exe>]        (run from the archive root)
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
const EDGE = process.argv[2] || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const root = process.cwd();
const page = pathToFileURL(path.join(root, 'app', 'fixed', 'priorlab.html')).href;
const prof = path.join(root, '..', '.edge-profile-capture');      // outside the archive
const port = 9333;
const edge = spawn(EDGE, ['--headless=new', '--disable-gpu', '--no-first-run', '--no-default-browser-check', `--user-data-dir=${prof}`,
  `--remote-debugging-port=${port}`, '--window-size=1400,2000', 'about:blank'], { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms));
let ws, id = 0; const pending = new Map(); const events = [];
async function connect() {
  for (let i = 0; i < 100; i++) {
    try { const l = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json(); const p = l.find(t => t.type === 'page'); if (p) return p.webSocketDebuggerUrl; } catch {}
    await sleep(200);
  }
  throw new Error('Edge DevTools endpoint not reachable');
}
const send = (method, params = {}) => new Promise((res, rej) => { const i = ++id; pending.set(i, { res, rej }); ws.send(JSON.stringify({ id: i, method, params })); });
const evaluate = async expr => { const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true }); if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails)); return r.result.value; };
async function shot(file, selector, pad = 8) {
  const rect = await evaluate(`(() => { const r = document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect(); return { x: r.left + scrollX, y: r.top + scrollY, w: r.width, h: r.height }; })()`);
  const r = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true,
    clip: { x: Math.max(0, rect.x - pad), y: Math.max(0, rect.y - pad), width: rect.w + 2 * pad, height: rect.h + 2 * pad, scale: 1 } });
  fs.writeFileSync(path.join(root, 'figures', file), Buffer.from(r.data, 'base64'));
  return rect;
}
try {
  ws = new WebSocket(await connect());
  await new Promise(r => ws.addEventListener('open', r));
  ws.addEventListener('message', m => { const d = JSON.parse(m.data); if (d.id && pending.has(d.id)) { const p = pending.get(d.id); pending.delete(d.id); d.error ? p.rej(new Error(d.error.message)) : p.res(d.result); } else events.push(d.method); });
  const version = await (await fetch(`http://127.0.0.1:${port}/json/version`)).json();
  await send('Page.enable'); await send('Runtime.enable');
  await send('Emulation.setDeviceMetricsOverride', { width: 1300, height: 2000, deviceScaleFactor: 3, mobile: false });
  await send('Page.navigate', { url: page });
  for (let i = 0; i < 100 && !events.includes('Page.loadEventFired'); i++) await sleep(100);
  await sleep(800);                                     // the page initialises 100 ms after load
  // MYPAN consensus prior for p_C (Hampson et al. 2015): 5/25/75/95% quantiles 0.30/0.50/0.78/0.91, limits 0 and 1
  const inputs = [['paramName', 'p_C'], ['paramDesc', '6-month remission rate on cyclophosphamide (MYPAN)'],
    ['pLower', '0.05'], ['qLower', '0.30'], ['pQ1', '0.25'], ['qQ1', '0.50'], ['pMedian', '0.75'], ['qMedian', '0.78'],
    ['pQ3', '0.95'], ['qQ3', '0.91'], ['pUpper', ''], ['qUpper', ''], ['limLower', '0'], ['limUpper', '1'], ['tDf', '3']];
  for (const [k, v] of inputs) {
    await evaluate(`(() => { const e = document.getElementById(${JSON.stringify(k)}); e.focus(); e.value = ${JSON.stringify(v)};
      e.dispatchEvent(new Event('input', { bubbles: true })); e.dispatchEvent(new Event('change', { bubbles: true })); })()`);
  }
  await sleep(500);
  const log = { edge: version.Browser, page: 'app/fixed/priorlab.html', captured: new Date().toISOString(), deviceScaleFactor: 3 };
  log.validation = await evaluate(`document.getElementById('quantileValidation').textContent`);
  await shot('fig1a.png', '#quantileSection');
  await shot('fig1b.png', '#elicitChart');
  await evaluate(`document.getElementById('tabBtn-fit').click()`);
  await sleep(800);
  log.fitTable = await evaluate(`[...document.querySelectorAll('#fitTableBody tr')].map(tr => [...tr.children].map(td => td.textContent))`);
  log.feedback = await evaluate(`[...document.querySelectorAll('#feedbackTables table')].map(t => [...t.querySelectorAll('tr')].map(tr => [...tr.children].map(c => c.textContent)))`);
  await shot('fig2a.png', '#fitTable');
  await shot('fig2b.png', '#feedbackTables');
  fs.writeFileSync(path.join(root, 'figures', 'capture-log.json'), JSON.stringify(log, null, 2));
  console.log('captured with', version.Browser, '; validation:', log.validation, '; fit rows:', log.fitTable.length);
} finally {
  try { await send('Browser.close'); } catch {}
  await sleep(500);
  try { edge.kill(); } catch {}
}

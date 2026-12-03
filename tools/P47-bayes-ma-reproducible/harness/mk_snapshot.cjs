'use strict';
// node harness/mk_snapshot.cjs <allmeta checkout> <dest, e.g. app/original> <commit sha>
// Copies each validated page and every script it references (same relative paths) and writes SOURCE_SHA256.
const fs = require('node:fs'), path = require('node:path'), crypto = require('node:crypto');
const [src, dest, sha] = process.argv.slice(2);
const PAGES = ['bayesian-ma', 'bayesian-mcmc', 'bma-tau-priors'];
const files = new Set();
for (const p of PAGES) {
  const rel = p + '/index.html'; files.add(rel);
  const html = fs.readFileSync(path.join(src, rel), 'utf8');
  for (const m of html.matchAll(/<script[^>]*\bsrc\s*=\s*"([^"]+)"/gi)) {
    if (/^https?:/.test(m[1])) continue;
    files.add(path.posix.normalize(path.posix.join(p, m[1])));
  }
}
const lines = [];
for (const rel of [...files].sort()) {
  const from = path.join(src, rel), to = path.join(dest, 'allmeta', rel);
  fs.mkdirSync(path.dirname(to), { recursive: true });
  const buf = fs.readFileSync(from); fs.writeFileSync(to, buf);
  lines.push(crypto.createHash('sha256').update(buf).digest('hex') + '  allmeta/' + rel);
}
fs.writeFileSync(path.join(dest, 'SOURCE_SHA256'), '# allmeta commit ' + sha + '\n' + lines.join('\n') + '\n');
console.log('snapshot', dest, files.size, 'files');

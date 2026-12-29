// Sign-in codes of server/relay.js without the game: one use, expiry, one connection per pilot, the guess limit.
//   node tools/link_check.js          (starts its own relay on port 8095 with a temporary data folder)
const { spawn } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');
const WebSocket = require('../server/node_modules/ws');

const PORT = 8095;
const data = fs.mkdtempSync(path.join(os.tmpdir(), 'space-link-'));
const relay = spawn(process.execPath, [path.join(__dirname, '../server/relay.js')],
  { env: { ...process.env, PORT, DATA_DIR: data, LINK_MS: '4000' }, stdio: ['ignore', 'pipe', 'inherit'] });
let fails = 0;
const check = (ok, what) => { if (!ok) fails++; console.log(`${ok ? 'PASS' : 'FAIL'} ${what}`); };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function open(ip) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(`ws://127.0.0.1:${PORT}`, { headers: { 'x-real-ip': ip } });
    const got = [];
    const c = { ws, closed: 0, send: (m) => ws.send(JSON.stringify(m)),
      async next(t) {
        for (let i = 0; i < 100; i++) {
          const k = got.findIndex((m) => m.t === t);
          if (k >= 0) return got.splice(k, 1)[0];
          await sleep(20);
        }
        return null;
      } };
    ws.on('message', (d) => got.push(JSON.parse(d)));
    ws.on('close', (code) => { c.closed = code; });
    ws.on('open', () => resolve(c));
    ws.on('error', reject);
  });
}

(async () => {
  await new Promise((r) => relay.stdout.once('data', r));
  const a = await open('1.1.1.1');
  a.send({ t: 'linkcode' });
  check(!(await a.next('linkcode')), 'no code without a pilot');
  a.send({ t: 'hello', name: 'TestLinkA' });
  const wa = await a.next('welcome');
  a.send({ t: 'save', state: { cash: 4242 }, kills: 3, profit: 9 });
  a.send({ t: 'linkcode' });
  const l1 = await a.next('linkcode');
  check(/^\d{8}$/.test(l1.code), 'a code of 8 digits');
  a.send({ t: 'linkcode' });
  check((await a.next('linkcode')).code === l1.code, 'the same code while it is fresh');
  const b = await open('2.2.2.2');
  b.send({ t: 'link', code: `${l1.code.slice(0, 4)} ${l1.code.slice(4)}`, v: '0.2.60', os: 'Android' });
  const wb = await b.next('welcome');
  check(wb && wb.name === 'TestLinkA' && wb.key === wa.key && wb.profile.cash === 4242, 'the code opens the same pilot with the progress');
  await sleep(200);
  check(a.closed === 4000, 'the first device is signed off');
  const c = await open('3.3.3.3');
  c.send({ t: 'link', code: l1.code });
  check((await c.next('err'))?.code === 'link_bad', 'the code works once');
  b.send({ t: 'linkcode' });
  const l2 = await b.next('linkcode');
  await sleep(4200);
  c.send({ t: 'link', code: l2.code });
  check((await c.next('err'))?.code === 'link_bad', 'an old code has expired');
  for (let i = 0; i < 8; i++) { c.send({ t: 'link', code: '1' }); await c.next('err'); }
  b.send({ t: 'linkcode' });
  const l3 = await b.next('linkcode');
  c.send({ t: 'link', code: l3.code });
  check((await c.next('err'))?.code === 'link_limit', 'after 10 wrong codes the address has to wait, even with a right one');
  c.send({ t: 'link', code: {} });
  c.send({ t: 'link' });
  const d = await open('4.4.4.4');
  d.send({ t: 'link', code: l3.code });
  check((await d.next('welcome'))?.name === 'TestLinkA', 'another address is not held up');
  const e = await open('5.5.5.5');
  e.send({ t: 'hello', key: wa.key });
  check((await e.next('welcome'))?.name === 'TestLinkA', 'the first device can come back with its key');
  console.log(`link check: fails=${fails}`);
  relay.kill();
  await sleep(300);
  fs.rmSync(data, { recursive: true, force: true });
  process.exit(fails ? 1 : 0);
})();

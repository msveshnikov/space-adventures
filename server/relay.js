// Space Adventures multiplayer server.
//
// One shared galaxy: a room per star system. Clients send their ship state ~10 times a second, stamped with their own
// clock (ts); the server forwards it to everyone else in the same system. It also keeps accounts (pilot name + secret device key, unique names),
// server-side progress, shared market prices (sales push a price down for everyone, it drifts back to normal),
// PvP law (attacking a lawful pilot in a core/frontier system makes you wanted, with a bounty) and the global
// leaderboard (pirate kills, trade profit). Pirates are shared: the game that spawned them simulates them and the
// others in the system see copies, can shoot them and earn the bounty (messages npc*, phit, distress).
//
//   PORT=8092 HOST=127.0.0.1 node relay.js
//   clients connect to wss://maxims.top/space-ws
//
// Logs: readable lines to stdout (journalctl -u space-relay). Data: data/space.sqlite, data/prices.json.
// Usage log: every finished pilot session is appended as one JSON line to data/sessions.jsonl (see stats.js).
// Countries come from nginx GeoIP2 headers; IPs are never stored, only a salted hash to count unique visitors.

const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const { WebSocketServer } = require('ws');
const { DatabaseSync } = require('node:sqlite');

const PORT = Number(process.env.PORT) || 8092;
const HOST = process.env.HOST || '127.0.0.1';
const DATA = process.env.DATA_DIR || path.join(__dirname, 'data');
// Heartbeat: a client that just vanishes (TV switched off, phone lost the network, app killed) never sends a close,
// and nginx would keep the socket for an hour. Ping everyone every PING_MS; whoever has not answered (pong or any
// message) for DEAD_MS is dropped, and the others in the system get "left" at once. Godot and browsers answer pings
// by themselves while the game runs; the client reconnects on its own if it comes back.
const PING_MS = Number(process.env.PING_MS) || 20_000;
const DEAD_MS = Number(process.env.DEAD_MS) || 75_000;
fs.mkdirSync(DATA, { recursive: true });

// security level per system (0 core, 1 frontier, 2 wild) and goods; kept in sync with assets/levels/galaxy.json
const GALAXY = JSON.parse(fs.readFileSync(path.join(__dirname, 'galaxy.json'), 'utf8'));
const SECURITY = Object.fromEntries(GALAXY.systems.map((s) => [s.id, s.security]));
const RULES = { k: 0.35, halfLifeMs: 900_000, maxOff: 0.5 };
const MAX_PROFILE = 96 * 1024;
// One-time sign-in codes (0.2.60): a signed-in pilot asks for one, another device sends it and gets the same account.
// Kept in memory only. 8 digits, so guessing is limited per address and in total.
const LINK_MS = Number(process.env.LINK_MS) || 30 * 60_000;
const LINK_WINDOW_MS = 10 * 60_000;
const LINK_TRIES = 10;          // wrong codes per address in the window
const LINK_TRIES_ALL = 2000;    // wrong codes from everybody in the window
const WANTED_BOUNTY = 2500;

// ------------------------------------------------------------------ storage
const db = new DatabaseSync(path.join(DATA, 'space.sqlite'));
db.exec('PRAGMA journal_mode = WAL');
db.exec(`CREATE TABLE IF NOT EXISTS accounts (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, name_lc TEXT NOT NULL UNIQUE, key TEXT NOT NULL UNIQUE,
  profile TEXT, kills INTEGER NOT NULL DEFAULT 0, profit INTEGER NOT NULL DEFAULT 0, pvp INTEGER NOT NULL DEFAULT 0,
  created INTEGER NOT NULL, updated INTEGER NOT NULL)`);
const q = {
  byKey: db.prepare('SELECT * FROM accounts WHERE key = ?'),
  byId: db.prepare('SELECT * FROM accounts WHERE id = ?'),
  byName: db.prepare('SELECT id FROM accounts WHERE name_lc = ?'),
  create: db.prepare('INSERT INTO accounts (name, name_lc, key, created, updated) VALUES (?, ?, ?, ?, ?)'),
  save: db.prepare('UPDATE accounts SET profile = ?, kills = ?, profit = ?, updated = ? WHERE id = ?'),
  rename: db.prepare('UPDATE accounts SET name = ?, name_lc = ? WHERE id = ?'),
  pvp: db.prepare('UPDATE accounts SET pvp = pvp + 1 WHERE id = ?'),
  topKills: db.prepare('SELECT name, kills AS v FROM accounts WHERE kills > 0 ORDER BY kills DESC, id LIMIT 20'),
  topProfit: db.prepare('SELECT name, profit AS v FROM accounts WHERE profit > 0 ORDER BY profit DESC, id LIMIT 20'),
  count: db.prepare('SELECT COUNT(*) AS n FROM accounts'),
};

const SESSIONS_FILE = path.join(DATA, 'sessions.jsonl');
const SALT_FILE = path.join(DATA, '.salt');
if (!fs.existsSync(SALT_FILE)) fs.writeFileSync(SALT_FILE, crypto.randomBytes(16).toString('hex'));
const SALT = fs.readFileSync(SALT_FILE, 'utf8').trim();

function header(req, name) {
  const v = req.headers[name];
  return String(Array.isArray(v) ? v[0] : v || '').trim();
}

// Short stable id for an address, so unique visitors can be counted without keeping IPs.
function visitorHash(ip) {
  return crypto.createHash('sha256').update(SALT + ip).digest('hex').slice(0, 10);
}

// Device: the client's OS from hello, refined by the browser user agent for the web build.
function platform(os, ua) {
  os = String(os || '').slice(0, 16);
  if (os && os.toLowerCase() !== 'web') return os;
  if (/Android/i.test(ua)) return 'Web/Android';
  if (/iPhone|iPad|iPod/i.test(ua)) return 'Web/iOS';
  if (/Macintosh/i.test(ua)) return 'Web/Mac';
  if (/Windows/i.test(ua)) return 'Web/Windows';
  if (/Linux|CrOS/i.test(ua)) return 'Web/Linux';
  return os ? 'Web' : '?';
}

function duration(ms) {
  const s = Math.round(ms / 1000);
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  return h ? `${h}h${String(m).padStart(2, '0')}m` : m ? `${m}m${String(s % 60).padStart(2, '0')}s` : `${s}s`;
}

function logSession(entry) {
  fs.appendFile(SESSIONS_FILE, JSON.stringify(entry) + '\n', (err) => {
    if (err) console.error(`sessions log: ${err.message}`);
  });
}

const PRICES_FILE = path.join(DATA, 'prices.json');
let prices = {}; // "sys:good" -> { off, t }
try { prices = JSON.parse(fs.readFileSync(PRICES_FILE, 'utf8')); } catch { prices = {}; }
setInterval(() => fs.writeFile(PRICES_FILE, JSON.stringify(prices), () => {}), 60_000);

function offNow(key) {
  const p = prices[key];
  if (!p) return 0;
  return p.off * Math.pow(0.5, (Date.now() - p.t) / RULES.halfLifeMs);
}

function systemPrices(sys) {
  const out = {};
  for (const key of Object.keys(prices)) {
    const [s, g] = key.split(':');
    if (Number(s) === sys) {
      const v = offNow(key);
      if (Math.abs(v) > 0.002) out[g] = Number(v.toFixed(4));
    }
  }
  return out;
}

// The newest released version (the latest GitHub release), sent in `welcome`: older clients offer an update.
let latest = '';
async function checkLatest() {
  try {
    const r = await fetch('https://api.github.com/repos/msveshnikov/space-adventures/releases/latest',
      { headers: { 'User-Agent': 'space-relay', Accept: 'application/vnd.github+json' } });
    const j = await r.json();
    if (j && typeof j.tag_name === 'string') latest = j.tag_name.replace(/^v/, '');
  } catch (e) {
    console.error(`latest version: ${e.message}`);
  }
}
checkLatest();
setInterval(checkLatest, 20 * 60_000);

function top() {
  let online = 0;
  for (const c of clients.values()) if (c.account) online++;
  return { kills: q.topKills.all(), profit: q.topProfit.all(), pilots: q.count.get().n, online };
}

// ------------------------------------------------------------------ rooms
const clients = new Map(); // id -> client
const rooms = new Map(); // sys -> Set<client>
let nextId = 1;

function send(c, obj) {
  if (c.ws.readyState === c.ws.OPEN) c.ws.send(JSON.stringify(obj));
}

function toRoom(sys, obj, except) {
  const room = rooms.get(sys);
  if (!room) return;
  const text = JSON.stringify(obj);
  for (const c of room) if (c !== except && c.ws.readyState === c.ws.OPEN) c.ws.send(text);
}

// Ship states: a newer one follows in 0.1 s, so whoever cannot keep up (a slow phone link) skips some instead of
// getting an ever longer queue and seeing everybody further and further in the past.
const MAX_QUEUE = 24 * 1024;
// Phrases: a little more than the game itself allows (4 in 10 s), so network delay never eats one.
const SAY_MAX = 6;
const SAY_MS = 10_000;
function stateToRoom(sys, obj, except) {
  const room = rooms.get(sys);
  if (!room) return;
  const text = JSON.stringify(obj);
  for (const c of room) if (c !== except && c.ws.readyState === c.ws.OPEN && c.ws.bufferedAmount < MAX_QUEUE) c.ws.send(text);
}

// The sender's clock; left out (undefined) for clients before 0.2.58.
function stamp(m) {
  return Number.isFinite(m.ts) ? m.ts : undefined;
}

function toAll(obj) {
  const text = JSON.stringify(obj);
  for (const c of clients.values()) if (c.account && c.ws.readyState === c.ws.OPEN) c.ws.send(text);
}

function pub(c) {
  return { id: c.id, name: c.name, ship: c.ship, wanted: c.wanted, docked: c.docked };
}

function leave(c) {
  if (c.sys == null) return;
  const room = rooms.get(c.sys);
  if (room) {
    room.delete(c);
    if (!room.size) rooms.delete(c.sys);
  }
  toRoom(c.sys, { t: 'left', id: c.id, name: c.name });
  c.sys = null;
}

function cleanName(s) {
  return String(s || '').replace(/[\u0000-\u001f<>]/g, '').trim().slice(0, 20);
}

// ------------------------------------------------------------------ sign-in codes
const linkCodes = new Map(); // code -> { id: account id, until }
const linkFails = new Map(); // visitor hash (or '*') -> { t, n }

function sweepLinks() {
  const now = Date.now();
  for (const [code, l] of linkCodes) if (l.until <= now) linkCodes.delete(code);
  for (const [who, f] of linkFails) if (now - f.t > LINK_WINDOW_MS) linkFails.delete(who);
}

// The pilot's current code while it has some life left (reopening the window shows the same one), else a new one.
function linkCodeFor(accountId) {
  sweepLinks();
  for (const [code, l] of linkCodes) {
    if (l.id !== accountId) continue;
    if (l.until - Date.now() > LINK_MS / 6) return { code, left: l.until - Date.now() };
    linkCodes.delete(code);
  }
  let code;
  do code = String(crypto.randomInt(0, 100_000_000)).padStart(8, '0'); while (linkCodes.has(code));
  linkCodes.set(code, { id: accountId, until: Date.now() + LINK_MS });
  return { code, left: LINK_MS };
}

function link(c, m) {
  sweepLinks();
  const fails = (who) => linkFails.get(who)?.n || 0;
  if (fails(c.visitor) >= LINK_TRIES || fails('*') >= LINK_TRIES_ALL) return send(c, { t: 'err', code: 'link_limit' });
  const code = String(m.code || '').replace(/\D/g, '');
  const l = linkCodes.get(code);
  const acc = l ? q.byId.get(l.id) : null;
  if (!acc) {
    for (const who of [c.visitor, '*']) {
      const f = linkFails.get(who) || { t: Date.now(), n: 0 };
      f.n++;
      linkFails.set(who, f);
    }
    return send(c, { t: 'err', code: 'link_bad' });
  }
  linkCodes.delete(code);     // works once
  console.log(`link ${JSON.stringify(acc.name)} signed in with a code (${c.country || '?'})`);
  signIn(c, m, acc);
}

function limited(c, kind, perSec) {
  const now = Date.now();
  const b = (c.rate[kind] ||= { t: now, n: 0 });
  if (now - b.t > 1000) { b.t = now; b.n = 0; }
  return ++b.n > perSec;
}

const wss = new WebSocketServer({ port: PORT, host: HOST, maxPayload: 128 * 1024 });

wss.on('connection', (ws, req) => {
  const c = { id: nextId++, ws, name: '', account: null, sys: null, ship: 'sparrow', wanted: false, docked: true,
    rate: {}, since: Date.now(), country: header(req, 'x-country-code'), countryName: header(req, 'x-country-name'),
    visitor: visitorHash(header(req, 'x-real-ip') || req.socket.remoteAddress || ''), ua: header(req, 'user-agent'),
    os: '?', version: '', fresh: false, systems: [], ships: [], maxOnline: 1, hits: 0, kills: 0, deaths: 0,
    crimes: 0, trades: 0, coop: 0, lastDistress: 0, said: [], says: 0 };
  c.seen = Date.now();
  clients.set(c.id, c);
  ws.on('pong', () => { c.seen = Date.now(); });

  ws.on('message', (raw) => {
    c.seen = Date.now();
    let m;
    try { m = JSON.parse(raw); } catch { return; }
    if (!m || typeof m.t !== 'string') return;
    if (c.replaced) return;     // the pilot flies on another device now: a late save must not overwrite it
    if (!c.account) {
      if (m.t === 'hello') hello(c, m);
      else if (m.t === 'link') link(c, m);
      return;
    }
    switch (m.t) {
      case 'linkcode': {
        if (limited(c, 'linkcode', 2)) return;
        const l = linkCodeFor(c.account.id);
        return send(c, { t: 'linkcode', code: l.code, left: Math.floor(l.left / 1000) });
      }
      case 'join': {
        const sys = Number(m.sys);
        if (!(sys in SECURITY)) return;
        if (c.sys !== sys) {
          leave(c);
          c.sys = sys;
          if (!rooms.has(sys)) rooms.set(sys, new Set());
          const room = rooms.get(sys);
          send(c, { t: 'roster', sys, players: [...room].map(pub), prices: systemPrices(sys) });
          room.add(c);
          c.docked = !!m.docked;
          if (!c.systems.includes(sys)) c.systems.push(sys);
          toRoom(sys, { t: 'joined', ...pub(c) }, c);
        }
        return;
      }
      // the limits leave room for the burst that comes in one go after a lost packet on a long link
      case 's': {
        if (c.sys == null || limited(c, 's', 40)) return;
        c.docked = !!m.dk;
        c.ship = String(m.ship || 'sparrow').slice(0, 24);
        if (!c.ships.includes(c.ship) && c.ships.length < 8) c.ships.push(c.ship);
        c.paint = String(m.pt || 'factory').slice(0, 16);
        stateToRoom(c.sys, { t: 's', id: c.id, ts: stamp(m), p: m.p, q: m.q, v: m.v, sh: m.sh, hu: m.hu, dk: c.docked, th: m.th, ship: c.ship, pt: c.paint }, c);
        return;
      }
      case 'fire': {
        if (c.sys == null || limited(c, 'fire', 30)) return;
        toRoom(c.sys, { t: 'fire', id: c.id, ts: stamp(m), p: m.p, d: m.d, k: m.k }, c);
        return;
      }
      case 'hit': {
        if (c.sys == null || limited(c, 'hit', 40)) return;
        const target = clients.get(Number(m.to));
        if (!target || target.sys !== c.sys || target.docked) return;
        const dmg = Math.max(0, Math.min(Number(m.dmg) || 0, 70));
        c.hits++;
        // the law: attacking a lawful pilot outside wild space makes you wanted
        if (SECURITY[c.sys] < 2 && !target.wanted && !c.wanted) {
          c.wanted = true;
          c.crimes++;
          toAll({ t: 'wanted', id: c.id, name: c.name, bounty: WANTED_BOUNTY, sys: c.sys });
          console.log(`wanted ${JSON.stringify(c.name)} for attacking ${JSON.stringify(target.name)} in system ${c.sys}`);
        }
        send(target, { t: 'hit', from: c.id, fromName: c.name, dmg });
        return;
      }
      case 'died': {
        if (c.sys == null) return;
        const killer = clients.get(Number(m.by));
        c.deaths++;
        if (killer && killer.account) {
          killer.kills++;
          q.pvp.run(killer.account.id);
          if (c.wanted) send(killer, { t: 'reward', cr: WANTED_BOUNTY, reason: 'wanted', victim: c.name });
          toAll({ t: 'killfeed', killer: killer.name, victim: c.name, sys: c.sys });
        }
        if (c.wanted) {
          c.wanted = false;
          toAll({ t: 'clear', id: c.id });
        }
        return;
      }
      // the pilot paid a fine, did Marta's errand or destroyed a pirate base: no longer wanted (0.2.55)
      case 'pardon': {
        if (limited(c, 'pardon', 1)) return;
        if (c.wanted) {
          c.wanted = false;
          toAll({ t: 'clear', id: c.id });
          console.log(`pardon ${JSON.stringify(c.name)}`);
        }
        return;
      }
      // shared pirates: the pilot whose game spawned them simulates them and sends their state to the room;
      // the others see copies, their hits go back to the owner, the owner reports the kill (and who earned it)
      case 'npc': {
        if (c.sys == null || limited(c, 'npc', 40) || !Array.isArray(m.l)) return;
        stateToRoom(c.sys, { t: 'npc', id: c.id, ts: stamp(m), l: m.l.slice(0, 16) }, c);
        return;
      }
      case 'npcfire': {
        if (c.sys == null || limited(c, 'npcfire', 40)) return;
        toRoom(c.sys, { t: 'npcfire', id: c.id, ts: stamp(m), n: Number(m.n), p: m.p, d: m.d }, c);
        return;
      }
      case 'npchit': {
        if (c.sys == null || limited(c, 'npchit', 30)) return;
        const owner = clients.get(Number(m.to));
        if (!owner || owner.sys !== c.sys) return;
        c.coop++;
        send(owner, { t: 'npchit', from: c.id, n: Number(m.n), dmg: Math.max(0, Math.min(Number(m.dmg) || 0, 70)) });
        return;
      }
      case 'bhit': {
        // a hit on a part of a pirate base: the other pilots in the system apply it to their copy of the base
        if (c.sys == null || limited(c, 'bhit', 30)) return;
        c.coop++;
        toRoom(c.sys, { t: 'bhit', id: c.id, i: Math.max(0, Math.min(Math.floor(Number(m.i) || 0), 15)), dmg: Math.max(0, Math.min(Number(m.dmg) || 0, 70)) }, c);
        return;
      }
      case 'phit': {
        if (c.sys == null || limited(c, 'phit', 40)) return;
        const target = clients.get(Number(m.to));
        if (!target || target.sys !== c.sys || target.docked) return;
        send(target, { t: 'phit', from: c.id, n: Number(m.n), dmg: Math.max(0, Math.min(Number(m.dmg) || 0, 80)) });
        return;
      }
      case 'npcdie': {
        if (c.sys == null || limited(c, 'npcdie', 10)) return;
        const assist = Array.isArray(m.assist) ? m.assist.slice(0, 8).map(Number) : [];
        toRoom(c.sys, { t: 'npcdie', id: c.id, n: Number(m.n), by: Number(m.by), assist,
          bounty: Math.max(0, Math.min(Math.floor(Number(m.bounty) || 0), 20000)), ace: String(m.ace || '').slice(0, 40) }, c);
        return;
      }
      case 'where': {
        // who flies where (for the galaxy map): system -> pilot names, without the asking pilot
        if (limited(c, 'where', 2)) return;
        const out = {};
        for (const x of clients.values()) if (x.account && x.sys != null && x !== c) (out[x.sys] ||= []).push(x.name);
        return send(c, { t: 'where', sys: out });
      }
      // a ready-made phrase (0.2.62): only its id, the games know the words; the pilots in the system get it
      case 'say': {
        const phrase = String(m.p || '');
        if (c.sys == null || !/^[a-z]{2,12}$/.test(phrase)) return;
        const now = Date.now();
        c.said = c.said.filter((t) => now - t < SAY_MS);
        if (c.said.length >= SAY_MAX) return;
        c.said.push(now);
        c.says++;
        toRoom(c.sys, { t: 'say', id: c.id, name: c.name, p: phrase }, c);
        return;
      }
      case 'distress': {
        const now = Date.now();
        if (c.sys == null || now - c.lastDistress < 60_000) return;
        c.lastDistress = now;
        toAll({ t: 'distress', id: c.id, name: c.name, sys: c.sys });
        return;
      }
      case 'trade': {
        if (limited(c, 'trade', 20)) return;
        const sys = Number(m.sys);
        const good = String(m.good || '').slice(0, 24);
        const n = Math.max(0, Math.min(Number(m.q) || 0, 1000));
        const stock = Math.max(1, Number(m.stock) || 50);
        if (!(sys in SECURITY) || !good || !n) return;
        c.trades++;
        const key = `${sys}:${good}`;
        let off = offNow(key);
        off += m.sell ? -RULES.k * n / (stock + n) : RULES.k * n / Math.max(stock - n, 1);
        off = Math.max(-RULES.maxOff, Math.min(RULES.maxOff, off));
        prices[key] = { off, t: Date.now() };
        toRoom(sys, { t: 'price', sys, good, off: Number(off.toFixed(4)) });
        return;
      }
      case 'save': {
        if (limited(c, 'save', 2)) return;
        const text = JSON.stringify(m.state || {});
        if (text.length > MAX_PROFILE) return send(c, { t: 'err', code: 'too_big' });
        const kills = Math.max(0, Math.floor(Number(m.kills) || 0));
        const profit = Math.max(0, Math.floor(Number(m.profit) || 0));
        q.save.run(text, kills, profit, Date.now(), c.account.id);
        return;
      }
      case 'top': return send(c, { t: 'top', ...top(), pilots: q.count.get().n, online: [...clients.values()].filter((x) => x.account).length });
      case 'rename': {
        const name = cleanName(m.name);
        if (name.length < 2) return send(c, { t: 'err', code: 'name_short' });
        const other = q.byName.get(name.toLowerCase());
        if (other && other.id !== c.account.id) return send(c, { t: 'err', code: 'name_taken' });
        q.rename.run(name, name.toLowerCase(), c.account.id);
        c.name = name;
        return send(c, { t: 'renamed', name });
      }
    }
  });

  ws.on('close', (code) => {
    leave(c);
    clients.delete(c.id);
    if (!c.account) return;
    const ms = Date.now() - c.since;
    console.log(`bye ${JSON.stringify(c.name)} after ${Math.round(ms / 1000)}s (${duration(ms)}) ${c.country || '?'} ${c.os}` +
      ` systems ${c.systems.join(',') || '-'}${c.hits ? ` pvp hits ${c.hits}` : ''}`);
    logSession({
      start: new Date(c.since).toISOString(), end: new Date().toISOString(), seconds: Math.round(ms / 1000),
      name: c.name, fresh: c.fresh, country: c.country || '??', countryName: c.countryName, visitor: c.visitor,
      os: c.os, version: c.version, systems: c.systems, ships: c.ships, maxOnline: c.maxOnline, hits: c.hits,
      kills: c.kills, deaths: c.deaths, crimes: c.crimes, trades: c.trades, coop: c.coop, says: c.says, code,
    });
  });
});

function hello(c, m) {
  const key = String(m.key || '');
  let acc = key ? q.byKey.get(key) : null;
  if (!acc) {
    const name = cleanName(m.name);
    if (name.length < 2) return send(c, { t: 'err', code: 'name_short' });
    if (q.byName.get(name.toLowerCase())) return send(c, { t: 'err', code: 'name_taken' });
    const newKey = crypto.randomBytes(24).toString('hex');
    const now = Date.now();
    q.create.run(name, name.toLowerCase(), newKey, now, now);
    acc = q.byKey.get(newKey);
    console.log(`new pilot ${JSON.stringify(name)} (${c.country || '?'})`);
    c.fresh = true;
  }
  signIn(c, m, acc);
}

function signIn(c, m, acc) {
  // one connection per account: an older one is dropped
  for (const other of clients.values()) {
    if (other !== c && other.account && other.account.id === acc.id) {
      other.replaced = true;
      other.ws.close(4000, 'replaced');
    }
  }
  c.account = acc;
  c.name = acc.name;
  c.os = platform(m.os, c.ua);
  c.version = String(m.v || '').slice(0, 16);
  const online = [...clients.values()].filter((x) => x.account).length;
  for (const x of clients.values()) if (x.account) x.maxOnline = Math.max(x.maxOnline, online);
  let profile = null;
  try { profile = acc.profile ? JSON.parse(acc.profile) : null; } catch { profile = null; }
  send(c, { t: 'welcome', id: c.id, name: acc.name, key: acc.key, profile, updated: acc.updated, latest, ...top() });
  console.log(`hello ${JSON.stringify(acc.name)} v=${c.version} os=${c.os} ${c.country || '?'} (${online} online)`);
}

setInterval(() => {
  const now = Date.now();
  for (const c of clients.values()) {
    if (now - c.seen > DEAD_MS) {
      console.log(`timeout ${JSON.stringify(c.name)} silent ${Math.round((now - c.seen) / 1000)}s`);
      c.ws.terminate();   // fires 'close': leave() tells the room, the session is logged
    } else if (c.ws.readyState === c.ws.OPEN) {
      c.ws.ping();
    }
  }
}, PING_MS);

console.log(`space relay on ws://${HOST}:${PORT}`);

// A bad link for tests: a WebSocket proxy in front of the relay that delays every message and now and then holds the
// queue (what TCP does when it loses a packet). The order is kept.
//   node tools/lag_proxy.js <listen port> <target ws url> <delay ms, one way> <jitter ms> <loss 0..1>
const path = require('path');
const { WebSocketServer, WebSocket } = require(path.join(__dirname, '../server/node_modules/ws'));
const [port, target, delay, jitter, loss] = [Number(process.argv[2]), process.argv[3], ...process.argv.slice(4, 7).map(Number)];

function pipe(to) {
  const queue = [];
  let last = 0;
  let timer = null;
  const pump = () => {
    timer = null;
    const now = performance.now();
    while (queue.length && queue[0][0] <= now) {
      const m = queue.shift()[1];
      if (to.readyState === WebSocket.OPEN) to.send(m);
    }
    if (queue.length) timer = setTimeout(pump, Math.max(1, queue[0][0] - now));
  };
  return (raw) => {
    let at = performance.now() + delay + Math.random() * jitter;
    if (Math.random() < loss) at += delay * 2 + 60;
    last = Math.max(last, at);
    queue.push([last, raw.toString()]);
    if (!timer) timer = setTimeout(pump, Math.max(1, last - performance.now()));
  };
}

new WebSocketServer({ port, host: '127.0.0.1' }).on('connection', (a) => {
  const b = new WebSocket(target);
  const up = pipe(b);
  const early = [];
  a.on('message', (m) => (b.readyState === WebSocket.OPEN ? up(m) : early.push(m)));
  b.on('open', () => early.splice(0).forEach(up));
  b.on('message', pipe(a));
  a.on('close', () => b.close());
  b.on('close', () => a.close());
  a.on('error', () => {});
  b.on('error', () => a.close());
});
console.log(`lag proxy :${port} -> ${target}, ${delay} ms + ${jitter} ms, loss ${loss}`);

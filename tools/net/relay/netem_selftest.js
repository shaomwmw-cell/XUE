'use strict';
// 弱网注入自测（零依赖）：自起带 NW_NETEM_ENABLE=1 的中转子进程，验证
// 延迟 / 丢包 / TCP 重传折算 / 动态改参 / 定向断链，以及默认关闭时控制台不可用。
// 运行：node netem_selftest.js
const { spawn } = require('child_process');
const http = require('http');
const path = require('path');
const { WS, sleep, opened } = require('./selftest.js');

const HOST = '127.0.0.1';
const PORT = 18790 + (process.pid % 400);
const PORT_PLAIN = PORT + 1;
let fails = 0;
function ck(ok, label) { console.log((ok ? 'PASS ' : 'FAIL ') + label); if (!ok) fails++; }

function request(method, port, url, body) {
  return new Promise((resolve, reject) => {
    const data = body === undefined ? null : Buffer.from(JSON.stringify(body));
    const req = http.request({ host: HOST, port, path: url, method,
      headers: data ? { 'Content-Type': 'application/json', 'Content-Length': data.length } : {} }, (r) => {
      let d = '';
      r.on('data', (c) => { d += c; });
      r.on('end', () => resolve({ code: r.statusCode, body: d, json: (() => { try { return JSON.parse(d); } catch (e) { return null; } })() }));
    });
    req.on('error', reject);
    if (data) req.write(data);
    req.end();
  });
}
const get = (url, port = PORT) => request('GET', port, url);
const post = (url, body) => request('POST', PORT, url, body);

function start(port, env) {
  const child = spawn(process.execPath, [path.join(__dirname, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(port) }, env || {}),
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  let log = '';
  child.stdout.on('data', (d) => { log += d; });
  child.stderr.on('data', (d) => { log += d; });
  return { child, log: () => log };
}
async function waitHealth(port, limit = 10000) {
  const t0 = Date.now();
  while (Date.now() - t0 < limit) {
    try { const r = await get('/health', port); if (r.code === 200) return r.json; } catch (e) { /* not up yet */ }
    await sleep(100);
  }
  throw new Error('relay not healthy on ' + port);
}

async function main() {
  const s = start(PORT, { NW_NETEM_ENABLE: '1', NW_LATENCY_MS: '150', NW_LOSS_PCT: '0' });
  try {
    const h0 = await waitHealth(PORT);
    ck(h0.netem && h0.netem.latency === 150 && h0.netem.loss === 0, '/health 暴露 netem 参数 latency=150');
    ck(h0.netem.stats.sent === 0, '初始统计为 0');

    const h = new WS(HOST, PORT); await opened(h);
    const tCreate = Date.now();
    h.send({ op: 'create', v: 18 });
    const created = await h.wait((m) => m.op === 'created', 3000, 'created');
    ck(Date.now() - tCreate < 300, '控制帧 created 不受延迟注入（<300ms）');
    const c = new WS(HOST, PORT); await opened(c);
    c.send({ op: 'join', code: created.code, v: 18 });
    await c.wait((m) => m.op === 'joined', 3000, 'joined');
    await h.wait((m) => m.op === 'members', 3000, 'members');

    // 1) 150ms 单程延迟
    const lat = [];
    for (let i = 0; i < 8; i++) h.send({ op: 'msg', d: ['lat', i, Date.now()] });
    const t1 = Date.now();
    while (Date.now() - t1 < 3000 && c.msgs.filter((m) => m.op === 'msg' && m.d && m.d[0] === 'lat').length < 8) await sleep(20);
    for (const m of c.msgs) if (m.op === 'msg' && m.d && m.d[0] === 'lat') lat.push(Date.now() - m.d[2]);
    ck(lat.length === 8, '150ms 注入下 8 条游戏帧全部到达');
    const avg = lat.reduce((a, b) => a + b, 0) / Math.max(1, lat.length);
    ck(avg >= 140 && avg < 420, '平均单程延迟 ' + Math.round(avg) + 'ms 落在 140~420ms');
    const h1 = (await get('/health')).json;
    ck(h1.netem.stats.delayed >= 8 && h1.netem.stats.bytes > 0, '延迟帧与字节数已统计');

    // 2) 3% 丢包（drop 模式）
    const r2 = await post('/debug/netem', { latency: 0, jitter: 0, loss: 3, mode: 'drop' });
    ck(r2.json && r2.json.netem.loss === 3, '/debug/netem 动态改参生效');
    for (let i = 0; i < 200; i++) h.send({ op: 'msg', d: ['drop', i] });
    const t2 = Date.now();
    while (Date.now() - t2 < 2000) await sleep(30);
    const got = c.msgs.filter((m) => m.op === 'msg' && m.d && m.d[0] === 'drop').length;
    const h2 = (await get('/health')).json;
    ck(h2.netem.stats.dropped > 0, '3% 丢包已注入 dropped=' + h2.netem.stats.dropped);
    ck(got === 200 - (h2.netem.stats.dropped - 0) || (got >= 185 && got <= 200),
      'drop 模式收到 ' + got + '/200（期望接近 97%）');

    // 3) 3% 丢包折算 TCP 重传：不丢消息，只增加延迟
    const before = h2.netem.stats.dropped;
    await post('/debug/netem', { loss: 3, mode: 'retransmit' });
    for (let i = 0; i < 100; i++) h.send({ op: 'msg', d: ['retx', i] });
    const t3 = Date.now();
    while (Date.now() - t3 < 2500) await sleep(30);
    const got3 = c.msgs.filter((m) => m.op === 'msg' && m.d && m.d[0] === 'retx').length;
    const h3 = (await get('/health')).json;
    ck(got3 === 100, 'retransmit 模式 100/100 消息最终到达（模拟 TCP 不丢包）');
    ck(h3.netem.stats.retransmitted > 0 && h3.netem.stats.dropped > before,
      '重传计数 retransmitted=' + h3.netem.stats.retransmitted);

    // 4) 定向断链：踢非房主，房间不解散
    await post('/debug/netem', { latency: 0, loss: 0 });
    const r4 = await post('/debug/netem', { dropId: 2 });
    ck(r4.json.dropped === 1, 'dropId=2 精确断开 1 个非房主连接');
    const left = await h.wait((m) => m.op === 'left' && m.id === 2, 3000, 'left');
    ck(left !== null && left.members.join(',') === '1', '房主收到 left id=2，房间仍在');
    const h4 = (await get('/health')).json;
    ck(h4.clients === 1 && h4.netem.stats.drops === 1, '断链统计 drops=1 且房间保留房主');
    const dbg = (await get('/debug/netem')).json;
    ck(dbg.rooms.length === 1 && dbg.rooms[0].members.join(',') === '1', '/debug/netem 房间概览正确');
    h.close(); c.close();
  } finally {
    s.child.kill('SIGTERM');
    await sleep(250);
    if (!s.child.killed) s.child.kill('SIGKILL');
  }

  // 5) 未开启注入时控制台关闭、行为与旧版一致
  const p = start(PORT_PLAIN, {});
  try {
    const hp = await waitHealth(PORT_PLAIN);
    ck(!hp.netem, '默认 /health 不含 netem 字段（线上行为不变）');
    const r = await get('/debug/netem', PORT_PLAIN);
    ck(r.code === 404, '默认 /debug/netem 返回 404');
  } finally {
    p.child.kill('SIGTERM');
    await sleep(200);
    if (!p.child.killed) p.child.kill('SIGKILL');
  }

  console.log('NETEM_FAILURES=' + fails);
  process.exit(fails > 0 ? 1 : 0);
}
main().catch((e) => { console.error('ERROR', e && e.stack || e); process.exit(1); });

'use strict';
// 夜班病历 · 回魂夜 — 异地联机中转服务（零依赖 Node.js，单端口 HTTP + WebSocket）
// 房主 create 得 6 位房间号，队友 join 房间号；之后 msg 在房间内广播（发往指定 to 则单发）。
// 所有设备都只「向外」连本服务，因此不需要同一 WiFi，也不用路由器端口映射。
//   GET / 或 /health  -> 运行状态 JSON
//   WS 任意路径（推荐 /ws）
// 房间协议（JSON 文本帧）：
//   客户端 -> 服务: {op:"create",v} / {op:"join",code,v} / {op:"msg",d,to?} / {op:"ping"} / {op:"close_room"}
//   服务 -> 客户端: {op:"created",code,id,members,host} / {op:"joined",code,id,members,host}
//                  {op:"members",members,joined} / {op:"msg",from,d} / {op:"left",id,members}
//                  {op:"host_left"} / {op:"err",msg} / {op:"pong",t}

const http = require('http');
const crypto = require('crypto');

const PORT = parseInt(process.env.PORT || '8080', 10);
const HOST = '0.0.0.0';
const MAX_PLAYERS = 4;
const MAX_FRAME = 262144;          // 单帧上限 256KB（快照 JSON 远小于此）
const PING_EVERY_MS = 20000;       // 服务端主动 ping，探测死连接
const DEAD_MS = 75000;             // 超过该时间无 pong 则断开
const GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
const STARTED = Date.now();

// ---- 弱网注入（仅测试用；NW_NETEM_ENABLE 未开启时行为与旧版完全一致）----
// NW_LATENCY_MS  单程附加延迟；NW_JITTER_MS 抖动上限；NW_LOSS_PCT 游戏数据帧丢弃百分比。
// NW_LOSS_MODE=drop 直接丢帧（严苛，检验游戏层快照/重传容错）；=retransmit 折算为 2 倍延迟（贴近 TCP 重传）。
// 只作用于 op:"msg" 的游戏数据帧，created/joined/members/left/err 等控制帧保持可靠。
const NETEM_ON = process.env.NW_NETEM_ENABLE === '1';
const NETEM = {
  latency: NETEM_ON ? parseInt(process.env.NW_LATENCY_MS || '0', 10) : 0,
  jitter: NETEM_ON ? parseInt(process.env.NW_JITTER_MS || '0', 10) : 0,
  loss: NETEM_ON ? parseFloat(process.env.NW_LOSS_PCT || '0') : 0,
  mode: (process.env.NW_LOSS_MODE === 'retransmit') ? 'retransmit' : 'drop',
};
const NSTAT = { sent: 0, dropped: 0, delayed: 0, retransmitted: 0, bytes: 0, drops: 0, lastDropAt: 0 };
const pendingTimers = new Set();

function netemDelay() {
  const j = NETEM.jitter > 0 ? Math.floor(Math.random() * (NETEM.jitter + 1)) : 0;
  return Math.max(0, NETEM.latency + j);
}
function netemDrop() {
  return NETEM.loss > 0 && Math.random() * 100 < NETEM.loss;
}

// code -> { code, peers: Map(id -> Conn), nextId, v, ch, ts }
const rooms = new Map();
const conns = new Set();

function encodeFrame(opcode, payload) {
  const len = payload.length;
  let header;
  if (len < 126) {
    header = Buffer.alloc(2);
    header[0] = 0x80 | opcode;
    header[1] = len;
  } else if (len < 65536) {
    header = Buffer.alloc(4);
    header[0] = 0x80 | opcode;
    header[1] = 126;
    header.writeUInt16BE(len, 2);
  } else {
    header = Buffer.alloc(10);
    header[0] = 0x80 | opcode;
    header[1] = 127;
    header.writeBigUInt64BE(BigInt(len), 2);
  }
  return Buffer.concat([header, payload]);
}

function membersOf(room) {
  return Array.from(room.peers.keys()).sort((a, b) => a - b);
}

function sendText(c, text, netem) {
  if (c.closed) return;
  if (netem && NETEM_ON) {
    NSTAT.sent++;
    NSTAT.bytes += text.length;
    if (netemDrop()) {
      NSTAT.dropped++;
      if (NETEM.mode === 'retransmit') {
        NSTAT.retransmitted++;
        const t = setTimeout(() => writeText(c, text), netemDelay() * 2 + 1);
        pendingTimers.add(t);
        return;
      }
      return; // drop 模式：直接丢弃该帧
    }
    const d = netemDelay();
    if (d > 0) {
      NSTAT.delayed++;
      const t = setTimeout(() => { pendingTimers.delete(t); writeText(c, text); }, d);
      pendingTimers.add(t);
      return;
    }
  }
  writeText(c, text);
}

function writeText(c, text) {
  if (c.closed) return;
  try {
    c.socket.write(encodeFrame(0x1, Buffer.from(text, 'utf8')));
  } catch (e) {
    c.destroy();
  }
}

function sendJson(c, obj) {
  sendText(c, JSON.stringify(obj));
}

function broadcast(room, obj, except) {
  const text = JSON.stringify(obj);
  for (const p of room.peers.values()) {
    if (p !== except) sendText(p, text);
  }
}

function leaveRoom(c) {
  const room = c.room;
  if (!room) return;
  c.room = null;
  if (!room.peers.has(c.id) || room.peers.get(c.id) !== c) return;
  room.peers.delete(c.id);
  if (c.isHost) {
    // 房主走了：通知所有人房间解散
    for (const p of room.peers.values()) {
      p.room = null;
      sendJson(p, { op: 'host_left' });
      try { p.close(4000, 'host left'); } catch (e) { /* ignore */ }
    }
    room.peers.clear();
    rooms.delete(room.code);
  } else {
    broadcast(room, { op: 'left', id: c.id, members: membersOf(room) }, c);
  }
}

function handleMessage(c, text) {
  let m;
  try { m = JSON.parse(text); } catch (e) { return; }
  if (!m || typeof m !== 'object') return;
  const op = String(m.op || '');
  if (op === 'ping') {
    sendJson(c, { op: 'pong', t: Date.now() });
    return;
  }
  if (op === 'create') {
    if (c.room) return;
    let code;
    do { code = String(100000 + crypto.randomInt(900000)); } while (rooms.has(code));
    c.id = 1;
    c.isHost = true;
    const room = { code, peers: new Map([[1, c]]), v: Number(m.v) || 0, ch: Number(m.ch) || 0, ts: Date.now() };
    c.room = room;
    rooms.set(code, room);
    sendJson(c, { op: 'created', code, id: 1, members: [1], host: 1 });
    return;
  }
  if (op === 'join') {
    if (c.room) return;
    const code = String(m.code || '').trim();
    const room = rooms.get(code);
    if (!room) { sendJson(c, { op: 'err', msg: '房间不存在或已过期' }); return; }
    if (room.peers.size >= MAX_PLAYERS) { sendJson(c, { op: 'err', msg: '房间已满（最多 4 人）' }); return; }
    const hv = room.v;
    const cv = Number(m.v) || 0;
    if (hv > 0 && cv > 0 && hv !== cv) {
      sendJson(c, { op: 'err', msg: '版本不一致（房主 ' + hv + ' / 你 ' + cv + '），请更新到同一版本' });
      return;
    }
    let id = 1;
    while (room.peers.has(id)) id++;
    if (id > 999) { sendJson(c, { op: 'err', msg: '房间人数已满' }); return; }
    c.id = id;
    c.isHost = false;
    c.room = room;
    room.peers.set(id, c);
    room.ts = Date.now();
    sendJson(c, { op: 'joined', code, id, members: membersOf(room), host: 1 });
    broadcast(room, { op: 'members', members: membersOf(room), joined: id }, c);
    return;
  }
  if (op === 'msg') {
    const room = c.room;
    if (!room) return;
    room.ts = Date.now();
    const out = JSON.stringify({ op: 'msg', from: c.id, d: m.d });
    const to = Number(m.to) || 0;
    if (to > 0) {
      const p = room.peers.get(to);
      if (p && p !== c) sendText(p, out, true);
    } else {
      for (const p of room.peers.values()) {
        if (p !== c) sendText(p, out, true);
      }
    }
    return;
  }
  if (op === 'close_room') {
    if (c.room && c.isHost) {
      const room = c.room;
      for (const p of room.peers.values()) {
        if (p === c) continue;
        p.room = null;
        sendJson(p, { op: 'host_left' });
        try { p.close(4000, 'host left'); } catch (e) { /* ignore */ }
      }
      room.peers.clear();
      rooms.delete(room.code);
      c.room = null;
    }
    return;
  }
}

function parseFrames(c) {
  let buf = c.buf;
  while (buf.length >= 2) {
    const b0 = buf[0];
    const b1 = buf[1];
    const fin = (b0 & 0x80) !== 0;
    const op = b0 & 0x0f;
    const masked = (b1 & 0x80) !== 0;
    let len = b1 & 0x7f;
    let off = 2;
    if (len === 126) {
      if (buf.length < 4) break;
      len = buf.readUInt16BE(2);
      off = 4;
    } else if (len === 127) {
      if (buf.length < 10) break;
      len = Number(buf.readBigUInt64BE(2));
      off = 10;
    }
    if (len > MAX_FRAME) { c.close(1009, 'too big'); return; }
    const maskLen = masked ? 4 : 0;
    if (buf.length < off + maskLen + len) break;
    let payload = buf.subarray(off + maskLen, off + maskLen + len);
    if (masked) {
      const mask = buf.subarray(off, off + 4);
      const out = Buffer.allocUnsafe(len);
      for (let i = 0; i < len; i++) out[i] = payload[i] ^ mask[i & 3];
      payload = out;
    } else {
      payload = Buffer.from(payload);
    }
    buf = buf.subarray(off + maskLen + len);

    if (op === 0x9) { // ping -> pong
      try { c.socket.write(encodeFrame(0xA, payload)); } catch (e) { c.destroy(); return; }
      continue;
    }
    if (op === 0xA) { // pong
      c.lastSeen = Date.now();
      continue;
    }
    if (op === 0x8) { // close
      c.close(1000, 'bye');
      return;
    }
    if (op === 0x1 || op === 0x2 || op === 0x0) {
      if (op !== 0x0) {
        c.fragOp = op;
        c.frags = [];
        c.fragLen = 0;
      } else if (c.fragOp === 0) {
        continue; // 没有起始帧的续帧，忽略
      }
      c.frags.push(payload);
      c.fragLen += payload.length;
      if (c.fragLen > MAX_FRAME) { c.close(1009, 'too big'); return; }
      if (fin) {
        const all = Buffer.concat(c.frags);
        const op0 = c.fragOp;
        c.frags = [];
        c.fragLen = 0;
        c.fragOp = 0;
        if (op0 === 0x1) handleMessage(c, all.toString('utf8'));
      }
    }
  }
  c.buf = buf;
}

class Conn {
  constructor(socket) {
    this.socket = socket;
    this.buf = Buffer.alloc(0);
    this.frags = [];
    this.fragLen = 0;
    this.fragOp = 0;
    this.room = null;
    this.id = 0;
    this.isHost = false;
    this.closed = false;
    this.lastSeen = Date.now();
    conns.add(this);
    socket.setNoDelay(true);
    socket.on('data', (d) => {
      if (this.closed) return;
      this.lastSeen = Date.now();
      this.buf = this.buf.length ? Buffer.concat([this.buf, d]) : d;
      try { parseFrames(this); } catch (e) { this.destroy(); }
    });
    socket.on('close', () => this.destroy());
    socket.on('error', () => this.destroy());
    socket.on('end', () => this.destroy());
  }

  sendRaw(text) { sendText(this, text); }

  close(code, reason) {
    if (this.closed) return;
    try {
      const body = Buffer.alloc(2);
      body.writeUInt16BE(code || 1000, 0);
      if (reason) this.socket.write(encodeFrame(0x8, Buffer.concat([body, Buffer.from(reason, 'utf8')])));
      else this.socket.write(encodeFrame(0x8, body));
    } catch (e) { /* ignore */ }
    this.socket.end();
    this.destroy();
  }

  destroy() {
    if (this.closed) return;
    this.closed = true;
    conns.delete(this);
    leaveRoom(this);
    try { this.socket.destroy(); } catch (e) { /* ignore */ }
  }
}

const server = http.createServer((req, res) => {
  const path = (req.url || '/').split('?')[0];
  if (path === '/' || path === '/health' || path === '/status') {
    let clients = 0;
    for (const r of rooms.values()) clients += r.peers.size;
    const bodyObj = {
      ok: true,
      service: 'nightward-relay',
      proto: 1,
      rooms: rooms.size,
      clients,
      connections: conns.size,
      uptime: Math.round((Date.now() - STARTED) / 1000),
    };
    if (NETEM_ON) { bodyObj.netem = Object.assign({}, NETEM, { stats: Object.assign({}, NSTAT) }); }
    const body = JSON.stringify(bodyObj);
    res.writeHead(200, {
      'Content-Type': 'application/json; charset=utf-8',
      'Cache-Control': 'no-store',
      'Access-Control-Allow-Origin': '*',
    });
    res.end(body);
    return;
  }
  // 测试专用控制台：只有 NW_NETEM_ENABLE=1 才开放，可动态改弱网参数或注入断链。
  if (NETEM_ON && path === '/debug/netem') {
    if (req.method === 'GET') {
      const overview = [];
      for (const r of rooms.values()) overview.push({ code: r.code, members: membersOf(r) });
      res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
      res.end(JSON.stringify({ ok: true, netem: NETEM, stats: NSTAT, rooms: overview }));
      return;
    }
    if (req.method === 'POST') {
      let raw = '';
      req.on('data', (d) => { raw += d; });
      req.on('end', () => {
        let cfg = {};
        try { cfg = JSON.parse(raw || '{}'); } catch (e) { cfg = {}; }
        for (const k of ['latency', 'jitter', 'loss']) {
          if (Number.isFinite(Number(cfg[k]))) NETEM[k] = Math.max(0, Number(cfg[k]));
        }
        if (cfg.mode === 'drop' || cfg.mode === 'retransmit') NETEM.mode = cfg.mode;
        let dropped = 0;
        if (cfg.dropAll) {
          for (const c of Array.from(conns)) { c.destroy(); dropped++; }
        } else if (cfg.dropId !== undefined) {
          const id = Number(cfg.dropId);
          // 只踢非房主：房主仍在、房间不解散，用于验证 30 秒席位保留与凭据重连。
          for (const c of Array.from(conns)) if (c.id === id && !c.isHost) { c.destroy(); dropped++; }
        }
        if (dropped) { NSTAT.drops += dropped; NSTAT.lastDropAt = Date.now(); }
        res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8' });
        res.end(JSON.stringify({ ok: true, netem: NETEM, stats: NSTAT, dropped }));
      });
      return;
    }
  }
  res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
  res.end('NightWard relay: connect with WebSocket, or GET /health');
});

server.on('upgrade', (req, socket) => {
  const key = req.headers['sec-websocket-key'];
  const upgrade = String(req.headers['upgrade'] || '').toLowerCase();
  if (!key || upgrade !== 'websocket') {
    socket.destroy();
    return;
  }
  const accept = crypto.createHash('sha1').update(key + GUID).digest('base64');
  socket.write(
    'HTTP/1.1 101 Switching Protocols\r\n' +
    'Upgrade: websocket\r\n' +
    'Connection: Upgrade\r\n' +
    'Sec-WebSocket-Accept: ' + accept + '\r\n' +
    '\r\n'
  );
  new Conn(socket);
});

server.on('clientError', (err, socket) => {
  try { socket.destroy(); } catch (e) { /* ignore */ }
});

setInterval(() => {
  const now = Date.now();
  for (const c of Array.from(conns)) {
    if (now - c.lastSeen > DEAD_MS) {
      c.destroy();
      continue;
    }
    try { c.socket.write(encodeFrame(0x9, Buffer.alloc(0))); } catch (e) { c.destroy(); }
  }
}, PING_EVERY_MS);

server.listen(PORT, HOST, () => {
  console.log('nightward-relay listening on ' + HOST + ':' + PORT);
});

process.on('SIGTERM', () => { server.close(() => process.exit(0)); });
process.on('SIGINT', () => { server.close(() => process.exit(0)); });

'use strict';
// 中转服务自测（零依赖，Node 直接跑）：node selftest.js [ws-host] [ws-port]
// 用原生 socket 手写 WebSocket 握手，验证 create / join / msg 广播 / 单发 / 离开 / 房主离开。
const net = require('net');
const crypto = require('crypto');

const HOST = process.argv[2] || '127.0.0.1';
const PORT = parseInt(process.argv[3] || '8790', 10);

class WS {
  constructor(host, port) {
    this.host = host || HOST;
    this.port = port || PORT;
    this.sock = net.connect(this.port, this.host);
    this.buf = Buffer.alloc(0);
    this.open = false;
    this.msgs = [];
    this.waiters = [];
    this.sock.on('data', (d) => {
      this.buf = Buffer.concat([this.buf, d]);
      if (!this.open) {
        const i = this.buf.indexOf('\r\n\r\n');
        if (i < 0) return;
        const head = this.buf.subarray(0, i).toString();
        this.buf = this.buf.subarray(i + 4);
        if (!/ 101 /.test(head.split('\r\n')[0])) { console.error('bad handshake', head); process.exit(1); }
        this.open = true;
        this.flush();
      }
      this.parse();
    });
  }
  handshake() {
    const key = crypto.randomBytes(16).toString('base64');
    this.sock.write(
      'GET /ws HTTP/1.1\r\nHost: ' + this.host + ':' + this.port + '\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n' +
      'Sec-WebSocket-Key: ' + key + '\r\nSec-WebSocket-Version: 13\r\n\r\n');
  }
  parse() {
    for (;;) {
      if (this.buf.length < 2) return;
      const op = this.buf[0] & 0x0f;
      let len = this.buf[1] & 0x7f;
      let off = 2;
      if (len === 126) { if (this.buf.length < 4) return; len = this.buf.readUInt16BE(2); off = 4; }
      else if (len === 127) { if (this.buf.length < 10) return; len = Number(this.buf.readBigUInt64BE(2)); off = 10; }
      if (this.buf.length < off + len) return;
      const payload = this.buf.subarray(off, off + len);
      this.buf = this.buf.subarray(off + len);
      if (op === 0x1) {
        const j = JSON.parse(payload.toString('utf8'));
        this.msgs.push(j);
        this.flush();
      } else if (op === 0x9) this.frame(0xA, payload);
    }
  }
  frame(op, payload) {
    const mask = crypto.randomBytes(4);
    let head;
    if (payload.length < 126) { head = Buffer.from([0x80 | op, 0x80 | payload.length]); }
    else if (payload.length < 65536) { head = Buffer.alloc(4); head[0] = 0x80 | op; head[1] = 0x80 | 126; head.writeUInt16BE(payload.length, 2); }
    else { head = Buffer.alloc(10); head[0] = 0x80 | op; head[1] = 0x80 | 127; head.writeBigUInt64BE(BigInt(payload.length), 2); }
    const body = Buffer.allocUnsafe(payload.length);
    for (let i = 0; i < payload.length; i++) body[i] = payload[i] ^ mask[i & 3];
    this.sock.write(Buffer.concat([head, mask, body]));
  }
  send(obj) { this.frame(0x1, Buffer.from(JSON.stringify(obj), 'utf8')); }
  flush() {
    for (let i = 0; i < this.waiters.length; i++) {
      const w = this.waiters[i];
      const hit = this.msgs.find(w.pred);
      if (hit) { this.waiters.splice(i, 1); i--; clearTimeout(w.timer); w.resolve(hit); }
    }
  }
  wait(pred, ms = 3000, label = '') {
    return new Promise((resolve, reject) => {
      const hit = this.msgs.find(pred);
      if (hit) return resolve(hit);
      const w = { pred, resolve };
      w.timer = setTimeout(() => { this.waiters = this.waiters.filter((x) => x !== w); reject(new Error('timeout waiting ' + label)); }, ms);
      this.waiters.push(w);
    });
  }
  close() { try { this.sock.destroy(); } catch (e) { /* ignore */ } }
}

let fails = 0;
function ck(ok, label) { console.log((ok ? 'PASS ' : 'FAIL ') + label); if (!ok) fails++; }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const opened = (ws) => new Promise((res) => { ws.handshake(); const t = setInterval(() => { if (ws.open) { clearInterval(t); res(); } }, 10); });

async function main() {
  const h = new WS(); await opened(h);
  h.send({ op: 'create', v: 18 });
  const created = await h.wait((m) => m.op === 'created', 3000, 'created');
  ck(/^\d{6}$/.test(created.code) && created.id === 1, 'create -> 6 位房间号 ' + created.code);

  h.send({ op: 'ping' });
  await h.wait((m) => m.op === 'pong', 2000, 'pong');
  ck(true, 'ping/pong');

  const c1 = new WS(); await opened(c1);
  c1.send({ op: 'join', code: created.code, v: 18 });
  const joined = await c1.wait((m) => m.op === 'joined', 3000, 'joined');
  ck(joined.id === 2 && joined.members.join(',') === '1,2', 'join -> id=2 members=1,2');
  const mem = await h.wait((m) => m.op === 'members' && m.joined === 2, 3000, 'members');
  ck(mem.members.join(',') === '1,2', '房主收到 members [1,2]');

  h.send({ op: 'msg', d: ['pose', 1, 2, 3] });
  const m1 = await c1.wait((m) => m.op === 'msg', 2000, 'msg');
  ck(m1.from === 1 && m1.d[0] === 'pose' && m1.d[1] === 1, '广播：客端收到房主 msg');
  c1.send({ op: 'msg', d: ['event', 'scare', 'hi'] });
  const m2 = await h.wait((m) => m.op === 'msg', 2000, 'msg2');
  ck(m2.from === 2 && m2.d[1] === 'scare', '广播：房主收到客端 msg');

  const c2 = new WS(); await opened(c2);
  c2.send({ op: 'join', code: created.code, v: 18 });
  const j2 = await c2.wait((m) => m.op === 'joined', 3000, 'joined2');
  ck(j2.id === 3 && j2.members.join(',') === '1,2,3', '第三人 join -> id=3');
  c2.send({ op: 'msg', to: 2, d: ['state', 1, { a: 1 }] });
  const s2 = await c1.wait((m) => m.op === 'msg' && m.from === 3, 2000, 'direct');
  ck(s2.d[0] === 'state', '单发 to=2：客 2 收到');
  await sleep(150);
  ck(!h.msgs.some((m) => m.op === 'msg' && m.from === 3), '单发 to=2：房主收不到');

  c1.close();
  const left = await h.wait((m) => m.op === 'left', 3000, 'left');
  ck(left.id === 2 && left.members.join(',') === '1,3', '离开广播 left id=2 members=1,3');

  const bad = new WS(); await opened(bad);
  bad.send({ op: 'join', code: '000000', v: 18 });
  const err = await bad.wait((m) => m.op === 'err', 2000, 'err');
  ck(err.msg.indexOf('不存在') >= 0, '错误房间号 -> err ' + err.msg);
  bad.close();

  const old = new WS(); await opened(old);
  old.send({ op: 'join', code: created.code, v: 17 });
  const err2 = await old.wait((m) => m.op === 'err', 2000, 'err-ver');
  ck(err2.msg.indexOf('版本不一致') >= 0, '版本不一致被拒');
  old.close();

  // 房主离开 -> 剩余成员收到 host_left
  h.close();
  await c2.wait((m) => m.op === 'host_left', 3000, 'host_left');
  ck(true, '房主离开 -> 客端收到 host_left');
  c2.close();

  console.log('FAILURES=' + fails);
  process.exit(fails > 0 ? 1 : 0);
}

if (require.main === module) main().catch((e) => { console.error('ERROR', e); process.exit(1); });
module.exports = { WS, ck, sleep, opened, getFails: () => fails };

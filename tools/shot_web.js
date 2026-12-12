// Loads the web build in headless Chrome via the DevTools protocol, waits, then
// captures a screenshot and prints console output.  usage:
//   node tools/shot_web.js <url> <out.png> [waitMs] [width] [height]
const { spawn } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');

const url = process.argv[2];
const out = process.argv[3];
const waitMs = Number(process.argv[4] || 12000);
const width = Number(process.argv[5] || 1024);
const height = Number(process.argv[6] || 576);
const tapX = process.argv[7] !== undefined ? Number(process.argv[7]) : null;
const tapY = process.argv[8] !== undefined ? Number(process.argv[8]) : null;
const taps = [];
for (let i = 7; i + 1 < process.argv.length; i += 2) {
  taps.push({ x: Number(process.argv[i]), y: Number(process.argv[i + 1]) });
}

const CHROME = 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const PORT = 9333;
const profile = path.join(os.tmpdir(), 'velvet-chrome-' + Date.now());

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function getJson(pathname) {
  for (let i = 0; i < 60; i++) {
    try {
      const res = await fetch(`http://127.0.0.1:${PORT}${pathname}`);
      if (res.ok) return await res.json();
    } catch (e) { /* not up yet */ }
    await sleep(250);
  }
  throw new Error('devtools endpoint not reachable');
}

class CDP {
  constructor(ws) {
    this.ws = ws;
    this.id = 0;
    this.pending = new Map();
    this.events = [];
    ws.addEventListener('message', (ev) => {
      const msg = JSON.parse(ev.data);
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        msg.error ? reject(new Error(JSON.stringify(msg.error))) : resolve(msg.result);
      } else if (msg.method) {
        this.events.push(msg);
      }
    });
  }
  send(method, params = {}, sessionId) {
    const id = ++this.id;
    const payload = { id, method, params };
    if (sessionId) payload.sessionId = sessionId;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify(payload));
      setTimeout(() => {
        if (this.pending.has(id)) {
          this.pending.delete(id);
          reject(new Error('timeout ' + method));
        }
      }, 30000);
    });
  }
}

(async () => {
  const chrome = spawn(CHROME, [
    '--headless=new',
    '--no-first-run',
    '--no-default-browser-check',
    `--remote-debugging-port=${PORT}`,
    `--user-data-dir=${profile}`,
    '--enable-unsafe-swiftshader',
    '--use-angle=swiftshader',
    '--hide-scrollbars',
    '--autoplay-policy=no-user-gesture-required',
    `--window-size=${width},${height}`,
    'about:blank',
  ], { stdio: 'ignore' });

  try {
    const version = await getJson('/json/version');
    const ws = new WebSocket(version.webSocketDebuggerUrl);
    await new Promise((resolve, reject) => {
      ws.addEventListener('open', resolve);
      ws.addEventListener('error', reject);
    });
    const cdp = new CDP(ws);

    const { targetId } = await cdp.send('Target.createTarget', { url: 'about:blank' });
    const { sessionId } = await cdp.send('Target.attachToTarget', { targetId, flatten: true });
    await cdp.send('Page.enable', {}, sessionId);
    await cdp.send('Runtime.enable', {}, sessionId);
    await cdp.send('Log.enable', {}, sessionId);
    await cdp.send('Emulation.setDeviceMetricsOverride',
      { width, height, deviceScaleFactor: 1, mobile: false }, sessionId);
    await cdp.send('Page.navigate', { url }, sessionId);

    await sleep(waitMs);

    if (taps.length > 0) {
      for (const t of taps) {
        try {
          const touchPoint = { x: t.x, y: t.y, radiusX: 8, radiusY: 8, force: 1, id: 1 };
          await cdp.send('Input.dispatchTouchEvent',
            { type: 'touchStart', touchPoints: [touchPoint] }, sessionId);
          await sleep(90);
          await cdp.send('Input.dispatchTouchEvent',
            { type: 'touchEnd', touchPoints: [] }, sessionId);
          console.log(`tapped ${t.x},${t.y}`);
        } catch (err) {
          console.error(`tap ${t.x},${t.y} failed:`, err.message);
        }
        await sleep(3000);
      }
    }

    let shotOk = false;
    for (let attempt = 0; attempt < 3 && !shotOk; attempt++) {
      try {
        const { data } = await cdp.send('Page.captureScreenshot',
          { format: 'png', fromSurface: true }, sessionId);
        fs.writeFileSync(out, Buffer.from(data, 'base64'));
        shotOk = true;
      } catch (err) {
        console.error(`screenshot attempt ${attempt + 1} failed:`, err.message);
        await sleep(1200);
      }
    }

    const logs = cdp.events
      .filter((e) => e.method === 'Runtime.consoleAPICalled' || e.method === 'Log.entryAdded')
      .map((e) => {
        if (e.method === 'Runtime.consoleAPICalled') {
          return `[console.${e.params.type}] ` + e.params.args.map((a) => a.value ?? a.description ?? '').join(' ');
        }
        return `[log.${e.params.entry.level}] ${e.params.entry.text}`;
      });
    console.log(logs.filter((l) => !l.includes('GPU stall')).slice(-40).join('\n'));
    if (!shotOk) process.exitCode = 1;
    else console.log(`saved ${out} (${width}x${height}) after ${waitMs}ms`);
    ws.close();
  } catch (err) {
    console.error('failed:', err.message);
    process.exitCode = 1;
  } finally {
    chrome.kill();
  }
})();

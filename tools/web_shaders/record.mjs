// 用無頭 Chrome 把網頁版整個遊戲走一遍，記下每一個編過的著色器（原始碼、在哪個場景第一次用到）。
//   node tools/web_shaders/record.mjs <網址> <輸出.json> <專案資料夾> [--short]
// --short：只走「開機 → 標題 → 開場劇情 → 農莊 → 世界地圖」（record.sh 用它在畫質「中」再錄一次：
// 選關地圖在中、低畫質會把擺設合成「調色盤」，那幾個著色器只有中、低才用到）
// 由 record.sh 呼叫（它會先匯出一份掛了 rec_nav.gd 的網頁版、開好本機伺服器）。
// 走的路線：開機 → 標題 → 開場劇情 → 農莊 → 世界地圖 → 每一章「開場劇情 → 每一關 → 結尾劇情」→ 最後的結局。
// 關卡清單從 levels/<章>/chapter.gd 讀，劇情場景從 levels/ice/story/ 找，加了新關卡不用改這裡。
// 不開視窗、靜音、用獨立的 Chrome 設定檔，不會動到使用者自己的 Chrome。
import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const [url, out, root, mode] = process.argv.slice(2);
const SHORT = mode === '--short';
if (!url || !out || !root) {
  console.error('用法：node record.mjs <網址> <輸出.json> <專案資料夾>');
  process.exit(1);
}
const CHROME = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const CHAPTERS = ['ice', 'forest', 'liuchiyu', 'fort', 'heaven'];   // 遊戲裡的順序
const STORY = 'res://levels/ice/story/';

// ───── 路線 ─────
function stagesOf(ch) {
  const f = join(root, 'levels', ch, 'chapter.gd');
  if (!existsSync(f)) {
    return [];
  }
  const src = readFileSync(f, 'utf8');
  const body = src.slice(src.indexOf('const STAGES'));
  const list = [...body.matchAll(/"scene":\s*"([^"]+)"/g)].map((m) => `res://levels/${ch}/${m[1]}`);
  return [...new Set(list)];
}
const resExists = (p) => existsSync(join(root, p.replace('res://', '')));
const steps = [
  ['until', 'RSCENE res://scenes/level_select.tscn', 90],
  ['until', 'RWARM off', 60],
  ['wait', 3],
  ['key', 'Space'],                                     // 標題畫面 → 開場劇情
  ['until', 'RSCENE res://scenes/intro.tscn', 20],
  ['spamUntil', 'Space', 1.2, 'RSCENE res://scenes/level_select.tscn', 240],   // 一句一句看完
  ['wait', 8],
  ['key', 'KeyM'], ['wait', 5], ['key', 'Escape'], ['wait', 3],
];
for (const ch of SHORT ? [] : CHAPTERS) {
  const op = `${STORY}${ch}_opening.tscn`;
  if (resExists(op)) {
    steps.push(['go', op], ['spamUntil', 'Space', 1.5, 'RSCENE res://levels/', 120], ['wait', 4]);
  }
  for (const st of stagesOf(ch)) {
    steps.push(['go', st], ['until', `RSCENE ${st}`, 30], ['until', 'RWARM off', 40], ['wait', 4]);
  }
  const ed = `${STORY}${ch}_ending.tscn`;
  if (resExists(ed)) {
    steps.push(['go', ed], ['spamUntil', 'Space', 1.5, 'RSCENE res://scenes/level_select.tscn', 120], ['wait', 3]);
  }
  steps.push(['go', 'res://scenes/level_select.tscn'], ['wait', 6]);
}
const ending = 'res://levels/heaven/ending/ending.tscn';
if (!SHORT && resExists(ending)) {
  steps.push(['go', ending], ['spamUntil', 'Space', 1.5, 'RSCENE res://scenes/level_select.tscn', 180], ['wait', 4]);
}
if (SHORT) {
  steps.push(['key', 'KeyM'], ['wait', 10], ['key', 'Escape'], ['wait', 6]);   // 世界地圖：主題島全部蓋好、合成調色盤
} else {
  steps.push(['go', 'res://scenes/level_select.tscn'], ['wait', 8]);
}

// ───── 錄著色器（在遊戲的網頁載入之前裝好）─────
const REC = `(function () {
  const P = WebGL2RenderingContext.prototype;
  const srcOf = new WeakMap(); const typeOf = new WeakMap(); const att = new WeakMap();
  window.__progs = [];
  const cs = P.createShader; P.createShader = function (t) { const sh = cs.call(this, t); if (sh) typeOf.set(sh, t === this.VERTEX_SHADER ? 0 : 1); return sh; };
  const ss = P.shaderSource; P.shaderSource = function (sh, src) { srcOf.set(sh, src); return ss.call(this, sh, src); };
  const as = P.attachShader; P.attachShader = function (pr, sh) { if (!att.has(pr)) att.set(pr, []); att.get(pr).push(sh); return as.call(this, pr, sh); };
  const tf = P.transformFeedbackVaryings; P.transformFeedbackVaryings = function (pr, v, m) { pr.__tf = [Array.from(v), m]; return tf.call(this, pr, v, m); };
  const lp = P.linkProgram; P.linkProgram = function (pr) {
    const sh = att.get(pr) || [];
    window.__progs.push({ t: Math.round(performance.now()), g: window.__fbScene || '', srcs: sh.map((x) => srcOf.get(x)), types: sh.map((x) => typeOf.get(x)), tf: pr.__tf || null });
    return lp.call(this, pr);
  };
})();`;

// ───── Chrome ─────
const port = 9300 + Math.floor(Math.random() * 600);
const profile = mkdtempSync(join(tmpdir(), 'fb-rec-'));
const chrome = spawn(CHROME, ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`,
  '--window-size=1280,800', '--use-angle=metal', '--enable-gpu', '--ignore-gpu-blocklist', '--no-first-run',
  '--no-default-browser-check', '--disable-background-timer-throttling', '--disable-renderer-backgrounding',
  '--mute-audio', 'about:blank'], { stdio: 'ignore' });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ws;
let id = 0;
const pending = new Map();
const lines = [];
for (let i = 0; i < 80 && !ws; i++) {
  try {
    const list = await (await fetch(`http://127.0.0.1:${port}/json`)).json();
    const page = list.find((t) => t.type === 'page');
    if (page) {
      ws = new WebSocket(page.webSocketDebuggerUrl);
      break;
    }
  } catch {}
  await sleep(250);
}
if (!ws) {
  console.error('連不上無頭 Chrome');
  process.exit(1);
}
// open 可能早就發生了（不能先 sleep 再等 open，會永遠等不到）
if (ws.readyState !== WebSocket.OPEN) {
  await new Promise((r) => ws.addEventListener('open', r));
}
ws.addEventListener('message', (m) => {
  const d = JSON.parse(m.data);
  if (d.id && pending.has(d.id)) {
    pending.get(d.id)(d);
    pending.delete(d.id);
  } else if (d.method === 'Runtime.consoleAPICalled') {
    const txt = d.params.args.map((a) => a.value ?? a.description ?? '').join(' ');
    lines.push(txt);
    if (/^R(SCENE|GO)/.test(txt)) {
      console.log(txt);
    }
  } else if (d.method === 'Runtime.exceptionThrown') {
    console.log('網頁錯誤：', d.params.exceptionDetails?.exception?.description || d.params.exceptionDetails?.text);
  }
});
const send = (method, params = {}) => new Promise((r) => {
  const i = ++id;
  pending.set(i, r);
  ws.send(JSON.stringify({ id: i, method, params }));
});
const KEYS = { Space: [' ', 32], Enter: ['Enter', 13], Escape: ['Escape', 27], KeyM: ['m', 77] };
async function press(code) {
  const [key, vk] = KEYS[code];
  await send('Input.dispatchKeyEvent', { type: 'keyDown', key, code, windowsVirtualKeyCode: vk, text: key.length === 1 ? key : undefined });
  await sleep(60);
  await send('Input.dispatchKeyEvent', { type: 'keyUp', key, code, windowsVirtualKeyCode: vk });
}
// 從現在起等到 console 出現 txt（mark：從第幾行開始找）
async function until(txt, sec, mark = lines.length) {
  const end = Date.now() + sec * 1000;
  while (Date.now() < end) {
    if (lines.slice(mark).some((l) => l.includes(txt))) {
      return true;
    }
    await sleep(250);
  }
  console.log(`（等不到「${txt}」，繼續）`);
  return false;
}

await send('Runtime.enable');
await send('Page.enable');
await send('Page.addScriptToEvaluateOnNewDocument', { source: REC });
await send('Page.navigate', { url });
let mark = 0;
for (const [k, a, b, c, d] of steps) {
  if (k === 'wait') {
    await sleep(a * 1000);
  } else if (k === 'key') {
    await press(a);
  } else if (k === 'go') {
    mark = lines.length;
    await send('Runtime.evaluate', { expression: 'window.__fbGo = ' + JSON.stringify(a) });
    continue;
  } else if (k === 'until') {
    await until(a, b, mark);
  } else if (k === 'spamUntil') {
    const end = Date.now() + d * 1000;
    const m0 = lines.length;
    while (Date.now() < end && !lines.slice(m0).some((l) => l.includes(c))) {
      await press(a);
      await sleep(b * 1000);
    }
  }
  mark = lines.length;
}
// 拿回來：原始碼加起來上百 MB，一次傳會卡死。先在網頁裡把重複的原始碼合併，再分批拿
const ev = async (expression) => {
  const r = await send('Runtime.evaluate', { expression, returnByValue: true });
  if (r.result.exceptionDetails) {
    throw new Error(JSON.stringify(r.result.exceptionDetails).slice(0, 300));
  }
  return r.result.result.value;
};
console.log(await ev(`(function () {
  const ids = new Map(); const srcs = []; const P = [];
  for (const p of window.__progs) {
    const s = p.srcs.map((x) => { let i = ids.get(x); if (i === undefined) { i = srcs.length; ids.set(x, i); srcs.push(x); } return i; });
    P.push({ t: p.t, g: p.g, s, types: p.types, tf: p.tf });
  }
  window.__pull = { srcs, P };
  return '錄到 ' + P.length + ' 個 program、' + srcs.length + ' 個不同的著色器';
})()`));
const P = JSON.parse(await ev('JSON.stringify(window.__pull.P)'));
const nS = await ev('window.__pull.srcs.length');
const srcs = [];
for (let i = 0; i < nS; i += 100) {
  srcs.push(...JSON.parse(await ev(`JSON.stringify(window.__pull.srcs.slice(${i}, ${i + 100}))`)));
}
const progs = P.map((p) => ({ t: p.t, g: p.g, srcs: p.s.map((i) => srcs[i]), types: p.types, tf: p.tf }));
writeFileSync(out, JSON.stringify({ progs }));
console.log(`→ ${out}`);
ws.close();
chrome.kill('SIGKILL');
await sleep(500);
rmSync(profile, { recursive: true, force: true });
process.exit(0);

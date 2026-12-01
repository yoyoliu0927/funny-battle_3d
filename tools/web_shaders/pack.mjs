// 把錄到的著色器（record.mjs 的輸出，可以好幾個檔）打包成 assets/web/shader_pack.tres。
//   node tools/web_shaders/pack.mjs <輸出.tres> <錄音1.json> [錄音2.json ...]
// 格式見 assets/web/loading_shell.html 的 fbShaders：gzip 過的 JSON，再 base64 放進一個 Resource 的 metadata。
//   L：所有原始碼「行」的大陣列（重複的段落只存一次）
//   S：每個著色器＝L 裡的哪幾段（[開始, 幾行, 開始, 幾行, …]）
//   H：每個著色器的 [雜湊, 0 頂點／1 片段]（雜湊跟 loading_shell.html 的 hashStr 一樣）
//   P：每個 program 的 [著色器, 著色器（照遊戲 attachShader 的順序）, transform feedback（T 的第幾個，-1 沒有）, 場景（G 的第幾個）]，照遊戲第一次用到的順序
//   T：transform feedback 設定；G：場景路徑
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { gzipSync, gunzipSync } from 'node:zlib';

const [out, ...inputs] = process.argv.slice(2);
if (!out || !inputs.length) {
  console.error('用法：node pack.mjs <輸出.tres> <錄音.json> [...]');
  process.exit(1);
}

function hashStr(s) {
  let a = 2166136261;
  let b = 5381;
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    a = Math.imul(a ^ c, 16777619);
    b = (Math.imul(b, 33) + c) | 0;
  }
  return (a >>> 0).toString(36) + '.' + (b >>> 0).toString(36) + '.' + s.length;
}

const L = [];
const where = new Map();      // 行 → 在 L 的位置（最後 32 個）
const S = [];
const H = [];
const shaderIdx = new Map();  // 雜湊 → S 的第幾個
const T = [];
const tfIdx = new Map();
const G = [];
const P = [];
const seen = new Set();

function addLines(lines) {
  for (const l of lines) {
    let w = where.get(l);
    if (!w) {
      w = [];
      where.set(l, w);
    }
    w.push(L.length);
    if (w.length > 32) {
      w.shift();
    }
    L.push(l);
  }
}

// 一個著色器拆成「L 裡的哪幾段」：先找能接著上一段的、再找最長的；找不到的行加到 L 後面
function encode(src) {
  const a = src.split('\n');
  const ops = [];
  let i = 0;
  let lastEnd = -1;
  while (i < a.length) {
    let bestPos = -1;
    let bestLen = 0;
    const cands = [];
    if (lastEnd >= 0 && lastEnd < L.length && L[lastEnd] === a[i]) {
      cands.push(lastEnd);
    }
    for (const c of where.get(a[i]) || []) {
      cands.push(c);
    }
    for (const c of cands) {
      let m = 0;
      while (i + m < a.length && c + m < L.length && L[c + m] === a[i + m]) {
        m++;
      }
      if (m > bestLen) {
        bestLen = m;
        bestPos = c;
      }
    }
    if (bestLen === 0) {
      // 找不到：這一行和後面也找不到的行一起加到 L
      let j = i;
      while (j < a.length && (j === i || !where.has(a[j]))) {
        j++;
      }
      bestPos = L.length;
      bestLen = j - i;
      addLines(a.slice(i, j));
    }
    const n = ops.length;
    if (n && ops[n - 2] + ops[n - 1] === bestPos) {
      ops[n - 1] += bestLen;
    } else {
      ops.push(bestPos, bestLen);
    }
    i += bestLen;
    lastEnd = bestPos + bestLen;
  }
  return ops;
}

// 頂點(0)還是片段(1)：錄的時候有記就用記的；沒記就猜（寫 gl_Position 的是頂點；
// 粒子的 transform feedback 頂點著色器不寫 gl_Position，但有 //tfb: 標記）
function guessType(src, other) {
  if (/\bgl_Position\b/.test(src)) {
    return 0;
  }
  if (/\bgl_Position\b/.test(other)) {
    return 1;
  }
  return src.includes('//tfb:') ? 0 : 1;
}

function shader(src, type) {
  const h = hashStr(src);
  let i = shaderIdx.get(h);
  if (i === undefined) {
    i = S.length;
    shaderIdx.set(h, i);
    S.push(encode(src));
    H.push([h, type]);
  }
  return i;
}

let total = 0;
for (const f of inputs) {
  const d = JSON.parse(readFileSync(f, 'utf8'));
  for (const p of d.progs) {
    total++;
    if (!p.srcs || p.srcs.length !== 2 || p.srcs.some((s) => typeof s !== 'string')) {
      continue;
    }
    const hs = p.srcs.map(hashStr);
    const key = hs.join('|') + '|' + (p.tf ? JSON.stringify(p.tf) : '');
    if (seen.has(key)) {
      continue;
    }
    seen.add(key);
    // 照遊戲 attachShader 的順序（Godot 先放片段、再放頂點）
    const types = p.types || [guessType(p.srcs[0], p.srcs[1]), guessType(p.srcs[1], p.srcs[0])];
    const si = p.srcs.map((src, k) => shader(src, types[k]));
    if (H[si[0]][1] === H[si[1]][1]) {
      console.warn('兩個都是同一種著色器？略過一個 program');
      continue;
    }
    let ti = -1;
    if (p.tf) {
      const k = JSON.stringify(p.tf);
      ti = tfIdx.get(k);
      if (ti === undefined) {
        ti = T.length;
        tfIdx.set(k, ti);
        T.push(p.tf);
      }
    }
    let gi = G.indexOf(p.g || '');
    if (gi < 0) {
      gi = G.length;
      G.push(p.g || '');
    }
    P.push([si[0], si[1], ti, gi]);
  }
}

const json = JSON.stringify({ v: 1, L, S, H, P, T, G });
const gz = gzipSync(Buffer.from(json), { level: 9 });

// 驗算：每個著色器都還原得回來、雜湊對得上
const back = JSON.parse(gunzipSync(gz).toString());
for (let i = 0; i < back.S.length; i++) {
  const r = back.S[i];
  let lines = [];
  for (let k = 0; k < r.length; k += 2) {
    lines = lines.concat(back.L.slice(r[k], r[k] + r[k + 1]));
  }
  if (hashStr(lines.join('\n')) !== back.H[i][0]) {
    console.error('還原失敗：第', i, '個著色器');
    process.exit(1);
  }
}

const b64 = gz.toString('base64');
writeFileSync(out, `[gd_resource type="Resource" format=3]\n\n[resource]\nmetadata/pack = "${b64}"\n`);
// 同一份也寫進網頁的載入外殼（同一個資料夾的 loading_shell.html 的 FB_PACK）：網頁一打開就能先解、
// 遊戲一建好 WebGL 就開始在背景編（不用等遊戲開機跑到一半才交過來）
const shell = join(dirname(out), 'loading_shell.html');
if (existsSync(shell)) {
  const html = readFileSync(shell, 'utf8');
  const re = /\/\*FB_PACK\*\/'[^']*';\/\*FB_PACK_END\*\//;
  if (re.test(html)) {
    writeFileSync(shell, html.replace(re, () => `/*FB_PACK*/'${b64}';/*FB_PACK_END*/`));
    console.log(`→ ${shell}（FB_PACK）`);
  } else {
    console.warn(`${shell} 裡找不到 FB_PACK，網頁外殼沒有更新`);
  }
}
console.log(`錄到 ${total} 次、不重複的 program ${P.length} 個、著色器 ${S.length} 個、場景 ${G.length} 個；`
  + `JSON ${(json.length / 1e6).toFixed(1)} MB → gzip ${(gz.length / 1024).toFixed(0)} KB → ${out}`);

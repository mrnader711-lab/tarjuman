// ترجمان: reads English game subtitles from the camera and shows them in Arabic.
// Pipeline: camera frame -> crop the pink box -> keep bright subtitle pixels -> Tesseract OCR (on device)
// -> wait until the line is stable -> simplify slang -> Google translate (MyMemory as backup) -> big Arabic text.
{
const $ = id => document.getElementById(id);
const store = {
  get(k, d) { try { const v = localStorage.getItem(k); return v ? JSON.parse(v) : d } catch (e) { return d } },
  set(k, v) { try { localStorage.setItem(k, JSON.stringify(v)) } catch (e) {} }
};

/* ---------- settings ---------- */
const COLORS = ['#ffffff', '#ffe066', '#19e3c6', '#ff8fc1', '#9fd0ff'];
const S = Object.assign({ size: 30, color: '#ffffff', bg: 80, showEn: false, slang: true, subColor: 'white', th: 0, speed: 700,
  box: { x: .05, y: .55, w: .9, h: .22 } }, store.get('trj-set', {}));
const save = () => store.set('trj-set', S);
const applyLook = () => {
  const r = document.documentElement.style;
  r.setProperty('--subSize', S.size + 'px');
  r.setProperty('--subColor', S.color);
  r.setProperty('--subBg', S.bg / 100);
  $('en').hidden = !S.showEn;
  $('sizeOut').textContent = S.size; $('bgOut').textContent = S.bg + '%';
  $('thOut').textContent = S.th > 0 ? '+' + S.th : S.th;
};
$('colors').innerHTML = COLORS.map(c => `<button type="button" class="sw" data-c="${c}" style="background:${c}" aria-label="${c}" aria-pressed="false"></button>`).join('');
const markChips = () => {
  for (const b of $('colors').children) b.setAttribute('aria-pressed', b.dataset.c === S.color);
  for (const b of $('subColor').children) b.setAttribute('aria-pressed', b.dataset.v === S.subColor);
};
$('colors').onclick = e => { const c = e.target.dataset.c; if (c) { S.color = c; save(); markChips(); applyLook() } };
$('subColor').onclick = e => { const v = e.target.dataset.v; if (v) { S.subColor = v; save(); markChips() } };
$('size').value = S.size; $('bg').value = S.bg; $('th').value = S.th; $('speed').value = S.speed;
$('showEn').checked = S.showEn; $('slang').checked = S.slang;
for (const id of ['size', 'bg', 'th', 'speed']) $(id).addEventListener('input', () => { S[id] = +$(id).value; save(); applyLook() });
for (const id of ['showEn', 'slang']) $(id).addEventListener('change', () => { S[id] = $(id).checked; save(); applyLook() });
markChips(); applyLook();

/* ---------- slang -> plain English (word-for-word slang reads wrong in Arabic) ---------- */
const SLANG = [
  [/\b(i'?ve )?got eyes on (him|her|them|you|it|the target|the suspect)\b/gi, 'I can see $2'],
  [/\beyes on\b!?/gi, 'I see him!'], [/\bi got eyes\b/gi, 'I can see him'],
  [/\b(i'?ve )?got (a )?visual( on (him|her|them|it|the suspect))?\b/gi, 'I can see him'],
  [/\bno visual( on [\w ]+)?\b/gi, "I can't see him"], [/\blost visual\b/gi, 'I lost sight of him'],
  [/\b(move|haul) your ass\b/gi, 'hurry up'], [/\bget your ass (over )?here\b/gi, 'come here'],
  [/\bkick (his|her|your|their) ass\b/gi, 'beat $1'],
  [/\b(his|her|their|your|my) (sorry |dumb |fat )?ass(es)?\b/gi, (m, p) => ({ his: 'him', her: 'her', their: 'them', your: 'you', my: 'me' })[p.toLowerCase()]],
  [/\b(go )?suck (a|my) dick\b/gi, 'go to hell'], [/\bwhat the (fuck|hell|shit)\b/gi, 'what is this'],
  [/\bholy shit\b/gi, 'oh my god'], [/\bshit\b/gi, 'damn'], [/\bfuck(ing)? (off|you)\b/gi, 'get lost'],
  [/\bfucking\s*/gi, ''], [/\bfuck\b/gi, 'damn'], [/\bmotherfucker\b/gi, 'bastard'],
  [/\bfreeze!/gi, "don't move!"], [/\bpull (the car )?over\b/gi, 'stop the car on the side'],
  [/\bten[- ]four\b|\b10-4\b|\broger( that)?\b|\bcopy that\b/gi, 'understood'],
  [/\bbackup\b/gi, 'reinforcements'], [/\by'?all\b/gi, 'you all'], [/\bgonna\b/gi, 'going to'],
  [/\bwanna\b/gi, 'want to'], [/\bgotta\b/gi, 'have to'], [/\bain'?t\b/gi, 'is not'],
  [/\bcuz\b|\b'cause\b/gi, 'because'], [/\bdude\b|\bbro\b|\bhomie\b/gi, 'man'], [/\bcops\b/gi, 'police'],
  [/\bfeds\b/gi, 'federal agents'], [/\bwhat'?s up\b/gi, 'how are you'], [/\blet'?s (roll|bounce)\b/gi, "let's go"],
  [/\bnah\b/gi, 'no'], [/\b(yeah|yup|yep)\b/gi, 'yes']
];
const plain = s => { for (const [re, to] of SLANG) s = s.replace(re, to); return s.replace(/\s{2,}/g, ' ').trim() };

/* ---------- translation ---------- */
const cache = new Map();
async function gtx(text) {
  const u = 'https://translate.googleapis.com/translate_a/single?client=gtx&sl=en&tl=ar&dt=t&q=' + encodeURIComponent(text);
  const r = await fetch(u); if (!r.ok) throw new Error(r.status);
  const j = await r.json();
  return j[0].map(s => s && s[0] || '').join('').trim();
}
async function mymemory(text) {
  const r = await fetch('https://api.mymemory.translated.net/get?langpair=en|ar&q=' + encodeURIComponent(text));
  const j = await r.json(); return (j.responseData && j.responseData.translatedText || '').trim();
}
async function toArabic(text) {
  if (cache.has(text)) return cache.get(text);
  let ar = '';
  try { ar = await gtx(text) } catch (e) {}
  if (!ar) try { ar = await mymemory(text) } catch (e) {}
  if (!ar) throw new Error('translate');
  if (cache.size > 3000) cache.clear();
  cache.set(text, ar); return ar;
}

/* ---------- OCR text clean-up ---------- */
const SPEAKER = /^([A-Z][A-Za-z.'\- ]{0,24}?)\s*[:;]\s*(.+)$/;
function parse(lines) {
  const out = [];
  for (let raw of lines) {
    let t = raw.replace(/[|_~=<>{}\[\]\\@#$%^*+©®™¢£¥§¶•“”]/g, ' ').replace(/[‘’`]/g, "'").replace(/\s{2,}/g, ' ').trim();
    const letters = (t.match(/[A-Za-z]/g) || []).length;
    if (letters < 3 || letters / t.replace(/\s/g, '').length < .6) continue;
    const m = t.match(SPEAKER);
    if (m && m[1].split(' ').length <= 3) out.push({ who: m[1].trim(), text: m[2].trim() });
    else if (out.length) out[out.length - 1].text += ' ' + t;
    else out.push({ who: '', text: t });
  }
  return out.filter(u => u.text.length > 1);
}
const key = utts => utts.map(u => (u.who ? u.who + ': ' : '') + u.text).join(' ');
const norm = s => s.toLowerCase().replace(/[^a-z]/g, '');
function sim(a, b) {
  a = norm(a); b = norm(b);
  if (!a || !b) return 0; if (a === b) return 1;
  let prev = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    const cur = [i];
    for (let j = 1; j <= b.length; j++) cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
    prev = cur;
  }
  return 1 - prev[b.length] / Math.max(a.length, b.length);
}

/* ---------- log ---------- */
let LOG = store.get('trj-log', []);
const fmtTime = t => new Date(t).toLocaleTimeString('ar', { hour: 'numeric', minute: '2-digit' });
function logAdd(en, ar, replaceLast) {
  const item = { t: Date.now(), en, ar };
  if (replaceLast && LOG.length) LOG[LOG.length - 1] = item; else LOG.push(item);
  if (LOG.length > 800) LOG = LOG.slice(-800);
  store.set('trj-log', LOG);
}
function drawLog() {
  const ol = $('lines'); ol.textContent = '';
  const today = LOG.filter(x => new Date(x.t).toDateString() === new Date().toDateString());
  $('sum').textContent = LOG.length
    ? `اليوم: ${today.length} جملة` + (today.length ? ` من ${fmtTime(today[0].t)} إلى ${fmtTime(today[today.length - 1].t)}` : '') + ` · المجموع ${LOG.length}`
    : 'ما فيه حوارات للحين.';
  for (const x of LOG.slice().reverse().slice(0, 300)) {
    const li = document.createElement('li');
    const tm = document.createElement('time'); tm.textContent = fmtTime(x.t);
    const a = document.createElement('div'); a.textContent = x.ar;
    const e = document.createElement('div'); e.className = 'e'; e.textContent = x.en;
    li.append(tm, a, e); ol.append(li);
  }
}
const openLog = () => { drawLog(); $('log').showModal() };
$('openLog').onclick = openLog; $('openLog2').onclick = openLog;
$('clearLog').onclick = () => { LOG = []; store.set('trj-log', LOG); drawLog() };
$('copyLog').onclick = async () => {
  const txt = LOG.map(x => `[${fmtTime(x.t)}] ${x.ar}\n${x.en}`).join('\n\n');
  try { await navigator.clipboard.writeText(txt); $('copyLog').textContent = 'تم النسخ' } catch (e) { $('copyLog').textContent = 'ما قدرت أنسخ' }
  setTimeout(() => $('copyLog').textContent = 'نسخ الكل', 1500);
};

/* ---------- show subtitle ---------- */
function show(utts, arLines) {
  const p = $('ar'); p.textContent = ''; p.classList.remove('idle');
  utts.forEach((u, i) => {
    let ar = arLines[i] || '';
    if (i) p.append('\n');
    if (u.who) {
      const m = ar.match(/^([^:：]{1,30})[:：]\s*(.*)$/s);
      const s = document.createElement('span'); s.className = 'who';
      s.textContent = (m ? m[1].trim() : u.who) + ': ';
      p.append(s, m ? m[2] : ar);
    } else p.append(ar);
  });
  $('en').textContent = key(utts);
}

/* ---------- camera + box ---------- */
const video = $('cam'), stage = $('stage'), boxEl = $('box'), pill = $('pill');
let stream = null, worker = null, timer = null, paused = false, busy = false, wake = null;
const placeBox = () => {
  const b = S.box;
  Object.assign(boxEl.style, { left: b.x * 100 + '%', top: b.y * 100 + '%', width: b.w * 100 + '%', height: b.h * 100 + '%' });
};
placeBox();
{ // drag to move, corners to resize
  let drag = null;
  boxEl.addEventListener('pointerdown', e => {
    const r = stage.getBoundingClientRect();
    drag = { mode: e.target.classList.contains('h') ? e.target.classList[1] : 'move', x: e.clientX, y: e.clientY, b: { ...S.box }, W: r.width, H: r.height };
    boxEl.setPointerCapture(e.pointerId); e.preventDefault();
  });
  boxEl.addEventListener('pointermove', e => {
    if (!drag) return;
    const dx = (e.clientX - drag.x) / drag.W, dy = (e.clientY - drag.y) / drag.H, b = { ...drag.b }, min = .06;
    if (drag.mode === 'move') { b.x += dx; b.y += dy }
    else {
      if (drag.mode[1] === 'l') { b.x += dx; b.w -= dx } else b.w += dx;
      if (drag.mode[0] === 't') { b.y += dy; b.h -= dy } else b.h += dy;
    }
    b.w = Math.max(min, Math.min(1, b.w)); b.h = Math.max(min, Math.min(1, b.h));
    b.x = Math.max(0, Math.min(1 - b.w, b.x)); b.y = Math.max(0, Math.min(1 - b.h, b.y));
    S.box = b; placeBox();
  });
  const end = () => { if (drag) { drag = null; save(); lastSig = null } };
  boxEl.addEventListener('pointerup', end); boxEl.addEventListener('pointercancel', end);
}

// crop of the video under the box, in video pixels
function cropRect() {
  const vw = video.videoWidth, vh = video.videoHeight, W = stage.clientWidth, H = stage.clientHeight;
  if (!vw || !W) return null;
  const sc = Math.max(W / vw, H / vh), ox = (W - vw * sc) / 2, oy = (H - vh * sc) / 2, b = S.box;
  let x = (b.x * W - ox) / sc, y = (b.y * H - oy) / sc, w = b.w * W / sc, h = b.h * H / sc;
  x = Math.max(0, x); y = Math.max(0, y); w = Math.min(vw - x, w); h = Math.min(vh - y, h);
  return w > 8 && h > 8 ? { x, y, w, h } : null;
}

const work = document.createElement('canvas'), wctx = work.getContext('2d', { willReadFrequently: true });
let lastSig = null;
// Keeps only bright (subtitle-coloured) pixels and turns them into black text on white, which Tesseract reads best.
function grab() {
  const r = cropRect(); if (!r) return null;
  const scale = Math.max(1, Math.min(2.5, 1400 / r.w));
  const w = Math.round(r.w * scale), h = Math.round(r.h * scale);
  work.width = w; work.height = h;
  wctx.drawImage(video, r.x, r.y, r.w, r.h, 0, 0, w, h);
  const img = wctx.getImageData(0, 0, w, h), d = img.data, n = w * h, val = new Uint8Array(n), hist = new Uint32Array(256);
  for (let i = 0, p = 0; i < n; i++, p += 4) {
    const R = d[p], G = d[p + 1], B = d[p + 2];
    const v = S.subColor === 'white' ? Math.min(R, G, B) : S.subColor === 'yellow' ? Math.max(0, Math.min(R, G) - (B >> 1)) + 40 : (R * 3 + G * 6 + B) / 10;
    val[i] = Math.min(255, v); hist[val[i]]++;
  }
  // Otsu threshold, nudged up (subtitles are the brightest thing) and by the user's sensitivity
  let sum = 0; for (let i = 0; i < 256; i++) sum += i * hist[i];
  let sB = 0, wB = 0, best = 0, t = 160;
  for (let i = 0; i < 256; i++) {
    wB += hist[i]; if (!wB) continue; const wF = n - wB; if (!wF) break;
    sB += i * hist[i]; const mB = sB / wB, mF = (sum - sB) / wF, between = wB * wF * (mB - mF) ** 2;
    if (between > best) { best = between; t = i }
  }
  t = Math.max(120, Math.min(245, t + 15 - S.th));
  for (let i = 0, p = 0; i < n; i++, p += 4) { const o = val[i] > t ? 0 : 255; d[p] = d[p + 1] = d[p + 2] = o; d[p + 3] = 255 }
  // white margin around the text helps Tesseract
  const pad = 24; work.width = w + pad * 2; work.height = h + pad * 2;
  wctx.fillStyle = '#fff'; wctx.fillRect(0, 0, work.width, work.height);
  wctx.putImageData(img, pad, pad);
  // tiny signature to skip OCR when nothing changed
  const sig = new Uint8Array(64 * 12);
  for (let y = 0; y < 12; y++) for (let x = 0; x < 64; x++) sig[y * 64 + x] = val[Math.floor((y + .5) * h / 12) * w + Math.floor((x + .5) * w / 64)];
  if ($('set').open) { const pk = $('peek'), c = pk.getContext('2d'); pk.height = Math.round(pk.width * h / w) || 70; c.drawImage(work, 0, 0, pk.width, pk.height) }
  return sig;
}
const diff = (a, b) => { let s = 0; for (let i = 0; i < a.length; i++) s += Math.abs(a[i] - b[i]); return s / a.length };

/* ---------- main loop ---------- */
let prevKey = '', sentKey = '', lastOcr = 0, empty = 0;
async function tick() {
  timer = setTimeout(tick, S.speed);
  if (paused || busy || !worker || video.readyState < 2) return;
  const sig = grab(); if (!sig) return;
  if (lastSig && diff(sig, lastSig) < 3 && Date.now() - lastOcr < 4000) return;
  lastSig = sig; busy = true; lastOcr = Date.now();
  try {
    const { data } = await worker.recognize(work);
    const lines = (data.lines || []).filter(l => l.confidence >= 45).map(l => l.text);
    const utts = parse(lines), k = key(utts);
    const conf = data.confidence || 0;
    if (!k) { if (++empty > 2) pill.textContent = 'أدوّر على ترجمة...'; prevKey = ''; return }
    empty = 0; pill.textContent = 'أقرأ الشاشة';
    const stable = sim(k, prevKey) >= .85 || conf >= 85;
    prevKey = k;
    if (!stable || sim(k, sentKey) >= .8) return;
    // second line of the same sentence appeared: update the last entry instead of adding a new one
    const grows = sentKey && norm(k).startsWith(norm(sentKey).slice(0, Math.max(8, norm(sentKey).length - 3)));
    sentKey = k;
    pill.textContent = 'أترجم...';
    const src = utts.map(u => (u.who ? u.who + ': ' : '') + (S.slang ? plain(u.text) : u.text)).join('\n');
    const ar = await toArabic(src);
    const arLines = utts.length > 1 ? ar.split('\n') : [ar.replace(/\n/g, ' ')];
    show(utts, arLines);
    logAdd(k, arLines.join('\n'), grows);
    pill.textContent = 'أقرأ الشاشة';
  } catch (e) {
    pill.textContent = navigator.onLine ? 'صار خطأ بالترجمة، أحاول مرة ثانية' : 'ما فيه إنترنت';
    sentKey = '';
  } finally { busy = false }
}

async function keepAwake() { try { wake = await navigator.wakeLock.request('screen') } catch (e) {} }
document.addEventListener('visibilitychange', () => { if (!document.hidden && stream) keepAwake() });

async function start() {
  const msg = $('homeMsg'); msg.textContent = '';
  if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) { msg.textContent = 'المتصفح ما يدعم الكاميرا. افتح الرابط من Safari.'; return }
  try {
    stream = await navigator.mediaDevices.getUserMedia({ audio: false, video: { facingMode: { ideal: 'environment' }, width: { ideal: 1920 }, height: { ideal: 1080 } } });
  } catch (e) {
    msg.textContent = e.name === 'NotAllowedError'
      ? 'لازم تسمح بالكاميرا: الإعدادات ← Safari ← الكاميرا ← اسمح، وبعدين جرّب مرة ثانية.'
      : 'ما قدرت أفتح الكاميرا. سكّر التطبيقات اللي تستخدمها وجرّب.';
    return;
  }
  video.srcObject = stream; await video.play().catch(() => {});
  $('home').hidden = true; $('live').hidden = false;
  keepAwake();
  if (!worker) {
    pill.textContent = 'أحمّل قارئ النصوص (أول مرة بس)...';
    try {
      const abs = p => new URL(p, location.href).href;
      worker = await Tesseract.createWorker('eng', 1, {
        workerPath: abs('vendor/worker.min.js'), corePath: abs('vendor/core'), langPath: abs('lang'),
        gzip: true, workerBlobURL: false,
        logger: m => { if (m.status && m.progress < 1 && /load|initializ/i.test(m.status)) pill.textContent = 'أحمّل قارئ النصوص ' + Math.round(m.progress * 100) + '%' }
      });
      await worker.setParameters({ tessedit_pageseg_mode: '6', preserve_interword_spaces: '1' });
    } catch (e) { pill.textContent = 'ما قدرت أحمّل قارئ النصوص. تأكد من الإنترنت وافتح التطبيق مرة ثانية.'; return }
  }
  pill.textContent = 'أقرأ الشاشة';
  clearTimeout(timer); tick();
}
function stop() {
  clearTimeout(timer); timer = null;
  if (stream) stream.getTracks().forEach(t => t.stop()); stream = null;
  try { wake && wake.release() } catch (e) {} wake = null;
  $('live').hidden = true; $('home').hidden = false;
}
$('go').onclick = start;
$('exit').onclick = stop;
$('pause').onclick = () => { paused = !paused; $('pause').textContent = paused ? 'كمّل' : 'إيقاف مؤقت'; pill.textContent = paused ? 'موقف' : 'أقرأ الشاشة' };
$('hideCam').onclick = () => { document.documentElement.style.setProperty('--barH', document.querySelector('.bar').offsetHeight + 'px'); const on = $('live').classList.toggle('only'); $('hideCam').setAttribute('aria-pressed', on) };
$('openSet').onclick = () => $('set').showModal();

if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(() => {});

// exposed for testing
window.__trj = { parse, key, sim, plain };
}

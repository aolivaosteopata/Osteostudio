/* OsteoStudio – raccolta firma a schermo intero, ottimizzata per Apple Pencil.
   - Nessun testo attorno: niente selezioni accidentali né Scribble.
   - Palm rejection: dopo il primo tocco della Pencil, dita e palmo sono ignorati.
   - Punti: si usano tutti gli eventi disponibili, ma si tiene un punto solo quando la punta si è
     spostata di almeno ~2 px: i micro-movimenti del sensore non diventano spigoli.
   - Curva: Bézier quadratiche sui punti medi (ogni punto fa da "guida"), quindi le curve
     escono tonde anche con pochi punti, senza il ritardo di un filtro.
   - Pulizia: punti guida levigati con i vicini; uncini di attacco e stacco eliminati.
   - Inchiostro: forma unica a spessore variabile (cerchi e raccordi orientati, regola nonzero).
   - Sfera: spessore dalla pressione e dalla velocità. Stilografica: spessore dalla direzione
     rispetto al pennino, che segue la rotazione della Pencil (azimuthAngle).
   - Esporta un JPEG ad alta risoluzione ritagliato attorno alla firma, su fondo bianco. */
'use strict';
const SignaturePad = (() => {
  const INK = '#13233f';
  const PENS = { ballpoint: 'Sfera', fountain: 'Stilografica' };
  const SIZES = { fine: 2.0, medium: 2.8, bold: 3.8 }; // spessore di base in px CSS
  const SIZE_LABELS = { fine: 'Fine', medium: 'Media', bold: 'Spessa' };
  const MIN_DIST = 2.4;                                 // px CSS fra due punti tenuti
  const HOOK_LEN = 8, HOOK_ANGLE = 45 * Math.PI / 180;  // uncini di attacco/stacco da eliminare
  const PREF_KEY = 'osteostudio.signpen';
  const loadPref = () => { try { return JSON.parse(localStorage.getItem(PREF_KEY)) || {}; } catch { return {}; } };
  const savePref = (v) => { try { localStorage.setItem(PREF_KEY, JSON.stringify(v)); } catch { /* opzionale */ } };

  /* Raggio dell'inchiostro. a = {p, v, pen, az}, dir = direzione del tratto (rad). */
  function radius(s, a, dir) {
    const base = SIZES[s.size] || SIZES.medium;
    const pr = a.pen ? 0.62 + 0.62 * Math.pow(a.p, 0.9) : 1;          // pressione: modula senza assottigliare troppo
    const sp = Math.max(0.78, 1 - (a.v || 0) * 0.09);                  // più veloce = un po' più sottile
    let w = base * pr * sp;
    if (s.pen === 'fountain') {
      const nib = a.az != null ? a.az + Math.PI / 4 : Math.PI / 4;      // pennino inclinato a 45°
      w *= 0.4 + 1.1 * Math.abs(Math.sin(dir - nib));
    }
    return Math.max(0.45, w / 2);
  }
  /* Attacco e stacco morbidi: d = distanza percorsa dall'inizio del tratto. */
  function taper(s, d) {
    const total = s.done ? s.pts[s.pts.length - 1].d : Infinity;
    const T = Math.min(6, (s.done ? total : 18) / 3);
    if (!(T > 0)) return 1;
    const a = Math.min(1, 0.5 + 0.5 * d / T);
    const b = Math.min(1, 0.45 + 0.55 * (total - d) / T);
    return Math.min(a, b);
  }
  /* Punto guida i levigato con i vicini: toglie le gobbe dei punti imprecisi senza cambiare la forma. */
  function sp(s, i) {
    const P = s.pts, n = P.length, a = P[i];
    if (i <= 0 || i >= n - 1) return a;
    const b = P[i - 1], c = P[i + 1];
    return { ...a, x: (b.x + 2 * a.x + c.x) / 4, y: (b.y + 2 * a.y + c.y) / 4 };
  }
  const mid = (a, b) => ({ x: (a.x + b.x) / 2, y: (a.y + b.y) / 2, p: (a.p + b.p) / 2, v: (a.v + b.v) / 2, d: (a.d + b.d) / 2, pen: b.pen, az: b.az != null ? b.az : a.az });
  /* Pezzo k della curva:
     k = 0          → dal primo punto al primo punto medio (retta)
     1 ≤ k ≤ n-2    → Bézier quadratica dal medio (k-1,k) al medio (k,k+1), guida il punto k
     k = n-1        → dall'ultimo punto medio all'ultimo punto (solo a tratto finito) */
  function piece(s, k) {
    const n = s.pts.length, S = (i) => sp(s, i);
    let A, C, B;
    if (k === 0) { A = S(0); B = mid(S(0), S(1)); }
    else if (k <= n - 2) { A = mid(S(k - 1), S(k)); C = S(k); B = mid(S(k), S(k + 1)); }
    else { A = mid(S(n - 2), S(n - 1)); B = S(n - 1); }
    if (!C) C = mid(A, B);
    const len = Math.hypot(C.x - A.x, C.y - A.y) + Math.hypot(B.x - C.x, B.y - C.y);
    const steps = Math.max(1, Math.ceil(len / 0.5));
    const out = [];
    for (let j = 1; j <= steps; j++) {
      const t = j / steps, u = 1 - t;
      const q = (a, c, b) => u * u * a + 2 * u * t * c + t * t * b;
      const x = q(A.x, C.x, B.x), y = q(A.y, C.y, B.y);
      const dx = 2 * u * (C.x - A.x) + 2 * t * (B.x - C.x), dy = 2 * u * (C.y - A.y) + 2 * t * (B.y - C.y);
      const pt = { p: q(A.p, C.p, B.p), v: q(A.v, C.v, B.v), pen: B.pen, az: B.az };
      const r = radius(s, pt, Math.atan2(dy, dx)) * taper(s, q(A.d, C.d, B.d));
      out.push({ x, y, r });
    }
    return out;
  }
  /* Cerchi in senso orario e raccordi orientati allo stesso modo: l'unione si riempie senza buchi. */
  function addDisc(path, x, y, r) { path.moveTo(x + r, y); path.arc(x, y, r, 0, Math.PI * 2, false); }
  function addJoin(path, a, b) {
    const dx = b.x - a.x, dy = b.y - a.y, l = Math.hypot(dx, dy);
    if (l < 1e-3) return;
    const ux = -dy / l, uy = dx / l;
    const q = [[a.x + ux * a.r, a.y + uy * a.r], [b.x + ux * b.r, b.y + uy * b.r], [b.x - ux * b.r, b.y - uy * b.r], [a.x - ux * a.r, a.y - uy * a.r]];
    let area = 0;
    for (let k = 0; k < 4; k++) { const [x1, y1] = q[k], [x2, y2] = q[(k + 1) % 4]; area += x1 * y2 - x2 * y1; }
    if (area < 0) q.reverse();
    path.moveTo(q[0][0], q[0][1]); for (let k = 1; k < 4; k++) path.lineTo(q[k][0], q[k][1]); path.closePath();
  }
  function firstSample(s) {
    const a = s.pts[0], b = s.pts[1] || a;
    return { x: a.x, y: a.y, r: radius(s, a, Math.atan2(b.y - a.y, b.x - a.x)) * (s.pts.length > 1 ? taper(s, 0) : 1) };
  }
  /* Pezzi disponibili: a tratto in corso fino a n-2, a tratto finito fino a n-1. */
  const piecesAvailable = (s) => (s.pts.length < 2 ? 0 : s.done ? s.pts.length : Math.max(0, s.pts.length - 2));
  function strokePath(s, from, to, prev) {
    const path = new Path2D();
    if (!prev) { prev = firstSample(s); addDisc(path, prev.x, prev.y, prev.r); }
    for (let k = from; k < to; k++) {
      for (const c of piece(s, k)) { addJoin(path, prev, c); addDisc(path, c.x, c.y, c.r); prev = c; }
    }
    return { path, prev };
  }
  function drawStroke(ctx, s) {
    ctx.fillStyle = INK;
    ctx.fill(strokePath(s, 0, piecesAvailable(s), null).path, 'nonzero');
  }

  /* Uncino: primo/ultimo pezzetto corto che va in direzione diversa dal resto del tratto. */
  function removeHooks(s) {
    const P = s.pts;
    const ang = (a, b, c, d) => {
      const ux = b.x - a.x, uy = b.y - a.y, vx = d.x - c.x, vy = d.y - c.y;
      const l = Math.hypot(ux, uy) * Math.hypot(vx, vy);
      return l ? Math.acos(Math.max(-1, Math.min(1, (ux * vx + uy * vy) / l))) : 0;
    };
    for (let k = 0; k < 2 && P.length >= 4; k++) {          // fino a due punti all'attacco
      if (Math.hypot(P[1].x - P[0].x, P[1].y - P[0].y) < HOOK_LEN && ang(P[0], P[1], P[1], P[3]) > HOOK_ANGLE) {
        const d0 = P[1].d; P.shift(); P.forEach((q) => { q.d -= d0; });
      } else break;
    }
    for (let k = 0; k < 2 && P.length >= 4; k++) {          // fino a due punti allo stacco
      const n = P.length;
      if (Math.hypot(P[n - 1].x - P[n - 2].x, P[n - 1].y - P[n - 2].y) < HOOK_LEN && ang(P[n - 4], P[n - 2], P[n - 2], P[n - 1]) > HOOK_ANGLE) P.pop();
      else break;
    }
  }

  function open({ title = 'Firma', subtitle = '' } = {}) {
    return new Promise((resolve) => {
      const pref = { pen: 'ballpoint', size: 'medium', ...loadPref() };
      const root = document.createElement('div');
      root.className = 'sigfull';
      root.innerHTML = `
        <div class="sigfull-bar">
          <button class="btn" data-a="cancel">Annulla</button>
          <div class="ttl"><b>${title}</b><span>${subtitle}</span></div>
          <button class="btn" data-a="undo" disabled>↶ Annulla tratto</button>
          <button class="btn danger" data-a="clear" disabled>Cancella</button>
          <button class="btn primary" data-a="ok" disabled>Conferma firma</button>
        </div>
        <div class="sigfull-tools">
          <span class="muted small">Penna</span>
          <div class="seg">${Object.entries(PENS).map(([k, l]) => `<button data-pen="${k}" class="${pref.pen === k ? 'on' : ''}">${l}</button>`).join('')}</div>
          <span class="muted small" style="margin-left:10px">Tratto</span>
          <div class="seg">${Object.entries(SIZE_LABELS).map(([k, l]) => `<button data-size="${k}" class="${pref.size === k ? 'on' : ''}">${l}</button>`).join('')}</div>
        </div>
        <div class="sigfull-stage"><div class="sigfull-paper"><canvas></canvas><div class="sigfull-line"><span>✕</span></div><div class="sigfull-hint">Firma sopra la linea</div></div></div>`;
      document.documentElement.classList.add('signing');
      document.body.appendChild(root);
      const paper = root.querySelector('.sigfull-paper');
      const cv = root.querySelector('canvas');
      const ctx = cv.getContext('2d', { desynchronized: true }) || cv.getContext('2d');
      const strokes = [];
      let cur = null, curPrev = null, drawn = 0, penSeen = false, dpr = 2, cssW = 0, cssH = 0, raf = 0;

      function resize() {
        const r = paper.getBoundingClientRect();
        if (!r.width || !r.height) return;
        dpr = Math.max(2, Math.min(3, (window.devicePixelRatio || 1) * 1.5)); // sovracampionamento per bordi nitidi
        cssW = r.width; cssH = r.height;
        cv.width = Math.round(cssW * dpr); cv.height = Math.round(cssH * dpr);
        cv.style.width = cssW + 'px'; cv.style.height = cssH + 'px';
        redraw();
      }
      function redraw() {
        ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.clearRect(0, 0, cv.width, cv.height);
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        strokes.forEach((s) => drawStroke(ctx, s));
        curPrev = null; drawn = 0;
        if (cur) frame();
      }
      function sync() {
        const has = strokes.length > 0;
        root.querySelector('[data-a="ok"]').disabled = !has;
        root.querySelector('[data-a="undo"]').disabled = !has;
        root.querySelector('[data-a="clear"]').disabled = !has;
        root.querySelector('.sigfull-hint').style.opacity = has || cur ? 0 : 1;
      }
      /* Disegno incrementale: a ogni fotogramma si aggiungono i pezzi di curva già definiti. */
      function frame() {
        raf = 0;
        if (!cur) return;
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        ctx.fillStyle = INK;
        if (!curPrev) { const r = strokePath(cur, 0, 0, null); ctx.fill(r.path, 'nonzero'); curPrev = r.prev; }
        const to = piecesAvailable(cur);
        if (to > drawn) { const r = strokePath(cur, drawn, to, curPrev); ctx.fill(r.path, 'nonzero'); curPrev = r.prev; drawn = to; }
      }
      const schedule = () => { if (!raf) raf = requestAnimationFrame(frame); };

      const addPoint = (e, r, force = false) => {
        const pen = e.pointerType === 'pen';
        const x = e.clientX - r.left, y = e.clientY - r.top, t = e.timeStamp;
        const P = cur.pts, last = P[P.length - 1];
        const rawP = pen ? (e.pressure > 0 ? e.pressure : (last ? last.p : 0.5)) : 0.5;
        cur.raw = { x, y, p: rawP, pen, az: e.azimuthAngle, t };
        if (!last) { P.push({ x, y, t, p: rawP, v: 0, d: 0, pen, az: e.azimuthAngle }); return; }
        cur.ps = cur.ps * 0.75 + rawP * 0.25;                // pressione smussata anche sui punti scartati
        const dist = Math.hypot(x - last.x, y - last.y);
        if (dist < (force ? 0.8 : MIN_DIST)) return;        // micro-movimenti: niente spigoli
        const dt = Math.max(1, t - last.t);
        const v = last.v * 0.7 + (dist / dt) * 0.3;          // velocità smussata (px/ms)
        P.push({ x, y, t, p: cur.ps, v, d: last.d + dist, pen, az: e.azimuthAngle });
      };
      let activeId = null;
      cv.addEventListener('pointerdown', (e) => {
        if (e.pointerType === 'pen') penSeen = true;
        else if (penSeen && e.pointerType === 'touch') return; // palm rejection
        if (activeId !== null) return;
        e.preventDefault();
        activeId = e.pointerId;
        try { cv.setPointerCapture(e.pointerId); } catch { /* non indispensabile */ }
        cur = { pen: pref.pen, size: pref.size, pts: [], ps: e.pointerType === 'pen' && e.pressure > 0 ? e.pressure : 0.5 };
        drawn = 0; curPrev = null;
        addPoint(e, cv.getBoundingClientRect());
        schedule(); sync();
      });
      cv.addEventListener('pointermove', (e) => {
        if (!cur || e.pointerId !== activeId) return;
        e.preventDefault();
        const r = cv.getBoundingClientRect();
        const evs = e.getCoalescedEvents ? e.getCoalescedEvents() : [];
        for (const ev of (evs.length ? evs : [e])) addPoint(ev, r);
        schedule();
      });
      const end = (e) => {
        if (!cur || e.pointerId !== activeId) return;
        activeId = null;
        removeHooks(cur);
        cur.done = true;
        delete cur.raw;
        strokes.push(cur); cur = null; curPrev = null;
        redraw(); sync();                                   // ridisegno completo con lo stacco morbido
      };
      cv.addEventListener('pointerup', end);
      cv.addEventListener('pointercancel', end);
      // iPad: impedisce selezione del testo, lente, scroll e Scribble durante la firma
      const block = (e) => { if (e.target === cv || (root.contains(e.target) && !e.target.closest('button'))) e.preventDefault(); };
      ['touchstart', 'touchmove', 'touchend'].forEach((t) => root.addEventListener(t, block, { passive: false }));
      root.addEventListener('selectstart', (e) => e.preventDefault());
      root.addEventListener('contextmenu', (e) => e.preventDefault());

      function exportJPEG() {
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
        strokes.forEach((s) => s.pts.forEach((p) => { x0 = Math.min(x0, p.x); y0 = Math.min(y0, p.y); x1 = Math.max(x1, p.x); y1 = Math.max(y1, p.y); }));
        const padPx = 16;
        x0 = Math.max(0, x0 - padPx); y0 = Math.max(0, y0 - padPx); x1 = Math.min(cssW, x1 + padPx); y1 = Math.min(cssH, y1 + padPx);
        const w = Math.max(1, x1 - x0), h = Math.max(1, y1 - y0);
        const scale = Math.max(2, Math.min(5, 2400 / w));   // alta risoluzione per la stampa
        const out = document.createElement('canvas');
        out.width = Math.round(w * scale); out.height = Math.round(h * scale);
        const o = out.getContext('2d');
        o.fillStyle = '#fff'; o.fillRect(0, 0, out.width, out.height);
        o.setTransform(scale, 0, 0, scale, -x0 * scale, -y0 * scale);
        strokes.forEach((s) => drawStroke(o, s));
        return { url: out.toDataURL('image/jpeg', 0.94), w: out.width, h: out.height };
      }
      function close(v) {
        ro.disconnect();
        if (raf) cancelAnimationFrame(raf);
        document.removeEventListener('keydown', onKey, true);
        document.documentElement.classList.remove('signing');
        root.remove();
        resolve(v);
      }
      const onKey = (e) => {
        if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); close(null); }
        else if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z') { e.preventDefault(); e.stopPropagation(); root.querySelector('[data-a="undo"]').click(); }
      };
      document.addEventListener('keydown', onKey, true);
      root.addEventListener('click', (e) => {
        const b = e.target.closest('button'); if (!b || b.disabled || !root.contains(b)) return;
        if (b.dataset.pen || b.dataset.size) {
          if (b.dataset.pen) pref.pen = b.dataset.pen; else pref.size = b.dataset.size;
          b.parentElement.querySelectorAll('button').forEach((x) => x.classList.toggle('on', x === b));
          savePref(pref);
          return;
        }
        const a = b.dataset.a;
        if (a === 'cancel') close(null);
        else if (a === 'undo') { strokes.pop(); redraw(); sync(); }
        else if (a === 'clear') { strokes.length = 0; redraw(); sync(); }
        else if (a === 'ok' && strokes.length) close(exportJPEG());
      });
      const ro = new ResizeObserver(() => {
        // al ridimensionamento la firma viene riscalata in proporzione
        const r = paper.getBoundingClientRect();
        if (cssW && r.width && (r.width !== cssW || r.height !== cssH)) {
          const kx = r.width / cssW, ky = r.height / cssH;
          strokes.forEach((s) => s.pts.forEach((p) => { p.x *= kx; p.y *= ky; }));
        }
        resize();
      });
      ro.observe(paper);
      sync();
    });
  }
  return { open };
})();

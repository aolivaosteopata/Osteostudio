/* OsteoStudio – raccolta firma a schermo intero, ottimizzata per Apple Pencil.
   - Nessun testo attorno: niente selezioni accidentali né Scribble.
   - Palm rejection: dopo il primo tocco della Pencil, dita e palmo sono ignorati.
   - Tutti i punti inviati dalla Pencil (eventi "coalesced", fino a 240 Hz).
   - Tratto continuo: i punti reali sono interpolati con curve Catmull-Rom e disegnati come
     "inchiostro" a spessore variabile (cerchi e raccordi pieni), senza giunture visibili.
   - Sfera: spessore dalla pressione (smussata), leggermente più sottile quando si scrive veloci.
   - Stilografica: spessore dalla direzione del tratto rispetto al pennino; l'orientamento del
     pennino segue la rotazione della Pencil (azimuthAngle) quando disponibile.
   - Esporta un JPEG ad alta risoluzione ritagliato attorno alla firma, su fondo bianco. */
'use strict';
const SignaturePad = (() => {
  const INK = '#13233f';
  const PENS = { ballpoint: 'Sfera', fountain: 'Stilografica' };
  const SIZES = { fine: 2.0, medium: 2.8, bold: 3.8 }; // spessore di base in px CSS
  const SIZE_LABELS = { fine: 'Fine', medium: 'Media', bold: 'Spessa' };
  const PREF_KEY = 'osteostudio.signpen';
  const loadPref = () => { try { return JSON.parse(localStorage.getItem(PREF_KEY)) || {}; } catch { return {}; } };
  const savePref = (v) => { try { localStorage.setItem(PREF_KEY, JSON.stringify(v)); } catch { /* opzionale */ } };

  /* Filtro "One Euro": leviga molto i movimenti lenti (dove il tremolio si vede)
     e poco quelli veloci (così il tratto non resta indietro). t in secondi. */
  function oneEuro(minCutoff = 2.5, beta = 0.012, dCutoff = 1.0) {
    let xPrev = null, dxPrev = 0, tPrev = 0;
    const alpha = (cutoff, dt) => { const tau = 1 / (2 * Math.PI * cutoff); return 1 / (1 + tau / dt); };
    return (x, t) => {
      if (xPrev === null) { xPrev = x; tPrev = t; return x; }
      const dt = Math.max(1 / 1000, t - tPrev); tPrev = t;
      const dx = (x - xPrev) / dt;
      const ad = alpha(dCutoff, dt); dxPrev = ad * dx + (1 - ad) * dxPrev;
      const a = alpha(minCutoff + beta * Math.abs(dxPrev), dt);
      xPrev = a * x + (1 - a) * xPrev;
      return xPrev;
    };
  }

  /* Raggio dell'inchiostro in un punto. a = punto, dir = direzione del tratto (rad). */
  function radius(s, a, dir) {
    const base = SIZES[s.size] || SIZES.medium;
    const pr = a.pen ? 0.62 + 0.62 * Math.pow(a.p, 0.9) : 1;          // pressione: modula senza assottigliare troppo
    const sp = Math.max(0.8, 1 - (a.v || 0) * 0.08);                   // più veloce = un po' più sottile
    let w = base * pr * sp;
    if (s.pen === 'fountain') {
      const nib = a.az != null ? a.az + Math.PI / 4 : Math.PI / 4;      // pennino inclinato a 45°
      w *= 0.4 + 1.1 * Math.abs(Math.sin(dir - nib));
    }
    return Math.max(0.45, w / 2);
  }
  const cr = (p0, p1, p2, p3, t) => {                                   // Catmull-Rom
    const t2 = t * t, t3 = t2 * t;
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3);
  };
  /* Attacco e stacco morbidi (primi/ultimi px del tratto), come su carta. */
  function taper(s, idx) {
    const cum = s.cum;
    if (!cum || cum.length < 3) return 1;
    const i = Math.min(cum.length - 1, Math.max(0, Math.floor(idx)));
    const total = cum[cum.length - 1];
    const fromStart = cum[i], toEnd = s.done ? total - cum[i] : Infinity;
    const T = Math.min(6, total / 3);
    if (T <= 0) return 1;
    const a = Math.min(1, 0.5 + 0.5 * fromStart / T);
    const b = Math.min(1, 0.45 + 0.55 * toEnd / T);
    return Math.min(a, b);
  }
  /* Aggiunge al percorso un cerchio (senso orario) e il raccordo fra due cerchi, orientato
     anch'esso in senso orario: con la regola "nonzero" l'unione si riempie senza buchi. */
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
  /* Campioni (ogni ~0,6 px) della curva fra i punti i-1 e i. */
  function samples(s, i) {
    const P = s.pts, n = P.length;
    const p0 = P[Math.max(0, i - 2)], p1 = P[i - 1], p2 = P[i], p3 = P[Math.min(n - 1, i + 1)];
    const len = Math.hypot(p2.x - p1.x, p2.y - p1.y);
    const steps = Math.max(1, Math.ceil(len / 0.6));
    const out = [];
    // direzione stabile (su 4 punti) per lo spessore della stilografica: niente bordi "seghettati"
    const dir = Math.atan2(p3.y - p0.y + (p2.y - p1.y), p3.x - p0.x + (p2.x - p1.x));
    let px = p1.x, py = p1.y;
    for (let k = 1; k <= steps; k++) {
      const t = k / steps;
      const x = cr(p0.x, p1.x, p2.x, p3.x, t), y = cr(p0.y, p1.y, p2.y, p3.y, t);
      const pt = { p: p1.p + (p2.p - p1.p) * t, v: p1.v + (p2.v - p1.v) * t, pen: p2.pen, az: p2.az != null ? p2.az : p1.az };
      const r = radius(s, pt, dir) * taper(s, i - 1 + t);
      out.push({ x, y, r });
      px = x; py = y;
    }
    return out;
  }
  function firstSample(s) {
    const a = s.pts[0], b = s.pts[1] || a;
    return { x: a.x, y: a.y, r: radius(s, a, Math.atan2(b.y - a.y, b.x - a.x)) * (s.pts.length > 2 ? taper(s, 0) : 1) };
  }
  /* Percorso dei segmenti [from, to) del tratto; prev = ultimo campione già disegnato. */
  function strokePath(s, from, to, prev) {
    const path = new Path2D();
    if (!prev) { prev = firstSample(s); addDisc(path, prev.x, prev.y, prev.r); }
    for (let i = Math.max(1, from); i < to; i++) {
      for (const c of samples(s, i)) { addJoin(path, prev, c); addDisc(path, c.x, c.y, c.r); prev = c; }
    }
    return { path, prev };
  }
  function drawStroke(ctx, s) {
    ctx.fillStyle = INK;
    ctx.fill(strokePath(s, 1, s.pts.length, null).path, 'nonzero');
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
      let cur = null, curPrev = null, penSeen = false, dpr = 2, cssW = 0, cssH = 0, drawn = 0, raf = 0;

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
        if (cur) { const r = strokePath(cur, 1, Math.max(1, cur.pts.length - 1), null); ctx.fillStyle = INK; ctx.fill(r.path, 'nonzero'); curPrev = r.prev; drawn = Math.max(1, cur.pts.length - 1); }
      }
      function sync() {
        const has = strokes.length > 0;
        root.querySelector('[data-a="ok"]').disabled = !has;
        root.querySelector('[data-a="undo"]').disabled = !has;
        root.querySelector('[data-a="clear"]').disabled = !has;
        root.querySelector('.sigfull-hint').style.opacity = has || cur ? 0 : 1;
      }
      /* Disegno incrementale a ogni fotogramma: il pezzo i-1→i si disegna quando arriva i+1. */
      function frame() {
        raf = 0;
        if (!cur) return;
        const n = cur.pts.length;
        if (n - 1 <= drawn) return;                        // il pezzo i-1→i si disegna quando arriva i+1
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        ctx.fillStyle = INK;
        const r = strokePath(cur, drawn, n - 1, curPrev);
        ctx.fill(r.path, 'nonzero');
        curPrev = r.prev; drawn = n - 1;
      }
      const schedule = () => { if (!raf) raf = requestAnimationFrame(frame); };

      const addPoint = (e, r) => {
        const pen = e.pointerType === 'pen';
        const t = e.timeStamp;
        const x = cur.fx(e.clientX - r.left, t / 1000), y = cur.fy(e.clientY - r.top, t / 1000); // tremolio filtrato
        const P = cur.pts, last = P[P.length - 1];
        const rawP = pen ? (e.pressure > 0 ? e.pressure : (last ? last.p : 0.5)) : 0.5;
        if (last) {
          const d = Math.hypot(x - last.x, y - last.y);
          if (d < 0.5) return;                               // punti troppo vicini
          const dt = Math.max(1, t - last.t);
          const v = last.v * 0.75 + (d / dt) * 0.25;         // velocità smussata (px/ms)
          const p = last.p * 0.7 + rawP * 0.3;               // pressione smussata
          P.push({ x, y, t, p, v, pen, az: e.azimuthAngle });
          cur.cum.push(cur.cum[cur.cum.length - 1] + d);
        } else {
          P.push({ x, y, t, p: rawP, v: 0, pen, az: e.azimuthAngle });
          cur.cum.push(0);
        }
      };
      let activeId = null;
      cv.addEventListener('pointerdown', (e) => {
        if (e.pointerType === 'pen') penSeen = true;
        else if (penSeen && e.pointerType === 'touch') return; // palm rejection
        if (activeId !== null) return;
        e.preventDefault();
        activeId = e.pointerId;
        try { cv.setPointerCapture(e.pointerId); } catch { /* non indispensabile */ }
        cur = { pen: pref.pen, size: pref.size, pts: [], cum: [], fx: oneEuro(), fy: oneEuro() };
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
        cur.done = true;
        delete cur.fx; delete cur.fy;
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

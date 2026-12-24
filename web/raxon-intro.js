/* RAXON entrance: the aperture.
   A lime point blooms into a circle that opens past the screen edges with the
   chart drawn inside it, the wordmark lands, then it opens onto the sign-in
   screen. Under two seconds, played over the page that is already loading.

   It plays in full on every visit, first one and every one after: nothing is
   stored and nothing is read back, so there is no per-device memory of having
   seen it. The one exception is a user who has asked their system for reduced
   motion; that is an accessibility setting, not a repeat visit, so it still
   skips.

   The overlay never takes a tap: pointer-events stay off in the stylesheet, so
   the app underneath is live from the first frame. */
(function () {
  'use strict';

  var mount = document.getElementById('raxon-intro');
  if (!mount) { return; }

  function remove() {
    if (mount && mount.parentNode) { mount.parentNode.removeChild(mount); }
    mount = null;
  }

  var forced = Object.prototype.hasOwnProperty.call(window, '__RAXON_INTRO_T__');
  var calm = false;
  try { calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches; } catch (e) {}

  if (!forced && calm) { remove(); return; }

  var area = mount.querySelector('.ri-area');
  var line = mount.querySelector('.ri-line');
  var ball = mount.querySelector('.ri-ball');
  var wm = mount.querySelector('.ri-wm');
  if (!area || !line || !ball || !wm) { remove(); return; }

  /* Design space: the artwork was drawn on a 390x844 canvas with the aperture
     centred at (195,398) and the lockup's own centre at (195,433). */
  var CX = 195, CY = 398, BX = 195, BY = 433, FLOOR = 526, BALL_R = 17;
  var PTS = [[52, 520], [124, 428], [186, 468], [256, 372], [300, 330]];
  var BALL = [322, 302];

  var dx = BALL[0] - PTS[4][0], dy = BALL[1] - PTS[4][1];
  var dl = Math.sqrt(dx * dx + dy * dy);
  var PATH = PTS.concat([[BALL[0] - dx / dl * (BALL_R + 2), BALL[1] - dy / dl * (BALL_R + 2)]]);
  var SEG = [], TOTAL = 0, i;
  for (i = 1; i < PATH.length; i++) {
    var l = Math.sqrt(Math.pow(PATH[i][0] - PATH[i - 1][0], 2) + Math.pow(PATH[i][1] - PATH[i - 1][1], 2));
    SEG.push(l);
    TOTAL += l;
  }

  /* The line is drawn up to `p` of its own length; the ball rides the tip and
     only settles at the crest once the line has arrived there. */
  function tip(p) {
    var target = TOTAL * Math.max(0, Math.min(1, p));
    var out = [PATH[0]], acc = 0;
    for (var j = 0; j < SEG.length; j++) {
      var a = PATH[j], b = PATH[j + 1];
      if (acc + SEG[j] <= target) { out.push(b); acc += SEG[j]; }
      else {
        var f = SEG[j] ? (target - acc) / SEG[j] : 0;
        out.push([a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f]);
        return out;
      }
    }
    return out;
  }

  var w = 0, h = 0, k = 1, rEnd = 900;
  function measure() {
    w = window.innerWidth || 390;
    h = window.innerHeight || 844;
    k = Math.min(w / 390, h / 844);
    if (!(k > 0)) { k = 1; }
    rEnd = (Math.sqrt(w * w + h * h) / 2 + 80) / k;
  }
  measure();

  /* t = ms, r = aperture radius in design units, s = lockup scale, p = how much
     of the line is drawn, wm = wordmark, rim = rim alpha, lo = lockup alpha,
     dot / ring / echo = the point and the two rings left behind. */
  function frames() {
    return [
      { t: 0,    r: 0,    s: 0.46, p: 0,    wm: 0, rim: 0,     lo: 1, dot: 0,    ring: 0,    echo: 0,    fo: 1, bg: 1 },
      { t: 170,  r: 0,    s: 0.46, p: 0,    wm: 0, rim: 0,     lo: 1, dot: 1,    ring: 0.55, echo: 0,    fo: 1, bg: 1 },
      { t: 282,  r: 0,    s: 0.46, p: 0.06, wm: 0, rim: 0.30,  lo: 1, dot: 0.82, ring: 0.22, echo: 0,    fo: 1, bg: 1 },
      { t: 524,  r: 118,  s: 0.46, p: 0.55, wm: 0, rim: 0.745, lo: 1, dot: 0,    ring: 0,    echo: 0,    fo: 1, bg: 1 },
      { t: 852,  r: 188,  s: 0.70, p: 1,    wm: 1, rim: 0.588, lo: 1, dot: 0,    ring: 0,    echo: 0,    fo: 1, bg: 1 },
      { t: 1114, r: 330,  s: 0.96, p: 1,    wm: 1, rim: 0.333, lo: 1, dot: 0,    ring: 0,    echo: 0,    fo: 1, bg: 1 },
      { t: 1310, r: rEnd, s: 0.96, p: 1,    wm: 0, rim: 0,     lo: 0, dot: 0,    ring: 0,    echo: 0.85, fo: 0.35, bg: 0.35 },
      { t: 1474, r: rEnd, s: 0.96, p: 1,    wm: 0, rim: 0,     lo: 0, dot: 0,    ring: 0,    echo: 0.7,  fo: 0, bg: 0 },
      { t: 1703, r: rEnd, s: 0.96, p: 1,    wm: 0, rim: 0,     lo: 0, dot: 0,    ring: 0,    echo: 0.35, fo: 0, bg: 0 },
      { t: 1900, r: rEnd, s: 0.96, p: 1,    wm: 0, rim: 0,     lo: 0, dot: 0,    ring: 0,    echo: 0,    fo: 0, bg: 0 }
    ];
  }

  var KEYS = ['r', 's', 'p', 'wm', 'rim', 'lo', 'dot', 'ring', 'echo', 'fo', 'bg'];
  var F = frames();
  var T = F.map(function (f) { return f.t; });
  var Y = {}, M = {};

  /* Slopes for a monotone cubic through the keyframes (Fritsch-Carlson). The
     curve carries its velocity through every keyframe instead of easing to a
     stop at each one, which is what made the old smoothstep version read as a
     series of small steps rather than one move. */
  function slopes(xs, ys) {
    var n = xs.length, d = [], m = [], i;
    for (i = 0; i < n - 1; i++) { d[i] = (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i]); }
    m[0] = d[0];
    m[n - 1] = d[n - 2];
    for (i = 1; i < n - 1; i++) { m[i] = (d[i - 1] + d[i]) / 2; }
    for (i = 0; i < n - 1; i++) {
      if (d[i] === 0) { m[i] = 0; m[i + 1] = 0; continue; }
      var a = m[i] / d[i], b = m[i + 1] / d[i], q = a * a + b * b;
      if (q > 9) { var k = 3 / Math.sqrt(q); m[i] = k * a * d[i]; m[i + 1] = k * b * d[i]; }
    }
    return m;
  }

  KEYS.forEach(function (key) {
    var ys = F.map(function (f) { return f[key]; });
    Y[key] = ys;
    M[key] = slopes(T, ys);
  });

  function state(t) {
    var n = T.length, j = 0;
    while (j < n - 2 && t > T[j + 1]) { j++; }
    var h = T[j + 1] - T[j];
    var u = h ? Math.max(0, Math.min(1, (t - T[j]) / h)) : 0;
    var u2 = u * u, u3 = u2 * u;
    var h00 = 2 * u3 - 3 * u2 + 1, h10 = u3 - 2 * u2 + u;
    var h01 = -2 * u3 + 3 * u2, h11 = u3 - u2;
    var out = {};
    for (var i = 0; i < KEYS.length; i++) {
      var key = KEYS[i];
      out[key] = h00 * Y[key][j] + h10 * h * M[key][j] + h01 * Y[key][j + 1] + h11 * h * M[key][j + 1];
    }
    return out;
  }

  function px(v) { return (Math.round(v * 100) / 100) + 'px'; }

  function draw(st) {
    var cx = w / 2, cy = h / 2 - 24 * k; /* 398 of 844: the aperture sits high */
    var K = k * st.s;

    mount.style.setProperty('--ri-cx', px(cx));
    mount.style.setProperty('--ri-cy', px(cy));
    mount.style.setProperty('--ri-k', K.toFixed(4));
    mount.style.setProperty('--ri-r', px(st.r * k));
    mount.style.setProperty('--ri-rim', st.rim.toFixed(3));
    mount.style.setProperty('--ri-echo', st.echo.toFixed(3));
    mount.style.setProperty('--ri-ring-o', st.ring.toFixed(3));
    mount.style.setProperty('--ri-dot', st.dot.toFixed(3));
    mount.style.setProperty('--ri-dot-o', st.dot > 0 ? '1' : '0');
    mount.style.setProperty('--ri-lo', st.lo.toFixed(3));
    mount.style.setProperty('--ri-fo', st.fo.toFixed(3));
    mount.style.setProperty('--ri-bg', st.bg.toFixed(3));

    var drawn = tip(st.p), d = 'M', j;
    for (j = 0; j < drawn.length; j++) {
      d += (j ? 'L' : '') + drawn[j][0].toFixed(1) + ' ' + drawn[j][1].toFixed(1);
    }
    line.setAttribute('d', st.p > 0.001 ? d : '');
    var last = drawn[drawn.length - 1];
    if (st.p > 0.001) {
      area.setAttribute('d', d + 'L' + last[0].toFixed(1) + ' ' + FLOOR +
        'L' + drawn[0][0].toFixed(1) + ' ' + FLOOR + 'Z');
    } else {
      area.setAttribute('d', '');
    }

    if (st.p > 0.001) {
      var atCrest = st.p >= 0.999;
      ball.setAttribute('cx', (atCrest ? BALL[0] : last[0]).toFixed(1));
      ball.setAttribute('cy', (atCrest ? BALL[1] : last[1]).toFixed(1));
      ball.setAttribute('r', (BALL_R * (0.42 + 0.58 * st.p)).toFixed(2));
    } else {
      ball.setAttribute('r', '0');
    }
    wm.setAttribute('opacity', st.wm.toFixed(3));
  }

  if (forced) {
    var t0 = Number(window.__RAXON_INTRO_T__) || 0;
    draw(state(t0));
    window.__raxonIntroSeek = function (t) { draw(state(Number(t) || 0)); };
    return;
  }

  /* Opening onto a blank page is worse than a slightly longer entrance, so the
     last second waits for Flutter's own first-frame event. Capped, so a slow
     bundle still gets through. */
  var appReady = false;
  window.addEventListener('flutter-first-frame', function () { appReady = true; });

  var start = 0;
  function tick(now) {
    if (!mount) { return; }
    if (!start) { start = now; }
    var t = now - start;
    var clock = (t >= 1310 && !appReady && t < 2300) ? 1310 : t;
    draw(state(clock));
    if (clock >= 1900) { remove(); return; }
    window.requestAnimationFrame(tick);
  }
  window.requestAnimationFrame(tick);
  /* A rotation mid-entrance only re-measures; the running tick picks it up. */
  window.addEventListener('resize', measure);
})();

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
  if (!mount) {
    if (typeof window.__raxonBootApp === 'function') { window.__raxonBootApp(); }
    return;
  }

  /* The app bundle is 4 MB of JavaScript. Parsing it on the main thread while
     the entrance is animating is what made the entrance stall on a phone, so
     the bootstrap is only started once the composition has landed (and
     immediately on every path that skips the entrance, so the app still
     starts). */
  function boot() {
    if (typeof window.__raxonBootApp === 'function') { window.__raxonBootApp(); }
  }

  function remove() {
    boot();
    if (mount && mount.parentNode) { mount.parentNode.removeChild(mount); }
    mount = null;
  }

  var forced = Object.prototype.hasOwnProperty.call(window, '__RAXON_INTRO_T__');
  var calm = false;
  try { calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches; } catch (e) {}

  if (!forced && calm) { boot(); remove(); return; }

  var area = mount.querySelector('.ri-area');
  var line = mount.querySelector('.ri-line');
  var ball = mount.querySelector('.ri-ball');
  var wm = mount.querySelector('.ri-wm');
  if (!area || !line || !ball || !wm) { boot(); remove(); return; }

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

  /* Every property gets its own window on the 1.9 s timeline and the windows
     overlap, so the scene never waits for one element to finish before the next
     begins. There are no shared keyframe times left to stop at: the aperture
     radius is a single 1.15 s move from closed to past the edges, and each
     element starts while the one before it is still travelling.

     The easing is smootherstep, which is C2: velocity and acceleration are both
     continuous, so a window hands over to the next without a visible jolt. A
     property only rests at the two ends of its own window; the scene as a whole
     is moving from the first millisecond to the last. This is the same set of
     windows as lib/entrance.dart (_continuousAt), so the app and the site play
     the identical motion.

     Timings, all in ms of the same 1.9 s:
       dot   0-120 bloom, 120-340 fade
       ring  30-290 out, 290-540 fade
       r     90-1600 the aperture opens, one move, no interior stop
       rim   130-400 rise, 400-1600 fall
       p     140-900 the chart draws
       s     300-1080 lockup grows to 0.975, 1080-1260 settles to 0.96
       wm    500-1060 wordmark in, 1180-1640 out with the dissolve
       echo  1200-1460 in, 1460-1900 out
       fo    1220-1580 the field clears
       bg    1280-1680 the midnight clears */
  function smoother(u) { return u * u * u * (u * (u * 6 - 15) + 10); }

  function ramp(t, a, b, from, to) {
    if (t <= a) { return from; }
    if (t >= b) { return to; }
    return from + (to - from) * smoother((t - a) / (b - a));
  }

  /* Runs stages in order, each one [startMs, endMs, target] carrying on from
     where the previous one ended. */
  function seq(t, from, stages) {
    var v = from;
    for (var i = 0; i < stages.length; i++) {
      v = ramp(t, stages[i][0], stages[i][1], v, stages[i][2]);
    }
    return v;
  }

  function state(ms) {
    return {
      dot:  seq(ms, 0,    [[0, 120, 1], [120, 340, 0]]),
      ring: seq(ms, 0,    [[30, 290, 0.62], [290, 540, 0]]),
      r:    seq(ms, 0,    [[90, 1600, 560]]),
      rim:  seq(ms, 0,    [[130, 400, 0.50], [400, 1600, 0]]),
      p:    seq(ms, 0,    [[140, 900, 1]]),
      s:    seq(ms, 0.46, [[300, 1080, 0.975], [1080, 1260, 0.96]]),
      wm:   seq(ms, 0,    [[500, 1060, 1], [1180, 1640, 0]]),
      echo: seq(ms, 0,    [[1200, 1460, 0.85], [1460, 1900, 0]]),
      fo:   seq(ms, 1,    [[1220, 1580, 0]]),
      bg:   seq(ms, 1,    [[1280, 1680, 0]]),
      /* The lockup no longer fades on its own: it rides the field's fade out,
         which is what clears the screen at the end. */
      lo:   1
    };
  }

  function px(v) { return (Math.round(v * 100) / 100) + 'px'; }

  /* Writing the same value again is not free on a weak phone: every
     setProperty and setAttribute invalidates style for the whole overlay. The
     scene is stepped once per frame, but most of its values only change for
     part of the timeline, so each write is skipped when the value it would
     write is the one already there. The output is identical; the work is not. */
  var wrote = {};
  function setVar(name, value) {
    if (wrote[name] === value) { return; }
    wrote[name] = value;
    mount.style.setProperty(name, value);
  }
  function setAttr(el, name, value) {
    var key = name + ':' + (el === line ? 'line' : el === area ? 'area' : el === ball ? 'ball' : 'wm');
    if (wrote[key] === value) { return; }
    wrote[key] = value;
    el.setAttribute(name, value);
  }

  function draw(st) {
    var cx = w / 2, cy = h / 2 - 24 * k; /* 398 of 844: the aperture sits high */
    var K = k * st.s;

    setVar('--ri-cx', px(cx));
    setVar('--ri-cy', px(cy));
    setVar('--ri-k', K.toFixed(4));
    setVar('--ri-r', px(st.r * k));
    setVar('--ri-rim', st.rim.toFixed(3));
    setVar('--ri-echo', st.echo.toFixed(3));
    setVar('--ri-ring-o', st.ring.toFixed(3));
    setVar('--ri-dot', st.dot.toFixed(3));
    setVar('--ri-dot-o', st.dot > 0 ? '1' : '0');
    setVar('--ri-lo', st.lo.toFixed(3));
    setVar('--ri-fo', st.fo.toFixed(3));
    setVar('--ri-bg', st.bg.toFixed(3));

    var drawn = tip(st.p), d = 'M', j;
    for (j = 0; j < drawn.length; j++) {
      d += (j ? 'L' : '') + drawn[j][0].toFixed(1) + ' ' + drawn[j][1].toFixed(1);
    }
    setAttr(line, 'd', st.p > 0.001 ? d : '');
    var last = drawn[drawn.length - 1];
    if (st.p > 0.001) {
      setAttr(area, 'd', d + 'L' + last[0].toFixed(1) + ' ' + FLOOR +
        'L' + drawn[0][0].toFixed(1) + ' ' + FLOOR + 'Z');
    } else {
      setAttr(area, 'd', '');
    }

    if (st.p > 0.001) {
      var atCrest = st.p >= 0.999;
      setAttr(ball, 'cx', (atCrest ? BALL[0] : last[0]).toFixed(1));
      setAttr(ball, 'cy', (atCrest ? BALL[1] : last[1]).toFixed(1));
      setAttr(ball, 'r', (BALL_R * (0.42 + 0.58 * st.p)).toFixed(2));
    } else {
      setAttr(ball, 'r', '0');
    }
    setAttr(wm, 'opacity', st.wm.toFixed(3));
  }

  if (forced) {
    var t0 = Number(window.__RAXON_INTRO_T__) || 0;
    draw(state(t0));
    window.__raxonIntroSeek = function (t) { draw(state(Number(t) || 0)); };
    return;
  }

  var start = 0;
  function tick(now) {
    if (!mount) { return; }
    if (!start) { start = now; }
    var t = now - start;
    draw(state(t));
    /* The bundle starts loading while the composition fades out, so the parse
       lands on the last quiet stretch instead of the middle of the build. */
    if (t >= 1250) { boot(); }
    if (t >= 1900) { remove(); return; }
    window.requestAnimationFrame(tick);
  }
  window.requestAnimationFrame(tick);
  /* A rotation mid-entrance only re-measures; the running tick picks it up. */
  window.addEventListener('resize', measure);
})();

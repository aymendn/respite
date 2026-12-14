// Dot sky: draws a painted sky as a lattice of soft dots (WebGL).
// Clouds drift on their own and bend around the pointer. At night the same
// dots turn into a moonlit sky with twinkling stars and the odd shooting star.
// One file for the app (break screens, onboarding, settings) and the website.
// `bare: true` draws only the cloud dots on a transparent canvas, for use on a plain page.
(function () {
  "use strict";

  var VERT = "attribute vec2 p; void main(){ gl_Position = vec4(p, 0.0, 1.0); }";

  var FRAG = [
    "precision highp float;",
    "uniform sampler2D uTex;",
    "uniform vec2 uRes;",
    "uniform float uDpr;",
    "uniform float uAspect;",   // image width / height
    "uniform float uTime;",
    "uniform vec2 uMouse;",     // 0..1 in canvas space
    "uniform float uHover;",
    "uniform float uSpeed;",
    "uniform float uNight;",    // 0 day .. 1 night
    "uniform vec2 uSky;",       // open sky: red channel, luma
    "uniform float uAnchor;",   // which part of the image stays in view: 0 top .. 1 bottom
    "uniform float uGap;",      // dot spacing in CSS px
    "uniform vec3 uMoon;",      // CSS px centre + radius, radius 0 = no moon
    "uniform float uStars;",    // share of sky cells that hold a star
    "uniform float uBare;",
    "uniform float uLift;",
    "uniform float uZoom;",
    "uniform float uSolid;",    // bare: 1 fills cloud bodies with the page colour, 0 leaves only the dots     // below 1 the painting sits smaller, anchored to its bottom edge     // share of the canvas height kept as open sky above the painting     // 1: clouds only, on transparent

    "float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }",
    "float b2(vec2 a) { return mod(a.x * 2.0 + a.y * 3.0, 4.0); }",
    "float bayer(vec2 c) { vec2 m = mod(c, 4.0); return (b2(mod(m, 2.0)) * 4.0 + b2(floor(m / 2.0)) + 0.5) / 16.0 - 0.5; }",

    // Fit the painting like CSS cover into the canvas below uLift; above it, the painting's top row
    // (open sky) carries on. Sideways it mirrors, so the wind can pan forever.
    "vec2 cover(vec2 uv, float ca) {",
    "  uv.y = (uv.y - uLift) / (1.0 - uLift);",
    "  ca /= 1.0 - uLift;",
    "  vec2 vis = (ca > uAspect ? vec2(1.0, uAspect / ca) : vec2(ca / uAspect, 1.0)) / uZoom;",
    "  vec2 slack = 1.0 - vis;",
    "  vec2 img = vec2(slack.x * 0.5, slack.y * uAnchor) + uv * vis;",
    "  return vec2(1.0 - abs(mod(img.x, 2.0) - 1.0), clamp(img.y, 0.004, 0.999));",
    "}",
    // How far above the painting's top edge a point is (0 inside the painting).
    "float above(vec2 uv, float ca) {",
    "  uv.y = (uv.y - uLift) / (1.0 - uLift);",
    "  ca /= 1.0 - uLift;",
    "  vec2 vis = (ca > uAspect ? vec2(1.0, uAspect / ca) : vec2(ca / uAspect, 1.0)) / uZoom;",
    "  return smoothstep(0.03, -0.02, (1.0 - vis.y) * uAnchor + uv.y * vis.y);",
    "}",

    "float disc(float d, float r, float aa) { return smoothstep(r + aa, r - aa, d); }",

    "void main() {",
    "  vec2 size = uRes / uDpr;",
    "  vec2 css = vec2(gl_FragCoord.x, uRes.y - gl_FragCoord.y) / uDpr;",
    "  float ca = size.x / max(size.y, 1.0);",
    "  float g = uGap;",
    "  float aa = 0.75 / uDpr;",

    // Hex lattice: nearest centre of two offset rectangular grids.
    "  vec2 L = vec2(g, g * 1.7320508);",
    "  vec2 cA = (floor(css / L) + 0.5) * L;",
    "  vec2 cB = floor((css - L * 0.5) / L) * L + L;",
    "  vec2 cc = distance(css, cA) < distance(css, cB) ? cA : cB;",
    "  vec2 cell = floor(cc / (L * 0.5) + 0.5);",
    "  float dd = distance(css, cc);",
    "  vec2 nuv = cc / size;",
    "  vec2 puv = css / size;",
    "  float t = uTime;",

    // Slow breathing of the whole field.
    "  float w1 = sin(nuv.x * 9.0 + nuv.y * 6.0 - t * 0.62);",
    "  float w2 = cos(nuv.x * 17.0 - nuv.y * 11.0 + t * 0.85);",
    "  float w3 = sin((nuv.x - nuv.y) * 24.0 + t * 1.2);",
    "  float drift = (w1 * 0.45 + w2 * 0.35 + w3 * 0.2) * 0.055;",

    // The pointer parts the clouds and swirls them as it moves.
    "  vec2 d = (nuv - uMouse) * vec2(ca, 1.0);",
    "  float dl = length(d);",
    "  float field = smoothstep(0.22, 0.0, dl) * uHover;",
    "  vec2 dir = dl > 0.001 ? d / dl : vec2(0.0);",
    "  vec2 sw = vec2(-dir.y, dir.x);",
    "  vec2 wind = vec2(sin(t * 0.045) * 0.018 + t * 0.0009, cos(t * 0.06) * 0.004);",
    "  vec2 off = wind + vec2(w1, w2) * 0.0025 + (dir * 0.008 + sw * 0.012 * uSpeed) * field;",

    "  vec3 col = texture2D(uTex, cover(nuv + off, ca)).rgb;",
    // Above the painting the backdrop is blurred sideways, so the open sky there doesn't streak.
    "  vec2 bp = puv + off * 0.4;",
    "  vec3 sharp = texture2D(uTex, cover(bp, ca)).rgb;",
    "  vec3 base = sharp;",
    "  float up = above(bp, ca);",
    "  if (up > 0.0) base = mix(sharp, (sharp * 2.0 + texture2D(uTex, cover(bp + vec2(0.025, 0.0), ca)).rgb",
    "    + texture2D(uTex, cover(bp - vec2(0.025, 0.0), ca)).rgb + texture2D(uTex, cover(bp + vec2(0.06, 0.0), ca)).rgb",
    "    + texture2D(uTex, cover(bp - vec2(0.06, 0.0), ca)).rgb) / 6.0, up);",
    "  float luma = dot(col, vec3(0.299, 0.587, 0.114));",
    "  float bright = smoothstep(uSky.x + 0.01, 0.76, col.r);",
    // Grey cloud shadows count as cloud; deeper blue sky (as at the top of a gradient) does not.
    "  float shadow = smoothstep(uSky.y - 0.01, uSky.y - 0.13, luma) * (1.0 - smoothstep(0.18, 0.32, col.b - col.r));",
    "  float cloud = clamp(bright + shadow * 0.7, 0.0, 1.0);",
    "  float bay = bayer(cell);",

    "  float skyD = 0.20 + drift * 0.45 + bay * 0.15;",
    "  float cloudD = mix(0.28, 0.97, pow(bright, 0.82)) - shadow * 0.14 + drift * 1.15 + bay * 0.22;",
    "  float dens = clamp(mix(skyD, cloudD, cloud) + field * 0.16 * cloud, 0.08, 0.999);",
    "  float dotM = disc(dd, dens * g * 0.46, aa);",

    // Day palette.
    // Between the dots, clouds take a calm blue-grey instead of the painting, so only the dots draw them.
    "  vec3 gapD = mix(vec3(0.36, 0.53, 0.72), vec3(0.55, 0.67, 0.81), smoothstep(0.2, 0.9, bright));",
    "  vec3 bgD = mix(base * 1.04, gapD, smoothstep(0.04, 0.35, cloud));",
    "  vec3 brightDotD = mix(vec3(0.66, 0.82, 0.95), vec3(0.99, 0.995, 1.0), smoothstep(0.15, 0.72, bright));",
    "  vec3 dotD = mix(base + vec3(0.14, 0.18, 0.22), mix(vec3(0.30, 0.55, 0.76), brightDotD, smoothstep(0.0, 0.25, bright)), cloud);",
    "  float strD = mix(0.24, mix(0.55, 0.96, clamp(bright * 1.25 + shadow * 0.5, 0.0, 1.0)), cloud);",

    // Night palette: deep blue sky, clouds lit silver by the moon.
    "  float moonLight = uMoon.z > 0.0 ? smoothstep(uMoon.z * 16.0, 0.0, distance(cc, uMoon.xy)) : 0.0;",
    "  vec3 skyTop = vec3(0.075, 0.115, 0.235), skyLow = vec3(0.165, 0.205, 0.360);",
    "  vec3 bgN = mix(skyTop, skyLow, smoothstep(0.0, 1.0, nuv.y)) + base * vec3(0.03, 0.04, 0.06) + bright * vec3(0.05, 0.06, 0.08) + moonLight * vec3(0.05, 0.06, 0.08);",
    "  vec3 brightDotN = mix(vec3(0.42, 0.50, 0.70), vec3(0.86, 0.89, 0.97), smoothstep(0.15, 0.72, bright)) + moonLight * vec3(0.07, 0.07, 0.05) * bright;",
    "  vec3 dotN = mix(mix(skyTop, skyLow, nuv.y) + vec3(0.06, 0.08, 0.12) + moonLight * 0.05, mix(vec3(0.26, 0.33, 0.52), brightDotN, smoothstep(0.0, 0.25, bright)), cloud);",
    "  float strN = mix(0.30 + moonLight * 0.2, mix(0.5, 0.92, clamp(bright * 1.25 + shadow * 0.5, 0.0, 1.0)), cloud);",

    "  vec3 bg = mix(bgD, bgN, uNight);",
    "  vec3 dc = mix(dotD, dotN, uNight);",
    "  float st = mix(strD, strN, uNight);",
    "  vec3 c = mix(bg, dc, dotM * st);",

    "  float open = 1.0 - smoothstep(0.08, 0.45, cloud);",

    // Stars: a few sky cells twinkle on their own clock.
    "  if (uStars > 0.0 && uNight > 0.01) {",
    "    float h = hash(cell);",
    "    if (h > 1.0 - uStars) {",
    "      float k = fract(h * 91.7);",
    "      float big = step(0.85, fract(h * 57.1));",
    "      float tw = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(t * (0.5 + k * 1.6) + h * 300.0), 3.0);",
    "      float r = g * mix(0.11 + 0.07 * fract(h * 37.3), 0.24, big);",
    "      vec3 sc = mix(vec3(1.0, 0.95, 0.84), vec3(0.85, 0.92, 1.0), fract(h * 13.1));",
    "      float high = smoothstep(0.95, 0.15, nuv.y);",
    "      c = mix(c, sc, disc(dd, r, aa) * mix(0.7, 1.0, big) * tw * open * high * uNight);",
    "    }",

    // Shooting star every few seconds, drawn with the same dots.
    "    float P = 13.0;",
    "    float n = floor(t / P);",
    "    float ph = t - n * P;",
    "    if (ph < 1.4) {",
    "      float r1 = hash(vec2(n, 3.1)), r2 = hash(vec2(n, 7.7)), r3 = hash(vec2(n, 1.9));",
    "      vec2 sdir = normalize(vec2(-0.86 + r3 * 0.3, 0.5));",
    "      vec2 start = vec2(size.x * (0.35 + 0.6 * r1), size.y * (0.04 + 0.30 * r2));",
    "      vec2 head = start + sdir * ph * max(size.x, 600.0) * 0.32;",
    "      vec2 v = cc - head;",
    "      float along = dot(v, -sdir);",
    "      float perp = abs(dot(v, vec2(-sdir.y, sdir.x)));",
    "      float len = 140.0;",
    "      float env = smoothstep(0.0, 0.2, ph) * smoothstep(1.4, 0.9, ph);",
    "      float on = step(0.0, along + g * 0.5) * step(along, len) * step(perp, g * 0.62);",
    "      float fade = pow(1.0 - clamp(along / len, 0.0, 1.0), 1.6);",
    "      c = mix(c, vec3(1.0, 0.97, 0.9), disc(dd, g * (0.14 + 0.2 * fade), aa) * on * fade * env * open * uNight);",
    "    }",
    "  }",

    // The moon: a small crescent on a finer dot grid, with a soft glow. Clouds pass in front.
    "  if (uMoon.z > 0.0 && uNight > 0.01) {",
    "    float R = uMoon.z;",
    "    float fg = g * 0.5;",
    "    vec2 fc = (floor(css / fg) + 0.5) * fg;",
    "    float fdd = distance(css, fc);",
    "    float md = distance(fc, uMoon.xy) / R;",
    "    float cut = distance(fc, uMoon.xy + vec2(-0.42, -0.28) * R) / R;",
    "    float disk = step(md, 1.0);",
    "    float lit = disk * smoothstep(0.86, 0.98, cut);",
    "    float behind = 1.0 - smoothstep(0.1, 0.6, cloud);",
    "    vec3 mc = vec3(1.0, 0.96, 0.86);",
    "    float glowD = distance(css, uMoon.xy) / R;",
    "    c += vec3(0.10, 0.11, 0.14) * pow(smoothstep(5.0, 0.9, glowD), 2.0) * (0.5 + 0.5 * behind) * uNight;",
    "    c = mix(c, mc * 0.42, disc(fdd, fg * 0.30, aa) * disk * (1.0 - lit) * 0.35 * behind * uNight);",
    "    c = mix(c, mc, disc(fdd, fg * 0.42, aa) * lit * behind * uNight);",
    "  }",

    "  if (uBare > 0.5) {",
    "    vec3 tintD = mix(vec3(0.55, 0.66, 0.80), vec3(0.74, 0.82, 0.91), smoothstep(0.2, 0.9, bright));",
    "    vec3 tintN = mix(vec3(0.24, 0.31, 0.49), vec3(0.56, 0.63, 0.80), smoothstep(0.2, 0.9, bright));",
    // Dots on the page colour; inside a cloud the page colour is solid, so the clouds hide what's behind.
    "    float a = dotM * smoothstep(0.28, 0.5, cloud) * mix(0.75, 1.0, bright) * smoothstep(0.0, 0.3, nuv.y);",
    "    a *= mix(1.0, 0.55, uNight);",
    "    vec3 paper = mix(vec3(0.957, 0.965, 0.976), vec3(0.055, 0.086, 0.157), uNight);",
    "    float body = smoothstep(0.3, 0.36, cloud) * uSolid;",
    "    float cover = max(body, a);",
    "    vec3 rgb = mix(paper, mix(tintD, tintN, uNight), a / max(cover, 0.001));",
    "    gl_FragColor = vec4(rgb * cover, cover);",
    "    return;",
    "  }",
    "  gl_FragColor = vec4(c, 1.0);",
    "}"
  ].join("\n");

  var instances = [];
  var night = 0, nightTarget = 0;
  var reduce = window.matchMedia && matchMedia("(prefers-reduced-motion: reduce)").matches;

  function shader(gl, type, src) {
    var s = gl.createShader(type);
    gl.shaderSource(s, src);
    gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) { console.warn(gl.getShaderInfoLog(s)); return null; }
    return s;
  }

  // The most common colour in the image is its open sky; clouds are judged against it.
  function skyTone(img) {
    var w = 64, h = 40, cv = document.createElement("canvas");
    cv.width = w; cv.height = h;
    var cx = cv.getContext("2d");
    cx.drawImage(img, 0, 0, w, h);
    var px = cx.getImageData(0, 0, w, h).data, bins = {}, best = null, bestN = 0;
    for (var i = 0; i < px.length; i += 4) {
      var key = (px[i] >> 4) + "," + (px[i + 1] >> 4) + "," + (px[i + 2] >> 4);
      var b = bins[key] || (bins[key] = { n: 0, r: 0, g: 0, b: 0 });
      b.n++; b.r += px[i]; b.g += px[i + 1]; b.b += px[i + 2];
      if (b.n > bestN) { bestN = b.n; best = b; }
    }
    var r = best.r / best.n / 255, g = best.g / best.n / 255, bl = best.b / best.n / 255;
    return [r, 0.299 * r + 0.587 * g + 0.114 * bl];
  }

  function mount(canvas, opt) {
    opt = opt || {};
    var gl = canvas.getContext("webgl", { alpha: !!opt.bare, premultipliedAlpha: true, antialias: false, depth: false, stencil: false });
    if (!gl) return null;
    var vs = shader(gl, gl.VERTEX_SHADER, VERT), fs = shader(gl, gl.FRAGMENT_SHADER, FRAG);
    if (!vs || !fs) return null;
    var prog = gl.createProgram();
    gl.attachShader(prog, vs); gl.attachShader(prog, fs); gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) return null;
    gl.useProgram(prog);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, -1, 1, 1, -1, 1, 1]), gl.STATIC_DRAW);
    var loc = gl.getAttribLocation(prog, "p");
    gl.enableVertexAttribArray(loc);
    gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
    var tex = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, tex);
    [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T].forEach(function (k) { gl.texParameteri(gl.TEXTURE_2D, k, gl.CLAMP_TO_EDGE); });
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);

    var U = {};
    ["uTex", "uRes", "uDpr", "uAspect", "uTime", "uMouse", "uHover", "uSpeed", "uNight", "uSky", "uAnchor", "uGap", "uMoon", "uStars", "uBare", "uLift", "uZoom", "uSolid"]
      .forEach(function (n) { U[n] = gl.getUniformLocation(prog, n); });
    gl.uniform1i(U.uTex, 0);
    gl.uniform1f(U.uAnchor, opt.anchor == null ? 0.5 : opt.anchor);
    gl.uniform1f(U.uGap, opt.gap || 7);
    gl.uniform1f(U.uStars, opt.bare ? 0 : opt.stars == null ? 0.0035 : opt.stars);
    gl.uniform1f(U.uBare, opt.bare ? 1 : 0);
    gl.uniform1f(U.uLift, opt.lift || 0);
    gl.uniform1f(U.uZoom, opt.zoom || 1);
    gl.uniform1f(U.uSolid, opt.solid === false ? 0 : 1);

    var ptr = { x: 0.5, y: 0.5, on: false }, m = { x: 0.5, y: 0.5, on: 0, speed: 0 };
    // Visible until the observer says otherwise: in a web view inside a window that was hidden when the page
    // loaded, the first visibility report can be late.
    var self = { canvas: canvas, ready: false, visible: true, w: 1, h: 1, ptr: ptr };
    var t0 = performance.now() - (opt.offset || 0) * 1000;

    var host = opt.hover || canvas.parentElement;
    function move(e) {
      var r = canvas.getBoundingClientRect();
      ptr.x = (e.clientX - r.left) / r.width; ptr.y = (e.clientY - r.top) / r.height; ptr.on = true;
    }
    host.addEventListener("pointermove", move);
    host.addEventListener("pointerdown", move);
    host.addEventListener("pointerleave", function () { ptr.on = false; });

    function resize() {
      var r = canvas.getBoundingClientRect(), dpr = Math.min(window.devicePixelRatio || 1, 2);
      var w = Math.max(1, Math.round(r.width * dpr)), h = Math.max(1, Math.round(r.height * dpr));
      if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; gl.viewport(0, 0, w, h); }
      self.w = r.width; self.h = r.height;
      gl.uniform2f(U.uRes, w, h);
      gl.uniform1f(U.uDpr, dpr);
      var moon = opt.moon ? opt.moon(r.width, r.height) : [0, 0, 0];
      gl.uniform3f(U.uMoon, moon[0], moon[1], moon[2]);
      if (self.ready) draw(performance.now());
    }

    function draw(now) {
      var dx = ptr.x - m.x, dy = ptr.y - m.y;
      m.x += dx * 0.12; m.y += dy * 0.12;
      m.on += ((ptr.on ? 1 : 0) - m.on) * 0.08;
      m.speed += (Math.min(1, Math.hypot(dx, dy) * 18) - m.speed) * 0.12;
      gl.uniform1f(U.uTime, reduce ? 0 : (now - t0) / 1000);
      gl.uniform2f(U.uMouse, m.x, m.y);
      gl.uniform1f(U.uHover, m.on);
      gl.uniform1f(U.uSpeed, m.speed);
      gl.uniform1f(U.uNight, night);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
    }
    self.draw = draw;

    var img = new Image();
    img.decoding = "async";
    img.onload = function () {
      gl.uniform1f(U.uAspect, img.naturalWidth / img.naturalHeight);
      var tone = skyTone(img);
      gl.uniform2f(U.uSky, tone[0], tone[1]);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, tex);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, img);
      self.ready = true;
      resize();
      canvas.classList.add("on");
      kick();
    };
    img.src = opt.src;

    new ResizeObserver(resize).observe(canvas);
    new IntersectionObserver(function (es) { self.visible = es[0].isIntersecting; if (self.visible) kick(); }).observe(canvas);
    instances.push(self);
    return self;
  }

  var raf = 0;
  function frame(now) {
    raf = 0;
    night += (nightTarget - night) * 0.06;
    if (Math.abs(nightTarget - night) < 0.002) night = nightTarget;
    var any = false;
    instances.forEach(function (s) { if (s.ready && s.visible) { s.draw(now); any = true; } });
    if (any && (!reduce || night !== nightTarget)) raf = requestAnimationFrame(frame);
  }
  function kick() { if (!raf) raf = requestAnimationFrame(frame); }
  function wake() { instances.forEach(function (s) { s.visible = true; }); kick(); }
  document.addEventListener("visibilitychange", function () { if (!document.hidden) wake(); });

  window.Sky = {
    mount: mount,
    setNight: function (on, instant) { nightTarget = on ? 1 : 0; if (instant) night = nightTarget; kick(); },
    instances: instances,
    // For hosts that know better than the page when it comes on screen (a web view in a window shown later).
    wake: wake,
    // For hosts that see the pointer themselves (the app's web view takes no clicks): x, y in 0..1.
    pointer: function (x, y, on) {
      instances.forEach(function (s) { s.ptr.x = x; s.ptr.y = y; s.ptr.on = on !== false; });
      kick();
    }
  };
})();

// Respite's ambient scenes, drawn live with WebGL at the display's frame rate.
// The fragment shaders are a direct port of the Metal source in Respite/Shared/AuroraBackground.swift,
// with the same uniforms: (width, height, time, warmth) and (tint.rgb, light).
//
// Usage: <canvas data-scene="aurora|silk|water|drift" data-scale="1"></canvas>
// data-scale lowers the render resolution (the full-page sky uses 0.5: it's soft, so nobody can tell).
// Off-screen canvases and hidden tabs don't draw. Reduce Motion shows a single still frame.
(function () {
  "use strict";

  var COMMON = [
    "precision highp float;",
    "uniform vec4 uA; // width, height, time, warmth",
    "uniform vec4 uB; // tint.rgb, light",
    "float rHash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }",
    "vec2 rHash2(vec2 p) { return vec2(rHash(p), rHash(p + 17.31)); }",
    "float rNoise(vec2 p) {",
    "  vec2 i = floor(p); vec2 f = fract(p);",
    "  float a = rHash(i); float b = rHash(i + vec2(1.0, 0.0));",
    "  float c = rHash(i + vec2(0.0, 1.0)); float d = rHash(i + vec2(1.0, 1.0));",
    "  vec2 u = f * f * (3.0 - 2.0 * f);",
    "  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);",
    "}",
    "float rFbm(vec2 p) {",
    "  float v = 0.0; float a = 0.5;",
    "  for (int i = 0; i < 5; i++) { v += a * rNoise(p); p = p * 2.03 + vec2(17.0, 9.0); a *= 0.5; }",
    "  return v;",
    "}",
    "vec3 nightDeep(vec3 tint) { return vec3(0.025, 0.035, 0.07) + tint * 0.03; }",
    "vec3 nightMid(vec3 tint) { return mix(vec3(0.10, 0.20, 0.36), tint, 0.25) * 0.62; }",
    "vec3 ice(vec3 tint) { return mix(tint, vec3(1.0), 0.6); }",
    "float vignette(vec2 uv) { return mix(0.55, 1.05, smoothstep(1.25, 0.25, length(uv - vec2(0.5, 0.45)) * 1.3)); }",
    "vec4 finish(vec3 c, vec3 tint, vec2 uv, float light) {",
    "  if (light < 0.5) { return vec4(c * vignette(uv), 1.0); }",
    "  vec3 h = max(c - nightDeep(tint), 0.0);",
    "  float k = clamp(dot(h, vec3(0.299, 0.587, 0.114)) * 2.4, 0.0, 1.0);",
    "  vec3 pale = mix(vec3(0.965, 0.98, 0.99), ice(tint), 0.3);",
    "  vec3 ink = mix(tint, vec3(0.1, 0.25, 0.45), 0.25);",
    "  vec3 col = mix(pale, ink, k * 0.7);",
    "  col *= mix(1.0, 0.93, smoothstep(0.35, 1.0, length(uv - 0.5) * 1.4));",
    "  return vec4(col, 1.0);",
    "}",
    // Metal's uv has y growing downwards.
    "vec2 sceneUV() { return vec2(gl_FragCoord.x / uA.x, 1.0 - gl_FragCoord.y / uA.y); }",
  ].join("\n");

  var SCENES = {
    aurora: [
      "void main() {",
      "  vec2 size = uA.xy; float time = uA.z; float warmth = uA.w; vec3 tint = uB.rgb;",
      "  vec2 uv = sceneUV();",
      "  float aspect = size.x / max(size.y, 1.0);",
      "  vec2 p = vec2(uv.x * aspect, uv.y) * 1.4;",
      "  float t = time * 0.035;",
      "  vec2 q = vec2(rFbm(p + vec2(0.0, t)), rFbm(p + vec2(5.2, -t * 0.8)));",
      "  vec2 r = vec2(rFbm(p + 3.0 * q + vec2(1.7, 9.2) + t * 0.6), rFbm(p + 3.0 * q + vec2(8.3, 2.8) - t * 0.4));",
      "  float f = rFbm(p + 2.5 * r);",
      "  vec3 c = mix(nightDeep(tint), nightMid(tint), smoothstep(0.15, 0.75, f));",
      "  c = mix(c, tint * 0.62, smoothstep(0.42, 1.0, length(q)) * 0.68);",
      "  c = mix(c, ice(tint) * 0.55, smoothstep(0.55, 1.0, r.x * f * 1.5) * warmth * 0.5);",
      "  gl_FragColor = finish(c, tint, uv, uB.w);",
      "}",
    ],
    silk: [
      "void main() {",
      "  vec2 size = uA.xy; float time = uA.z; vec3 tint = uB.rgb;",
      "  vec2 uv = sceneUV();",
      "  vec2 p = (uv - 0.5) * vec2(size.x / max(size.y, 1.0), 1.0);",
      "  float t = time * 0.09;",
      "  vec3 c = mix(nightDeep(tint), nightMid(tint) * 0.8, smoothstep(1.0, 0.0, uv.y));",
      "  for (int i = 0; i < 5; i++) {",
      "    float fi = float(i);",
      "    float y = p.y + 0.16 * sin(p.x * 1.3 + t * (1.0 + fi * 0.23) + fi * 1.7)",
      "              + 0.07 * sin(p.x * 2.9 - t * 0.8 + fi * 2.3)",
      "              + 0.03 * rNoise(vec2(p.x * 2.0 + t, fi * 3.1));",
      "    float d = y - (fi - 2.0) * 0.085;",
      "    float width = 0.018 + 0.012 * sin(p.x * 2.0 + t + fi);",
      "    float band = exp(-d * d / (width * width));",
      "    float sheen = 0.55 + 0.45 * sin(p.x * 3.0 - t * 2.0 + fi);",
      "    vec3 ribbon = mix(tint, ice(tint), fi / 5.0);",
      "    c += ribbon * band * sheen * 0.32;",
      "    c += ribbon * exp(-abs(d) * 9.0) * 0.035;",
      "  }",
      "  gl_FragColor = finish(c, tint, uv, uB.w);",
      "}",
    ],
    water: [
      "void main() {",
      "  vec2 size = uA.xy; float time = uA.z; vec3 tint = uB.rgb;",
      "  vec2 uv = sceneUV();",
      "  float aspect = size.x / max(size.y, 1.0);",
      "  float t = time * 0.12 + 23.0;",
      "  vec2 p = mod(vec2(uv.x * aspect, uv.y) * 5.0, 6.28318) - 250.0;",
      "  vec2 i = p; float c = 1.0; float inten = 0.005;",
      "  for (int n = 0; n < 5; n++) {",
      "    float tt = t * (1.0 - (3.5 / float(n + 1)));",
      "    i = p + vec2(cos(tt - i.x) + sin(tt + i.y), sin(tt - i.y) + cos(tt + i.x));",
      "    c += 1.0 / length(vec2(p.x / (sin(i.x + tt) / inten), p.y / (cos(i.y + tt) / inten)));",
      "  }",
      "  c /= 5.0;",
      "  c = 1.17 - pow(c, 1.4);",
      "  float lightK = pow(abs(c), 8.0);",
      "  vec3 water = mix(nightDeep(tint) * 1.2, nightMid(tint), uv.y);",
      "  vec3 col = water + mix(tint, ice(tint), 0.35) * lightK * 0.45;",
      "  gl_FragColor = finish(col, tint, uv, uB.w);",
      "}",
    ],
    drift: [
      "void main() {",
      "  vec2 size = uA.xy; float t = uA.z; vec3 tint = uB.rgb;",
      "  vec2 uv = sceneUV();",
      "  vec2 p = vec2(uv.x * size.x / max(size.y, 1.0), uv.y);",
      "  vec3 c = mix(nightMid(tint) * 0.7, nightDeep(tint), uv.y);",
      "  for (int layer = 0; layer < 3; layer++) {",
      "    float fl = float(layer);",
      "    float scale = 4.0 + fl * 3.5;",
      "    float speed = 0.025 + fl * 0.012;",
      "    vec2 g = p * scale + vec2(fl * 7.3, t * speed * scale);",
      "    vec2 id = floor(g);",
      "    vec2 f = fract(g) - 0.5;",
      "    float h = rHash(id + fl * 31.0);",
      "    if (h > 0.55) { continue; }",
      "    vec2 pos = (rHash2(id + fl * 13.0) - 0.5) * 0.5;",
      "    pos += 0.08 * vec2(sin(t * 0.3 + h * 6.28), cos(t * 0.25 + h * 4.0));",
      "    float d = length(f - pos);",
      "    float radius = 0.05 + 0.08 * rHash(id + 5.0);",
      "    float twinkle = 0.65 + 0.35 * sin(t * (0.6 + h) + h * 40.0);",
      "    float b = smoothstep(radius, 0.0, d);",
      "    float glow = exp(-d * d * 30.0) * 0.25;",
      "    float depth = 1.0 / (1.0 + fl * 0.8);",
      "    c += mix(tint, ice(tint), h) * (b * b * 0.8 + glow) * twinkle * depth * 0.55;",
      "  }",
      "  gl_FragColor = finish(c, tint, uv, uB.w);",
      "}",
    ],
  };

  var VERTEX = "attribute vec2 a; void main() { gl_Position = vec4(a, 0.0, 1.0); }";

  // Default Aurora app colour, as the app uses it: #4BCFD6 on dark, #3D8FB1 on light.
  var TINTS = { dark: [0x4b / 255, 0xcf / 255, 0xd6 / 255], light: [0x3d / 255, 0x8f / 255, 0xb1 / 255] };

  var reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
  var start = performance.now() / 1000 - 40; // like the app: start 40 s in, so the scene is already settled
  var views = [];

  function compile(gl, type, src) {
    var s = gl.createShader(type);
    gl.shaderSource(s, src);
    gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
    return s;
  }

  function View(canvas) {
    var gl = canvas.getContext("webgl", { antialias: false, alpha: false, premultipliedAlpha: false, powerPreference: "low-power" });
    if (!gl) throw new Error("no webgl");
    var prog = gl.createProgram();
    gl.attachShader(prog, compile(gl, gl.VERTEX_SHADER, VERTEX));
    gl.attachShader(prog, compile(gl, gl.FRAGMENT_SHADER, COMMON + "\n" + SCENES[canvas.dataset.scene].join("\n")));
    gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(prog));
    gl.useProgram(prog);
    var buf = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, buf);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    var loc = gl.getAttribLocation(prog, "a");
    gl.enableVertexAttribArray(loc);
    gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);

    this.canvas = canvas;
    this.gl = gl;
    this.uA = gl.getUniformLocation(prog, "uA");
    this.uB = gl.getUniformLocation(prog, "uB");
    this.scale = parseFloat(canvas.dataset.scale || "1");
    this.visible = true;
    this.dirty = true;
  }

  View.prototype.draw = function (time) {
    var c = this.canvas, gl = this.gl;
    var dpr = Math.min(window.devicePixelRatio || 1, 2) * this.scale;
    var w = Math.max(1, Math.round(c.clientWidth * dpr)), h = Math.max(1, Math.round(c.clientHeight * dpr));
    if (c.width !== w || c.height !== h) { c.width = w; c.height = h; }
    gl.viewport(0, 0, w, h);
    var dark = document.documentElement.dataset.theme === "dark";
    var tint = dark ? TINTS.dark : TINTS.light;
    gl.uniform4f(this.uA, w, h, time, 0.3);
    gl.uniform4f(this.uB, tint[0], tint[1], tint[2], dark ? 0 : 1);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    this.dirty = false;
  };

  function frame(now) {
    var still = reduceMotion.matches;
    var t = still ? 40 : now / 1000 - start;
    for (var i = 0; i < views.length; i++) {
      var v = views[i];
      if (v.visible && (!still || v.dirty)) v.draw(t);
    }
    requestAnimationFrame(frame);
  }

  function init() {
    var canvases = document.querySelectorAll("canvas[data-scene]");
    var io = "IntersectionObserver" in window ? new IntersectionObserver(function (entries) {
      entries.forEach(function (e) { e.target._view.visible = e.isIntersecting; e.target._view.dirty = true; });
    }) : null;
    for (var i = 0; i < canvases.length; i++) {
      var canvas = canvases[i];
      try {
        var v = new View(canvas);
        canvas._view = v;
        views.push(v);
        if (io) io.observe(canvas);
      } catch (err) {
        // No WebGL: the canvas's fallback (a still gradient or a video) shows instead.
        document.documentElement.classList.add("no-webgl");
        canvas.remove();
      }
    }
    function markDirty() { views.forEach(function (v) { v.dirty = true; }); }
    new MutationObserver(markDirty).observe(document.documentElement, { attributes: true, attributeFilter: ["data-theme"] });
    window.addEventListener("resize", markDirty);
    reduceMotion.addEventListener("change", markDirty);
    if (views.length) requestAnimationFrame(frame);
  }

  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init);
  else init();
})();

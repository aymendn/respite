import SwiftUI
import MetalKit

/// Slow, relaxing GPU-drawn scenes used behind onboarding and as break backgrounds.
/// Every scene is tinted by the user's app colour.
enum AmbientScene: String, CaseIterable, Identifiable {
    case aurora, silk, water, drift
    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var fragmentName: String {
        switch self {
        case .aurora: "auroraFragment"
        case .silk: "silkFragment"
        case .water: "waterFragment"
        case .drift: "driftFragment"
        }
    }
}

/// Full-bleed animated scene drawn with Metal. Shaders are compiled at runtime by the OS, so building
/// the app doesn't need Xcode's separate Metal toolchain. Freezes when Reduce Motion is on.
struct AmbientBackground: NSViewRepresentable {
    var scene: AmbientScene = .aurora
    /// 0…1, how much of the light "ice" highlight to mix in (aurora only).
    var warmth: Double = 0.3
    var speed: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> NSView {
        guard let renderer = AmbientRenderer.shared else {
            // No Metal: a static gradient stand-in.
            let view = NSView()
            view.wantsLayer = true
            let gradient = CAGradientLayer()
            gradient.colors = [NSColor(srgbRed: 0.063, green: 0.195, blue: 0.355, alpha: 1).cgColor,
                               NSColor(srgbRed: 0.03, green: 0.06, blue: 0.12, alpha: 1).cgColor]
            view.layer = gradient
            return view
        }
        let view = MTKView(frame: .zero, device: renderer.device)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 30
        view.layer?.isOpaque = true
        view.delegate = context.coordinator
        context.coordinator.renderer = renderer
        update(view, context: context)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        update(view, context: context)
    }

    private func update(_ view: NSView, context: Context) {
        let drawer = context.coordinator
        drawer.scene = scene
        drawer.warmth = Float(warmth)
        drawer.speed = speed
        // Reading the preference here keeps the scene in step with the chosen app colour and theme.
        let dark = context.environment.colorScheme == .dark
        drawer.light = !dark
        drawer.tint = AmbientRenderer.rgb(Preferences.shared.appColor.nsColor, dark: dark)
        (view as? MTKView)?.isPaused = reduceMotion
        if reduceMotion { (view as? MTKView)?.draw() }
    }

    func makeCoordinator() -> AmbientDrawer { AmbientDrawer() }

    static func dismantleNSView(_ view: NSView, coordinator: AmbientDrawer) {
        (view as? MTKView)?.isPaused = true
        (view as? MTKView)?.delegate = nil
    }
}

/// Kept for call sites that only want the aurora.
typealias AuroraBackground = AmbientBackground

final class AmbientDrawer: NSObject, MTKViewDelegate {
    var renderer: AmbientRenderer?
    var scene: AmbientScene = .aurora
    var warmth: Float = 0.3
    var speed: Double = 1
    var tint = SIMD3<Float>(0.29, 0.81, 0.84)
    var light = false
    private let start = CACurrentMediaTime() - 40

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let time = Float((CACurrentMediaTime() - start) * speed)
        renderer?.draw(scene, in: view, time: time, warmth: warmth, tint: tint, light: light)
    }
}

final class AmbientRenderer {
    static let shared = AmbientRenderer()

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private var pipelines: [AmbientScene: MTLRenderPipelineState] = [:]

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else { return nil }
        do {
            let library = try device.makeLibrary(source: Self.source, options: nil)
            for scene in AmbientScene.allCases {
                let descriptor = MTLRenderPipelineDescriptor()
                descriptor.vertexFunction = library.makeFunction(name: "ambientVertex")
                descriptor.fragmentFunction = library.makeFunction(name: scene.fragmentName)
                descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
                pipelines[scene] = try device.makeRenderPipelineState(descriptor: descriptor)
            }
        } catch {
            NSLog("Respite: ambient shaders failed: \(error)")
            return nil
        }
        self.device = device
        self.queue = queue
    }

    /// The colour as it looks in the given appearance, in sRGB components.
    static func rgb(_ color: NSColor, dark: Bool = true) -> SIMD3<Float> {
        var out = SIMD3<Float>(0.29, 0.81, 0.84)
        NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
            if let c = color.usingColorSpace(.sRGB) {
                out = SIMD3(Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent))
            }
        }
        return out
    }

    func draw(_ scene: AmbientScene, in view: MTKView, time: Float, warmth: Float, tint: SIMD3<Float>, light: Bool = false) {
        guard let pipeline = pipelines[scene],
              let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var uniforms = [
            SIMD4<Float>(Float(view.drawableSize.width), Float(view.drawableSize.height), time, warmth),
            SIMD4<Float>(tint.x, tint.y, tint.z, light ? 1 : 0),
        ]
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<SIMD4<Float>>.stride * 2, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    // All scenes run at very low frequencies and low contrast so they stay calm.
    private static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct VOut { float4 position [[position]]; float2 uv; };
    struct Uniforms { float4 a; float4 b; }; // a = (width, height, time, warmth), b = (tint.rgb, light ? 1 : 0)

    vertex VOut ambientVertex(uint vid [[vertex_id]]) {
        float2 p = float2((vid << 1) & 2, vid & 2);
        VOut o;
        o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
        o.uv = float2(p.x, 1.0 - p.y);
        return o;
    }

    static float rHash(float2 p) {
        p = fract(p * float2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    static float2 rHash2(float2 p) {
        return float2(rHash(p), rHash(p + 17.31));
    }

    static float rNoise(float2 p) {
        float2 i = floor(p);
        float2 f = fract(p);
        float a = rHash(i);
        float b = rHash(i + float2(1.0, 0.0));
        float c = rHash(i + float2(0.0, 1.0));
        float d = rHash(i + float2(1.0, 1.0));
        float2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
    }

    static float rFbm(float2 p) {
        float v = 0.0;
        float a = 0.5;
        for (int i = 0; i < 5; i++) {
            v += a * rNoise(p);
            p = p * 2.03 + float2(17.0, 9.0);
            a *= 0.5;
        }
        return v;
    }

    // Night tones derived from the tint, so every scene sits in the user's colour family.
    static float3 nightDeep(float3 tint) { return float3(0.025, 0.035, 0.07) + tint * 0.03; }
    static float3 nightMid(float3 tint)  { return mix(float3(0.10, 0.20, 0.36), tint, 0.25) * 0.62; }
    static float3 ice(float3 tint)       { return mix(tint, float3(1.0), 0.6); }

    static float vignette(float2 uv) {
        return mix(0.55, 1.05, smoothstep(1.25, 0.25, length(uv - float2(0.5, 0.45)) * 1.3));
    }

    // Final colour. Dark theme: the night scene with a vignette. Light theme: a pale sky where the
    // scene's light becomes soft colour, so every scene works on a bright background too.
    static float4 finish(float3 c, float3 tint, float2 uv, float light) {
        if (light < 0.5) { return float4(c * vignette(uv), 1.0); }
        float3 h = max(c - nightDeep(tint), 0.0);
        float k = clamp(dot(h, float3(0.299, 0.587, 0.114)) * 2.4, 0.0, 1.0);
        float3 pale = mix(float3(0.965, 0.98, 0.99), ice(tint), 0.3);
        float3 ink = mix(tint, float3(0.1, 0.25, 0.45), 0.25);
        float3 col = mix(pale, ink, k * 0.7);
        col *= mix(1.0, 0.93, smoothstep(0.35, 1.0, length(uv - 0.5) * 1.4));
        return float4(col, 1.0);
    }

    // Aurora: domain-warped noise, curtains of the tint over a night sky.
    fragment float4 auroraFragment(VOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
        float2 size = u.a.xy; float time = u.a.z; float warmth = u.a.w; float3 tint = u.b.rgb;
        float2 uv = in.uv;
        float aspect = size.x / max(size.y, 1.0);
        float2 p = float2(uv.x * aspect, uv.y) * 1.4;
        float t = time * 0.035;

        float2 q = float2(rFbm(p + float2(0.0, t)), rFbm(p + float2(5.2, -t * 0.8)));
        float2 r = float2(rFbm(p + 3.0 * q + float2(1.7, 9.2) + t * 0.6),
                          rFbm(p + 3.0 * q + float2(8.3, 2.8) - t * 0.4));
        float f = rFbm(p + 2.5 * r);

        float3 c = mix(nightDeep(tint), nightMid(tint), smoothstep(0.15, 0.75, f));
        c = mix(c, tint * 0.62, smoothstep(0.42, 1.0, length(q)) * 0.68);
        c = mix(c, ice(tint) * 0.55, smoothstep(0.55, 1.0, r.x * f * 1.5) * warmth * 0.5);
        return finish(c, tint, uv, u.b.w);
    }

    // Silk: soft ribbons of light that flow and fold slowly.
    fragment float4 silkFragment(VOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
        float2 size = u.a.xy; float time = u.a.z; float3 tint = u.b.rgb;
        float2 uv = in.uv;
        float2 p = (uv - 0.5) * float2(size.x / max(size.y, 1.0), 1.0);
        float t = time * 0.09;

        float3 c = mix(nightDeep(tint), nightMid(tint) * 0.8, smoothstep(1.0, 0.0, uv.y));
        for (int i = 0; i < 5; i++) {
            float fi = float(i);
            float y = p.y
                + 0.16 * sin(p.x * 1.3 + t * (1.0 + fi * 0.23) + fi * 1.7)
                + 0.07 * sin(p.x * 2.9 - t * 0.8 + fi * 2.3)
                + 0.03 * rNoise(float2(p.x * 2.0 + t, fi * 3.1));
            float offset = (fi - 2.0) * 0.085;
            float d = y - offset;
            float width = 0.018 + 0.012 * sin(p.x * 2.0 + t + fi);
            float band = exp(-d * d / (width * width));
            float sheen = 0.55 + 0.45 * sin(p.x * 3.0 - t * 2.0 + fi);
            float3 ribbon = mix(tint, ice(tint), fi / 5.0);
            c += ribbon * band * sheen * 0.32;
            c += ribbon * exp(-abs(d) * 9.0) * 0.035;   // soft halo
        }
        return finish(c, tint, uv, u.b.w);
    }

    // Water: slow caustic light, like sunlight on the floor of a pool.
    fragment float4 waterFragment(VOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
        float2 size = u.a.xy; float time = u.a.z; float3 tint = u.b.rgb;
        float2 uv = in.uv;
        float aspect = size.x / max(size.y, 1.0);
        float t = time * 0.12 + 23.0;
        float2 p = fmod(float2(uv.x * aspect, uv.y) * 5.0, 6.28318) - 250.0;
        float2 i = p;
        float c = 1.0;
        float inten = 0.005;
        for (int n = 0; n < 5; n++) {
            float tt = t * (1.0 - (3.5 / float(n + 1)));
            i = p + float2(cos(tt - i.x) + sin(tt + i.y), sin(tt - i.y) + cos(tt + i.x));
            c += 1.0 / length(float2(p.x / (sin(i.x + tt) / inten), p.y / (cos(i.y + tt) / inten)));
        }
        c /= 5.0;
        c = 1.17 - pow(c, 1.4);
        float light = pow(abs(c), 8.0);

        float3 water = mix(nightDeep(tint) * 1.2, nightMid(tint), uv.y);
        float3 col = water + mix(tint, ice(tint), 0.35) * light * 0.45;
        return finish(col, tint, uv, u.b.w);
    }

    // Drift: soft points of light rising slowly in three depth layers, gently twinkling.
    fragment float4 driftFragment(VOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
        float2 size = u.a.xy; float time = u.a.z; float3 tint = u.b.rgb;
        float2 uv = in.uv;
        float2 p = float2(uv.x * size.x / max(size.y, 1.0), uv.y);
        float t = time;

        float3 c = mix(nightMid(tint) * 0.7, nightDeep(tint), uv.y);
        for (int layer = 0; layer < 3; layer++) {
            float fl = float(layer);
            float scale = 4.0 + fl * 3.5;
            float speed = 0.025 + fl * 0.012;
            float2 g = p * scale + float2(fl * 7.3, t * speed * scale);
            float2 id = floor(g);
            float2 f = fract(g) - 0.5;
            float h = rHash(id + fl * 31.0);
            if (h > 0.55) { continue; }                 // leave most cells empty
            float2 pos = (rHash2(id + fl * 13.0) - 0.5) * 0.5;
            pos += 0.08 * float2(sin(t * 0.3 + h * 6.28), cos(t * 0.25 + h * 4.0));
            float d = length(f - pos);
            float radius = 0.05 + 0.08 * rHash(id + 5.0);
            float twinkle = 0.65 + 0.35 * sin(t * (0.6 + h) + h * 40.0);
            float b = smoothstep(radius, 0.0, d);
            float glow = exp(-d * d * 30.0) * 0.25;
            float depth = 1.0 / (1.0 + fl * 0.8);
            c += mix(tint, ice(tint), h) * (b * b * 0.8 + glow) * twinkle * depth * 0.55;
        }
        return finish(c, tint, uv, u.b.w);
    }
    """
}

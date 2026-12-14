// Renders Respite's animated break backgrounds to PNG frames, off-screen, using the exact shader
// source from Respite/Shared/AuroraBackground.swift. Used to make the README / website animations.
//
// Usage: swift tools/render_scenes.swift <scene> <light 0|1> <width> <height> <frames> <seconds-per-frame> <out-dir>
// Example: swift tools/render_scenes.swift silk 0 360 225 36 0.33 /tmp/silk-dark
import AppKit
import Metal

let args = CommandLine.arguments
guard args.count == 8 else {
    print("usage: render_scenes <aurora|silk|water|drift> <light 0|1> <width> <height> <frames> <seconds-per-frame> <out-dir>")
    exit(1)
}
let scene = args[1], light = args[2] == "1"
let width = Int(args[3])!, height = Int(args[4])!, frames = Int(args[5])!, step = Float(args[6])!
let outDir = URL(fileURLWithPath: args[7])
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

// Pull the Metal source straight out of the app so the frames always match it.
let swiftFile = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Respite/Shared/AuroraBackground.swift")
let file = try String(contentsOf: swiftFile, encoding: .utf8)
guard let start = file.range(of: "private static let source = \"\"\""),
      let end = file.range(of: "\"\"\"", range: start.upperBound..<file.endIndex) else {
    print("could not find shader source"); exit(1)
}
let source = String(file[start.upperBound..<end.lowerBound])

// Default Aurora app colour: #4BCFD6 on dark, #3D8FB1 on light.
let tint: SIMD3<Float> = light ? SIMD3(0x3D, 0x8F, 0xB1) / 255 : SIMD3(0x4B, 0xCF, 0xD6) / 255

let device = MTLCreateSystemDefaultDevice()!
let library = try device.makeLibrary(source: source, options: nil)
let descriptor = MTLRenderPipelineDescriptor()
descriptor.vertexFunction = library.makeFunction(name: "ambientVertex")
descriptor.fragmentFunction = library.makeFunction(name: "\(scene)Fragment")
descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
let queue = device.makeCommandQueue()!

let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
textureDescriptor.usage = [.renderTarget, .shaderRead]
textureDescriptor.storageMode = .shared
let texture = device.makeTexture(descriptor: textureDescriptor)!

for i in 0..<frames {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = texture
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    let buffer = queue.makeCommandBuffer()!
    let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)!
    var uniforms = [SIMD4<Float>(Float(width), Float(height), 40 + Float(i) * step, 0.35),
                    SIMD4<Float>(tint.x, tint.y, tint.z, light ? 1 : 0)]
    encoder.setRenderPipelineState(pipeline)
    encoder.setFragmentBytes(&uniforms, length: MemoryLayout<SIMD4<Float>>.stride * 2, index: 0)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
    buffer.commit()
    buffer.waitUntilCompleted()

    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
    // BGRA → RGBA
    for p in stride(from: 0, to: bytes.count, by: 4) { bytes.swapAt(p, p + 2) }
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: width * 4, bitsPerPixel: 32)!
    bytes.withUnsafeBufferPointer { memcpy(rep.bitmapData!, $0.baseAddress!, bytes.count) }
    try rep.representation(using: .png, properties: [:])!
        .write(to: outDir.appendingPathComponent(String(format: "%03d.png", i)))
}
print("wrote \(frames) frames to \(outDir.path)")

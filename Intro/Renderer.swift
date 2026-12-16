import Foundation
import Metal
import simd

typealias V3 = SIMD3<Float>
typealias V4 = SIMD4<Float>
typealias M4 = simd_float4x4

let identity = matrix_identity_float4x4
let white = V4(1, 1, 1, 1)

func shift(_ p: V3) -> M4 {
    var m = identity
    m.columns.3 = V4(p, 1)
    return m
}

func rotate(_ radians: Float, _ axis: V3) -> M4 {
    M4(simd_quatf(angle: radians, axis: axis))
}

func slide(_ a: Float, _ b: Float, _ s: Float) -> Float { a + (b - a) * s }
func blend(_ a: V3, _ b: V3, _ s: Float) -> V3 { a + (b - a) * s }
func clamp(_ t: Float) -> Float { max(0, min(1, t)) }
func smooth(_ a: Float, _ b: Float, _ t: Float) -> Float {
    let q = clamp((t - a) / (b - a))
    return q * q * (3 - 2 * q)
}

func tint(_ rgb: UInt32, _ alpha: Float = 1) -> V4 {
    V4(Float(rgb >> 16 & 255), Float(rgb >> 8 & 255), Float(rgb & 255), 255) * (alpha / 255)
}

struct Vertex {
    var position: V4
    var uv: V4

    init(_ x: Float, _ y: Float, _ z: Float, _ u: Float = 0, _ v: Float = 0) {
        position = V4(x, y, z, 1)
        uv = V4(u, v, 0, 0)
    }

    init(_ p: V3, _ u: Float = 0, _ v: Float = 0) {
        self.init(p.x, p.y, p.z, u, v)
    }
}

struct Uniforms {
    var matrix: M4
    var color: V4
    var options: V4
}

struct Camera {
    let eye: V3
    let target: V3
    let roll: Float
    let offset: SIMD2<Float>
    let height: Float

    var axes: (right: V3, up: V3, back: V3) {
        let back = simd_normalize(eye - target)
        let right = simd_normalize(simd_cross(V3(0, 1, 0), back))
        let up = simd_cross(back, right)
        return (right * cos(roll) + up * sin(roll), -right * sin(roll) + up * cos(roll), back)
    }

    var matrix: M4 {
        let (x, y, z) = axes
        let view = M4(V4(x.x, y.x, z.x, 0), V4(x.y, y.y, z.y, 0), V4(x.z, y.z, z.z, 0),
                      V4(-simd_dot(x, eye), -simd_dot(y, eye), -simd_dot(z, eye), 1))
        let n: Float = 0.12, f: Float = 110
        let projection = M4(V4(1 / (height * (16.0 / 9)), 0, 0, 0), V4(0, 1 / height, 0, 0),
                            V4(-offset.x, -offset.y, -f / (f - n), -1), V4(0, 0, -n * f / (f - n), 0))
        return projection * view
    }

    func mix(_ b: Camera, _ t: Float) -> Camera {
        Camera(eye: blend(eye, b.eye, t), target: blend(target, b.target, t), roll: slide(roll, b.roll, t),
               offset: offset + (b.offset - offset) * t, height: slide(height, b.height, t))
    }
}

func quad(_ w: Float, _ h: Float, _ z: Float = 0) -> [Vertex] {
    let a = Vertex(-w / 2, h / 2, z, 0, 0), b = Vertex(-w / 2, -h / 2, z, 0, 1)
    let c = Vertex(w / 2, -h / 2, z, 1, 1), d = Vertex(w / 2, h / 2, z, 1, 0)
    return [a, b, c, a, c, d]
}

struct Shape {
    let top: [Vertex]
    let bottom: [Vertex]
    let bevel: [Vertex]
    let sides: [[Vertex]]

    init(w: Float, h: Float, depth: Float, radius: Float) {
        let bevelSize = min(depth * 0.3, radius * 0.5)
        func perimeter(_ inset: Float, _ z: Float) -> [Vertex] {
            (0..<4).flatMap { corner in
                (0...6).map { subdivision in
                    let angle = (Float(corner) + Float(subdivision) / 6) * .pi / 2
                    let x = (corner == 0 || corner == 3 ? 1 : -1) * (w / 2 - radius)
                    let y = (corner <= 1 ? 1 : -1) * (h / 2 - radius)
                    let px = x + (radius - inset) * cos(angle)
                    let py = y + (radius - inset) * sin(angle)
                    return Vertex(px, py, z, px / w + 0.5, 0.5 - py / h)
                }
            }
        }
        func wall(_ a: [Vertex], _ b: [Vertex], _ i: Int) -> [Vertex] {
            let j = (i + 1) % a.count
            return [a[i], b[i], b[j], a[i], b[j], a[j]]
        }
        let front = perimeter(bevelSize, 0)
        let upper = perimeter(0, -bevelSize)
        let lower = perimeter(0, -depth + bevelSize)
        let rear = perimeter(bevelSize, -depth)
        let edges = front.indices
        top = edges.flatMap { [Vertex(0, 0, 0, 0.5, 0.5), front[$0], front[($0 + 1) % front.count]] }
        bottom = edges.flatMap { [Vertex(0, 0, -depth), rear[$0], rear[($0 + 1) % rear.count]] }
        bevel = edges.flatMap { wall(front, upper, $0) + wall(lower, rear, $0) }
        sides = (0..<4).map { corner in
            (corner * 7..<corner * 7 + 7).flatMap { wall(upper, lower, $0) }
        }
    }
}

final class Renderer {
    let width: Int
    let height: Int
    let device: MTLDevice
    let queue: MTLCommandQueue
    let target: MTLTexture
    let multisampledColor: MTLTexture
    let depth: MTLTexture
    let artPipeline: MTLRenderPipelineState
    let spacePipeline: MTLRenderPipelineState
    let writable: MTLDepthStencilState
    let readOnly: MTLDepthStencilState
    let overlay: MTLDepthStencilState
    let blank: MTLTexture
    let bytes: UnsafeMutableRawPointer
    var encoder: MTLRenderCommandEncoder!
    var viewProjection = identity

    init(width: Int, height: Int, shader: String) throws {
        self.width = width
        self.height = height
        let device = MTLCreateSystemDefaultDevice()!
        self.device = device
        queue = device.makeCommandQueue()!
        let colorDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width,
                                                                 height: height, mipmapped: false)
        colorDesc.usage = .renderTarget
        colorDesc.storageMode = .shared
        target = device.makeTexture(descriptor: colorDesc)!
        let samples = 4
        let colorMSAA = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width,
                                                                 height: height, mipmapped: false)
        colorMSAA.textureType = .type2DMultisample
        colorMSAA.sampleCount = samples
        colorMSAA.usage = .renderTarget
        colorMSAA.storageMode = .memoryless
        multisampledColor = device.makeTexture(descriptor: colorMSAA)!
        let depthDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width,
                                                                 height: height, mipmapped: false)
        depthDesc.usage = .renderTarget
        depthDesc.textureType = .type2DMultisample
        depthDesc.sampleCount = samples
        depthDesc.storageMode = .memoryless
        depth = device.makeTexture(descriptor: depthDesc)!
        let library = try device.makeLibrary(source: shader, options: nil)
        func pipeline(_ vertex: String, _ fragment: String, blending: Bool) throws -> MTLRenderPipelineState {
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = library.makeFunction(name: vertex)
            desc.fragmentFunction = library.makeFunction(name: fragment)
            desc.colorAttachments[0].pixelFormat = .bgra8Unorm
            desc.depthAttachmentPixelFormat = .depth32Float
            desc.rasterSampleCount = samples
            if blending {
                let color = desc.colorAttachments[0]!
                color.isBlendingEnabled = true
                color.sourceRGBBlendFactor = .one
                color.destinationRGBBlendFactor = .oneMinusSourceAlpha
                color.sourceAlphaBlendFactor = .one
                color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor: desc)
        }
        func depthState(_ compare: MTLCompareFunction, _ write: Bool) -> MTLDepthStencilState {
            let desc = MTLDepthStencilDescriptor()
            desc.depthCompareFunction = compare
            desc.isDepthWriteEnabled = write
            return device.makeDepthStencilState(descriptor: desc)!
        }
        artPipeline = try pipeline("place", "surface", blending: true)
        spacePipeline = try pipeline("fullscreen", "space", blending: false)
        writable = depthState(.less, true)
        readOnly = depthState(.less, false)
        overlay = depthState(.always, false)
        let pixel = Art(1, 1)
        pixel.box(0, 0, 1, 1, 0, 0xFFFFFF)
        blank = pixel.texture(device)
        bytes = UnsafeMutableRawPointer.allocate(byteCount: width * height * 4, alignment: 4096)
    }

    deinit { bytes.deallocate() }

    func draw(camera: Camera, time: Float, speed: Float, vanishing: SIMD2<Float>, scene: () -> Void) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = multisampledColor
        pass.colorAttachments[0].resolveTexture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        let command = queue.makeCommandBuffer()!
        encoder = command.makeRenderCommandEncoder(descriptor: pass)!
        encoder.setRenderPipelineState(spacePipeline)
        encoder.setDepthStencilState(overlay)
        var sky = V4(time, speed, vanishing.x, vanishing.y)
        encoder.setFragmentBytes(&sky, length: MemoryLayout<V4>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.setRenderPipelineState(artPipeline)
        encoder.setDepthStencilState(writable)
        viewProjection = camera.matrix
        scene()
        encoder.endEncoding()
        command.commit()
        command.waitUntilCompleted()
        precondition(command.status == .completed, command.error?.localizedDescription ?? "Metal rendering failed")
        target.getBytes(bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
    }

    func paint(_ mesh: [Vertex], matrix: M4, texture: MTLTexture? = nil, color: V4 = white,
               sheen: Float = 0, glow: Float = 0) {
        if mesh.isEmpty { return }
        var u = Uniforms(matrix: matrix, color: color, options: V4(sheen, glow, 0, 0))
        mesh.withUnsafeBytes { data in
            encoder.setVertexBytes(data.baseAddress!, length: data.count, index: 0)
        }
        encoder.setVertexBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setFragmentTexture(texture ?? blank, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: mesh.count)
    }

    func slab(_ shape: Shape, _ model: M4, _ texture: MTLTexture, edge: UInt32, rim: UInt32) {
        let m = viewProjection * model
        paint(shape.bottom, matrix: m, color: tint(0x162139))
        for (index, mesh) in shape.sides.enumerated() {
            let shade: Float = [0.69, 0.58, 0.88, 0.78][index]
            let shaded = tint(edge) * V4(shade, shade, shade, 1)
            paint(mesh, matrix: m, color: shaded)
        }
        // setVertexBytes accepts up to 4 KiB per call.
        for start in stride(from: 0, to: shape.bevel.count, by: 84) {
            let end = min(start + 84, shape.bevel.count)
            paint(Array(shape.bevel[start..<end]), matrix: m, color: tint(rim))
        }
        paint(shape.top, matrix: m, texture: texture, sheen: 1)
    }

    func line(_ points: [V3], camera: Camera, width: Float, color: UInt32, opacity: Float) {
        encoder.setDepthStencilState(readOnly)
        defer { encoder.setDepthStencilState(writable) }
        let up = camera.axes.up
        let edges = points.indices.map { i -> V3 in
            let tangent = points[min(i + 1, points.count - 1)] - points[max(i - 1, 0)]
            let cross = simd_cross(tangent, camera.eye - points[i])
            let normal = simd_length_squared(cross) > 0.000001 ? simd_normalize(cross) : up
            return normal * width * (0.14 + 0.86 * Float(i) / Float(points.count - 1))
        }
        let strip = (0..<(points.count-1)).flatMap { i -> [Vertex] in
            let j = i + 1
            let a = Vertex(points[i] + edges[i], 0, 0), b = Vertex(points[i] - edges[i], 0, 1)
            let c = Vertex(points[j] - edges[j], 1, 1), d = Vertex(points[j] + edges[j], 1, 0)
            return [a, b, c, a, c, d]
        }
        for start in stride(from: 0, to: strip.count, by: 120) {
            let mesh = Array(strip[start..<min(start + 120, strip.count)])
            paint(mesh, matrix: viewProjection, color: tint(color, opacity * 0.31), glow: 3.6)
        }
        for start in stride(from: 0, to: strip.count, by: 120) {
            let mesh = Array(strip[start..<min(start + 120, strip.count)])
            paint(mesh, matrix: viewProjection, color: tint(color, opacity * 0.87), glow: 42)
        }
    }

    func hud(_ texture: MTLTexture, _ opacity: Float, offset: Float = 0) {
        guard opacity > 0 else { return }
        encoder.setDepthStencilState(overlay)
        paint(quad(2, 2, 0), matrix: shift(V3(0, offset, 0)), texture: texture, color: white * opacity)
        encoder.setDepthStencilState(writable)
    }

    func writeFrame() {
        let frame = Data(bytesNoCopy: bytes, count: width * height * 4, deallocator: .none)
        FileHandle.standardOutput.write(frame)
    }
}

import Foundation
import Metal
import simd

struct Shot {
    let start: Float
    let end: Float
    let title: String
    let subtitle: String
    let poses: [(Float, Camera)]
    var hero: Bool { title == "DualPane" }
}

func cam(_ eye: V3, _ at: V3, _ roll: Float = 0,
         _ x: Float = 0, _ y: Float = 0.13, _ focal: Float = 0.33) -> Camera {
    Camera(eye: eye, target: at, roll: roll, offset: SIMD2(x, y), height: focal)
}

let shots: [Shot] = [
    Shot(start: 0, end: 4.4, title: "DualPane", subtitle: "Two panes. One workspace.", poses: [
        (0, cam(V3(10,-4.8,8.7), .zero, -0.36, 0.29, 0.08)),
        (0.40, cam(V3(6,-2.2,13.9), .zero, -0.16, 0.29, 0.04)),
        (1, cam(V3(2.5,1.5,17.45), .zero, 0.015, 0.31, 0.04))
    ]),
    Shot(start: 4.4, end: 8.9, title: "Two independent panes", subtitle: "Browse side by side.", poses: [
        (0, cam(V3(-9,-2.2,13.2), V3(-1,0,0), -0.18)),
        (0.46, cam(V3(0.7,-5.7,9.1), V3(0,0.38,0.3), 0.18, 0, 0.27)),
        (1, cam(V3(7.4,2.7,13.5), V3(0.1,0,0.4), 0.07))
    ]),
    Shot(start: 8.9, end: 13.5, title: "Favorites and three views", subtitle: "List · Grid · Details", poses: [
        (0, cam(V3(-8.4,2.9,7.9), V3(-3.8,1.6,0.9), 0.16, 0.16, 0.02)),
        (0.50, cam(V3(-3.8,4.6,9.2), V3(-2.8,1.7,0.8), -0.06, 0.08, 0.06)),
        (1, cam(V3(-1.7,1.7,14.1), V3(-1.8,0.4,0.1), -0.02, 0.10, 0.11))
    ]),
    Shot(start: 13.5, end: 18.4, title: "Search subfolders", subtitle: "See results in the active pane.", poses: [
        (0, cam(V3(10.6,3.9,8.1), V3(2.3,1.3,0.35), -0.23, 0.19, 0.10)),
        (0.51, cam(V3(4.4,3.2,10.3), V3(2.1,1.5,0.55), -0.02, 0.14, 0.05)),
        (1, cam(V3(2.1,1.6,12.3), V3(1.6,0.9,0.2), 0.07, 0.09, 0.11))
    ]),
    Shot(start: 18.4, end: 23.8, title: "Drag to copy", subtitle: "Hold ⌘ to move.", poses: [
        (0, cam(V3(-10.7,-3.4,8.0), V3(-2.1,0.65,1.0), -0.25, 0.13, 0.13)),
        (0.49, cam(V3(-1.4,-4.6,11.0), V3(0.0,0.9,1.8), 0.19, 0.00, 0.13)),
        (1, cam(V3(5.1,1.8,13.7), V3(0.5,0.25,0.0), 0.00, 0.02, 0.13))
    ]),
    Shot(start: 23.8, end: 27.2, title: "Quick Look", subtitle: "Press Space to preview.", poses: [
        (0, cam(V3(8.2,-1.5,9.3), V3(1.9,0.3,0.8), -0.18, 0.15, 0.14)),
        (0.55, cam(V3(4.8,1.6,10.6), V3(1.9,0.43,1.45), -0.025, 0.21, 0.13)),
        (1, cam(V3(1.9,2.0,12.0), V3(1.7,0.35,1.1), 0.04, 0.20, 0.12))
    ]),
    Shot(start: 27.2, end: 30, title: "DualPane", subtitle: "A file manager for macOS.", poses: [
        (0, cam(V3(-6.8,3.7,13.1), .zero, 0.19, 0.29, 0.04)),
        (1, cam(V3(1.4,1.0,17.65), .zero, -0.01, 0.33, 0.04))
    ])
]

func caption(_ shot: Shot) -> Art {
    let art = Art(1920, 1080)
    if shot.hero {
        art.box(108, 416, 34, 49, 7, 0x61D1FC)
        art.box(148, 416, 34, 49, 7, 0x8A9FFF)
        art.box(116, 425, 18, 29, 4, 0x183857)
        art.box(156, 425, 18, 29, 4, 0x242B61)
        art.text("DualPane", 102, 589, 114, 0xF4FAFF, bold: true, tracking: -3)
        art.text(shot.subtitle, 111, 644, 34, 0xB9D5E9)
    } else {
        for line in 0..<264 {
            let opacity = 0.95 * smooth(0, 197, Float(line))
            art.box(0, CGFloat(816 + line), 1920, 1, 0, 0x050B1A, alpha: CGFloat(opacity))
        }
        art.box(109, 879, 65, 4, 2, 0x6DDBFF)
        art.text(shot.title, 105, 960, 66, 0xF0F7FF, bold: true, tracking: -1.2)
        art.text(shot.subtitle, 110, 1010, 28, 0xBDDAEC)
    }
    return art
}

func transform(_ p: V3, yaw: Float = 0, pitch: Float = 0, roll: Float = 0, size: Float = 1) -> M4 {
    var scale = identity
    scale.columns.0.x = size
    scale.columns.1.y = size
    scale.columns.2.z = size
    return shift(p) * rotate(roll, V3(0,0,1)) * rotate(yaw, V3(0,1,0)) * rotate(pitch, V3(1,0,0)) * scale
}

let cyan: UInt32 = 0x6CD9FF
let gold: UInt32 = 0xFFC587

final class Film {
    let r: Renderer
    let shell = Shape(w: 12.12, h: 7.36, depth: 0.37, radius: 0.24)
    let pane = Shape(w: 5.82, h: 6.61, depth: 0.30, radius: 0.17)
    let key = Shape(w: 0.88, h: 0.71, depth: 0.20, radius: 0.115)
    let search = Shape(w: 4.64, h: 0.483, depth: 0.17, radius: 0.19)
    let transfer = Shape(w: 1.76, h: 1.257, depth: 0.22, radius: 0.12)
    let confirm = Shape(w: 3.50, h: 1.67, depth: 0.14, radius: 0.10)
    let preview = Shape(w: 5.23, h: 3.81, depth: 0.25, radius: 0.16)
    let shellTex: MTLTexture
    let panels: [Panel: MTLTexture]
    let keys: [MTLTexture]
    let searchTex: MTLTexture
    let transferTex: MTLTexture
    let confirmTex: MTLTexture
    let previewTex: MTLTexture
    let captions: [MTLTexture]
    let black: MTLTexture

    init(renderer: Renderer) {
        r = renderer
        let gpu = renderer.device
        shellTex = windowArt().texture(gpu)
        let variants: [Panel] = [.left, .grid, .right, .copied, .previewSelected] + (1...4).map(Panel.typing)
        panels = Dictionary(uniqueKeysWithValues: variants.map { ($0, panelArt($0).texture(gpu)) })
        keys = [Icon.new, .list, .grid, .details, .star].map { keyArt($0).texture(gpu) }
        searchTex = searchArt().texture(gpu)
        transferTex = transferArt().texture(gpu)
        confirmTex = confirmationArt().texture(gpu)
        previewTex = quickLookArt().texture(gpu)
        captions = shots.map { caption($0).texture(gpu) }
        let fade = Art(1, 1)
        fade.box(0, 0, 1, 1, 0, 0x030713)
        black = fade.texture(gpu)
    }

    func flight(_ u: Float) -> V3 {
        let a = V3(-3.30, 1.15, 0.20)
        let b = V3(-3.12, 2.05, 5.35)
        let c = V3(1.95, -0.20, 5.65)
        let d = V3(2.77, 1.17, 0.27)
        let v = 1 - u
        return a * (v*v*v) + b * (3*v*v*u) + c * (3*v*u*u) + d * (u*u*u)
    }

    func picture(_ t: Float) {
        let index = shots.lastIndex { t >= $0.start } ?? 0
        let shot = shots[index]
        let u = clamp((t - shot.start) / (shot.end - shot.start))
        let poses = shot.poses
        let segment = min(poses.count - 2, poses.lastIndex { u >= $0.0 } ?? 0)
        let (first, a) = poses[segment]
        let (last, b) = poses[segment + 1]
        let q = clamp((u-first)/(last-first))
        let cam = a.mix(b, 0.36 * q + 0.64 * smooth(0, 1, q))
        let burst = exp(-pow((u - (index == 1 ? 0.44 : 0.23)) * 6.5, 2))
        let speed: Float = (index == 1 || index == 4 ? 0.94 : index == 0 || index == 6 ? 0.63 : 0.35) * burst
        let split = index == 1 ? smooth(0, 0.43, u) * (1-smooth(0.52, 0.99, u)) : 0
        let entry = index == 0 ? 1-smooth(0, 0.69, u) : 0
        let left: Panel = (index == 2 && u > 0.55) || index == 3 ? .grid : .left
        let letters = Int(clamp((u - 0.16) / 0.37) * 4.999)
        let land: Float = 0.86
        let right: Panel
        if index == 3 && letters > 0 { right = .typing(letters) }
        else if index == 4 && u >= land { right = .copied }
        else if index == 5 { right = .previewSelected }
        else if index == 6 { right = .copied }
        else { right = .right }

        r.draw(camera: cam, time: t, speed: speed, vanishing: SIMD2(0.47 * sin(t * 0.91), 0.12 * cos(t))) {
            for orbit in 0..<3 {
                let phase = t * (0.36 + Float(orbit) * 0.11) + Float(orbit) * 2.02
                let radius = 8.50 + Float(orbit) * 1.0
                let points = (0...37).map { n -> V3 in
                    let a = phase + Float(n) / 37 * (2.12 + speed * 2.0)
                    return V3(radius * cos(a), (3.7 + Float(orbit)*0.38) * sin(a) + 0.70 * sin(a * 2 + phase),
                              -1.8 + 3.6 * sin(a + Float(orbit)*1.4))
                }
                r.line(points, camera: cam, width: 0.039 + 0.071 * speed,
                       color: orbit == 1 ? gold : cyan, opacity: 0.31 + 0.34 * speed)
            }

            let pitch: Float = 0.24 * entry
            let yaw: Float = 0.28 * entry
            let roll: Float = -0.16 * entry
            let body = transform(V3(0, 0, -0.22 - 0.8 * split), yaw: yaw, pitch: pitch, roll: roll)
            r.slab(shell, body, shellTex, edge: 0x375776, rim: 0x8299B4)

            for sign: Float in [-1, 1] {
                let thumb = sign < 0 ? left : right
                let lift: Float = sign < 0 ? 2.65 : 1.74
                let p = V3(sign * (2.995 + 0.98 * split + 0.50 * entry),
                           -0.183 + sign * (0.58 * split + 0.37 * entry),
                           0.11 + lift * split + 0.36 * entry)
                let m = transform(p, yaw: yaw - sign * (0.52 * split + 0.18 * entry),
                                  pitch: pitch - sign * 0.24 * split, roll: roll + sign * 0.13 * split)
                r.slab(pane, m, panels[thumb]!, edge: sign < 0 ? 0x29639B : 0x3E5073,
                       rim: sign < 0 ? 0x88C8F8 : 0xA4B3D3)
            }

            if index == 2 {
                for (j, tex) in keys.enumerated() {
                    let shiftTime = Float(j) * 0.027
                    let out = smooth(0.08 + shiftTime, 0.44 + shiftTime, u) * (1 - smooth(0.69, 0.98-shiftTime, u))
                    if out <= 0 { continue }
                    let x: Float = [43, 101, 143, 185, 42][j]
                    let y: Float = j == 4 ? 70 : 29
                    let origin = V3(-2.995 + (x / 768 - 0.5) * 5.82,
                                    -0.183 + (0.5 - y / 874) * 6.61, 0.19)
                    let mark = Float(j)
                    let end = j == 4 ? V3(-4.0, 1.48, 2.64) : V3(-4.8 + mark * 1.05, 2.65 + 0.18 * sin(mark), 2.4 + 0.25 * mark)
                    let p = blend(origin, end, out)
                    r.line([origin, blend(origin,p,0.48), p], camera: cam, width: 0.028, color: j == 4 ? gold : cyan, opacity: 0.81*out)
                    r.slab(key, transform(p, yaw: -0.15 * out + mark * 0.06, pitch: 0.23 * out,
                                             roll: (mark - 2) * 0.10 * out, size: 0.38 + 0.82 * out),
                           tex, edge: j == 4 ? 0xB47730 : 0x285A99, rim: j == 4 ? gold : cyan)
                }
            }
            if index == 3 && letters == 4 {
                let lift = smooth(0.45, 0.67, u) * (1 - smooth(0.84, 0.995, u))
                if lift > 0 {
                    let p = V3(3.81 - 0.74 * lift, 2.91 - 0.11 * lift, 0.20 + lift * 1.63)
                    r.slab(search, transform(p, yaw: 0.14 * lift, pitch: 0.09, roll: -0.035 * lift,
                                              size: 0.87 + 0.20 * lift),
                           searchTex, edge: 0x1478C2, rim: cyan)
                }
            }
            if index == 4 {
                let go = smooth(0.12, 0.72, u)
                let held = smooth(0.10, 0.29, u) * (1 - smooth(0.62, 0.73, u))
                if held > 0.001 {
                    for j in 0..<3 {
                        let points = (0...42).map { n -> V3 in
                            let v = max(0, go - (1 - Float(n) / 42) * 0.49)
                            let a = v * 21 + Float(j) * 2.1
                            var p = flight(v)
                            p += V3(0.22 * sin(a), 0.29 * cos(a), 0.21 * sin(a * 0.74)) * sin(v * .pi)
                            return p
                        }
                        r.line(points, camera: cam, width: j == 0 ? 0.117 : 0.049,
                               color: j == 2 ? gold : cyan, opacity: 0.91 * held)
                    }
                    r.slab(transfer, transform(flight(go), yaw: 0.85 * sin(go * 5.4),
                                               pitch: 0.36 * sin(go * 4.1),
                                               roll: 0.36 * sin(go * 5.0), size: 0.30 + 0.94 * held),
                           transferTex, edge: 0x1F74BC, rim: cyan)
                }
                let dialog = smooth(0.67, 0.71, u) * (1 - smooth(0.85, 0.875, u))
                if dialog > 0.001 {
                    let p = V3(2.12 - 0.28 * dialog, 0.48, 1.45 + 0.8 * dialog)
                    r.slab(confirm, transform(p, yaw: 0.17, pitch: 0.06, size: 0.86 + 0.14 * dialog),
                           confirmTex, edge: 0x394C74, rim: 0xB6DFFF)
                }
                if u >= land {
                    let pulse = (u-land)/(1-land)
                    let center = flight(1) + V3(0, -0.08, 0.08)
                    for j in 0..<2 {
                        let radius = 0.11 + pulse * (1.4 + 0.6 * Float(j))
                        let points = (0...42).map { i -> V3 in
                            let a = Float(i) / 42 * 2 * .pi
                            return center + V3(radius * cos(a), 0.49 * radius * sin(a), 0.15 * radius)
                        }
                        r.line(points, camera: cam, width: 0.08, color: j == 0 ? cyan : gold,
                               opacity: 0.74 * (1-pulse))
                    }
                }
            }
            if index == 5 {
                let show = smooth(0.04, 0.42, u) * (1 - 0.20 * smooth(0.86, 1, u))
                if show > 0.01 {
                    let p = blend(V3(3.15, 0.67, 0.22), V3(2.26, 0.64, 3.2), show)
                    r.slab(preview, transform(p, yaw: 0.30 * (1-show) + 0.09,
                                              pitch: 0.34 * (1-show), roll: -0.18 * (1-show),
                                              size: 0.12 + 0.88 * show),
                           previewTex, edge: 0x34497C, rim: 0x859FE9)
                }
            }

            let arrive = smooth(0.08, shot.hero ? 0.43 : 0.23, u)
            let leave = index == 6 ? 1 : 1 - smooth(0.87, 1, u)
            r.hud(captions[index], arrive * leave, offset: -0.028 * (1-arrive))
            if index == 0 { r.hud(black, 1 - smooth(0, 0.15, u)) }
            if index == 6 { r.hud(black, smooth(0.81, 1, u)) }
        }
    }
}

let args = Array(CommandLine.arguments.dropFirst())
let w = args.first == "--stills" ? 960 : 1920
let h = w * 9 / 16
let fps = 30
let renderer = try Renderer(width: w, height: h, shader: String(contentsOfFile: "Light.metal", encoding: .utf8))
let film = Film(renderer: renderer)
let times = args.first == "--stills" ? args.dropFirst().compactMap(Float.init) : (0..<900).map { Float($0) / Float(fps) }
precondition(shots.first?.start == 0 && shots.last?.end == 30 && !times.isEmpty)
precondition(simd_distance(film.flight(0), V3(-3.30,1.15,0.20)) < 0.001 &&
             simd_distance(film.flight(1), V3(2.77,1.17,0.27)) < 0.001)
for t in times {
    autoreleasepool {
        film.picture(t)
        renderer.writeFrame()
    }
}

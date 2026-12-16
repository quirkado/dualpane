import Foundation
import CoreGraphics
import CoreText
import Metal
import simd

final class Art {
    let width: Int
    let height: Int
    let canvas: CGContext

    init(_ width: Int, _ height: Int) {
        self.width = width
        self.height = height
        canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                           bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue |
                               CGImageAlphaInfo.premultipliedFirst.rawValue)!
        canvas.translateBy(x: 0, y: CGFloat(height))
        canvas.scaleBy(x: 1, y: -1)
    }

    func ink(_ color: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(color >> 16 & 255) / 255,
                green: CGFloat(color >> 8 & 255) / 255, blue: CGFloat(color & 255) / 255, alpha: alpha)
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat,
             _ fill: UInt32, _ outline: UInt32? = nil, alpha: CGFloat = 1) {
        let path = CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
                          cornerWidth: r, cornerHeight: r, transform: nil)
        canvas.addPath(path)
        canvas.setFillColor(ink(fill, alpha))
        if let outline {
            canvas.setStrokeColor(ink(outline, alpha))
            canvas.setLineWidth(1.4)
            canvas.drawPath(using: .fillStroke)
        } else {
            canvas.fillPath()
        }
    }

    func stroke(_ points: [(CGFloat, CGFloat)], _ color: UInt32, _ width: CGFloat = 1.5, alpha: CGFloat = 1) {
        guard let first = points.first else { return }
        canvas.beginPath()
        canvas.move(to: CGPoint(x: first.0, y: first.1))
        for (x, y) in points.dropFirst() { canvas.addLine(to: CGPoint(x: x, y: y)) }
        canvas.setLineCap(.round)
        canvas.setLineJoin(.round)
        canvas.setStrokeColor(ink(color, alpha))
        canvas.setLineWidth(width)
        canvas.strokePath()
    }

    func text(_ value: String, _ x: CGFloat, _ baseline: CGFloat, _ size: CGFloat,
              _ color: UInt32 = 0x1C2533, bold: Bool = false, mono: Bool = false, tracking: CGFloat = 0) {
        let face = mono ? "Menlo-Bold" : bold ? "HelveticaNeue-Bold" : "HelveticaNeue"
        let font = CTFontCreateWithName(face as CFString, size, nil)
        let attributes: [String: Any] = [
            kCTFontAttributeName as String: font, kCTForegroundColorAttributeName as String: ink(color),
            kCTKernAttributeName as String: tracking,
        ]
        let string = NSAttributedString(string: value, attributes: attributes.mapKeys)
        let line = CTLineCreateWithAttributedString(string)
        canvas.saveGState()
        canvas.translateBy(x: x, y: baseline)
        canvas.scaleBy(x: 1, y: -1)
        canvas.textMatrix = .identity
        canvas.textPosition = .zero
        CTLineDraw(line, canvas)
        canvas.restoreGState()
    }

    func folder(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
        box(x, y, size * 0.47, size * 0.28, size * 0.07, 0x278CC7)
        box(x, y + size * 0.12, size, size * 0.65, size * 0.11, 0x42ACDF, 0x288FC4)
        box(x + 1, y + size * 0.16, size - 2, size * 0.12, size * 0.045, 0x77CCEA)
    }

    func file(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
        box(x + 3, y, size * 0.72, size * 0.82, size * 0.09, 0xFFFFFF, 0xB5C1CE)
        stroke([(x + size * 0.28, y + size * 0.38), (x + size * 0.63, y + size * 0.38)], 0x8499AD)
        stroke([(x + size * 0.28, y + size * 0.56), (x + size * 0.63, y + size * 0.56)], 0x8499AD)
    }

    func texture(_ device: MTLDevice) -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                            width: width, height: height, mipmapped: false)
        let texture = device.makeTexture(descriptor: desc)!
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                        withBytes: canvas.data!, bytesPerRow: width * 4)
        return texture
    }
}

private extension Dictionary where Key == String, Value == Any {
    var mapKeys: [NSAttributedString.Key: Any] {
        Dictionary<NSAttributedString.Key, Any>(uniqueKeysWithValues: map { (NSAttributedString.Key($0.key), $0.value) })
    }
}

enum Icon {
    case new, list, grid, details, star, search, back, forward, up, folder, more
}

extension Art {
    func icon(_ symbol: Icon, _ x: CGFloat, _ y: CGFloat, _ side: CGFloat, _ color: UInt32) {
        func line(_ points: [(CGFloat, CGFloat)]) {
            stroke(points.map { (x + $0.0 * side, y + $0.1 * side) }, color, side * 0.064)
        }
        func tile(_ a: CGFloat, _ b: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            box(x + side * a, y + side * b, side * w, side * h, side * 0.045, color)
        }
        switch symbol {
        case .new, .folder:
            line([(0.05, 0.29), (0.05, 0.78), (0.94, 0.78), (0.94, 0.34),
                  (0.43, 0.34), (0.32, 0.22), (0.05, 0.22), (0.05, 0.29)])
            if symbol == .new {
                line([(0.74, 0.31), (0.74, 0.57)])
                line([(0.60, 0.44), (0.88, 0.44)])
            }
        case .list, .details:
            for row in [0.23, 0.49, 0.75] {
                tile(0.08, row, 0.11, 0.09)
                tile(0.32, row, 0.60, 0.09)
            }
            if symbol == .details {
                line([(0.03, 0.08), (0.97, 0.08), (0.97, 0.94), (0.03, 0.94), (0.03, 0.08)])
                line([(0.67, 0.09), (0.67, 0.93)])
            }
        case .grid:
            for a in [0.10, 0.54] {
                for b in [0.10, 0.54] {
                    box(x + side * a, y + side * b, side * 0.34, side * 0.34, side * 0.06, 0xFFFFFF, color)
                }
            }
        case .star:
            let points = (0...10).map { index -> (CGFloat, CGFloat) in
                let angle = Double(index) * .pi / 5 - .pi / 2
                let radius = index.isMultiple(of: 2) ? 0.47 : 0.22
                return (0.5 + radius * cos(angle), 0.52 + radius * sin(angle))
            }
            canvas.beginPath()
            canvas.move(to: CGPoint(x: x + points[0].0 * side, y: y + points[0].1 * side))
            for (a, b) in points.dropFirst() { canvas.addLine(to: CGPoint(x: x + a * side, y: y + b * side)) }
            canvas.setFillColor(ink(color))
            canvas.fillPath()
        case .search:
            line((0...24).map { i in
                let a = Double(i) * .pi / 12
                return (0.40 + 0.28 * cos(a), 0.40 + 0.28 * sin(a))
            })
            line([(0.62, 0.62), (0.91, 0.91)])
        case .back: line([(0.62, 0.17), (0.30, 0.50), (0.62, 0.83)])
        case .forward: line([(0.38, 0.17), (0.70, 0.50), (0.38, 0.83)])
        case .up: line([(0.13, 0.62), (0.50, 0.28), (0.87, 0.62)])
        case .more:
            for a in [0.16, 0.43, 0.70] { tile(a, 0.46, 0.12, 0.12) }
        }
    }
}

private let blue: UInt32 = 0x0878EB
private let muted: UInt32 = 0x657181

func windowArt() -> Art {
    let art = Art(1536, 936)
    art.box(0, 0, 1536, 936, 26, 0xE1E8F1)
    art.box(0, 0, 1536, 65, 26, 0xEDF2F8)
    for (index, color) in [0xFF6059, 0xFFBF34, 0x5BCD52].enumerated() {
        art.box(21 + CGFloat(index * 27), 16, 17, 17, 8.5, UInt32(color))
    }
    art.text("DualPane", 116, 31, 19, bold: true)
    return art
}

enum Panel: Hashable {
    case left, grid, right, typing(Int), copied, previewSelected
}

private let leftFiles = ["Compositions", "Recordings", "Mixes", "Cover", "Deliveries", "Session log.txt"]
private let rightFiles = ["Archive", "Project", "References", "Cover.png", "Take 01.wav", "Take 02.wav"]
private let query = "take"

func panelArt(_ mode: Panel) -> Art {
    let art = Art(768, 874)
    let isLeft = mode == .left || mode == .grid
    let foreground: UInt32 = 0x213042
    let edge: UInt32 = isLeft ? 0x72ABF8 : 0xA9B4C2
    let favorites = [("Project", 59.0, 89.0), ("Studio", 154.0, 81.0), ("Desktop", 241.0, 112.0)]
    var search = ""
    if case let .typing(count) = mode { search = String(query.prefix(count)) }

    art.box(2, 2, 764, 870, 23, 0xF5F7FB, edge)
    art.box(16, 13, 54, 33, 8, 0xE0E5EC)
    art.icon(.new, 35, 19, 19, foreground)
    for (index, symbol) in [Icon.list, .grid, .details].enumerated() {
        let active = index == (mode == .grid ? 1 : 2)
        let x = CGFloat(81 + index * 42)
        art.box(x, 13, 41, 33, 7, active ? blue : 0xE3E8F0)
        art.icon(symbol, x + 12, 21, 17, active ? 0xFFFFFF : foreground)
    }
    art.box(216, 13, 536, 33, 16.5, 0xFEFEFF, search.isEmpty ? 0xD8E0EC : 0x3F99F7)
    art.icon(.search, 230, 21, 15, muted)
    art.text(search.isEmpty ? "Search" : search, 253, 36, 17, search.isEmpty ? muted : foreground)
    if !search.isEmpty {
        let caret = 255 + CGFloat(search.count) * 8
        art.stroke([(caret, 21), (caret, 37)], blue, 1.5)
    }

    art.box(16, 55, 52, 31, 8, 0xDFE5ED)
    art.icon(.star, 33, 62, 18, foreground)
    for (title, x, width) in favorites {
        art.box(x + 16, 55, width, 31, 8, 0xE1E6EE)
        art.text(title, x + 28, 76, 16)
    }
    for (index, symbol) in [Icon.back, .forward, .up, .folder].enumerated() {
        let x = CGFloat(529 + 57 * index)
        art.box(x, 55, 51, 31, 8, 0xE3E8EF)
        art.icon(symbol, x + 17, 62, 16, index == 0 ? 0x9AA6B3 : foreground)
    }
    art.box(16, 97, 736, 39, 11, 0xFDFEFF, 0xAEBAC9)
    art.box(33, 108, 13, 16, 2, 0xF9AA32)
    art.text("Studio", 55, 124, 17, muted)
    art.text("›", 112, 124, 19, muted)
    art.folder(129, 109, 22)
    art.text("Demo", 159, 124, 17, muted)
    art.text("›", 210, 124, 19, muted)
    art.folder(230, 109, 22)
    art.text(isLeft ? "Music" : "Project", 260, 124, 17, muted)
    let arrowX: CGFloat = isLeft ? 317 : 329
    art.stroke([(arrowX, 112), (arrowX+7, 120), (arrowX+14, 112)], muted)

    var items = isLeft ? leftFiles : rightFiles
    if mode == .copied || mode == .previewSelected { items.insert("Mixes", at: 2) }
    if !search.isEmpty { items = rightFiles.filter { $0.lowercased().contains(search) } }

    if mode == .grid {
        for (index, item) in items.enumerated() {
            let x = CGFloat(48 + (index % 3) * 230)
            let y = CGFloat(180 + (index / 3) * 169)
            if index == 2 { art.box(x-12, y-14, 177, 143, 13, 0xDCEEFF, 0x85BDF9) }
            if item.contains(".") { art.file(x + 37, y, 78) }
            else { art.folder(x + 37, y, 78) }
            art.text(item, x + 10, y + 103, 17, bold: index == 2)
        }
    } else {
        art.text("Name", 30, 166, 15, bold: true)
        art.text("Size", 450, 166, 15, bold: true)
        art.text("Modified", 602, 166, 15, bold: true)
        art.stroke([(16, 179), (752, 179)], 0xCED7E2, 1.5)
        for x: CGFloat in [436, 588] { art.stroke([(x, 150), (x, 172)], 0xD3DBE6) }
        for (index, item) in items.enumerated() {
            let y = CGFloat(189 + 38 * index)
            let isFile = item.contains(".")
            if (mode == .copied && item == "Mixes") || (mode == .previewSelected && item == "Cover.png") ||
                (mode == .left && item == "Mixes") {
                art.box(18, y - 3, 730, 34, 7, 0xD7EAFE)
            }
            if isFile { art.file(33, y + 1, 23) }
            else { art.folder(33, y + 2, 23) }
            art.text(item, 67, y + 20, 17)
            art.text(isFile ? (item.hasSuffix(".wav") ? "24.8 MB" : "1.2 MB") : "-", 453, y + 20, 16)
            art.text("2026-11-\(17 + index % 4)  14:\(11 + index * 2)", 602, y + 20, 15)
        }
    }
    art.text("\(items.count) items", 18, 855, 15, muted)
    art.text(isLeft ? "Music" : "Project", 638, 855, 15, muted)
    art.box(704, 833, 47, 30, 8, 0xE0E6EE)
    art.icon(.more, 720, 839, 16, foreground)
    return art
}

func keyArt(_ symbol: Icon) -> Art {
    let art = Art(192, 155)
    let favorite = symbol == .star
    art.box(0, 0, 192, 155, 26, favorite ? 0xFFF0CC : 0xEAF6FF)
    art.box(5, 5, 182, 145, 22, favorite ? 0xFFE5A2 : 0xD6EEFF, favorite ? 0xFFF7DA : 0xEFFAFF)
    art.icon(symbol, 60, 41, 72, favorite ? 0x643C10 : 0x0A5A9D)
    return art
}

func searchArt() -> Art {
    let art = Art(960, 100)
    art.box(0, 0, 960, 100, 40, 0xF9FCFF)
    art.box(4, 4, 952, 92, 36, 0xE6F5FF, 0x67BCFF)
    art.icon(.search, 32, 31, 35, 0x1671B5)
    art.text("take", 87, 66, 42, 0x153650, bold: true)
    art.stroke([(174, 29), (174, 73)], blue, 3)
    art.text("2 results", 754, 64, 31, 0x2D6286)
    return art
}

func transferArt() -> Art {
    let art = Art(448, 320)
    art.box(0, 0, 448, 320, 28, 0xECF7FF)
    art.box(5, 5, 438, 310, 24, 0xDAEFFC, 0x90CBF7)
    art.folder(147, 49, 154)
    art.text("Mixes", 164, 225, 42, 0x173655, bold: true)
    art.text("FOLDER", 186, 267, 18, 0x376B90, mono: true, tracking: 1.5)
    return art
}

func confirmationArt() -> Art {
    let art = Art(700, 334)
    art.box(0, 0, 700, 334, 25, 0xF6F8FE)
    art.box(40, 49, 86, 86, 20, 0xD9EEFC)
    art.folder(54, 69, 58)
    art.text("Copy 1 item?", 156, 102, 41, 0x182B45, bold: true)
    art.text("Mixes → Project", 157, 158, 31, 0x4B647F)
    art.box(326, 237, 148, 55, 13, 0xDEE5EE)
    art.text("Cancel", 359, 273, 28)
    art.box(496, 237, 160, 55, 13, 0x0878EB)
    art.text("Copy", 527, 273, 28, 0xFFFFFF, bold: true)
    return art
}

func quickLookArt() -> Art {
    let art = Art(800, 582)
    art.box(0, 0, 800, 582, 24, 0x111C32)
    art.box(13, 48, 774, 516, 14, 0x080E21)
    art.box(22, 18, 13, 13, 6.5, 0xFF685D)
    art.text("Cover.png", 314, 29, 19, 0xEDF5FF, bold: true)
    let center = (400.0, 308.0)
    for i in 0..<94 {
        let ring = Double(i) / 94
        let points = (0...220).map { j -> (CGFloat, CGFloat) in
            let angle = Double(j) * .pi / 110
            let a = angle + ring * 1.38
            let r = 40 + 163 * ring + 22 * sin(3 * a + ring * 8) + 9 * cos(5 * a)
            return (center.0 + r * cos(a) * 1.46,
                    center.1 + r * sin(a) * 0.80 + 26 * sin(2 * a + ring * 4))
        }
        art.stroke(points, i < 40 ? 0xFFC479 : i < 73 ? 0x94B1FF : 0x69DCFC,
                   i.isMultiple(of: 7) ? 1.3 : 0.8, alpha: 0.49 + ring * 0.17)
    }
    return art
}

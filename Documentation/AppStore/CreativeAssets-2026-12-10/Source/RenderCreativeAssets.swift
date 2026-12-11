import AppKit
import ImageIO
import UniformTypeIdentifiers

// Offline App Store artwork preparation. Not part of any application target.
struct AssetLayout {
    let name: String
    let width: Int
    let height: Int
    let safeArea: CGRect
    let tower: CGRect
    let brand: CGRect
    let title: CGRect
    let subtitle: CGRect
    let brandSize: CGFloat
    let titleSize: CGFloat
    let subtitleSize: CGFloat
    let headline: String
    let explanation: String
}

enum ArtworkError: Error {
    case arguments, missingSource, context, encoding, unsafeElement(String), textOverflow(String)
}

guard CommandLine.arguments.count == 2 else { throw ArtworkError.arguments }
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let fileManager = FileManager.default
let upload = root.appendingPathComponent("Upload", isDirectory: true)
let preview = root.appendingPathComponent("Preview", isDirectory: true)
try fileManager.createDirectory(at: upload, withIntermediateDirectories: true)
try fileManager.createDirectory(at: preview, withIntermediateDirectories: true)
let sourceURL = root.appendingPathComponent("Source/Tower-Master-1024.png")
guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
      let master = CGImageSourceCreateImageAtIndex(source, 0, nil),
      let tower = master.cropping(to: CGRect(x: 210, y: 140, width: 585, height: 750)) else {
    throw ArtworkError.missingSource
}
let background = NSColor(srgbRed: 0.976, green: 0.969, blue: 0.953, alpha: 1)
let accent = NSColor(srgbRed: 0.69, green: 0.105, blue: 0.075, alpha: 1)
let ink = NSColor(srgbRed: 0.105, green: 0.12, blue: 0.125, alpha: 1)
let muted = NSColor(srgbRed: 0.30, green: 0.31, blue: 0.31, alpha: 1)
let layouts = [
    AssetLayout(name: "RedComputing-Header-3840x1646", width: 3840, height: 1646,
                safeArea: CGRect(x: 1097, y: 493, width: 1646, height: 661),
                tower: CGRect(x: 1130, y: 527, width: 452.4, height: 580),
                brand: CGRect(x: 1680, y: 545, width: 1000, height: 60),
                title: CGRect(x: 1680, y: 615, width: 1000, height: 280),
                subtitle: CGRect(x: 1680, y: 933, width: 1000, height: 85),
                brandSize: 35, titleSize: 106, subtitleSize: 43,
                headline: "Plan your\nnext PC.", explanation: "Compare hardware. Build knowledge."),
    AssetLayout(name: "RedComputing-Search-3840x2560", width: 3840, height: 2560,
                safeArea: CGRect(x: 836, y: 765, width: 2168, height: 1030),
                tower: CGRect(x: 900, y: 825, width: 650, height: 833.3333333333),
                brand: CGRect(x: 1660, y: 900, width: 1250, height: 75),
                title: CGRect(x: 1660, y: 1020, width: 1250, height: 365),
                subtitle: CGRect(x: 1660, y: 1440, width: 1250, height: 150),
                brandSize: 44, titleSize: 132, subtitleSize: 49,
                headline: "Plan your PC.\nKnow your parts.", explanation: "Build planning. Comparisons.\nPractical hardware guides."),
    AssetLayout(name: "RedComputing-Universal-5244x2950", width: 5244, height: 2950,
                safeArea: CGRect(x: 1921, y: 660, width: 1402, height: 962),
                tower: CGRect(x: 1965, y: 750, width: 500, height: 641.0256410256),
                brand: CGRect(x: 2530, y: 790, width: 740, height: 55),
                title: CGRect(x: 2530, y: 880, width: 740, height: 250),
                subtitle: CGRect(x: 2530, y: 1190, width: 740, height: 95),
                brandSize: 31, titleSize: 90, subtitleSize: 39,
                headline: "Plan your\nnext PC.", explanation: "Plan. Compare. Learn.")
]

func drawText(_ value: String, in rect: CGRect, size: CGFloat, weight: NSFont.Weight, color: NSColor) throws {
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineSpacing = size * 0.04
    paragraph.lineBreakMode = .byWordWrapping
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: paragraph
    ]
    let measured = (value as NSString).boundingRect(with: NSSize(width: rect.width, height: 10000),
                                                   options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes)
    guard measured.height <= rect.height else { throw ArtworkError.textOverflow(value) }
    (value as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes)
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw ArtworkError.encoding
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw ArtworkError.encoding }
}

func writeOverview(_ image: CGImage, to url: URL) throws {
    let scale = min(1400 / CGFloat(image.width), 900 / CGFloat(image.height))
    let width = Int(CGFloat(image.width) * scale)
    let height = Int(CGFloat(image.height) * scale)
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw ArtworkError.context }
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        .draw(in: CGRect(x: 0, y: 0, width: width, height: height), from: .zero,
              operation: .copy, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
    NSGraphicsContext.restoreGraphicsState()
    guard let result = context.makeImage() else { throw ArtworkError.encoding }
    try writePNG(result, to: url)
}

func decorativeCircuit(width: CGFloat, height: CGFloat) {
    // Ambient geometry, not a technical diagram or a depiction of an app feature.
    NSColor(srgbRed: 0.84, green: 0.76, blue: 0.72, alpha: 0.38).setStroke()
    let path = NSBezierPath()
    path.lineWidth = 3
    let offset = height * 0.5
    for index in 0..<5 {
        let delta = CGFloat(index) * 64
        path.move(to: NSPoint(x: -30, y: offset + delta))
        path.line(to: NSPoint(x: width * 0.12 + delta * 0.25, y: offset + delta))
        path.line(to: NSPoint(x: width * 0.18 + delta * 0.25, y: offset + delta - 120))
        path.line(to: NSPoint(x: width * 0.25, y: offset + delta - 120))
        path.move(to: NSPoint(x: width + 30, y: offset - delta))
        path.line(to: NSPoint(x: width * 0.88 - delta * 0.25, y: offset - delta))
        path.line(to: NSPoint(x: width * 0.82 - delta * 0.25, y: offset - delta + 120))
        path.line(to: NSPoint(x: width * 0.76, y: offset - delta + 120))
    }
    path.stroke()
}

var records: [[String: Any]] = []
for layout in layouts {
    let elements = ["tower": layout.tower, "brand": layout.brand, "title": layout.title, "subtitle": layout.subtitle]
    for (name, rect) in elements {
        guard layout.safeArea.contains(rect) else { throw ArtworkError.unsafeElement(name) }
    }
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: layout.width, height: layout.height, bitsPerComponent: 8,
                                  bytesPerRow: layout.width * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw ArtworkError.context }
    context.translateBy(x: 0, y: CGFloat(layout.height))
    context.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    background.setFill()
    NSBezierPath(rect: CGRect(x: 0, y: 0, width: layout.width, height: layout.height)).fill()
    let glow = NSGradient(starting: NSColor(srgbRed: 0.91, green: 0.79, blue: 0.73, alpha: 0.22), ending: background)
    glow?.draw(in: NSBezierPath(ovalIn: layout.safeArea.insetBy(dx: -500, dy: -300)), relativeCenterPosition: NSPoint(x: -0.5, y: 0))
    decorativeCircuit(width: CGFloat(layout.width), height: CGFloat(layout.height))
    let image = NSImage(cgImage: tower, size: NSSize(width: tower.width, height: tower.height))
    image.draw(in: layout.tower, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
               hints: [.interpolation: NSImageInterpolation.high])
    try drawText("RED COMPUTING", in: layout.brand, size: layout.brandSize, weight: .semibold, color: accent)
    try drawText(layout.headline, in: layout.title, size: layout.titleSize, weight: .bold, color: ink)
    try drawText(layout.explanation, in: layout.subtitle, size: layout.subtitleSize, weight: .regular, color: muted)
    NSGraphicsContext.restoreGraphicsState()
    guard let rendered = context.makeImage() else { throw ArtworkError.encoding }
    try writePNG(rendered, to: upload.appendingPathComponent(layout.name + ".png"))
    try writeOverview(rendered, to: preview.appendingPathComponent(layout.name + "-Overview.png"))
    // A literal crop of Apple's documented art-safe rectangle, not a simulated App Store device rendering.
    guard let safeCrop = rendered.cropping(to: layout.safeArea) else { throw ArtworkError.encoding }
    try writePNG(safeCrop, to: preview.appendingPathComponent(layout.name + "-SafeArea.png"))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    NSColor(srgbRed: 0.05, green: 0.45, blue: 0.32, alpha: 0.9).setStroke()
    let guide = NSBezierPath(rect: layout.safeArea)
    guide.lineWidth = 6
    guide.setLineDash([20, 12], count: 2, phase: 0)
    guide.stroke()
    NSGraphicsContext.restoreGraphicsState()
    guard let guided = context.makeImage() else { throw ArtworkError.encoding }
    try writePNG(guided, to: preview.appendingPathComponent(layout.name + "-Guide.png"))
    func rectangle(_ rect: CGRect) -> [String: CGFloat] {
        ["x": rect.minX, "y": rect.minY, "width": rect.width, "height": rect.height]
    }
    records.append([
        "file": "Upload/" + layout.name + ".png", "width": layout.width, "height": layout.height,
        "safeArea": rectangle(layout.safeArea), "criticalElements": elements.mapValues(rectangle),
        "criticalElementsInsideSafeArea": true,
        "headline": layout.headline, "subtitle": layout.explanation,
        "sourceCrop": ["x": 210, "y": 140, "width": 585, "height": 750],
        "method": "Existing approved tower illustration reused; deterministic AppKit layout; no new generative imagery"
    ])
    print("Rendered " + layout.name)
}
let data = try JSONSerialization.data(withJSONObject: ["assets": records], options: [.prettyPrinted, .sortedKeys])
try data.write(to: root.appendingPathComponent("LayoutRecipe.json"))

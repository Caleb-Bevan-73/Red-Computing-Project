import AppKit
import ImageIO
import UniformTypeIdentifiers

// Standalone review contact sheets; these are not App Store upload images or app code.
guard (2...3).contains(CommandLine.arguments.count) else { throw NSError(domain: "PreviewArguments", code: 1) }
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let recipeName = CommandLine.arguments.count == 3 ? CommandLine.arguments[2] : "LayoutRecipe.json"
let recipeData = try Data(contentsOf: root.appendingPathComponent(recipeName))
struct PreviewRecipe: Decodable {
    struct Image: Decodable { let file: String }
    let images: [Image]
}
let images = try JSONDecoder().decode(PreviewRecipe.self, from: recipeData).images
let preview = root.appendingPathComponent("Preview", isDirectory: true)
try FileManager.default.createDirectory(at: preview, withIntermediateDirectories: true)
for folder in ["iPhone-Medium-1206x2622", "iPhone-Large-1320x2868", "iPad-13-2064x2752"] {
    let records = images.filter { $0.file.contains("/" + folder + "/") }
    if records.isEmpty { continue }
    let columns = 3
    let tileWidth = 420
    let imageHeight = folder.hasPrefix("iPad") ? 560 : 910
    let rows = (records.count + columns - 1) / columns
    let width = columns * (tileWidth + 24) + 24
    let height = rows * (imageHeight + 56) + 72
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: width, height: height,
              bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
        throw NSError(domain: "PreviewGraphics", code: 1)
    }
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    NSColor.white.setFill()
    NSBezierPath(rect: CGRect(x: 0, y: 0, width: width, height: height)).fill()
    let heading = "UPDATED — " + folder + " — PREVIEW ONLY"
    (heading as NSString).draw(at: NSPoint(x: 24, y: 16), withAttributes: [
        .font: NSFont.systemFont(ofSize: 24, weight: .bold), .foregroundColor: NSColor.black
    ])
    for (index, record) in records.enumerated() {
        let file = record.file
        guard let source = CGImageSourceCreateWithURL(root.appendingPathComponent(file) as CFURL, nil),
              let bitmap = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw NSError(domain: "PreviewInput", code: 2)
        }
        let scale = min(CGFloat(tileWidth) / CGFloat(bitmap.width), CGFloat(imageHeight) / CGFloat(bitmap.height))
        let x = 24 + (index % columns) * (tileWidth + 24)
        let y = 64 + (index / columns) * (imageHeight + 56)
        let image = NSImage(cgImage: bitmap, size: NSSize(width: bitmap.width, height: bitmap.height))
        image.draw(in: CGRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(bitmap.width) * scale,
                             height: CGFloat(bitmap.height) * scale),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                   hints: [.interpolation: NSImageInterpolation.high])
        let name = URL(fileURLWithPath: file).lastPathComponent
        (name as NSString).draw(at: NSPoint(x: x, y: y + imageHeight + 8), withAttributes: [
            .font: NSFont.systemFont(ofSize: 17), .foregroundColor: NSColor.black
        ])
    }
    NSGraphicsContext.restoreGraphicsState()
    let destinationURL = preview.appendingPathComponent("UPDATED-" + folder + ".png")
    guard let result = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(destinationURL as CFURL,
              UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "PreviewEncoding", code: 3)
    }
    CGImageDestinationAddImage(destination, result, nil)
    guard CGImageDestinationFinalize(destination) else { throw NSError(domain: "PreviewEncoding", code: 4) }
    print(destinationURL.path)
}

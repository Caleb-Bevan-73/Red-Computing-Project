// Offline artwork preparation only. Never add this file to an application target.
// Imagegen supplies the artwork; this utility preserves it, cleans disconnected
// alpha debris, registers meaningfully separated raster layers, and exports sizes.
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let sourceDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let artworkDirectory = sourceDirectory.deletingLastPathComponent()
let exportDirectory = artworkDirectory.appendingPathComponent("Exports")
let layerDirectory = sourceDirectory.appendingPathComponent("Layers")
try FileManager.default.createDirectory(at: layerDirectory, withIntermediateDirectories: true)
guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { fatalError("sRGB unavailable") }
let alphaInfo = CGImageAlphaInfo.premultipliedLast.rawValue

func context(_ width: Int, _ height: Int) -> CGContext {
    guard let result = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                 bytesPerRow: width * 4, space: colorSpace, bitmapInfo: alphaInfo) else {
        fatalError("Cannot allocate artwork canvas \(width) × \(height)")
    }
    return result
}

func write(_ image: CGImage, _ url: URL) {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Cannot create PNG destination: \(url.path)")
    }
    CGImageDestinationAddImage(destination, image, nil)
    precondition(CGImageDestinationFinalize(destination), "PNG export failed: \(url.path)")
}

func image(_ url: URL) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let result = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        fatalError("Cannot read artwork: \(url.path)")
    }
    return result
}


func snapshot(_ context: CGContext) -> CGImage {
    guard let result = context.makeImage() else { fatalError("Cannot snapshot artwork canvas") }
    return result
}

func pixelData(_ context: CGContext) -> UnsafeMutablePointer<UInt8> {
    // Borrow the RGBA buffer owned by this context. Keep the context alive while
    // using the pointer; the caller must never deallocate the buffer itself.
    guard let data = context.data else { fatalError("Artwork canvas has no pixel buffer") }
    return data.assumingMemoryBound(to: UInt8.self)
}

let generated = image(sourceDirectory.appendingPathComponent("Tower-Refined-Generated.png"))
let originalWidth = generated.width
let originalHeight = generated.height
let cleaned = context(originalWidth, originalHeight)
cleaned.draw(generated, in: CGRect(x: 0, y: 0, width: originalWidth, height: originalHeight))
let pixels = pixelData(cleaned)
// Keep the connected tower, plus its two-pixel antialias perimeter. This removes
// disconnected generator flecks without inventing or repainting computer parts.
var visited = [Bool](repeating: false, count: originalWidth * originalHeight)
var largest: [Int] = []
for seed in visited.indices where !visited[seed] && pixels[seed * 4 + 3] >= 80 {
    var queue = [seed]
    visited[seed] = true
    var next = 0
    // Walk by index instead of removing the first element on every visit.
    // Mark neighbors when queued so the same pixel is not enqueued repeatedly.
    while next < queue.count {
        let position = queue[next]
        next += 1
        let x = position % originalWidth
        let y = position / originalWidth
        for dy in -1...1 {
            for dx in -1...1 where dx != 0 || dy != 0 {
                let nx = x + dx
                let ny = y + dy
                guard nx >= 0, nx < originalWidth, ny >= 0, ny < originalHeight else { continue }
                let neighbor = ny * originalWidth + nx
                if !visited[neighbor] && pixels[neighbor * 4 + 3] >= 80 {
                    visited[neighbor] = true
                    queue.append(neighbor)
                }
            }
        }
    }
    if queue.count > largest.count { largest = queue }
}
var retained = [Bool](repeating: false, count: visited.count)
for position in largest {
    let x = position % originalWidth
    let y = position / originalWidth
    for dy in -2...2 {
        for dx in -2...2 {
            let nx = x + dx
            let ny = y + dy
            if nx >= 0, nx < originalWidth, ny >= 0, ny < originalHeight {
                retained[ny * originalWidth + nx] = true
            }
        }
    }
}
for position in retained.indices where !retained[position] {
    for channel in 0...3 { pixels[position * 4 + channel] = 0 }
}
let cleanedImage = snapshot(cleaned)
// Original generator canvas is 1254 square; all output layers share this exact
// registration. A 0.86 canvas scale gives the tower ~72% of the final icon height.
let canvas = context(1024, 1024)
canvas.interpolationQuality = .high
let artworkRect = CGRect(x: 72, y: 72, width: 880, height: 880)
canvas.draw(cleanedImage, in: artworkRect)
let master = snapshot(canvas)
write(master, sourceDirectory.appendingPathComponent("Tower-Master-1024.png"))

// Paths use the image-review canvas (1280-square, origin top-left). Separate
// case/window/control regions remain pixel-aligned; no generated layer drift.
let regions: [(String, [(CGFloat, CGFloat)])] = [
    ("01-Interior", [(219, 352), (554, 220), (554, 1024), (219, 980)])
]
func path(_ points: [(CGFloat, CGFloat)]) -> CGPath {
    let path = CGMutablePath()
    for (index, point) in points.enumerated() {
        // Normalize review-canvas coordinates into the registered artwork rect.
        // Flip Y because the review canvas starts at the top and Quartz at the bottom.
        let x = artworkRect.minX + point.0 / 1280 * artworkRect.width
        let y = artworkRect.minY + (1 - point.1 / 1280) * artworkRect.height
        if index == 0 { path.move(to: CGPoint(x: x, y: y)) }
        else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    path.closeSubpath()
    return path
}
for region in regions {
    let layer = context(1024, 1024)
    layer.addPath(path([(217, 351), (556, 217), (556, 1027), (217, 982)]))
    layer.clip()
    layer.draw(master, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
    write(snapshot(layer), layerDirectory.appendingPathComponent(region.0 + ".png"))
}
let caseLayer = context(1024, 1024)
caseLayer.addRect(CGRect(x: 0, y: 0, width: 1024, height: 1024))
for region in regions { caseLayer.addPath(path(region.1)) }
caseLayer.clip(using: .evenOdd)
caseLayer.draw(master, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
write(snapshot(caseLayer), layerDirectory.appendingPathComponent("02-Red-Case.png"))

let paths = regions.map { region -> String in
    let points = region.1.enumerated().map { index, point in
        "\(index == 0 ? "M" : "L")\(point.0) \(point.1)"
    }.joined(separator: " ")
    return "<path id=\"\(region.0)\" d=\"\(points) Z\"/>"
}.joined(separator: "\n")
let embedded = try Data(contentsOf: sourceDirectory.appendingPathComponent("Tower-Master-1024.png")).base64EncodedString()
// Editable SVG is explicitly raster-backed, not claimed to be traced vectors.
// Registration matches PNG exports; masks are independently editable paths.
let svg = """
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1024" height="1024" viewBox="0 0 1024 1024">
<title>Red Computing — editable raster-backed tower layers</title>
<defs><image id="tower" width="1024" height="1024" xlink:href="data:image/png;base64,\(embedded)"/>
<clipPath id="interior"><path d="M217 351 L556 217 L556 1027 L217 982 Z" transform="translate(72 72) scale(0.6875)"/></clipPath>

<mask id="case"><rect width="1024" height="1024" fill="white"/><g fill="black" transform="translate(72 72) scale(0.6875)">\(paths)</g></mask></defs>
<g id="Interior" clip-path="url(#interior)"><use xlink:href="#tower"/></g>
<g id="Case" mask="url(#case)"><use xlink:href="#tower"/></g>

</svg>
"""
try svg.write(to: sourceDirectory.appendingPathComponent("Tower-Layered.svg"), atomically: true, encoding: .utf8)

// Legacy supported catalog path: opaque default, transparent dark (Apple's
// system background), and intentional grayscale tinted artwork on black.
let light = context(1024, 1024)
light.setFillColor(CGColor(gray: 0.975, alpha: 1))
light.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
light.draw(master, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
// Write default with RGB/no-alpha, as required for App Store icon delivery.
guard let rgb = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                    bytesPerRow: 1024 * 4, space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError("Cannot allocate opaque RGB canvas") }
rgb.draw(snapshot(light), in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
write(snapshot(rgb), exportDirectory.appendingPathComponent("RedComputing-Default-1024.png"))
write(master, exportDirectory.appendingPathComponent("RedComputing-Dark-1024.png"))

let tinted = context(1024, 1024)
tinted.draw(master, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
let tintPixels = pixelData(tinted)
for index in 0..<(1024 * 1024) {
    let offset = index * 4
    let luminance = (0.2126 * Double(tintPixels[offset]) + 0.7152 * Double(tintPixels[offset + 1]) + 0.0722 * Double(tintPixels[offset + 2])) / 255
    // Lift the red case to a pale midtone without flattening the gray interior.
    // Retains structural shading under arbitrary system-selected tint colors.
    let redExcess = max(0, Double(tintPixels[offset]) - max(Double(tintPixels[offset + 1]), Double(tintPixels[offset + 2]))) / 255
    let value = UInt8(min(255, max(0, (luminance * 1.30 + redExcess * 0.55) * 255)))
    for channel in 0...2 { tintPixels[offset + channel] = value }
    tintPixels[offset + 3] = 255
}
guard let graySpace = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2) else { fatalError("Gray Gamma 2.2 unavailable") }
guard let gray = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                     bytesPerRow: 1024, space: graySpace, bitmapInfo: CGImageAlphaInfo.none.rawValue) else { fatalError("Cannot allocate grayscale canvas") }
gray.draw(snapshot(tinted), in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
write(snapshot(gray), exportDirectory.appendingPathComponent("RedComputing-Tinted-1024.png"))
print("Exported registered layers, editable raster-backed SVG, and default/dark/tinted catalog artwork.")

// Preview and platform preparation. These drawings are labeled layout/tonal
// studies; system clear/glass/parallax rendering requires the native tools.
let previewDirectory = artworkDirectory.appendingPathComponent("Previews")
let platformDirectory = exportDirectory.appendingPathComponent("PlatformPreparation")
try FileManager.default.createDirectory(at: platformDirectory, withIntermediateDirectories: true)
let iconRect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
let mono = context(1024, 1024)
mono.draw(master, in: iconRect)
let monoPixels = pixelData(mono)
for index in 0..<(1024 * 1024) {
    let offset = index * 4
    let alpha = Double(monoPixels[offset + 3]) / 255
    let r = Double(monoPixels[offset]) / 255
    let g = Double(monoPixels[offset + 1]) / 255
    let b = Double(monoPixels[offset + 2]) / 255
    let value = UInt8(min(alpha, (0.2126 * r + 0.7152 * g + 0.0722 * b) * 1.30 + max(0, r - max(g, b)) * 0.55) * 255)
    for channel in 0...2 { monoPixels[offset + channel] = value }
}
let monoImage = snapshot(mono)
write(monoImage, sourceDirectory.appendingPathComponent("Tower-Mono-Foreground-1024.png"))
for region in regions {
    let layer = context(1024, 1024)
    layer.addPath(path([(217, 351), (556, 217), (556, 1027), (217, 982)]))
    layer.clip()
    layer.draw(monoImage, in: iconRect)
    write(snapshot(layer), layerDirectory.appendingPathComponent(region.0 + "-Mono.png"))
}
let monoCase = context(1024, 1024)
monoCase.addRect(iconRect)
for region in regions { monoCase.addPath(path(region.1)) }
monoCase.clip(using: .evenOdd)
monoCase.draw(monoImage, in: iconRect)
write(snapshot(monoCase), layerDirectory.appendingPathComponent("02-Red-Case-Mono.png"))

func label(_ string: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat = 16, white: Bool = false) {
    let color: NSColor = white ? .white : .black
    (string as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [
        .font: NSFont.systemFont(ofSize: size), .foregroundColor: color
    ])
}
func withText(_ destination: CGContext, _ work: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: destination, flipped: false)
    work()
    NSGraphicsContext.restoreGraphicsState()
}
func tile(_ destination: CGContext, _ image: CGImage, _ rect: CGRect, background: CGFloat) {
    destination.saveGState()
    // Approximate rounded rectangle for layout study only; production is unmasked.
    destination.addPath(CGPath(roundedRect: rect, cornerWidth: rect.width * 0.225,
                               cornerHeight: rect.height * 0.225, transform: nil))
    destination.clip()
    destination.setFillColor(CGColor(gray: background, alpha: 1))
    destination.fill(rect)
    destination.draw(image, in: rect)
    destination.restoreGState()
}
let originalIcon = image(artworkDirectory.appendingPathComponent("Original/RedComputingIcon.png"))
let defaultImage = image(exportDirectory.appendingPathComponent("RedComputing-Default-1024.png"))
let beforeAfter = context(1200, 760)
beforeAfter.setFillColor(CGColor(gray: 0.91, alpha: 1))
beforeAfter.fill(CGRect(x: 0, y: 0, width: 1200, height: 760))
tile(beforeAfter, originalIcon, CGRect(x: 55, y: 170, width: 500, height: 500), background: 0)
tile(beforeAfter, defaultImage, CGRect(x: 645, y: 170, width: 500, height: 500), background: 1)
withText(beforeAfter) {
    label("BEFORE", 55, 700, size: 24)
    label("REFINED / DEFAULT", 645, 700, size: 24)
    label("Artwork comparison • approximate masks • not a simulator capture", 55, 33)
    label("60 pt", 55, 135)
    label("60 pt", 645, 135)
}
tile(beforeAfter, originalIcon, CGRect(x: 55, y: 65, width: 60, height: 60), background: 0)
tile(beforeAfter, defaultImage, CGRect(x: 645, y: 65, width: 60, height: 60), background: 1)
write(snapshot(beforeAfter), previewDirectory.appendingPathComponent("Before-After.png"))

let sizeBoard = context(1100, 570)
sizeBoard.setFillColor(CGColor(gray: 0.92, alpha: 1))
sizeBoard.fill(CGRect(x: 0, y: 0, width: 1100, height: 570))
withText(sizeBoard) { label("SIZE STUDIES — exact pixel sizes at 1×; design mockups", 25, 530, size: 22) }
let variants: [(String, CGImage, CGFloat)] = [("Original", originalIcon, 0), ("Default", defaultImage, 0.975), ("Dark", master, 0.12), ("Grayscale", monoImage, 0.12)]
for (column, variant) in variants.enumerated() {
    let x = CGFloat(25 + column * 275)
    withText(sizeBoard) { label(variant.0, x, 485, size: 20) }
    for (row, size) in [29, 40, 60, 76, 80].enumerated() {
        let y = CGFloat(397 - row * 82)
        tile(sizeBoard, variant.1, CGRect(x: x, y: y, width: CGFloat(size), height: CGFloat(size)), background: variant.2)
        withText(sizeBoard) { label("\(size) pt", x + 105, y + 20) }
    }
}
write(snapshot(sizeBoard), previewDirectory.appendingPathComponent("Small-Sizes.png"))

let colors: [(String, (Double, Double, Double))] = [
    ("Red", (0.95, 0.20, 0.24)), ("Blue", (0.24, 0.50, 1)),
    ("Green", (0.22, 0.80, 0.42)), ("Purple", (0.67, 0.35, 0.98)),
    ("Neutral", (0.72, 0.74, 0.78))
]
let tintBoard = context(1200, 680)
tintBoard.setFillColor(CGColor(gray: 0.9, alpha: 1))
tintBoard.fill(CGRect(x: 0, y: 0, width: 1200, height: 680))
withText(tintBoard) { label("TINT / WALLPAPER TONAL STUDIES — not system appearance renders", 25, 635, size: 22) }
for (column, color) in colors.enumerated() {
    let tint = context(1024, 1024)
    tint.draw(monoImage, in: iconRect)
    let data = pixelData(tint)
    for pixel in 0..<(1024 * 1024) {
        let value = Double(data[pixel * 4])
        let factors = [color.1.0, color.1.1, color.1.2]
        for channel in 0...2 { data[pixel * 4 + channel] = UInt8(value * factors[channel]) }
    }
    for row in 0...1 {
        let x = CGFloat(25 + column * 235)
        let y = CGFloat(row == 0 ? 330 : 55)
        tintBoard.setFillColor(CGColor(gray: row == 0 ? 0.97 : 0.055, alpha: 1))
        tintBoard.fill(CGRect(x: x - 10, y: y - 20, width: 220, height: 270))
        tile(tintBoard, snapshot(tint), CGRect(x: x, y: y + 10, width: 195, height: 195), background: row == 0 ? 0.2 : 0.1)
        tile(tintBoard, snapshot(tint), CGRect(x: x, y: y - 10, width: 60, height: 60), background: row == 0 ? 0.2 : 0.1)
        withText(tintBoard) { label(color.0 + (row == 0 ? " / light" : " / dark"), x, y + 220, white: row == 1) }
    }
}
write(snapshot(tintBoard), previewDirectory.appendingPathComponent("Tint-Wallpaper-Studies.png"))

let platformSpecs: [(String, Int, Int, CGFloat)] = [
    ("Mac", 1024, 1024, 1), ("Watch", 1088, 1088, 0.88),
    ("Vision", 1024, 1024, 0.88), ("TV", 800, 480, 0.9)
]
let platformBoard = context(1200, 590)
platformBoard.setFillColor(CGColor(gray: 0.9, alpha: 1))
platformBoard.fill(CGRect(x: 0, y: 0, width: 1200, height: 590))
withText(platformBoard) { label("FUTURE PLATFORM LAYOUT STUDIES — no targets or app support added", 25, 545, size: 22) }
for (index, spec) in platformSpecs.enumerated() {
    let width = CGFloat(spec.1), height = CGFloat(spec.2)
    let side = min(width, height) * spec.3
    // Every adaptation retains aspect ratio; a TV layout is not a stretched square.
    let rect = CGRect(x: (width - side) / 2, y: (height - side) / 2, width: side, height: side)
    for layerName in ["01-Interior", "02-Red-Case"] {
        let layer = context(spec.1, spec.2)
        layer.interpolationQuality = .high
        layer.draw(image(layerDirectory.appendingPathComponent(layerName + ".png")), in: rect)
        write(snapshot(layer), platformDirectory.appendingPathComponent(spec.0 + "-" + layerName + ".png"))
    }
    let background = context(spec.1, spec.2)
    background.setFillColor(CGColor(gray: 0.975, alpha: 1))
    background.fill(CGRect(x: 0, y: 0, width: width, height: height))
    write(snapshot(background), platformDirectory.appendingPathComponent(spec.0 + "-00-Background.png"))
    let adapted = context(spec.1, spec.2)
    adapted.draw(snapshot(background), in: CGRect(x: 0, y: 0, width: width, height: height))
    adapted.draw(master, in: rect)
    let x = CGFloat(25 + index * 300)
    let previewRect = CGRect(x: x, y: 225, width: 250, height: spec.0 == "TV" ? 150 : 250)
    platformBoard.saveGState()
    if spec.0 == "Watch" || spec.0 == "Vision" {
        platformBoard.addEllipse(in: previewRect)
        platformBoard.clip()
    } else {
        platformBoard.addPath(CGPath(roundedRect: previewRect, cornerWidth: 50, cornerHeight: 50, transform: nil))
        platformBoard.clip()
    }
    platformBoard.draw(snapshot(adapted), in: previewRect)
    platformBoard.restoreGState()
    withText(platformBoard) {
        label(spec.0, x, 490, size: 22)
        label("\(spec.1) × \(spec.2) source", x, 175)
        label(spec.0 == "TV" ? "Conservative motion margins" : "Unmasked layer exports", x, 145, size: 14)
    }
}
write(snapshot(platformBoard), previewDirectory.appendingPathComponent("Platform-Layouts.png"))
print("Exported size/tint/platform studies and unmasked future-platform layer PNGs.")

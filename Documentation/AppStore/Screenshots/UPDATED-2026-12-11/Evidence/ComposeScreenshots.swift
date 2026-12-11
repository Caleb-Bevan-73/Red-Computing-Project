import AppKit
import ImageIO
import UniformTypeIdentifiers

// Standalone artwork renderer. This file is not part of the application target.
// Run from the project root: xcrun swift <this file> <screenshot directory>
struct Scene {
    let file: String
    let title: String
    let description: String
}

let phoneScenes = [
    Scene(file: "01-components.png", title: "Plan your next\nPC build", description: "Choose components and review\nyour configuration."),
    Scene(file: "02-processor-browser.png", title: "Explore your\ncomponent options", description: "Browse processors and review\ncompatibility guidance."),
    Scene(file: "03-learning.png", title: "Learn before\nyou build", description: "Read practical guides to PC\ncomponents and compatibility."),
    Scene(file: "04-gpu-comparison.png", title: "Explore GPU\nperformance", description: "Compare relative performance indexes\nwith clearly labeled estimates."),
    Scene(file: "05-share-build.png", title: "Share your\nbuild ideas", description: "Copy a summary or share\nan editable build file."),
    Scene(file: "06-privacy-policy.png", title: "Read the\nprivacy policy", description: "Access the full policy inside the app\nand open the public website.")
]
let tabletScenes = [
    Scene(file: "01-components.png", title: "Plan your next PC build", description: "Choose components and review your configuration."),
    Scene(file: "02-learning-library.png", title: "Find guidance for your build", description: "Search guides to components, compatibility, and GPU performance."),
    Scene(file: "04-gpu-comparison.png", title: "Explore GPU performance", description: "Compare relative performance indexes with clearly labeled estimates."),
    Scene(file: "05-share-build.png", title: "Share your build ideas", description: "Copy a summary or share an editable build file."),
    Scene(file: "06-privacy-policy.png", title: "Read the privacy policy", description: "Access the full policy inside the app and open the public website.")
]

enum RenderError: Error {
    case invalidArguments, missingImage(String), unexpectedNativeDimensions(String), graphicsContext, textOverflow(String), encoding
}

guard CommandLine.arguments.count == 2 ||
        (CommandLine.arguments.count == 3 && CommandLine.arguments[2] == "--phone-only") else {
    throw RenderError.invalidArguments
}
let phoneOnly = CommandLine.arguments.count == 3
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let outputRoot = root.appendingPathComponent("Upload", isDirectory: true)
let fm = FileManager.default
let background = NSColor(srgbRed: 0.976, green: 0.969, blue: 0.953, alpha: 1)
let ink = NSColor(srgbRed: 0.10, green: 0.11, blue: 0.11, alpha: 1)
let secondary = NSColor(srgbRed: 0.29, green: 0.30, blue: 0.30, alpha: 1)
let accent = NSColor(srgbRed: 0.70, green: 0.12, blue: 0.08, alpha: 1)
var records: [[String: Any]] = []

func text(_ string: String, rect: CGRect, size: CGFloat, weight: NSFont.Weight, color: NSColor) throws {
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byWordWrapping
    paragraph.lineSpacing = size * 0.06
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color,
        .paragraphStyle: paragraph
    ]
    let measured = (string as NSString).boundingRect(
        with: NSSize(width: rect.width, height: 10000),
        options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes
    )
    guard measured.height <= rect.height + 1 else { throw RenderError.textOverflow(string) }
    (string as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes)
}

func render(scenes: [Scene], sourceFolder: String, outputFolder: String, width: Int, height: Int, tablet: Bool) throws {
    let folder = outputRoot.appendingPathComponent(outputFolder, isDirectory: true)
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    let scale = CGFloat(width) / (tablet ? 2064 : 1206)
    let margin: CGFloat = (tablet ? 132 : 94) * scale
    let headerWidth = CGFloat(width) - 2 * margin
    for scene in scenes {
        let sourceURL = root.appendingPathComponent(sourceFolder).appendingPathComponent(scene.file)
        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              let native = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw RenderError.missingImage(sourceURL.path)
        }
        // Device-tool state captures can be point-sized. Artwork must use full-pixel
        // simulator exports; reject reduced sources before cropping or scaling them.
        guard native.width == (tablet ? 2064 : 1206), native.height == (tablet ? 2752 : 2622) else {
            throw RenderError.unexpectedNativeDimensions(sourceURL.path)
        }
        // Remove only the system status strip; retain all app content below its safe-area boundary.
        let cropTop = tablet ? 64 : 186
        let crop = CGRect(x: 0, y: cropTop, width: native.width, height: native.height - cropTop)
        guard let screenshot = native.cropping(to: crop),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw RenderError.graphicsContext
        }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        let graphics = NSGraphicsContext(cgContext: context, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        background.setFill()
        NSBezierPath(rect: CGRect(x: 0, y: 0, width: width, height: height)).fill()
        try text("RED COMPUTING", rect: CGRect(x: margin, y: 68 * scale, width: headerWidth, height: 60 * scale),
                 size: (tablet ? 37 : 30) * scale, weight: .semibold, color: accent)
        try text(scene.title, rect: CGRect(x: margin, y: (tablet ? 153 : 138) * scale, width: headerWidth, height: (tablet ? 150 : 214) * scale),
                 size: (tablet ? 104 : 85) * scale, weight: .bold, color: ink)
        try text(scene.description, rect: CGRect(x: margin, y: (tablet ? 300 : 367) * scale, width: headerWidth, height: 108 * scale),
                 size: (tablet ? 47 : 39) * scale, weight: .regular, color: secondary)
        let availableWidth = (tablet ? 1660 : 1018) * scale
        let top = (tablet ? 500 : 510) * scale
        let availableHeight = CGFloat(height) - top - 68 * scale
        let imageScale = min(availableWidth / CGFloat(screenshot.width), availableHeight / CGFloat(screenshot.height))
        let frame = CGRect(x: (CGFloat(width) - CGFloat(screenshot.width) * imageScale) / 2,
                           y: top, width: CGFloat(screenshot.width) * imageScale, height: CGFloat(screenshot.height) * imageScale)
        let radius: CGFloat = 28 * scale
        let path = NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.12)
        shadow.shadowBlurRadius = 28 * scale
        shadow.shadowOffset = NSSize(width: 0, height: 10 * scale)
        shadow.set()
        NSColor.white.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        // AppKit's flipped drawing preserves the screenshot's orientation and aspect ratio.
        let image = NSImage(cgImage: screenshot, size: NSSize(width: screenshot.width, height: screenshot.height))
        image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                   hints: [.interpolation: NSImageInterpolation.high])
        NSGraphicsContext.restoreGraphicsState()
        NSColor.black.withAlphaComponent(0.12).setStroke()
        path.lineWidth = 1.5 * scale
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let outputURL = folder.appendingPathComponent("UPDATED-" + scene.file)
        guard let result = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw RenderError.encoding
        }
        CGImageDestinationAddImage(destination, result, nil)
        guard CGImageDestinationFinalize(destination) else { throw RenderError.encoding }
        records.append([
            "file": "Upload/\(outputFolder)/UPDATED-\(scene.file)", "source": "\(sourceFolder)/\(scene.file)",
            "width": width, "height": height, "cropTopPixels": cropTop,
            "sourceWidth": native.width, "sourceHeight": native.height,
            "title": scene.title.replacingOccurrences(of: "\n", with: " "),
            "description": scene.description.replacingOccurrences(of: "\n", with: " "),
            "window": ["x": frame.minX, "y": frame.minY, "width": frame.width, "height": frame.height],
            "method": "Native screenshot crop and proportional scaling; AppKit text and card; no AI"
        ])
        print(outputURL.path)
    }
}

try render(scenes: phoneScenes, sourceFolder: "iPhone-Medium", outputFolder: "iPhone-Medium-1206x2622", width: 1206, height: 2622, tablet: false)
try render(scenes: phoneScenes, sourceFolder: "iPhone-Medium", outputFolder: "iPhone-Large-1320x2868", width: 1320, height: 2868, tablet: false)
if !phoneOnly {
    try render(scenes: tabletScenes, sourceFolder: "iPad-13", outputFolder: "iPad-13-2064x2752", width: 2064, height: 2752, tablet: true)
}
let data = try JSONSerialization.data(withJSONObject: ["images": records], options: [.prettyPrinted, .sortedKeys])
// Incremental review never replaces the complete final recipe.
try data.write(to: root.appendingPathComponent(phoneOnly ? "PhoneLayoutRecipe.json" : "LayoutRecipe.json"))

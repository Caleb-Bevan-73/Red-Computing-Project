import Foundation
import ImageIO
import CoreGraphics
import CryptoKit

// Reads native originals only. Pixel decoding verifies opacity without changing an image.
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let manager = FileManager.default
var records: [[String: Any]] = []
for family in ["iPhone-Medium", "iPad-13"] {
    let folder = root.appendingPathComponent("Evidence/OriginalsFullResolution/" + family)
    for file in try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).sorted(by: { $0.path < $1.path }) where file.pathExtension == "png" {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let color = CGColorSpace(name: CGColorSpace.sRGB) else { fatalError("Unreadable native original") }
        let expected = family == "iPhone-Medium" ? (1206, 2622) : (2064, 2752)
        precondition(image.width == expected.0 && image.height == expected.1)
        var samples = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let opaque = samples.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: color,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            let values = bytes.bindMemory(to: UInt8.self)
            return stride(from: 3, to: values.count, by: 4).allSatisfy { values[$0] == 255 }
        }
        precondition(opaque, "Native original has nonopaque pixels")
        let data = try Data(contentsOf: file)
        records.append(["file": family + "/" + file.lastPathComponent, "width": image.width, "height": image.height,
                        "alphaAll255": opaque, "sha256": SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()])
    }
}
let data = try JSONSerialization.data(withJSONObject: ["nativeOriginals": records], options: [.prettyPrinted, .sortedKeys])
try data.write(to: root.appendingPathComponent("Evidence/NativePixelVerification.json"))
print("Verified \(records.count) genuine native originals: exact dimensions and every alpha255; images unchanged.")

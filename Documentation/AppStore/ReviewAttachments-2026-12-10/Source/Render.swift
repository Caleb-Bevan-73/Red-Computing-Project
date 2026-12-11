import AppKit
import PDFKit
import Foundation

// Standalone document tool. This file is outside the app targets.
struct Section: Codable { let title: String; let body: String }
struct Page: Codable { let title: String; let subtitle: String; let sections: [Section] }
struct Guide: Codable { let filename: String; let pages: [Page] }
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let guides = try JSONDecoder().decode([Guide].self, from: Data(contentsOf: root.appendingPathComponent("Source/Content.json")))
let red = NSColor(calibratedRed: 0.60, green: 0.12, blue: 0.16, alpha: 1)
var receipts: [[String: Any]] = []
for guide in guides {
    let output = root.appendingPathComponent("Upload/" + guide.filename)
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let context = CGContext(output as CFURL, mediaBox: &box,
        [kCGPDFContextTitle: "Red Computing — App Review Guide", kCGPDFContextAuthor: "Red Computing"] as CFDictionary)
    else { fatalError("Cannot create PDF") }
    var expected: [String] = []
    for (index, page) in guide.pages.enumerated() {
        context.beginPDFPage(nil)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSColor.white.setFill()
        box.fill()
        red.setFill()
        CGRect(x: 44, y: 744, width: 524, height: 4).fill()
        var top: CGFloat = 64
        func write(_ text: String, size: CGFloat, bold: Bool = false, color: NSColor = .labelColor, gap: CGFloat = 10) {
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 3
            let attributed = NSAttributedString(string: text, attributes: [
                .font: bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size),
                .foregroundColor: color, .paragraphStyle: style
            ])
            let height = ceil(attributed.boundingRect(with: CGSize(width: 524, height: 1000),
                options: [.usesLineFragmentOrigin, .usesFontLeading]).height) + 2
            precondition(top + height < 724, "Page overflow: \(guide.filename) page \(index + 1)")
            attributed.draw(with: CGRect(x: 44, y: 792 - top - height, width: 524, height: height),
                options: [.usesLineFragmentOrigin, .usesFontLeading])
            top += height + gap
            expected.append(text)
        }
        write("RED COMPUTING  /  APP REVIEW", size: 10, bold: true, color: red, gap: 16)
        write(page.title, size: 25, bold: true, color: .black, gap: 8)
        write(page.subtitle, size: 11, color: .darkGray, gap: 23)
        for section in page.sections {
            write(section.title, size: 13, bold: true, color: red, gap: 5)
            write(section.body, size: 11.5, color: .black, gap: 17)
        }
        let footer = "Red Computing • Reviewer reference • \(index + 1) / \(guide.pages.count)"
        (footer as NSString).draw(at: CGPoint(x: 44, y: 30), withAttributes: [.font: NSFont.systemFont(ofSize: 9), .foregroundColor: NSColor.darkGray])
        NSGraphicsContext.restoreGraphicsState()
        context.endPDFPage()
    }
    context.closePDF()
    guard let document = PDFDocument(url: output), document.pageCount == guide.pages.count else { fatalError("PDF cannot be reopened") }
    let extracted = document.string ?? ""
    // PDF text extraction can insert a line break inside a hyphenated word.
    let normalize: (String) -> String = { $0.filter { !$0.isWhitespace } }
    for text in expected { precondition(normalize(extracted).contains(normalize(text)), "Missing PDF text: \(text)") }
    for index in 0..<document.pageCount {
        guard let page = document.page(at: index) else { fatalError("Missing page") }
        let image = page.thumbnail(of: NSSize(width: 918, height: 1188), for: .mediaBox)
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Preview failed") }
        try png.write(to: root.appendingPathComponent("Preview/" + guide.filename.replacingOccurrences(of: ".pdf", with: "-page-\(index + 1).png")))
    }
    receipts.append(["file": guide.filename, "pageCount": document.pageCount, "allTextExtracted": true,
                     "bytes": try Data(contentsOf: output).count])
}
try JSONSerialization.data(withJSONObject: receipts, options: [.prettyPrinted, .sortedKeys]).write(to: root.appendingPathComponent("PDFValidation.json"))
print("Generated and reopened \(guides.count) PDFs; all expected text extracted; layout bounds passed.")

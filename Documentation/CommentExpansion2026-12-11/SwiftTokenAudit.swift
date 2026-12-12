// Developer verification utility; this file is not included in an application target.
// Parse each supplied Swift source with the toolchain’s existing SwiftParser module.
// Compare every token kind and token text, including string contents, while excluding comment/spacing trivia.
// Paths are command-line inputs used only by this local audit; no app dependency is introduced.
import Foundation
import SwiftParser
import SwiftSyntax
import CryptoKit
// The first argument contains a JSON array of repository-relative Swift file paths.
let files = try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
var result: [[String: Any]] = []
for path in files {
    let source = try String(contentsOfFile: path, encoding: .utf8)
    let tree = Parser.parse(source: source)
    // Source-accurate traversal retains unexpected real tokens as well as ordinary syntax.
    let tokens = tree.tokens(viewMode: .sourceAccurate).map { [String(describing: $0.tokenKind), $0.text] }
    // Hash a deterministic token representation so the baseline can be checked without storing all source text.
    let bytes = try JSONSerialization.data(withJSONObject: tokens, options: [.sortedKeys])
    let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    result.append(["path": path, "tokenSHA256": hash, "tokenCount": tokens.count, "parseHasError": tree.hasError])
}
let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
// The second argument chooses an internal audit receipt, never a bundled runtime resource.
try data.write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
print("Audited \(result.count) Swift files")

import AppKit
import HTMLToMarkdown

enum MarkdownConverter {
  enum ConversionError: Error {
    case invalidRichText, unsupportedContent, emptyOutput
  }

  @MainActor
  static func convert(_ contents: [HistoryItemContent]) throws -> String {
    if let htmlData = contents.first(where: { NSPasteboard.PasteboardType($0.type) == .html })?.value {
      guard let html = String(data: htmlData, encoding: .utf8) ?? String(data: htmlData, encoding: .unicode) else {
        throw ConversionError.invalidRichText
      }
      return try convertHTML(html)
    }

    if let rtfData = contents.first(where: { NSPasteboard.PasteboardType($0.type) == .rtf })?.value {
      guard let attributedString = NSAttributedString(rtf: rtfData, documentAttributes: nil) else {
        throw ConversionError.invalidRichText
      }
      let htmlData = try attributedString.data(
        from: NSRange(location: 0, length: attributedString.length),
        documentAttributes: [.documentType: NSAttributedString.DocumentType.html]
      )
      guard let html = String(data: htmlData, encoding: .utf8) else {
        throw ConversionError.invalidRichText
      }
      return try convertHTML(html)
    }

    if let stringData = contents.first(where: { NSPasteboard.PasteboardType($0.type) == .string })?.value,
       let string = String(data: stringData, encoding: .utf8) {
      guard !string.isEmpty else { throw ConversionError.emptyOutput }
      return string
    }

    throw ConversionError.unsupportedContent
  }

  private static func convertHTML(_ html: String) throws -> String {
    var tableOptions = TableOptions()
    tableOptions.cellPaddingBehavior = .minimal
    tableOptions.headerPromotion = true

    let markdown = try HTMLToMarkdown.convert(
      normalizeWhitespace(html),
      // TablePlugin must be registered before GFMPlugin (which bundles its own
      // default-configured TablePlugin) so our options take precedence.
      plugins: [BasePlugin(), CommonmarkPlugin(), TablePlugin(options: tableOptions), GFMPlugin()]
    )
    guard !markdown.isEmpty else { throw ConversionError.emptyOutput }
    return markdown
  }

  // Word/Excel clipboard HTML is hard-wrapped with raw \r\n inside inline text
  // (e.g. right before a <b>), which the converter otherwise renders as a
  // visible line break. Collapse insignificant whitespace the way a browser
  // would, while leaving <pre> content untouched.
  private static func normalizeWhitespace(_ html: String) -> String {
    let preRanges = html.ranges(of: try! Regex("(?is)<pre[^>]*>.*?</pre>"))
    guard !preRanges.isEmpty else {
      return html.replacingOccurrences(of: #"[ \t\r\n]+"#, with: " ", options: .regularExpression)
    }

    var placeholders: [String: String] = [:]
    var working = html
    for (index, range) in preRanges.enumerated() {
      let token = "\u{0}PRE\(index)\u{0}"
      placeholders[token] = String(html[range])
      working = working.replacingOccurrences(of: String(html[range]), with: token)
    }

    working = working.replacingOccurrences(of: #"[ \t\r\n]+"#, with: " ", options: .regularExpression)

    for (token, original) in placeholders {
      working = working.replacingOccurrences(of: token, with: original)
    }

    return working
  }
}

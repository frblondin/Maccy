import AppKit
import SwiftSoup

// Removes the extra vertical space that AI chats and web pages put between
// paragraphs, headings and list items, while keeping the rest of the formatting.
enum SpacingCompactor {
  private static let compactableTypes: Set<NSPasteboard.PasteboardType> = [.html, .rtf, .string]
  private static let spacedBlocks = "p, div, li, ul, ol, dl, dt, dd, h1, h2, h3, h4, h5, h6, blockquote, pre, table"
  private static let removableBlocks = "p, div, h1, h2, h3, h4, h5, h6"
  private static let lineBreakContainers: Set<String> = [
    "body", "p", "div", "li", "dt", "dd", "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "td", "th"
  ]
  private static let contentElements = "img, svg, video, audio, iframe, object, embed, canvas, input, table, hr, math"
  private static let spacingProperties: Set<String> = [
    "line-height", "margin-top", "margin-bottom", "margin-block", "margin-block-start", "margin-block-end"
  ]

  // Other representations are dropped so the target app cannot fall back to a spaced-out version.
  static func compact(_ contents: [HistoryItemContent]) -> [HistoryItemContent] {
    contents.compactMap { content in
      let type = NSPasteboard.PasteboardType(content.type)
      guard compactableTypes.contains(type), let value = content.value else { return nil }

      let compacted: Data?
      switch type {
      case .html:
        compacted = compactHTML(value)
      case .rtf:
        compacted = compactRTF(value)
      default:
        compacted = compactPlainText(value)
      }
      return HistoryItemContent(type: content.type, value: compacted ?? value)
    }
  }

  static func compactHTML(_ data: Data) -> Data? {
    guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .unicode) else {
      return nil
    }

    do {
      let document = try SwiftSoup.parse(html)
      try unwrapSingleParagraphListItems(in: document)
      try removeRedundantLineBreaks(in: document)
      try removeEmptyBlocks(in: document)
      try removeBlockSpacing(in: document)
      document.outputSettings().prettyPrint(pretty: false)
      return Data(try document.outerHtml().utf8)
    } catch {
      return nil
    }
  }

  static func compactRTF(_ data: Data) -> Data? {
    guard let text = NSMutableAttributedString(rtf: data, documentAttributes: nil) else {
      return nil
    }

    removeBlankParagraphs(from: text)
    let fullRange = NSRange(location: 0, length: text.length)
    text.enumerateAttribute(.paragraphStyle, in: fullRange) { value, range, _ in
      guard let style = (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle else { return }
      style.paragraphSpacing = 0
      style.paragraphSpacingBefore = 0
      style.lineSpacing = 0
      style.lineHeightMultiple = 0
      style.minimumLineHeight = 0
      style.maximumLineHeight = 0
      text.addAttribute(.paragraphStyle, value: style, range: range)
    }
    return text.rtf(from: fullRange, documentAttributes: [:])
  }

  static func compactPlainText(_ data: Data) -> Data? {
    guard let text = String(data: data, encoding: .utf8) else { return nil }

    let compacted = text.replacingOccurrences(
      of: #"(\r?\n)(?:[ \t\u00A0]*\r?\n)+"#,
      with: "$1",
      options: .regularExpression
    )
    return Data(compacted.utf8)
  }

  // AI chats wrap each list item in its own <p>, which adds paragraph spacing to every bullet.
  private static func unwrapSingleParagraphListItems(in document: Document) throws {
    for item in try document.select("li") {
      let paragraphs = item.children().filter { $0.tagName() == "p" }
      if paragraphs.count == 1 {
        try paragraphs[0].unwrap()
      }
    }
  }

  private static func removeRedundantLineBreaks(in document: Document) throws {
    for lineBreak in try document.select("br").array() {
      let previous = meaningfulSibling(of: lineBreak, next: false)
      let next = meaningfulSibling(of: lineBreak, next: true)
      let isRepeated = (previous as? Element)?.tagName() == "br"
      let isAtBlockEdge = lineBreakContainers.contains(lineBreak.parent()?.nodeName() ?? "")
        && (previous == nil || next == nil)

      if isRepeated || isAtBlockEdge {
        try lineBreak.remove()
      }
    }
  }

  private static func removeEmptyBlocks(in document: Document) throws {
    for element in try document.select(removableBlocks).array().reversed() {
      guard try element.text().trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            try element.select(contentElements).isEmpty() else {
        continue
      }
      try element.remove()
    }
  }

  private static func removeBlockSpacing(in document: Document) throws {
    for element in try document.select("[style]") {
      let declarations = try element.attr("style")
        .split(separator: ";")
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { declaration in
          let property = declaration.split(separator: ":", maxSplits: 1).first?
            .trimmingCharacters(in: .whitespaces)
            .lowercased() ?? ""
          return !declaration.isEmpty && !spacingProperties.contains(property)
        }
      if declarations.isEmpty {
        try element.removeAttr("style")
      } else {
        try element.attr("style", declarations.joined(separator: ";"))
      }
    }

    for element in try document.select(spacedBlocks) {
      let style = try element.attr("style")
      let separator = style.isEmpty ? "" : ";"
      try element.attr("style", style + separator + "margin-top:0;margin-bottom:0")
    }
  }

  private static func meaningfulSibling(of node: Node, next: Bool) -> Node? {
    var sibling = next ? node.nextSibling() : node.previousSibling()
    while let current = sibling, (current as? TextNode)?.isBlank() == true || current is Comment {
      sibling = next ? current.nextSibling() : current.previousSibling()
    }
    return sibling
  }

  private static func removeBlankParagraphs(from text: NSMutableAttributedString) {
    let string = text.string as NSString
    var blankRanges: [NSRange] = []
    string.enumerateSubstrings(
      in: NSRange(location: 0, length: string.length),
      options: [.byParagraphs, .substringNotRequired]
    ) { _, range, enclosingRange, _ in
      if string.substring(with: range).trimmingCharacters(in: .whitespaces).isEmpty {
        blankRanges.append(enclosingRange)
      }
    }

    for range in blankRanges.reversed() {
      text.deleteCharacters(in: range)
    }
  }
}

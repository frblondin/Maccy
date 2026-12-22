import AppKit
import Testing
@testable import Maccy

@MainActor
struct SpacingCompactorTests {
  private func compactHTML(_ html: String) throws -> String {
    let data = try #require(SpacingCompactor.compactHTML(Data(html.utf8)))
    return try #require(String(data: data, encoding: .utf8))
  }

  @Test("Removes blank paragraphs and repeated line breaks from HTML")
  func removesBlankParagraphsAndLineBreaks() throws {
    let html = try compactHTML("<p>One<br><br><br>Two<br></p><p>&nbsp;</p><p><br></p><p>Three</p>")
    #expect(html.contains("One<br>Two</p>"))
    #expect(!html.contains("&nbsp;"))
    #expect(html.components(separatedBy: "<p").count - 1 == 2)
  }

  @Test("Unwraps single-paragraph list items and zeroes block margins")
  func compactsListItems() throws {
    let html = try compactHTML(
      #"<ul><li><p style="margin: 12px 0; line-height: 28px; color: red">Item</p></li></ul>"#
    )
    #expect(html.contains("Item</li>"))
    #expect(!html.contains("<p"))
    #expect(!html.contains("line-height"))
    #expect(html.contains("<li style=\"margin-top:0;margin-bottom:0\">"))
  }

  @Test("Keeps line breaks inside inline formatting")
  func keepsInlineLineBreaks() throws {
    let html = try compactHTML("<p><b>Bold<br></b>Next</p>")
    #expect(html.contains("<b>Bold<br></b>Next"))
  }

  @Test("Removes RTF blank paragraphs and paragraph spacing")
  func compactsRTF() throws {
    let style = NSMutableParagraphStyle()
    style.paragraphSpacing = 12
    style.paragraphSpacingBefore = 6
    let text = NSAttributedString(string: "One\n\n \nTwo", attributes: [.paragraphStyle: style])
    let rtf = try #require(text.rtf(from: NSRange(location: 0, length: text.length), documentAttributes: [:]))

    let compacted = try #require(SpacingCompactor.compactRTF(rtf))
    let result = try #require(NSAttributedString(rtf: compacted, documentAttributes: nil))
    #expect(result.string == "One\nTwo")
    let resultStyle = try #require(result.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
    #expect(resultStyle.paragraphSpacing == 0)
    #expect(resultStyle.paragraphSpacingBefore == 0)
  }

  @Test("Collapses blank lines in plain text")
  func compactsPlainText() throws {
    let data = try #require(SpacingCompactor.compactPlainText(Data("One\n\n \nTwo\r\n\r\n- Three".utf8)))
    #expect(String(data: data, encoding: .utf8) == "One\nTwo\r\n- Three")
  }

  @Test("Drops representations that cannot be compacted")
  func dropsOtherRepresentations() {
    let contents = [
      HistoryItemContent(type: NSPasteboard.PasteboardType.string.rawValue, value: Data("One\n\nTwo".utf8)),
      HistoryItemContent(type: "org.chromium.web-custom-data", value: Data([1]))
    ]
    let compacted = SpacingCompactor.compact(contents)
    #expect(compacted.map(\.type) == [NSPasteboard.PasteboardType.string.rawValue])
    #expect(compacted.first?.value == Data("One\nTwo".utf8))
  }
}

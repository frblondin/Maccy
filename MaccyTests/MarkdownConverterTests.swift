import AppKit
import Testing
@testable import Maccy

@MainActor
struct MarkdownConverterTests {
  private func content(_ text: String, as type: NSPasteboard.PasteboardType) -> HistoryItemContent {
    HistoryItemContent(type: type.rawValue, value: Data(text.utf8))
  }

  @Test("Converts rich clipboard HTML", arguments: [
    ("<p>Hello\r\n<strong>world</strong></p>", "Hello **world**"),
    ("<a href=\"https://maccy.app\">Maccy</a>", "[Maccy](https://maccy.app)"),
    ("<ul><li>one</li><li>two</li></ul>", "- one\n- two"),
    (
      "<table><col width=647><tr><td>Name</td><td>Contact</td></tr><tr><td>A</td><td>B</td></tr></table>",
      "| Name | Contact |\n|---|---|\n| A | B |"
    )
  ])
  func convertsHTML(input: String, expected: String) throws {
    let contents = [content(input, as: .html), content("Unformatted fallback", as: .string)]
    #expect(try MarkdownConverter.convert(contents) == expected)
  }

  @Test("Converts RTF without HTML")
  func convertsRTF() throws {
    let text = NSAttributedString(string: "bar", attributes: [.font: NSFont.boldSystemFont(ofSize: 12)])
    let rtf = text.rtf(from: NSRange(location: 0, length: text.length), documentAttributes: [:])
    let contents = [HistoryItemContent(type: NSPasteboard.PasteboardType.rtf.rawValue, value: rtf)]
    #expect(try MarkdownConverter.convert(contents) == "**bar**")
  }

  @Test("Preserves plain text")
  func preservesPlainText() throws {
    #expect(try MarkdownConverter.convert([content("foo bar", as: .string)]) == "foo bar")
  }

  @Test("Rejects unsupported clipboard content")
  func rejectsUnsupportedContent() {
    let contents = [HistoryItemContent(type: NSPasteboard.PasteboardType.tiff.rawValue, value: Data())]
    #expect(throws: MarkdownConverter.ConversionError.self) {
      try MarkdownConverter.convert(contents)
    }
  }
}

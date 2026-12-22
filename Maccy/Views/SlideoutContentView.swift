import SwiftUI

struct SlideoutContentView: View {
  @Environment(AppState.self) var appState

  var body: some View {
    VStack {
      ToolbarView()

      if let item = appState.navigator.leadHistoryItem {
        PreviewItemView(item: item)
        PasteOptionsView(item: item)
      } else if let pasteStack = appState.history.pasteStack,
        appState.navigator.pasteStackSelected {
        PasteStackPreviewView(pasteStack: pasteStack)
      } else {
        EmptyView()
      }
    }
    .padding(.horizontal)
    .padding(.bottom)
    .padding(.top, Popup.verticalPadding)
  }

}

private struct PasteOptionsView: View {
  @State private var appState = AppState.shared

  let item: HistoryItemDecorator

  private var formats: [History.PasteFormat] {
    History.pasteFormats(for: item)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text("PasteOptions", tableName: "PreviewItemView")
          .font(.headline)
        Spacer()
        Text("PasteOptionsKeyboardHint", tableName: "PreviewItemView")
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      ForEach(Array(formats.enumerated()), id: \.element.rawValue) { index, format in
        Button {
          appState.history.pasteFromPreview(item, format: format)
        } label: {
          HStack {
            Text(format.title, tableName: "PreviewItemView")
            Spacer()
            if appState.preview.isPasteOptionsFocused && appState.preview.selectedPasteOptionIndex == index {
              Text("↵")
                .foregroundStyle(.secondary)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 8)
          .padding(.vertical, 4)
          .background {
            RoundedRectangle(cornerRadius: 5)
              .fill(
                appState.preview.isPasteOptionsFocused && appState.preview.selectedPasteOptionIndex == index
                  ? Color.accentColor.opacity(0.2)
                  : Color.clear
              )
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("paste-option-\(format.rawValue)")
      }
    }
    .controlSize(.small)
    .padding(.top, 8)
    .excludeFromWindowMovableByBackground()
  }
}

private extension History.PasteFormat {
  var title: LocalizedStringKey {
    switch self {
    case .original: "Paste"
    case .compactSpacing: "PasteWithCompactSpacing"
    case .plainText: "PasteWithoutFormatting"
    case .markdown: "PasteAsMarkdown"
    }
  }
}

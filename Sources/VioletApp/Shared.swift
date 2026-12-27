import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VioletCore

@MainActor
enum Panels {
    static func files(_ types: [String] = [], many: Bool = false) -> [URL] {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = many
        panel.allowedContentTypes = types.compactMap { UTType(filenameExtension: $0) }
        return panel.runModal() == .OK ? panel.urls : []
    }

    static func folder(_ prompt: String = "选择") -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = prompt
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func save(_ name: String) -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
}

/// A label, the chosen path and a button to change it.
struct PathRow: View {
    let title: String
    let url: URL?
    let choose: () -> Void

    var body: some View {
        LabeledContent(title) {
            HStack {
                Text(url?.path(percentEncoded: false) ?? "未选择")
                    .foregroundStyle(url == nil ? .secondary : .primary).lineLimit(1).truncationMode(.middle)
                Button("选择…", action: choose)
            }
        }
    }
}

/// A destructive step waiting for the user's yes.
struct Confirmation: Identifiable {
    let id = UUID()
    let title: String, message: String, action: String
    let run: @MainActor () -> Void
}

extension View {
    func confirms(_ item: Binding<Confirmation?>) -> some View {
        alert(item.wrappedValue?.title ?? "", isPresented: Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } }),
              presenting: item.wrappedValue) { confirmation in
            Button(confirmation.action, role: .destructive) { confirmation.run() }
            Button("取消", role: .cancel) {}
        } message: { Text($0.message) }
    }
}

extension Int64 {
    var byteText: String { formatted(.byteCount(style: .binary)) }
}

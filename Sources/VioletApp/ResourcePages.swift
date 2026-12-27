import SwiftUI
import VioletCore

struct UnpackPage: View {
    @Environment(AppModel.self) private var model
    @State private var source: URL?
    @State private var payload: PayloadFile?
    @State private var chosen = Set<String>()

    var body: some View {
        Form {
            Section("固件") {
                PathRow(title: "文件", url: source, choose: choose)
                Text("支持 payload.bin、全量 OTA 的 ZIP，以及 OFP、OPS。").font(.caption).foregroundStyle(.secondary)
            }
            if let payload {
                Section("分区") {
                    HStack {
                        Button("全选") { chosen = Set(payload.images.map(\.name)) }
                        Button("全不选") { chosen = [] }
                        Text("已选 \(chosen.count) 个，共 \(payload.images.filter { chosen.contains($0.name) }.reduce(0) { $0 + $1.size }.byteText)").foregroundStyle(.secondary)
                    }
                    ForEach(payload.images) { image in
                        Toggle(isOn: Binding(get: { chosen.contains(image.name) }, set: { if $0 { chosen.insert(image.name) } else { chosen.remove(image.name) } })) {
                            LabeledContent(image.name, value: image.size.byteText)
                        }
                    }
                }
            }
            Button("解包到…", action: extract).disabled(source == nil || model.isBusy || (payload != nil && chosen.isEmpty))
        }
        .formStyle(.grouped)
    }

    private static func isOPlus(_ url: URL) -> Bool { ["ofp", "ops"].contains(url.pathExtension.lowercased()) }

    private func choose() {
        guard let url = Panels.files().first else { return }
        (source, payload, chosen) = (nil, nil, [])
        if Self.isOPlus(url) { source = url; return }
        model.start("读取固件") {
            payload = try await Task.detached { try PayloadFile(url) }.value
            source = url
        }
    }

    private func extract() {
        guard let source, let folder = Panels.folder("解包到这里") else { return }
        let output = folder.appending(path: source.deletingPathExtension().lastPathComponent)
        let progress = model.progress, payload = payload, names = Array(chosen)
        model.start("解包") {
            // Unpacking is slow and blocking, so it leaves the main thread; stopping the job still reaches it.
            let work = Task.detached {
                if let payload {
                    try payload.extract(names, to: output, progress: progress)
                } else if source.pathExtension.lowercased() == "ops" {
                    try OPSExtractor.extract(source, to: output, progress: progress)
                } else {
                    try await OFPExtractor().extract(source, to: output, progress: progress)
                }
            }
            try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
            Panels.reveal(output)
        }
    }
}

struct DownloadPage: View {
    @Environment(AppModel.self) private var model
    @State private var address = ""
    @State private var folder: URL? = .downloadsDirectory
    @State private var connections = 8

    var body: some View {
        Form {
            Section("下载") {
                TextField("链接", text: $address, prompt: Text(verbatim: "https://"), axis: .vertical).lineLimit(1...4)
                PathRow(title: "保存到", url: folder) { folder = Panels.folder() ?? folder }
                Stepper("线程：\(connections)", value: $connections, in: 1...16)
                Text("中断后，用同一个链接和文件夹再次下载即可继续。").font(.caption).foregroundStyle(.secondary)
            }
            Button("开始下载") {
                guard let folder else { return }
                model.start("下载") {
                    try await model.host.download(address, to: folder, connections: connections, onLine: model.lines)
                    Panels.reveal(folder)
                }
            }
            .disabled(address.isEmpty || model.isBusy)
        }
        .formStyle(.grouped)
    }
}

struct ToolsPage: View {
    @Environment(AppModel.self) private var model
    @State private var revision = 0

    var body: some View {
        Form {
            Section("依赖工具") {
                ForEach(Tool.allCases, id: \.self) { tool in
                    let found = model.locator.locate(tool)
                    LabeledContent {
                        Text(found?.path ?? tool.installHint).font(.caption.monospaced()).textSelection(.enabled)
                    } label: {
                        Label(tool.rawValue, systemImage: found == nil ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(found == nil ? .orange : .green)
                        Text(tool.purpose)
                    }
                }
            }
            .id(revision)
            Button("重新检查") { revision += 1 }
        }
        .formStyle(.grouped)
    }
}

import SwiftUI
import VioletCore

struct FilesPage: View {
    @Environment(AppModel.self) private var model
    @State private var path = "/sdcard"
    @State private var files: [RemoteFile] = []
    @State private var selection = Set<RemoteFile.ID>()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("上一级", systemImage: "chevron.up") { path = (path as NSString).deletingLastPathComponent }
                    .labelStyle(.iconOnly).disabled(path == "/")
                Text(path).lineLimit(1).truncationMode(.head).textSelection(.enabled)
                Spacer()
                Button("刷新", action: load)
                Button("上传…") { upload(Panels.files(many: true)) }
                Button("下载所选…", action: download).disabled(selection.isEmpty)
            }
            .padding(10)
            List(files, selection: $selection) { file in
                Label(file.name, systemImage: file.isFolder ? "folder.fill" : "doc")
            }
            .contextMenu(forSelectionType: RemoteFile.ID.self) { _ in } primaryAction: { ids in
                if let file = files.first(where: { ids.contains($0.id) }), file.isFolder { path = join(file.name) }
            }
            .dropDestination(for: URL.self) { urls, _ in upload(urls); return !urls.isEmpty }
            .overlay { if files.isEmpty { ContentUnavailableView("没有内容", systemImage: "folder", description: Text("连接手机后可浏览文件，也可以把文件拖到这里上传")) } }
        }
        .disabled(model.isBusy)
        .task(id: "\(path)|\(model.device?.id ?? "")") { if model.device?.mode == .system { load() } else { files = [] } }
    }

    private func join(_ name: String) -> String { path == "/" ? "/" + name : path + "/" + name }

    private func load() {
        selection = []
        model.startOnDevice("读取目录") { files = try await model.client.files(in: path, on: $0) }
    }

    private func upload(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        model.startOnDevice("上传") { device in
            for url in urls { try await model.client.push(url, to: path, on: device, onLine: model.lines) }
            files = try await model.client.files(in: path, on: device)
        }
    }

    private func download() {
        guard let folder = Panels.folder("下载到这里") else { return }
        let names = files.map(\.name).filter(selection.contains)
        model.startOnDevice("下载") { device in
            for name in names { try await model.client.pull(join(name), from: device, to: folder, onLine: model.lines) }
        }
    }
}

struct AppsPage: View {
    @Environment(AppModel.self) private var model
    @State private var showsSystem = false
    @State private var search = ""
    @State private var apps: [AndroidApp] = []
    @State private var selection = Set<AndroidApp.ID>()
    @State private var confirmation: Confirmation?

    private var visible: [AndroidApp] { search.isEmpty ? apps : apps.filter { $0.id.localizedCaseInsensitiveContains(search) } }
    /// Only what is on screen can be acted on, so a filter never hides an app that is about to be removed.
    private var chosen: [String] { visible.map(\.id).filter(selection.contains) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("类型", selection: $showsSystem) { Text("用户应用").tag(false); Text("系统应用").tag(true) }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                TextField("搜索包名", text: $search).textFieldStyle(.roundedBorder)
                Button("读取列表") { model.startOnDevice("读取应用") { try await reload($0) } }
                Button("安装 APK…") {
                    let files = Panels.files(["apk"], many: true)
                    guard !files.isEmpty else { return }
                    model.startOnDevice("安装应用") { device in
                        for file in files { try await model.client.install(file, on: device); model.append("已安装 \(file.lastPathComponent)") }
                    }
                }
            }
            .padding(10)
            Table(visible, selection: $selection) {
                TableColumn("包名", value: \.id)
                TableColumn("状态") { Text($0.isEnabled ? "正常" : "已冻结").foregroundStyle($0.isEnabled ? .secondary : .primary) }.width(80)
            }
            HStack {
                Text("已选 \(chosen.count) 个").foregroundStyle(.secondary)
                Spacer()
                Group {
                    Button("提取 APK…") {
                        guard let folder = Panels.folder("保存到这里") else { return }
                        each("提取 APK") { try await model.client.extract($0, from: $1, to: folder) }
                    }
                    Button("冻结") { each("冻结", reloads: true) { try await model.client.setEnabled(false, app: $0, on: $1) } }
                    Button("解冻") { each("解冻", reloads: true) { try await model.client.setEnabled(true, app: $0, on: $1) } }
                    Button("清除数据…") {
                        ask("清除数据", "这些应用中的所有内容将被删除，无法恢复。") { try await model.client.clearData(of: $0, on: $1) }
                    }
                    Button("卸载…") {
                        ask("卸载", showsSystem ? "卸载系统应用可能导致手机无法正常使用。" : "应用及其数据将被删除。") { try await model.client.uninstall($0, from: $1) }
                    }
                }
                .disabled(chosen.isEmpty)
            }
            .padding(10)
        }
        .disabled(model.isBusy || model.device?.mode != .system)
        .onChange(of: showsSystem) { apps = []; selection = [] }
        .onChange(of: model.selection) { apps = []; selection = [] }
        .confirms($confirmation)
    }

    private func reload(_ device: Device) async throws {
        apps = try await model.client.apps(on: device, system: showsSystem)
        selection = selection.intersection(apps.map(\.id))
    }

    private func each(_ title: String, reloads: Bool = false, _ action: @escaping (String, Device) async throws -> Void) {
        let names = chosen
        model.startOnDevice(title) { device in
            for name in names {
                try Task.checkCancellation()
                try await action(name, device)
                model.append("\(title)：\(name)")
            }
            if reloads { try await reload(device) }
        }
    }

    private func ask(_ title: String, _ message: String, _ action: @escaping (String, Device) async throws -> Void) {
        confirmation = Confirmation(title: "\(title) \(chosen.count) 个应用？", message: message + "\n\n" + chosen.prefix(8).joined(separator: "\n"), action: title) {
            each(title, reloads: true, action)
        }
    }
}

import SwiftUI
import VioletCore

struct PartitionsPage: View {
    @Environment(AppModel.self) private var model
    @State private var partitions: [Partition] = []
    @State private var search = ""
    @State private var selection: Partition.ID?
    @State private var confirmation: Confirmation?

    private var visible: [Partition] { search.isEmpty ? partitions : partitions.filter { $0.name.localizedCaseInsensitiveContains(search) } }
    private var chosen: Partition? { visible.first { $0.id == selection } }
    private var isFastboot: Bool { model.device?.mode == .fastboot }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("搜索分区", text: $search).textFieldStyle(.roundedBorder)
                Button("读取分区表") { model.startOnDevice("读取分区表") { partitions = try await model.client.partitions(of: $0) } }
            }
            .padding(10)
            Table(visible, selection: $selection) {
                TableColumn("名称") { partition in
                    Label(partition.name, systemImage: partition.isProtected ? "lock.shield.fill" : "internaldrive")
                        .foregroundStyle(partition.isProtected ? .purple : .primary)
                }
                TableColumn("大小") { Text($0.size?.byteText ?? "--") }.width(110)
            }
            HStack {
                Text(hint).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("回读…", action: read).disabled(chosen == nil || isFastboot)
                Button("写入镜像…", action: flash).disabled(chosen?.isProtected != false || !isFastboot)
                Button("擦除…", action: erase).disabled(chosen?.isProtected != false || !isFastboot)
            }
            .padding(10)
        }
        .disabled(model.device == nil || model.isBusy)
        .onChange(of: model.device) { partitions = []; selection = nil }
        .confirms($confirmation)
    }

    private var hint: String {
        if chosen?.isProtected == true { return "基带与设备标识分区受保护，只能回读" }
        return isFastboot ? "Fastboot：可写入和擦除" : "系统或 Recovery：可回读，需要 Root"
    }

    private func read() {
        guard let partition = chosen, let file = Panels.save(partition.name + ".img") else { return }
        model.startOnDevice("回读 \(partition.name)") { try await model.client.read(partition, from: $0, to: file) }
    }

    private func flash() {
        guard let partition = chosen, let device = model.device, let image = Panels.files().first else { return }
        confirmation = Confirmation(title: "写入 \(partition.name)？",
                                    message: "设备：\(device.id)\n镜像：\(image.lastPathComponent)\n\n镜像与机型或系统版本不符时，手机可能无法开机。", action: "写入") {
            model.start("写入 \(partition.name)", canStop: false) { try await model.client.flash(image, to: partition.name, of: device, onLine: model.lines) }
        }
    }

    private func erase() {
        guard let partition = chosen, let device = model.device else { return }
        confirmation = Confirmation(title: "擦除 \(partition.name)？", message: "设备：\(device.id)\n\n该分区的内容将被清空，无法恢复。", action: "擦除") {
            model.start("擦除 \(partition.name)", canStop: false) { try await model.client.erase(partition.name, of: device, onLine: model.lines) }
        }
    }
}

struct PatchPage: View {
    private static let schemes = ["KernelSU", "ReSukiSU", "SukiSU_Ultra"]
    @Environment(AppModel.self) private var model
    @State private var image: URL?
    @State private var scheme = "KernelSU"
    @State private var module: URL?

    private var modules: [URL] {
        guard let folder = Bundle.main.resourceURL?.appending(path: "LKM_Patch/\(scheme)") else { return [] }
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "ko" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private static func kmi(_ module: URL) -> String { module.lastPathComponent.replacing("_kernelsu.ko", with: "") }

    var body: some View {
        Form {
            Section("KernelSU 修补") {
                PathRow(title: "boot 或 init_boot 镜像", url: image) { image = Panels.files(["img"]).first ?? image }
                Picker("方案", selection: $scheme) { ForEach(Self.schemes, id: \.self) { Text($0.replacing("_", with: " ")) } }
                Picker("内核版本（KMI）", selection: $module) {
                    Text("请选择").tag(URL?.none)
                    ForEach(modules, id: \.self) { Text(Self.kmi($0)).tag(Optional($0)) }
                }
                Text("KMI 必须与手机内核一致，可在「设备」页查看内核版本。原始镜像不会被修改。").font(.caption).foregroundStyle(.secondary)
            }
            Button("开始修补…") {
                guard let image, let module, let folder = Panels.folder("保存到这里") else { return }
                model.start("修补镜像") {
                    let output = try await model.host.patch(image, module: module, kmi: Self.kmi(module), to: folder, onLine: model.lines)
                    Panels.reveal(output)
                }
            }
            .disabled(image == nil || module == nil || model.isBusy)
        }
        .formStyle(.grouped)
        .onChange(of: scheme) { module = nil }
    }
}

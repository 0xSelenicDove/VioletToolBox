import SwiftUI
import VioletCore

struct DevicePage: View {
    @Environment(AppModel.self) private var model
    @State private var address = ""
    @State private var code = ""
    @State private var confirmation: Confirmation?

    var body: some View {
        Form {
            Section("设备信息") {
                if let device = model.device {
                    LabeledContent("序列号", value: device.id)
                    LabeledContent("状态", value: device.mode.rawValue)
                    if device.mode == .unauthorized { Text("请在手机上允许 USB 调试").foregroundStyle(.orange) }
                    ForEach(model.details) { LabeledContent($0.name, value: $0.value).textSelection(.enabled) }
                } else {
                    Text(model.deviceError ?? "用数据线连接手机，并在开发者选项中打开 USB 调试").foregroundStyle(.secondary)
                }
            }
            Section("重启到") {
                HStack {
                    ForEach(RebootTarget.allCases) { target in
                        Button(target.rawValue) { reboot(to: target) }
                    }
                }
                HStack {
                    Button("切换 A/B 槽位") {
                        confirmation = Confirmation(title: "切换启动槽位？", message: "如果另一个槽位没有可用的系统，手机将无法开机，需要再切换回来。", action: "切换") {
                            model.startOnDevice("切换槽位") { device in
                                let slot = try await model.client.switchSlot(device)
                                model.append("下次将从 \(slot.uppercased()) 槽位启动")
                            }
                        }
                    }
                    .disabled(model.device?.mode != .fastboot)
                    Text("需要在 Fastboot 中操作").font(.caption).foregroundStyle(.secondary)
                }
            }
            .disabled(model.device == nil || model.isBusy)
            Section("无线调试") {
                TextField("IP:端口", text: $address, prompt: Text(verbatim: "192.168.1.8:37123"))
                TextField("配对码", text: $code, prompt: Text("仅首次配对需要"))
                HStack {
                    Button("配对") { run("无线配对") { try await model.client.pair(address: address, code: code) } }.disabled(code.isEmpty)
                    Button("连接") { run("无线连接") { try await model.client.connect(address: address) } }
                }
                .disabled(address.isEmpty || model.isBusy)
                Text("配对与连接使用不同的端口，请以手机「无线调试」页面显示的为准。").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .confirms($confirmation)
    }

    private func reboot(to target: RebootTarget) {
        let start = { model.startOnDevice("重启到 \(target.rawValue)") { try await model.client.reboot($0, to: target) } }
        guard target == .edl else { return start() }
        confirmation = Confirmation(title: "进入 9008 模式？", message: "手机会黑屏。本应用不支持 9008 刷写，通常需要长按电源键才能退出。", action: "进入 9008", run: start)
    }

    private func run(_ title: String, _ body: @escaping @MainActor () async throws -> String) {
        model.start(title) { model.append(try await body()) }
    }
}

struct MirrorPage: View {
    @Environment(AppModel.self) private var model
    @State private var options = MirrorOptions()

    var body: some View {
        Form {
            Section("画面") {
                Stepper("码率：\(options.megabits) Mbps", value: $options.megabits, in: 1...50)
                Picker("帧率", selection: $options.framesPerSecond) { ForEach([30, 60, 90, 120], id: \.self) { Text("\($0)") } }
                Picker("最长边", selection: $options.maximumSize) {
                    Text("原始大小").tag(0)
                    ForEach([1280, 1920, 2560], id: \.self) { Text(verbatim: "\($0)").tag($0) }
                }
            }
            Section("选项") {
                Toggle("保持唤醒", isOn: $options.staysAwake)
                Toggle("关闭手机屏幕", isOn: $options.screenOff)
                Toggle("窗口置顶", isOn: $options.alwaysOnTop)
            }
            Button("开始投屏") {
                model.startOnDevice("投屏") { try await model.host.mirror($0, options: options, onLine: model.lines) }
            }
            .disabled(model.device?.mode != .system || model.isBusy)
        }
        .formStyle(.grouped)
    }
}

struct BackupPage: View {
    private static let folders = [("照片与视频", "/sdcard/DCIM"), ("图片", "/sdcard/Pictures"), ("影片", "/sdcard/Movies"),
                                  ("下载", "/sdcard/Download"), ("文档", "/sdcard/Documents"), ("音乐", "/sdcard/Music")]
    @Environment(AppModel.self) private var model
    @State private var chosen: Set<String> = ["/sdcard/DCIM", "/sdcard/Pictures"]

    var body: some View {
        Form {
            Section("备份内容") {
                ForEach(Self.folders, id: \.1) { name, path in
                    Toggle(isOn: Binding(get: { chosen.contains(path) }, set: { if $0 { chosen.insert(path) } else { chosen.remove(path) } })) {
                        Text(name)
                        Text(path)
                    }
                }
            }
            Button("备份到…") {
                guard let folder = Panels.folder("备份到这里") else { return }
                let paths = Self.folders.map(\.1).filter(chosen.contains)
                model.startOnDevice("备份") { device in
                    let present = Set(try await model.client.files(in: "/sdcard", on: device).filter(\.isFolder).map(\.name))
                    for path in paths {
                        guard present.contains(String(path.dropFirst("/sdcard/".count))) else { model.append("手机上没有 \(path)，已跳过"); continue }
                        try await model.client.pull(path, from: device, to: folder, onLine: model.lines)
                    }
                    Panels.reveal(folder)
                }
            }
            .disabled(chosen.isEmpty || model.device?.mode != .system || model.isBusy)
        }
        .formStyle(.grouped)
    }
}

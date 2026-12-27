import SwiftUI
import VioletCore

enum Page: String, CaseIterable, Identifiable {
    case device = "设备", mirror = "投屏", files = "文件传输", apps = "应用管理", backup = "备份"
    case partitions = "分区读写", patch = "脱机修补"
    case unpack = "固件解包", download = "断点续传", tools = "依赖工具"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .device: "iphone.gen3"
        case .mirror: "rectangle.on.rectangle"
        case .files: "folder"
        case .apps: "square.grid.2x2"
        case .backup: "externaldrive.badge.timemachine"
        case .partitions: "internaldrive"
        case .patch: "bandage"
        case .unpack: "shippingbox"
        case .download: "arrow.down.circle"
        case .tools: "wrench.and.screwdriver"
        }
    }

    static let groups: [(String, [Page])] = [
        ("设备", [.device, .mirror, .files, .apps, .backup]), ("刷写", [.partitions, .patch]), ("资源", [.unpack, .download, .tools])
    ]

    @MainActor @ViewBuilder var content: some View {
        switch self {
        case .device: DevicePage()
        case .mirror: MirrorPage()
        case .files: FilesPage()
        case .apps: AppsPage()
        case .backup: BackupPage()
        case .partitions: PartitionsPage()
        case .patch: PatchPage()
        case .unpack: UnpackPage()
        case .download: DownloadPage()
        case .tools: ToolsPage()
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State var page: Page? = .device

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: $page) {
                ForEach(Page.groups, id: \.0) { title, pages in
                    Section(title) {
                        ForEach(pages) { Label($0.rawValue, systemImage: $0.icon).tag($0) }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180)
        } detail: {
            VSplitView {
                (page ?? .device).content.frame(maxWidth: .infinity, minHeight: 300, maxHeight: .infinity)
                LogPanel().frame(minHeight: 90, idealHeight: 150, maxHeight: 190)
            }
            .navigationTitle((page ?? .device).rawValue)
        }
        .toolbar {
            Picker("设备", selection: $model.selection) {
                if model.devices.isEmpty { Text("未连接设备").tag(Device.ID?.none) }
                ForEach(model.devices) { Text("\($0.id) · \($0.mode.rawValue)").tag(Optional($0.id)) }
            }
            .disabled(model.isBusy)
        }
        .task { await model.watchDevices() }
        .alert("操作失败", isPresented: Binding(get: { model.failure != nil }, set: { if !$0 { model.failure = nil } })) {
            Button("好") {}
        } message: { Text(model.failure ?? "") }
    }
}

struct LogPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if let job = model.job {
                    if let fraction = job.fraction {
                        ProgressView(value: min(max(fraction, 0), 1)).frame(width: 140)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    Text(job.title)
                    if job.canStop {
                        Button("停止", role: .destructive, action: model.stop)
                    } else {
                        Text("请勿断开手机").foregroundStyle(.orange)
                    }
                } else {
                    Text("日志").foregroundStyle(.secondary)
                }
                Spacer()
                Button("清空", action: model.clearLog).disabled(model.log.isEmpty)
            }
            .controlSize(.small)
            .padding(.horizontal, 12).padding(.vertical, 6)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(model.log) { line in
                        Text(line.text).foregroundStyle(line.isError ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    }
                }
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .defaultScrollAnchor(.bottom)
        }
    }
}

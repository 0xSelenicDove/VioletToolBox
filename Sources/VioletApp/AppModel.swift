import Foundation
import Observation
import VioletCore

/// State shared by every page: the connected phones, the running job and its log.
@MainActor @Observable
final class AppModel {
    struct LogLine: Identifiable {
        let id: Int
        let text: String
        let isError: Bool
    }

    struct Job {
        let title: String
        /// False while a partition is being written: stopping halfway leaves it unusable.
        let canStop: Bool
        var fraction: Double?
    }

    private static let pollInterval = Duration.seconds(2)
    private static let logLimit = 1000

    let client: DeviceClient
    let host: HostTasks
    let locator = ToolLocator()

    private(set) var devices: [Device] = []
    private(set) var details: [DeviceDetail] = []
    private(set) var log: [LogLine] = []
    private(set) var job: Job?
    private(set) var deviceError: String?
    var selection: Device.ID? { didSet { if selection != oldValue { details = [] } } }
    var failure: String?

    private var work: Task<Void, Never>?
    private var nextLine = 0

    init(runner: CommandRunning = ProcessRunner()) {
        client = DeviceClient(runner: runner)
        host = HostTasks(runner: runner)
    }

    var device: Device? { devices.first { $0.id == selection } }
    var isBusy: Bool { job != nil }

    // MARK: Devices

    /// Watches for phones. Paused during a job so status queries never interrupt a flash.
    func watchDevices() async {
        while !Task.isCancelled {
            if !isBusy { await refresh() }
            try? await Task.sleep(for: Self.pollInterval)
        }
    }

    func refresh() async {
        do {
            let found = try await client.devices()
            deviceError = nil
            let previous = device
            devices = found
            if device == nil { selection = found.first?.id }
            if let device, device != previous || details.isEmpty { details = (try? await client.details(of: device)) ?? [] }
            if device == nil { details = [] }
        } catch {
            devices = []
            details = []
            deviceError = error.localizedDescription
        }
    }

    // MARK: Jobs

    /// Runs one job at a time. Failures are logged and shown.
    func start(_ title: String, canStop: Bool = true, _ body: @escaping @MainActor () async throws -> Void) {
        guard job == nil else { return }
        job = Job(title: title, canStop: canStop)
        append("▶ \(title)")
        work = Task {
            do {
                try await body()
                append("✓ \(title)完成")
            } catch is CancellationError {
                append("已停止：\(title)", isError: true)
            } catch {
                append(error.localizedDescription, isError: true)
                failure = error.localizedDescription
            }
            job = nil
            work = nil
        }
    }

    /// Runs a job against the selected phone.
    func startOnDevice(_ title: String, _ body: @escaping @MainActor (Device) async throws -> Void) {
        guard let device else {
            failure = "没有连接设备"
            return
        }
        start(title) { try await body(device) }
    }

    func stop() { work?.cancel() }

    // MARK: Log

    func append(_ text: String, isError: Bool = false) {
        nextLine += 1
        log = (log + [LogLine(id: nextLine, text: text, isError: isError)]).suffix(Self.logLimit)
    }

    func clearLog() { log = [] }

    /// Passes a program's output to the log.
    var lines: LineHandler {
        { [weak self] line in Task { @MainActor in self?.append(line) } }
    }

    /// Shows an unpacker's progress, logging each file once.
    var progress: ProgressHandler {
        { [weak self] step in Task { @MainActor in self?.show(step) } }
    }

    private var lastFile = ""
    private func show(_ step: ExtractProgress) {
        job?.fraction = step.fraction
        guard step.message != lastFile else { return }
        lastFile = step.message
        append(step.message)
    }
}

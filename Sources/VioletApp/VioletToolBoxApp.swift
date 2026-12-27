import AppKit
import SwiftUI

struct VioletToolBoxApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("紫罗兰工具箱", id: "main") {
            RootView().environment(model).frame(minWidth: 900, minHeight: 600)
        }
        .defaultSize(width: 1040, height: 700)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("刷新设备") { Task { await model.refresh() } }.keyboardShortcut("r")
            }
        }
    }
}

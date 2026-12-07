import AppKit

@MainActor
final class EditorCoordinator {
    private var controllers: [InlineEditorController] = []

    /// 当前仍在显示的编辑浮层数量；供诊断/测试使用。
    var count: Int { controllers.count }

    func show(image: CGImage, screen: NSScreen, captureRect: CGRect) {
        let controller = InlineEditorController(image: image, screen: screen, captureRect: captureRect)
        controller.onClose = { [weak self, weak controller] in
            guard let self else { return }
            self.controllers.removeAll { $0 === controller }
        }
        controllers.append(controller)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

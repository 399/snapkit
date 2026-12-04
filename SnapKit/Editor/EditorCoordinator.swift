import AppKit

@MainActor
final class EditorCoordinator {
    private var controllers: [InlineEditorController] = []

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

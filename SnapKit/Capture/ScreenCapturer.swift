import AppKit
import CoreGraphics
import ScreenCaptureKit

enum CaptureError: LocalizedError {
    case permissionDenied
    case displayNotFound
    case windowNotFound
    case imageUnavailable
    case underlying(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "没有屏幕录制权限，无法采集画面。"
        case .displayNotFound:
            return "找不到对应的显示器。"
        case .windowNotFound:
            return "窗口已经关闭或不可采集。"
        case .imageUnavailable:
            return "截取到的图像为空。"
        case .underlying(let message):
            return "采集失败：\(message)"
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    var pixelScale: CGFloat {
        backingScaleFactor
    }

    static var screenUnderMouse: NSScreen? {
        let point = NSEvent.mouseLocation
        return screens.first { $0.frame.contains(point) } ?? main
    }

    static func screen(containing rect: CGRect) -> NSScreen? {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        return screens.first { $0.frame.contains(center) } ?? screens.first { $0.frame.intersects(rect) }
    }
}

enum ScreenCapturer {
    /// 采集整块显示器，输出 Retina 原生像素尺寸。
    static func captureScreen(_ screen: NSScreen) async throws -> CGImage {
        guard ScreenPermission.isGranted else { throw CaptureError.permissionDenied }

        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            throw CaptureError.underlying(error.localizedDescription)
        }

        guard let display = content.displays.first(where: { $0.displayID == screen.displayID }) else {
            throw CaptureError.displayNotFound
        }

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        // CGDisplayPixelsWide 在缩放模式下会返回 point 尺寸；用 display mode 才是真正的像素尺寸。
        let mode = CGDisplayCopyDisplayMode(screen.displayID)
        config.width = mode?.pixelWidth ?? Int((screen.frame.width * screen.backingScaleFactor).rounded())
        config.height = mode?.pixelHeight ?? Int((screen.frame.height * screen.backingScaleFactor).rounded())
        config.showsCursor = false
        config.captureResolution = .best
        config.scalesToFit = false

        do {
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        } catch {
            throw CaptureError.underlying(error.localizedDescription)
        }
    }

    /// 采集单个窗口（不含本应用窗口）。
    static func captureWindow(id: CGWindowID, scale: CGFloat) async throws -> CGImage {
        guard ScreenPermission.isGranted else { throw CaptureError.permissionDenied }

        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            throw CaptureError.underlying(error.localizedDescription)
        }

        guard let window = content.windows.first(where: { $0.windowID == id }) else {
            throw CaptureError.windowNotFound
        }

        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        config.width = max(1, Int((window.frame.width * scale).rounded()))
        config.height = max(1, Int((window.frame.height * scale).rounded()))
        config.showsCursor = false
        config.captureResolution = .best
        config.scalesToFit = true
        config.ignoreShadowsSingleWindow = true

        do {
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        } catch {
            throw CaptureError.underlying(error.localizedDescription)
        }
    }

    /// 按屏幕 point 坐标裁剪，自动处理 Retina 缩放与 y 轴翻转。
    static func crop(_ image: CGImage, selection: CGRect, screenFrame: CGRect) -> CGImage? {
        guard screenFrame.width > 0, screenFrame.height > 0 else { return nil }
        let sx = CGFloat(image.width) / screenFrame.width
        let sy = CGFloat(image.height) / screenFrame.height

        let raw = CGRect(
            x: (selection.minX - screenFrame.minX) * sx,
            y: (screenFrame.maxY - selection.maxY) * sy,
            width: selection.width * sx,
            height: selection.height * sy
        ).integral

        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let clipped = raw.intersection(bounds)
        guard clipped.width >= 1, clipped.height >= 1 else { return nil }
        return image.cropping(to: clipped)
    }
}

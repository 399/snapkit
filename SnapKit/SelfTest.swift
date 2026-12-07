import AppKit
import ScreenCaptureKit

/// 无 UI 自检：坐标裁剪 + 标注合成，用来验证打包后的核心链路。
enum SelfTest {
    static func run() -> Int32 {
        var failures: [String] = []
        failures.append(contentsOf: testCrop())
        failures.append(contentsOf: testRenderer())

        if failures.isEmpty {
            print("SELFTEST OK")
            return 0
        }
        for failure in failures { print("FAIL: \(failure)") }
        return 1
    }

    // MARK: - 裁剪

    private static func testCrop() -> [String] {
        var failures: [String] = []

        guard let image = makeImage(width: 200, height: 100, draw: { ctx in
            ctx.setFillColor(NSColor.blue.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 50))
            ctx.setFillColor(NSColor.red.cgColor)
            ctx.fill(CGRect(x: 0, y: 50, width: 200, height: 50))
        }) else {
            return ["无法创建测试图"]
        }

        let screenFrame = CGRect(x: 0, y: 0, width: 200, height: 100)
        let selection = CGRect(x: 0, y: 50, width: 200, height: 50) // 上半部分
        guard let cropped = ScreenCapturer.crop(image, selection: selection, screenFrame: screenFrame) else {
            return ["裁剪返回 nil"]
        }

        if cropped.width != 200 || cropped.height != 50 {
            failures.append("裁剪尺寸错误：\(cropped.width)×\(cropped.height)，期望 200×50")
        }

        let color = pixel(cropped, x: 20, y: 10)
        if color.red < 180 || color.blue > 90 {
            failures.append("裁剪 y 轴翻转错误：期望红色，实际 RGB \(color)")
        }
        return failures
    }

    // MARK: - 标注合成

    private static func testRenderer() -> [String] {
        var failures: [String] = []

        guard let base = makeImage(width: 300, height: 200, draw: { ctx in
            ctx.setFillColor(NSColor(calibratedWhite: 0.55, alpha: 1).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
        }) else {
            return ["无法创建底图"]
        }

        var arrow = Annotation(tool: .arrow, start: CGPoint(x: 40, y: 40), end: CGPoint(x: 240, y: 160))
        arrow.color = .systemRed
        arrow.lineWidth = 6

        var rectangle = Annotation(tool: .rectangle, start: CGPoint(x: 20, y: 20), end: CGPoint(x: 120, y: 80))
        rectangle.color = .systemBlue
        rectangle.lineWidth = 3

        var line = Annotation(tool: .line, start: CGPoint(x: 40, y: 100), end: CGPoint(x: 260, y: 100))
        line.color = .systemGreen
        line.lineWidth = 4

        var text = Annotation(tool: .text, start: CGPoint(x: 20, y: 120), end: CGPoint(x: 20, y: 120))
        text.text = "SnapKit"
        text.color = .white
        text.fontSize = 26

        let mosaic = Annotation(tool: .mosaic, start: CGPoint(x: 180, y: 20), end: CGPoint(x: 280, y: 90))

        var outlinedText = Annotation(tool: .text, start: CGPoint(x: 140, y: 180), end: CGPoint(x: 140, y: 180))
        outlinedText.text = "描边"
        outlinedText.color = .systemRed
        outlinedText.fontSize = 18
        outlinedText.textOutlineRatio = 0.12

        var backgroundText = Annotation(tool: .text, start: CGPoint(x: 220, y: 180), end: CGPoint(x: 220, y: 180))
        backgroundText.text = "底色"
        backgroundText.color = .systemBlue
        backgroundText.fontSize = 18
        backgroundText.textBackgroundFill = true

        let annotations = [arrow, rectangle, line, text, mosaic, outlinedText, backgroundText]
        guard let rendered = ImageExporter.render(image: base, annotations: annotations) else {
            return ["合成返回 nil"]
        }

        if rendered.width != 300 || rendered.height != 200 {
            failures.append("合成尺寸错误：\(rendered.width)×\(rendered.height)")
        }

        guard let basePNG = ImageExporter.pngData(base),
              let renderedPNG = ImageExporter.pngData(rendered) else {
            return failures + ["PNG 编码失败"]
        }
        if basePNG == renderedPNG {
            failures.append("标注没有改变像素")
        }

        let linePixel = pixel(rendered, x: 150, y: 100)
        if linePixel.green < 120 || linePixel.red > 120 {
            failures.append("线条没有画到预期位置：实际 RGB \(linePixel)")
        }

        let path = "/tmp/snapkit-selftest.png"
        try? renderedPNG.write(to: URL(fileURLWithPath: path))
        print("输出预览：\(path)")

        return failures
    }

    // MARK: - 工具

    private static func makeImage(width: Int, height: Int, draw: (CGContext) -> Void) -> CGImage? {
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        draw(ctx)
        return ctx.makeImage()
    }

    /// 返回 (red, green, blue)。y = 0 是图像顶部。
    private static func pixel(_ image: CGImage, x: Int, y: Int) -> (red: Int, green: Int, blue: Int) {
        let width = image.width
        let height = image.height
        guard x >= 0, x < width, y >= 0, y < height else { return (-1, -1, -1) }

        var data = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(
            data: &data,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return (-1, -1, -1) }

        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let offset = (y * width + x) * 4
        return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
    }
}

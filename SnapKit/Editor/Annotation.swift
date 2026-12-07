import AppKit

enum AnnotationTool: String, CaseIterable {
    case select
    case rectangle
    case ellipse
    case line
    case arrow
    case pen
    case highlighter
    case text
    case mosaic

    var title: String {
        switch self {
        case .select: return "鼠标"
        case .rectangle: return "矩形"
        case .ellipse: return "椭圆"
        case .line: return "线条"
        case .arrow: return "箭头"
        case .pen: return "铅笔"
        case .highlighter: return "马克笔"
        case .text: return "文字"
        case .mosaic: return "马赛克"
        }
    }

    var symbolName: String {
        switch self {
        case .select: return "cursorarrow"
        case .rectangle: return "rectangle"
        case .ellipse: return "circle"
        case .line: return "line.diagonal"
        case .arrow: return "arrow.up.right"
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .text: return "character"
        case .mosaic: return "square.grid.3x3.fill"
        }
    }
}

/// 标注全部使用“图像像素坐标、原点左下”，与画布缩放解耦。
struct Annotation {
    var tool: AnnotationTool
    var start: CGPoint
    var end: CGPoint
    var points: [CGPoint] = []
    var color: NSColor = .systemRed
    var lineWidth: CGFloat = 4
    var text: String = ""
    var fontSize: CGFloat = 28
    /// 文字描边宽度相对字号的比例；0 表示无描边。
    var textOutlineRatio: CGFloat = 0
    /// 是否给文字加圆角底色；底色使用 `color`，文字反白。
    var textBackgroundFill: Bool = false
    /// 文字旋转弧度（顺时针为正）；其他图形暂不使用。
    var rotation: CGFloat = 0

    var rect: CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }

    /// 平移整条标注（图像像素坐标）。
    func translated(byX dx: CGFloat, y dy: CGFloat) -> Annotation {
        var copy = self
        copy.start = CGPoint(x: start.x + dx, y: start.y + dy)
        copy.end = CGPoint(x: end.x + dx, y: end.y + dy)
        copy.points = points.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }
        return copy
    }

    /// 判断一个很小的拖拽是否值得提交。
    var isMeaningful: Bool {
        switch tool {
        case .select:
            return false
        case .pen, .highlighter:
            if points.count >= 2 { return true }
            return rect.width >= 2 || rect.height >= 2
        case .text:
            return !text.isEmpty
        case .mosaic:
            return rect.width >= 4 && rect.height >= 4
        default:
            return rect.width >= 2 || rect.height >= 2
        }
    }
}

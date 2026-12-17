import UIKit

nonisolated enum PhotoExportRenderer {
    private static let filmColor = UIColor(white: 0.9, alpha: 1)
    private static let bottomFilmColor = UIColor.white
    private static let canvasColor = UIColor.white
    static let imageStrokeColor = UIColor.black.withAlphaComponent(0.4)
    private static let tileColor = UIColor.black.withAlphaComponent(0.08)
    private static let watermarkText = "MiniSnap"
    private static let watermarkFontSize: CGFloat = 52
    private static let watermarkColor = UIColor.black.withAlphaComponent(0.4)
    private static let watermarkRightPadding: CGFloat = 38
    private static let watermarkBottomPadding: CGFloat = 40

    private struct FrameLayout {
        let canvasSize: CGSize
        let filmRect: CGRect
        let imageRect: CGRect
    }

    nonisolated private static func makeLayout() -> FrameLayout {
        let filmSize = CGSize(width: 1080, height: 1720)
        let shadowInset: CGFloat = 48
        let canvasSize = CGSize(width: filmSize.width + shadowInset * 2, height: filmSize.height + shadowInset * 2)
        let filmRect = CGRect(x: shadowInset, y: shadowInset, width: filmSize.width, height: filmSize.height)
        let imageRect = CGRect(x: filmRect.minX + 80, y: filmRect.minY + 140, width: 920, height: 1240)
        return FrameLayout(canvasSize: canvasSize, filmRect: filmRect, imageRect: imageRect)
    }

    nonisolated private static func drawFrame(photo: UIImage, layout: FrameLayout, context: CGContext) {
        drawFilmShadow(in: layout.filmRect, context: context)
        drawFilmBackground(in: layout.filmRect, imageRect: layout.imageRect)
        draw(photo, in: layout.imageRect)
        drawImageStroke(in: layout.imageRect)
        drawWatermark(filmRect: layout.filmRect, imageRect: layout.imageRect)
    }

    nonisolated static func framedPhoto(photo: UIImage, simulation: Mini99Simulation? = nil) -> UIImage {
        let layout = makeLayout()
        let format = UIGraphicsImageRendererFormat()
        // 按画布像素导出，避免屏幕倍率放大文件。
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: layout.canvasSize, format: format)

        return renderer.image { context in
            drawFrame(photo: photo, layout: layout, context: context.cgContext)
            drawSimulationLabel(simulation, imageRect: layout.imageRect)
        }
    }

    nonisolated static func recommendationImage(photo: UIImage, recommendation: ExposureRecommendation?, simulation: Mini99Simulation? = nil) -> UIImage {
        let layout = makeLayout()
        let format = UIGraphicsImageRendererFormat()
        // 按画布像素导出，避免屏幕倍率放大文件。
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: layout.canvasSize, format: format)

        return renderer.image { context in
            drawFrame(photo: photo, layout: layout, context: context.cgContext)
            drawSimulationLabel(simulation, imageRect: layout.imageRect)
            drawRecommendationTiles(recommendation, imageRect: layout.imageRect, filmRect: layout.filmRect)
        }
    }

    nonisolated private static func drawSimulationLabel(_ simulation: Mini99Simulation?, imageRect: CGRect) {
        guard let simulation else { return }
        let label = "模拟 \(simulation.effect.rawValue) · \(simulation.exposure.rawValue) · 暗角\(simulation.vignette ? "开" : "关")"
        drawText(label, in: CGRect(x: imageRect.minX, y: imageRect.maxY + 178, width: imageRect.width, height: 34), size: 24, weight: .medium, alignment: .center)
    }

    nonisolated private static func drawRecommendationTiles(
        _ recommendation: ExposureRecommendation?,
        imageRect: CGRect,
        filmRect: CGRect
    ) {
        // 参数面板放在照片底边与相纸底边之间的白边区，水印仍在更下方的右下角，互不遮挡
        let bandRect = CGRect(
            x: imageRect.minX,
            y: imageRect.maxY,
            width: imageRect.width,
            height: filmRect.maxY - imageRect.maxY
        )

        guard let recommendation else {
            drawText("暂无推荐参数", in: CGRect(x: bandRect.minX, y: bandRect.minY + 40, width: bandRect.width, height: 40), size: 32, weight: .semibold, alignment: .center)
            return
        }

        let control = recommendation.control
        let items = [
            ("模式", control.shootingMode.localizedName),
            ("镜头环", control.focusMode.localizedName),
            ("亮度", control.ev.rawValue),
            ("闪光", control.flash.localizedName)
        ]

        let tileGap: CGFloat = 16
        let tileWidth = (bandRect.width - tileGap * 3) / 4
        let tileHeight: CGFloat = 126
        let tileY = bandRect.minY + 24

        for (index, item) in items.enumerated() {
            let tileRect = CGRect(
                x: bandRect.minX + CGFloat(index) * (tileWidth + tileGap),
                y: tileY,
                width: tileWidth,
                height: tileHeight
            )
            tileColor.setFill()
            UIBezierPath(roundedRect: tileRect, cornerRadius: 14).fill()
            drawText(item.0, in: CGRect(x: tileRect.minX + 18, y: tileRect.minY + 22, width: tileRect.width - 36, height: 30), size: 24, weight: .medium)
            drawText(item.1, in: CGRect(x: tileRect.minX + 18, y: tileRect.minY + 58, width: tileRect.width - 36, height: 44), size: 34, weight: .bold)
        }
    }

    nonisolated private static func drawFilmShadow(in filmRect: CGRect, context: CGContext) {
        context.saveGState()
        context.setShadow(offset: .zero, blur: 28, color: UIColor.black.withAlphaComponent(0.16).cgColor)
        canvasColor.setFill()
        UIBezierPath(rect: filmRect).fill()
        context.restoreGState()
    }

    nonisolated private static func drawWatermark(filmRect: CGRect, imageRect: CGRect) {
        let font = UIFont(name: "ChalkboardSE-Bold", size: watermarkFontSize)
            ?? UIFont.systemFont(ofSize: watermarkFontSize, weight: .semibold)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: watermarkColor
        ]
        let text = watermarkText as NSString
        let textSize = text.size(withAttributes: attributes)
        let origin = CGPoint(
            x: filmRect.maxX - watermarkRightPadding - textSize.width,
            y: filmRect.maxY - watermarkBottomPadding - textSize.height
        )
        text.draw(at: origin, withAttributes: attributes)
    }

    nonisolated private static func drawImageStroke(in imageRect: CGRect) {
        imageStrokeColor.setStroke()
        let path = UIBezierPath(rect: imageRect.insetBy(dx: 1, dy: 1))
        path.lineWidth = 1
        path.stroke()
    }

    nonisolated private static func drawFilmBackground(in filmRect: CGRect, imageRect: CGRect) {
        filmColor.setFill()
        UIRectFill(filmRect)

        bottomFilmColor.setFill()
        UIRectFill(
            CGRect(
                x: filmRect.minX,
                y: imageRect.maxY,
                width: filmRect.width,
                height: filmRect.maxY - imageRect.maxY
            )
        )
    }

    nonisolated private static func draw(_ image: UIImage, in rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else {
            return
        }

        // 用方向感知的 image.size（而非 cgImage 原始像素）做 aspect-fill 居中并裁剪到 rect；
        // 否则横向 buffer + .right 方向会被 draw(in:) 拉伸变形。
        let imageSize = image.size
        let scale = max(rect.width / imageSize.width, rect.height / imageSize.height)
        let drawSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let drawOrigin = CGPoint(x: rect.midX - drawSize.width / 2, y: rect.midY - drawSize.height / 2)

        context.saveGState()
        UIBezierPath(rect: rect).addClip()
        image.draw(in: CGRect(origin: drawOrigin, size: drawSize))
        context.restoreGState()
    }

    nonisolated private static func drawText(
        _ text: String,
        in rect: CGRect,
        size: CGFloat,
        weight: UIFont.Weight,
        alignment: NSTextAlignment = .left
    ) {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = alignment

        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: UIColor.black,
            .paragraphStyle: paragraphStyle
        ]

        text.draw(in: rect, withAttributes: attributes)
    }
}

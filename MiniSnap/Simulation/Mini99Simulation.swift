import CoreImage
import UIKit

nonisolated enum Mini99ColorEffect: String, CaseIterable, Identifiable {
    case original = "OFF"
    case fadedGreen = "FG"
    case warmTone = "WT"
    case lightBlue = "LB"
    case softMagenta = "SM"
    case sepia = "SP"
    case lightLeak = "LL"

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .original: "原色"
        case .fadedGreen: "褪色绿"
        case .warmTone: "暖色调"
        case .lightBlue: "浅蓝"
        case .softMagenta: "柔和洋红"
        case .sepia: "复古棕"
        case .lightLeak: "漏光"
        }
    }
}

nonisolated struct Mini99Simulation: Equatable {
    var effect: Mini99ColorEffect = .original
    var exposure: ExposureValue = .n
    var vignette = false

    var isEnabled: Bool { effect != .original || exposure != .n || vignette }
}

nonisolated enum Mini99SimulationRenderer {
    static func render(photo: UIImage, settings: Mini99Simulation, context: CIContext) -> UIImage? {
        guard let source = CIImage(image: photo) else { return nil }
        let extent = source.extent
        let ratio = CGFloat(46.0 / 62.0)
        let width = min(extent.width, extent.height * ratio)
        let height = width / ratio
        let crop = CGRect(x: extent.midX - width / 2, y: extent.midY - height / 2, width: width, height: height)
        var image = source.cropped(to: crop).transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
        let bounds = image.extent
        image = image.applyingFilter("CIExposureAdjust", parameters: ["inputEV": settings.exposure.stops])

        // Artistic approximations of LED exposure, not measured film response curves.
        switch settings.effect {
        case .original: break
        case .fadedGreen:
            image = image.applyingFilter("CIColorControls", parameters: ["inputSaturation": 0.72, "inputContrast": 0.9])
            image = tint(image, red: 0.035, green: 0.09, blue: 0.025)
        case .warmTone:
            image = tint(image, red: 0.12, green: 0.045, blue: 0)
        case .lightBlue:
            image = tint(image, red: 0, green: 0.045, blue: 0.13)
        case .softMagenta:
            image = image.applyingFilter("CIColorControls", parameters: ["inputContrast": 0.92])
            image = tint(image, red: 0.1, green: 0.015, blue: 0.075)
        case .sepia:
            image = image.applyingFilter("CISepiaTone", parameters: ["inputIntensity": 0.8])
        case .lightLeak:
            let glow = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: bounds.width * 0.04, y: bounds.height * 0.65),
                "inputRadius0": bounds.width * 0.06,
                "inputRadius1": bounds.width * 0.95,
                "inputColor0": CIColor(red: 1, green: 0.22, blue: 0.04, alpha: 0.65),
                "inputColor1": CIColor(red: 1, green: 0.1, blue: 0, alpha: 0)
            ])!.outputImage!.cropped(to: bounds)
            image = glow.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: image])
        }

        if settings.vignette {
            image = image.applyingFilter("CIVignette", parameters: [
                "inputIntensity": 1.25, "inputRadius": min(bounds.width, bounds.height) * 0.35
            ])
        }
        guard let rendered = context.createCGImage(image.cropped(to: bounds), from: bounds) else { return nil }
        return UIImage(cgImage: rendered, scale: photo.scale, orientation: .up)
    }

    private static func tint(_ image: CIImage, red: CGFloat, green: CGFloat, blue: CGFloat) -> CIImage {
        image.applyingFilter("CIColorMatrix", parameters: [
            "inputBiasVector": CIVector(x: red, y: green, z: blue, w: 0)
        ])
    }
}

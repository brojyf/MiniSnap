import CoreImage
import UIKit
import SwiftUI
import XCTest
@testable import MiniSnap

final class Mini99SimulationTests: XCTestCase {
    private let context = CIContext(options: [.useSoftwareRenderer: true])

    func testEveryEffectRendersSamePortraitCropAndChangesPixels() throws {
        let source = grayImage()
        let original = try XCTUnwrap(Mini99SimulationRenderer.render(photo: ciImage(source), settings: Mini99Simulation(), context: context))
        let originalPixel = pixel(original, at: CGPoint(x: 30, y: 40))
        for effect in Mini99ColorEffect.allCases where effect != .original {
            let result = try XCTUnwrap(Mini99SimulationRenderer.render(photo: ciImage(source), settings: Mini99Simulation(effect: effect), context: context))
            XCTAssertEqual(result.size.width / result.size.height, 46.0 / 62, accuracy: 0.02)
            XCTAssertEqual(result.size, original.size)
            let sample = pixel(result, at: CGPoint(x: 30, y: 40))
            let change = abs(sample.0 - originalPixel.0) + abs(sample.1 - originalPixel.1) + abs(sample.2 - originalPixel.2)
            XCTAssertGreaterThan(change, 0.02, effect.rawValue)
        }
    }

    func testExposureDialBrightnessIsOrdered() throws {
        var brightness: [Double] = []
        for exposure in [ExposureValue.dMinus, .d, .n, .l, .lPlus] {
            let result = try XCTUnwrap(Mini99SimulationRenderer.render(photo: ciImage(grayImage()), settings: Mini99Simulation(exposure: exposure), context: context))
            brightness.append(pixel(result, at: CGPoint(x: 30, y: 40)).0)
        }
        for index in 1..<brightness.count {
            XCTAssertGreaterThan(brightness[index], brightness[index - 1])
        }
    }

    func testVignetteDarkensCornersMoreThanCenter() throws {
        let source = grayImage()
        let plain = try XCTUnwrap(Mini99SimulationRenderer.render(photo: ciImage(source), settings: Mini99Simulation(), context: context))
        let vignette = try XCTUnwrap(Mini99SimulationRenderer.render(photo: ciImage(source), settings: Mini99Simulation(vignette: true), context: context))
        let cornerLoss = pixel(plain, at: CGPoint(x: 1, y: 1)).0 - pixel(vignette, at: CGPoint(x: 1, y: 1)).0
        let center = CGPoint(x: vignette.size.width / 2, y: vignette.size.height / 2)
        let centerLoss = pixel(plain, at: center).0 - pixel(vignette, at: center).0
        XCTAssertGreaterThan(cornerLoss, centerLoss + 0.05)
    }

    func testRenderingIsDeterministicForPreviewAndExport() throws {
        let settings = Mini99Simulation(effect: .lightLeak, exposure: .d, vignette: true)
        let first = try XCTUnwrap(Mini99SimulationRenderer.render(photo: ciImage(grayImage()), settings: settings, context: context))
        let second = try XCTUnwrap(Mini99SimulationRenderer.render(photo: ciImage(grayImage()), settings: settings, context: context))
        XCTAssertEqual(first.pngData(), second.pngData())
    }

    @MainActor
    func testInspectorAndFiltersRenderForVisualReview() throws {
        let source = UIGraphicsImageRenderer(size: CGSize(width: 230, height: 310)).image { renderer in
            UIColor(red: 0.22, green: 0.42, blue: 0.7, alpha: 1).setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 230, height: 155))
            UIColor(red: 0.2, green: 0.5, blue: 0.25, alpha: 1).setFill()
            renderer.fill(CGRect(x: 0, y: 155, width: 230, height: 155))
            UIColor(red: 0.95, green: 0.73, blue: 0.5, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 65, y: 70, width: 100, height: 160)).fill()
        }
        let effects = Mini99ColorEffect.allCases
        let sheet = UIGraphicsImageRenderer(size: CGSize(width: 920, height: 700)).image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: 920, height: 700))
            for (index, effect) in effects.enumerated() {
                let origin = CGPoint(x: (index % 4) * 230, y: (index / 4) * 350)
                let settings = Mini99Simulation(effect: effect, vignette: index == 6)
                let result = Mini99SimulationRenderer.render(photo: ciImage(source), settings: settings, context: context)!
                result.draw(in: CGRect(origin: origin, size: CGSize(width: 230, height: 310)))
                (effect.rawValue as NSString).draw(at: CGPoint(x: origin.x + 12, y: origin.y + 320), withAttributes: [.foregroundColor: UIColor.black, .font: UIFont.systemFont(ofSize: 18)])
            }
        }
        let attachment = XCTAttachment(image: sheet)
        attachment.name = "Mini99 filter comparison"
        attachment.lifetime = .keepAlways
        add(attachment)
        try sheet.pngData()?.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("minisnap-filter-comparison.png"))
    }

    @MainActor
    func testInspectorLayoutRendersWithoutCamera() throws {
        let controller = UIHostingController(rootView: Mini99Inspector(camera: CameraViewModel()))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 430, height: 932)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
        let screenshot = UIGraphicsImageRenderer(size: window.bounds.size).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: screenshot)
        attachment.name = "Mini99 inspector"
        attachment.lifetime = .keepAlways
        add(attachment)
        window.isHidden = true
    }

    @MainActor
    func testFilteredImageExportsWithSimulationLabel() throws {
        let settings = Mini99Simulation(effect: .warmTone, exposure: .d, vignette: true)
        let simulated = try XCTUnwrap(Mini99SimulationRenderer.render(photo: ciImage(grayImage()), settings: settings, context: context))
        let framed = PhotoExportRenderer.framedPhoto(photo: simulated, simulation: settings)
        XCTAssertEqual(framed.size, CGSize(width: 1176, height: 1816))
        let expected = pixel(simulated, at: CGPoint(x: simulated.size.width / 2, y: simulated.size.height / 2))
        let actual = pixel(framed, at: CGPoint(x: 588, y: 808))
        XCTAssertEqual(actual.0, expected.0, accuracy: 0.03)
        XCTAssertEqual(actual.1, expected.1, accuracy: 0.03)
        XCTAssertEqual(actual.2, expected.2, accuracy: 0.03)
        let attachment = XCTAttachment(image: framed)
        attachment.name = "Mini99 simulated export"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func ciImage(_ image: UIImage) -> CIImage {
        CIImage(image: image)!
    }

    private func grayImage() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: 80, height: 100), format: format).image { renderer in
            UIColor(white: 0.4, alpha: 1).setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 80, height: 100))
        }
    }

    private func pixel(_ image: UIImage, at point: CGPoint) -> (Double, Double, Double) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let sample = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1), format: format).image { _ in
            image.draw(at: CGPoint(x: -point.x, y: -point.y))
        }
        var rgba = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &rgba, width: 1, height: 1, bitsPerComponent: 8,
                                bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        context.draw(sample.cgImage!, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (Double(rgba[0]) / 255, Double(rgba[1]) / 255, Double(rgba[2]) / 255)
    }
}

import CoreGraphics
import CoreVideo
import Foundation

struct SceneMeasurement: Equatable {
    let input: ExposureInput
    let faceBounds: CGRect?
}

struct LumaStats: Equatable {
    let average: Double
    let highlightRatio: Double
}

enum LumaAnalyzer {
    static func measurement(
        pixelBuffer: CVPixelBuffer,
        subjectBounds: CGRect?,
        subjectDetection: SubjectDetection,
        distance: Double,
        sceneEV100: Double? = nil
    ) -> SceneMeasurement? {
        guard CVPixelBufferIsPlanar(pixelBuffer) else {
            return nil
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        let width = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)

        guard let baseAddress = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0) else {
            return nil
        }

        let lumaPointer = baseAddress.assumingMemoryBound(to: UInt8.self)
        let visibleRect = CameraSamplingGeometry.viewfinderSensorRect(width: width, height: height)
        let sceneStats = stats(
            lumaPointer: lumaPointer,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow,
            rect: visibleRect
        )

        let subjectRect = subjectBounds.map {
            pixelRect(fromVisionBounds: $0, imageWidth: width, imageHeight: height).intersection(visibleRect)
        }
        let faceRect = subjectRect.flatMap { $0.isNull || $0.isEmpty ? nil : $0 }
            ?? visibleRect.insetBy(dx: visibleRect.width * 0.29, dy: visibleRect.height * 0.29)
        let faceStats = stats(
            lumaPointer: lumaPointer,
            width: width,
            height: height,
            bytesPerRow: bytesPerRow,
            rect: faceRect
        )

        let faceAreaRatio = (faceRect.width * faceRect.height) / (visibleRect.width * visibleRect.height)
        let input = ExposureInput(
            faceLuma: faceStats.average,
            sceneLuma: sceneStats.average,
            highlightRatio: sceneStats.highlightRatio,
            faceAreaRatio: faceAreaRatio,
            distance: distance,
            hasFace: subjectDetection == .face,
            subjectDetection: subjectDetection,
            sceneEV100: sceneEV100
        )

        return SceneMeasurement(input: input, faceBounds: subjectDetection == .face ? subjectBounds : nil)
    }

    private static func pixelRect(fromVisionBounds bounds: CGRect, imageWidth: Int, imageHeight: Int) -> CGRect {
        CameraSamplingGeometry.sensorRect(fromPortraitVisionBounds: bounds, width: imageWidth, height: imageHeight)
    }

    private static func stats(
        lumaPointer: UnsafePointer<UInt8>,
        width: Int,
        height: Int,
        bytesPerRow: Int,
        rect: CGRect
    ) -> LumaStats {
        let minX = max(0, min(width - 1, Int(rect.minX.rounded(.down))))
        let maxX = max(minX + 1, min(width, Int(rect.maxX.rounded(.up))))
        let minY = max(0, min(height - 1, Int(rect.minY.rounded(.down))))
        let maxY = max(minY + 1, min(height, Int(rect.maxY.rounded(.up))))
        let sampleWidth = maxX - minX
        let sampleHeight = maxY - minY
        let stepX = max(1, sampleWidth / 96)
        let stepY = max(1, sampleHeight / 128)

        var total = 0.0
        var count = 0.0
        var highlights = 0.0

        var y = minY
        while y < maxY {
            let row = lumaPointer + (y * bytesPerRow)

            var x = minX
            while x < maxX {
                let luma = Double(row[x]) / 255.0
                total += luma
                count += 1

                if luma > 0.9 {
                    highlights += 1
                }

                x += stepX
            }

            y += stepY
        }

        guard count > 0 else {
            return LumaStats(average: 0, highlightRatio: 0)
        }

        return LumaStats(average: total / count, highlightRatio: highlights / count)
    }
}

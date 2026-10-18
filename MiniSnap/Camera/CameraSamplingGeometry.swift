import CoreGraphics

nonisolated enum CameraSamplingGeometry {
    static func viewfinderSensorRect(width: Int, height: Int) -> CGRect {
        let sensorRatio = CGFloat(62.0 / 46.0)
        let cropWidth = min(CGFloat(width), CGFloat(height) * sensorRatio)
        let cropHeight = cropWidth / sensorRatio
        return CGRect(x: (CGFloat(width) - cropWidth) / 2, y: (CGFloat(height) - cropHeight) / 2,
                      width: cropWidth, height: cropHeight)
    }

    static func portraitVisionViewfinderRect(width: Int, height: Int) -> CGRect {
        let crop = viewfinderSensorRect(width: width, height: height)
        return CGRect(x: 1 - crop.maxY / CGFloat(height), y: 1 - crop.maxX / CGFloat(width),
                      width: crop.height / CGFloat(height), height: crop.width / CGFloat(width))
    }

    // Vision processes the sensor buffer with .right (90 degrees clockwise).
    static func sensorRect(fromPortraitVisionBounds bounds: CGRect, width: Int, height: Int) -> CGRect {
        CGRect(x: (1 - bounds.maxY) * CGFloat(width),
               y: (1 - bounds.maxX) * CGFloat(height),
               width: bounds.height * CGFloat(width),
               height: bounds.width * CGFloat(height))
            .intersection(CGRect(x: 0, y: 0, width: width, height: height))
    }
}

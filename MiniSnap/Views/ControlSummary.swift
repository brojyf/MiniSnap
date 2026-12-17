import SwiftUI

struct ControlSummary: View {
    let recommendation: ExposureRecommendation
    let subjectDetection: SubjectDetection
    let rotationAngle: Angle
    let distanceText: String
    let onDistanceTap: () -> Void

    static func distanceText(automatic: Double?, manual: Double) -> String {
        if let automatic { return String(format: "自动 %.1f m", automatic) }
        return String(format: "手动 %.1f m", manual)
    }

    static func headline(for recommendation: ExposureRecommendation, subjectDetection: SubjectDetection) -> String {
        let subject = subjectDetection.localizedName
        guard let meter = recommendation.meter else { return "\(subject)测光 · 仅按画面明暗估算" }
        if recommendation.control.shootingMode == .bulb {
            return "\(subject)测光 · B 门按住约 \(meter.shutterText())"
        }
        return "\(subject)测光 · 参考快门 \(meter.shutterText(exposure: recommendation.control.ev))"
    }

    var body: some View {
        VStack(alignment: .center, spacing: 4) {
            Text(Self.headline(for: recommendation, subjectDetection: subjectDetection))
                .font(.caption2.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(spacing: 8) {
                SummaryTile(
                    title: "模式",
                    value: recommendation.control.shootingMode.localizedName,
                    systemImage: "camera.aperture",
                    rotationAngle: rotationAngle
                )
                Button(action: onDistanceTap) {
                    SummaryTile(
                        title: "镜头环",
                        value: recommendation.control.focusMode.localizedName,
                        detail: distanceText,
                        systemImage: "scope",
                        rotationAngle: rotationAngle
                    )
                }
                .buttonStyle(.plain)
                SummaryTile(
                    title: "亮度",
                    value: recommendation.control.ev.rawValue,
                    systemImage: "plusminus",
                    rotationAngle: rotationAngle
                )
                SummaryTile(
                    title: "闪光",
                    value: recommendation.control.flash.localizedName,
                    systemImage: "bolt.fill",
                    rotationAngle: rotationAngle
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

struct SummaryTile: View {
    let title: String
    let value: String
    var detail: String? = nil
    let systemImage: String
    let rotationAngle: Angle

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.55)
                .lineLimit(1)
            if let detail {
                Text(detail)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .frame(maxWidth: .infinity, minHeight: 66, maxHeight: 66, alignment: .leading)
        .padding(8)
        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .rotationEffect(rotationAngle)
        .animation(.easeInOut(duration: 0.34), value: rotationAngle)
    }
}

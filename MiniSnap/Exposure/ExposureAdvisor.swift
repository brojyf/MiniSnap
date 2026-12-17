import Foundation

enum ExposureValue: String, CaseIterable, Identifiable {
    case lPlus = "L+"
    case l = "L"
    case n = "N"
    case d = "D"
    case dMinus = "D-"

    var id: String { rawValue }

    nonisolated var stops: Double {
        switch self {
        case .lPlus: 1
        case .l: 2.0 / 3
        case .n: 0
        case .d: -2.0 / 3
        case .dMinus: -5.0 / 3
        }
    }
}

enum FlashMode: String, CaseIterable, Identifiable {
    case fill = "Fill"
    case off = "Off"

    var id: String { rawValue }

    nonisolated var localizedName: String {
        switch self {
        case .fill:
            "强制"
        case .off:
            "关闭"
        }
    }
}

enum ShootingMode: String, CaseIterable, Identifiable {
    case normal = "Normal"
    case indoor = "Indoor"
    case sports = "Sports"
    case doubleExposure = "Double Exposure"
    case bulb = "Bulb"

    var id: String { rawValue }

    nonisolated var localizedName: String {
        switch self {
        case .normal:
            "普通"
        case .indoor:
            "室内"
        case .sports:
            "运动"
        case .doubleExposure:
            "双重曝光"
        case .bulb:
            "B 门"
        }
    }
}

enum Mini99FocusMode: String, CaseIterable, Identifiable {
    case macro = "Macro"
    case standard = "Standard"
    case landscape = "Landscape"

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .macro:
            "近摄"
        case .standard:
            "标准"
        case .landscape:
            "远景"
        }
    }

    static func recommended(for distance: Double) -> Mini99FocusMode {
        if distance < 0.6 {
            return .macro
        }

        if distance <= 3.0 {
            return .standard
        }

        return .landscape
    }
}

enum SubjectDetection: String, Equatable {
    case face
    case person
    case centerSubject

    var localizedName: String {
        switch self {
        case .face:
            "人脸"
        case .person:
            "人物"
        case .centerSubject:
            "中心"
        }
    }
}

struct ExposureControl: Equatable {
    let shootingMode: ShootingMode
    let focusMode: Mini99FocusMode
    let ev: ExposureValue
    let flash: FlashMode
}

struct ExposureInput: Equatable {
    let faceLuma: Double
    let sceneLuma: Double
    let highlightRatio: Double
    let faceAreaRatio: Double
    let distance: Double
    let hasFace: Bool
    let subjectDetection: SubjectDetection
    let sceneEV100: Double?

    init(
        faceLuma: Double,
        sceneLuma: Double,
        highlightRatio: Double,
        faceAreaRatio: Double,
        distance: Double,
        hasFace: Bool = true,
        subjectDetection: SubjectDetection? = nil,
        sceneEV100: Double? = nil
    ) {
        self.faceLuma = faceLuma
        self.sceneLuma = sceneLuma
        self.highlightRatio = highlightRatio
        self.faceAreaRatio = faceAreaRatio
        self.distance = distance
        self.hasFace = hasFace
        self.subjectDetection = subjectDetection ?? (hasFace ? .face : .centerSubject)
        self.sceneEV100 = sceneEV100.flatMap { $0.isFinite ? $0 : nil }
    }
}

struct ExposureRecommendation: Equatable {
    let control: ExposureControl
    let confidence: Double
    let reasons: [String]
    let warnings: [String]
    var meter: Mini99Meter? = nil
    var primaryWarning: String? = nil
}

enum ExposureAdvisor {
    static func decide(_ input: ExposureInput) -> ExposureRecommendation {
        let faceSceneDelta = input.faceLuma - input.sceneLuma
        let meter = input.sceneEV100.map { Mini99Meter(ev100: $0) }
        let lowLight = input.sceneEV100.map { $0 < 7 } ?? (input.sceneLuma < 0.25)
        let veryLowLight = meter?.needsBulb ?? (input.sceneLuma < 0.12)
        let backlit = faceSceneDelta < -0.12 && input.highlightRatio > 0.1
        let faceDark = input.faceLuma < 0.35
        let highContrast = input.highlightRatio > 0.2
        let flashReachable = input.distance >= 0.3 && input.distance <= 2.7
        let closeShadowFillUseful = flashReachable
            && input.faceLuma < 0.46
            && input.sceneLuma >= 0.25
            && faceSceneDelta < -0.04
            && !highContrast
        let focusMode = Mini99FocusMode.recommended(for: input.distance)
        let subjectName = switch input.subjectDetection {
        case .face: "人脸"
        case .person: "人物"
        case .centerSubject: "画面中心主体"
        }

        let control: ExposureControl
        var reasons: [String] = []

        if backlit {
            reasons.append("检测到逆光")
            reasons.append("\(subjectName)亮度低于背景")

            if !flashReachable && input.subjectDetection != .centerSubject {
                reasons.append("闪光无法有效补光，提高曝光以优先保证\(subjectName)")
                reasons.append("背景可能过曝，可换角度或为\(subjectName)增加照明")
                control = ExposureControl(shootingMode: .normal, focusMode: focusMode, ev: .l, flash: .off)
            } else {
                reasons.append(flashReachable ? "强制闪光补光优于提高曝光" : "主体超出闪光范围，换角度或为主体增加照明")
                control = ExposureControl(shootingMode: .normal, focusMode: focusMode, ev: input.sceneLuma > 0.6 ? .dMinus : .d, flash: flashReachable ? .fill : .off)
            }
        } else if lowLight {
            reasons.append("环境亮度较低")

            if veryLowLight && input.distance > 2.7 {
                if meter?.exceedsBulbLimit == true {
                    reasons.append("环境光过暗，参考曝光超过 B 门 10 秒上限")
                    reasons.append("增加照明，或靠近到 2.7 米内使用闪光")
                    control = ExposureControl(shootingMode: .normal, focusMode: focusMode, ev: .l, flash: .off)
                } else {
                    reasons.append("环境过暗且主体超过闪光有效距离")
                    reasons.append("B 门比闪光更适合保留夜景背景")
                    control = ExposureControl(shootingMode: .bulb, focusMode: focusMode, ev: .n, flash: .off)
                }
            } else if input.distance < 0.3 {
                reasons.append("主体低于相机最近合焦距离")
                reasons.append("先后退到 0.3 米外再使用闪光")
                control = ExposureControl(shootingMode: .normal, focusMode: focusMode, ev: .l, flash: .off)
            } else if flashReachable {
                reasons.append("主体在闪光有效距离内")
                reasons.append(focusMode == .macro ? "近摄不支持室内模式，使用普通模式" : "室内模式可提亮暗处背景")
                control = ExposureControl(shootingMode: focusMode == .macro ? .normal : .indoor, focusMode: focusMode, ev: .l, flash: .fill)
            } else {
                reasons.append("距离较远，闪光效果有限；普通模式关闭闪光并稳住相机")
                control = ExposureControl(shootingMode: .normal, focusMode: focusMode, ev: .l, flash: .off)
            }
        } else if let meter, meter.needsSupport && flashReachable {
            reasons.append("环境光偏暗，参考快门约 \(meter.shutterText())")
            reasons.append("强制闪光可避免手抖模糊和偏色")
            control = ExposureControl(shootingMode: .normal, focusMode: focusMode, ev: .n, flash: .fill)
        } else if closeShadowFillUseful {
            reasons.append("\(subjectName)略暗且在闪光有效距离内")
            reasons.append("强制闪光可补近处阴影并保留背景曝光")
            control = ExposureControl(shootingMode: .normal, focusMode: focusMode, ev: .n, flash: .fill)
        } else if faceDark {
            reasons.append("\(subjectName)偏暗")
            reasons.append(highContrast && flashReachable ? "背景高光较多，不提高曝光，由闪光补亮\(subjectName)" : "优先提高\(subjectName)曝光")
            control = ExposureControl(shootingMode: .normal, focusMode: focusMode, ev: highContrast && flashReachable ? .n : .l, flash: flashReachable ? .fill : .off)
        } else if input.sceneLuma > 0.7 && highContrast {
            reasons.append("环境高亮且对比强")
            reasons.append("降低曝光以保护背景高光")
            control = ExposureControl(shootingMode: .normal, focusMode: focusMode, ev: .dMinus, flash: .off)
        } else {
            reasons.append("\(subjectName)与背景亮度平衡")
            control = ExposureControl(shootingMode: .normal, focusMode: focusMode, ev: .n, flash: .off)
        }

        reasons.append("镜头环建议设为\(focusMode.localizedName)")

        return ExposureRecommendation(
            control: control,
            confidence: confidence(for: input, backlit: backlit, lowLight: lowLight, faceDark: faceDark, highContrast: highContrast),
            reasons: reasons,
            warnings: warnings(for: input) + (meter?.warnings ?? []),
            meter: meter,
            primaryWarning: primaryWarning(for: input, control: control, meter: meter)
        )
    }

    // 主界面只显示一条，按“不处理就会废片”的程度排序
    private static func primaryWarning(for input: ExposureInput, control: ExposureControl, meter: Mini99Meter?) -> String? {
        if input.distance < 0.3 {
            return "距离太近，请退到 0.3 米外"
        }

        if meter?.exceedsBulbLimit == true && control.flash == .off {
            return "光线太暗，请增加照明"
        }

        if control.shootingMode == .bulb {
            return meter.map { "B 门按住快门约 \($0.shutterText())，需固定相机" } ?? "B 门需要三脚架或固定支撑"
        }

        if input.highlightRatio > 0.25 {
            return "背景可能过曝"
        }

        if meter?.needsSupport == true, control.flash == .off || control.shootingMode == .indoor {
            return "快门较慢，请稳住相机"
        }

        return nil
    }

    private static func confidence(
        for input: ExposureInput,
        backlit: Bool,
        lowLight: Bool,
        faceDark: Bool,
        highContrast: Bool
    ) -> Double {
        var score = 0.62

        if input.hasFace && input.faceAreaRatio > 0.01 {
            score += 0.08
        }

        if backlit {
            score += 0.18
        } else if lowLight || faceDark || highContrast {
            score += 0.12
        } else {
            score += 0.06
        }

        if input.highlightRatio > 0.25 {
            score -= 0.04
        }

        if input.distance > 2.7 {
            score -= 0.08
        }

        return min(max(score, 0.45), 0.96)
    }

    private static func warnings(for input: ExposureInput) -> [String] {
        var warnings: [String] = []

        if input.faceLuma < 0.3 {
            warnings.append(input.hasFace ? "人脸可能仍然偏暗" : "中心主体可能仍然偏暗")
        }

        if input.highlightRatio > 0.25 {
            warnings.append("背景高光有过曝风险")
        }

        if input.distance > 2.7 {
            warnings.append("超过 2.7 米，闪光可能无效")
        }

        if input.distance < 0.3 {
            warnings.append("低于 0.3 米，Mini 99 可能无法合焦")
        }

        if (input.sceneEV100.map { Mini99Meter(ev100: $0).needsBulb && !Mini99Meter(ev100: $0).exceedsBulbLimit } ?? (input.sceneLuma < 0.12)) && input.distance > 2.7 {
            warnings.append("B 门需要桌面或三脚架稳定相机")
        }

        return warnings
    }
}

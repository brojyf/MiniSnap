# instax mini 99 调研与实现依据

核验日期：2026-10-18。以下区分官方数据、计算结果和软件启发式。

## 官方参数

| 项目 | 参数 |
| --- | --- |
| 镜头 | 60 mm，2 组 2 片，标称最大光圈 f/12.7 |
| 胶片 | instax mini，ISO 800 日光型彩色胶片 |
| 画面 / 相纸 | 46 × 62 mm / 54 × 86 mm |
| 对焦 | 手动三档：0.3–0.6 m、0.6–3 m、3 m–∞ |
| 自动快门 | 1.8 s–1/400 s |
| B 门 | 按住快门开启，最长 10 s |
| 自动曝光范围 | LV 5.0–14.8（ISO 800），保留官方 LV 写法，不视为软件参考快门范围 |
| 亮度拨盘 | D−: −5/3 EV；D: −2/3 EV；N: 0；L: +2/3 EV；L+: +1 EV |
| 闪光 | 自动、强制闪光、防红眼、关闭；有效范围约 0.3–2.7 m |
| 模式 | 普通、室内（慢速同步闪光）、运动、双重曝光、B 门 |
| 色彩 | FG 褪色绿、WT 暖色调、LB 浅蓝、SM 柔和洋红、SP 复古棕、LL 漏光 |
| 暗角 | 镜头内叶片减少周边进光；无官方曝光补偿数值可用 |

说明书第 14 页兼容表已按图像核验：

- 近摄不支持室内与运动模式；近摄 L+ 实际变为 L。
- 室内与运动不能关闭闪光。
- B 门不能选自动闪光；关闭闪光时亮度必须是 N。
- 双重曝光时，色彩 LED 仅在其中一次曝光点亮。
- 漏光有五种随机 LED 图案；软件只演示一种稳定图案。

## 实现与边界

`CameraViewModel` 优先读取当前视频帧的 EXIF 光圈、曝光时间与 ISO；缺失时使用 AVCaptureDevice 当前值。自动曝光调整期间不报告 EV，显示“画面明暗建议”。实际设备可能不附带完整 EXIF；设备值回退与当前帧可能存在时间差。

- EV100 = log2(N² / t) − log2(ISO / 100)。手机 AE 的测光目标、镜头透光率及计算摄影会带来误差，因此标记“估算”。
- 在 ISO 800、f/12.7 下，参考曝光时间 = 12.7² / (2^EV100 × 8) × 2^补偿EV。
- f/12.7 参考快门不代表 Mini 99 的实际程序快门。官方未提供完整光圈/快门程序曲线，不据此声称高亮必然超出真机自动曝光能力。
- 慢于 1/60 s 时提示稳定相机；超过 1.8 s 时提示静态场景尝试 B 门；超过 10 s 时提示增加照明，不把计算结果裁成合法值。
- EV100 < 7 为低照度建议阈值；这是软件启发式，并非富士给出的模式切换标准。相对亮度仍用于发现逆光、高光和主体阴影，无法据此恢复绝对照度。
- Vision 按 `.right` 方向处理，主体坐标需逆旋转映射回原始传感器；亮度和深度使用同一映射。场景亮度限定在与预览相同的 46:62 居中裁剪区，主体检测忽略中心落在取景框外的结果。全黑画面仍保留测光输入。
- 没有有效深度时可手动设置距离；距离与闪光范围不匹配时不推荐无效的强制闪光。
- 近摄或远距低光建议遵守模式兼容表。B 门关闭闪光时使用 N。
- 滤镜使用 Core Image 的色彩偏移、棕色调、局部漏光与暗角，效果在居中裁成 46:62 后生成。预览与照片保存使用同一张渲染图，导出标记模拟参数，推荐参数仍单独显示。
- 模拟亮度与推荐曝光独立，便于比较五档；不能视为测量后的真实相纸曝光效果。滤镜不参与测光，不模拟闪光照亮主体，也不声称还原胶片感光曲线、LED 输出或暗角的实际进光量。
- 色彩预览最高约 10 fps，主体分析约 3 fps；实际速度取决于设备。手机图像处理与真机胶片结果需要实拍标定。

## 取舍

优点：复用 AVFoundation 和 Core Image，不引入依赖；物理参数与可验证的参考曝光分离。缺点：不能复制未知 AE 程序与真实胶片响应。选择原因：只按官方公开数据实现可信的测光辅助。更简单的方案是纯画面亮度提示，已保留为元数据缺失时的回退。

## 官方来源

1. [Mini 99 规格](https://www.instax.com/mini99/zhs/spec/)
2. [Mini 99 说明书](https://instax.com/mini99/assets/pdf/manual_naen.pdf)，第 10–14、21 页。
3. [Mini 99 色彩效果及暗角介绍](https://www.instax.com/mini99/en/)
4. [instax mini 胶片技术资料](https://asset.fujifilm.com/www/ph/files/2020-12/5cc03b7f067001e7045d7c6d0f3070df/instax_mini_datasheet.pdf)
5. [Apple Vision 主体坐标](https://developer.apple.com/documentation/vision/vndetectedobjectobservation/boundingbox)
6. [Apple AVCaptureDevice ISO](https://developer.apple.com/documentation/avfoundation/avcapturedevice/iso)、[曝光时间](https://developer.apple.com/documentation/avfoundation/avcapturedevice/exposureduration)

## 验证

```sh
xcodebuild test -project MiniSnap.xcodeproj -scheme MiniSnap \
  -destination 'platform=iOS Simulator,id=F6F15302-7F33-46CC-A93B-603CA161B651' \
  -derivedDataPath /tmp/minisnap-derived CODE_SIGNING_ALLOWED=NO
```

单元测试覆盖拨盘 EV、ISO 换算、快门上下限提示、自动曝光后明亮画面的低光识别、模式兼容、远距逆光、全部滤镜、暗角、亮度顺序、预览/导出确定性与相框保存。模拟器不能验证真实摄像头、深度或实体 Mini 99 的出片；这些仍需设备实拍。

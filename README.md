# MiniSnap 📸

English | [简体中文](./README.zh.md)

---

> An Instax Mini 99 shooting assistant tool that helps you get the perfect shot every time.

## 📌 Introduction
MiniSnap is a simplified shooting assistant designed specifically for the **Instax Mini 99**. By evaluating real-time face and scene parameters through your device's camera, it provides intelligent and immediate shooting guidance. Our goal is to anchor on the most important factor—facial exposure—to help you avoid common Instax overexposure and underexposure issues.

## ✨ Key Features
* **Shooting Mode Recommendation:** Automatically suggests the best mode (Normal / Indoor / Bulb).
* **Focus Distance Recommendation:** Tells you exactly where to set the lens ring (Macro / Standard / Landscape) based on subject distance.
* **Exposure Control (EV) Recommendation:** Recommends precise exposure compensation (L+ / L / N / D / D-) to protect highlights.
* **Flash Mode Recommendation:** Intelligently advises when to use Fill Flash or keep it Off.
* **Mini 99 Viewfinder FOV Matching:** Real-time preview zoom that simulates the actual Mini 99 viewfinder perspective.

## Metering and filter simulation

Open “滤镜 · 测光” to inspect estimated EV100, reference shutter time at ISO 800 / f/12.7, and shooting advice. Preview six color effects (FG / WT / LB / SM / SP / LL), all five brightness settings, and vignette, then save the simulated photo. Manual distance is available when depth readings are unavailable.

Shutter times are references rather than predictions of the camera's AE program. Filters are artistic approximations and do not simulate subject illumination from flash. See the [research notes](research/mini99.md) for official sources, compatibility restrictions, formulas, and validation.

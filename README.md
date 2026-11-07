[![iOS Build](https://github.com/AppelJr/NeuralScene-iOS/actions/workflows/ios-build.yml/badge.svg)](https://github.com/AppelJr/NeuralScene-iOS/actions/workflows/ios-build.yml)
# NeuralScene iOS — Gate 2 test project

A minimal SwiftUI + Metal iOS app for validating the frozen NeuralScene Gate 1/2 boundary:

1. Render a deterministic triangle to private 512×288 BGRA sRGB color and depth targets.
2. Run the deterministic `color_process` Metal compute kernel into a distinct RGBA16Float output texture.
3. Run a GPU-side sample validation kernel after processing on the same command buffer.
4. Display the processed texture in the MTKView preview.
5. Print command-buffer and validation status in Xcode's device console.

No Core ML, diffusion, CVPixelBuffer, AVAssetWriter, network access, or telemetry is included.

## Open and run on iPhone

1. Open `NeuralScene.xcodeproj` in Xcode on a Mac.
2. Select the `NeuralScene` scheme and your connected iPhone (iOS 18+).
3. Set a unique signing team in **Signing & Capabilities** if Xcode requests it.
4. Build and Run.
5. Confirm the colored triangle is visible and inspect the Xcode console for:
   - `Gate 1 PASS: 512×288 private color/depth targets created.`
   - `Gate 2 PASS (setup only): compute and validation pipelines created.`
   - `Gate 2 PASS: GPU command buffer completed; deterministic sample validation passed.`

The first frame's GPU completion and sample-validation log is the meaningful Gate 2 smoke-test result. If any `FAIL` appears, Gate 2 has failed. The sample check validates the deterministic transformation at the center pixel; it is not a full-frame image comparison or performance benchmark.

## Build in CI

GitHub Actions workflow `.github/workflows/ios-build.yml` builds the simulator target on a macOS runner. This Linux workspace does not include Xcode or an iOS SDK, so the build must run on macOS/Xcode or your device.

## Gate status

Source package created; Xcode build and physical-device execution have **not** been run in this workspace. Gate 2 remains **NOT YET RUN** until the required build and on-device evidence is recorded.

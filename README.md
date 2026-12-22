# Focale

A native macOS photo editor for portraits, film color and print textures. Open a photo, choose what stays sharp and export a new copy. Depth estimation and upscaling run on your Mac.

**macOS 14+ · Apple silicon and Intel · Swift 6 · MIT**

[Download Focale for Mac](https://github.com/hugomrvt/Focale/releases/latest) · [Try the web demo](https://focale.mrvt.app/) · [Get help](https://focale.mrvt.app/help/)

[Build from source](#build-from-source) · [Editing guide](Docs/Guide.md) · [Tests](Docs/Testing.md) · [Changelog](CHANGELOG.md)

![Focale in dark mode showing a harbor portrait with the Sage print, a negative frame and a grid of print previews](Docs/Images/editor.png)

## One scene, three prints

Each print below starts from the same photo. The three edits share the default portrait settings at ƒ/2.8. The original shows the harbor in focus. Compare the ferry, the highlights on the water and the edges of the jacket.

| Original | Baryta |
| --- | --- |
| ![Unedited portrait with a sharply detailed ferry and harbor](Docs/Images/original.jpg) | ![Warm monochrome print with soft blacks and an ivory border](Docs/Images/baryta.jpg) |
| **Sage** | **Open Sea** |
| ![Muted green print with a textured surface and dark negative edges](Docs/Images/sage.jpg) | ![Turquoise shadows and rounded slide frame around the portrait](Docs/Images/open-sea.jpg) |

The demonstration portrait is synthetic. Focale produced the three edits and the editor preview. [Download the sample](Docs/Images/original.jpg) to try the controls.

## Try your first edit

1. Drag a JPEG, HEIC, PNG or TIFF into Focale. The app detects a subject and looks for embedded depth. If needed, it estimates depth locally.
2. Open **Portrait** and click the subject. Lower the ƒ-number for stronger blur. Use **Mask** to brush back fine detail, or turn off **Blur** to work on color alone.
3. In **Styles → Cameras**, try **Velvet 400**. Choose a different film or adjust its intensity. In **Prints**, try **Sage** and change the frame independently.
4. Press **⌘3** and drag the divider. Select **No Print** to judge the finish while keeping the camera, film and portrait settings.
5. In **Export**, inspect fine details with **100% Loupe**. Press **⌘S** to save a copy. Export before closing the photo. Individual edits live in memory during the session.

## Inside the editor

| Workspace | Controls |
| --- | --- |
| Styles | 16 camera and film combinations, six film stocks, eight prints, five frames, favorites and saved styles |
| Adjust | Histogram, clipping warnings, light and color, five-point luminance curve, crop, detail, optics, film grain, light leaks and direct flash |
| Portrait | Subject or radial focus, depth progression, three bokeh styles, background adjustments and two mask brushes |
| Export | JPEG or transparent PNG, original size, custom long edge, 2× and 4× upscaling, a detail loupe and batch export |

**Faithful** uses Lanczos resampling and adjustable sharpening. **On-Device AI** reconstructs detail with Real-ESRGAN and can alter lettering or faces. Check the loupe before exporting. Enlargements are limited to 64 megapixels and 16,384 pixels per side. AI enlargement is limited to 4×.

## Build from source

Use a Mac with full Xcode, a Swift 6 toolchain and the macOS SDK. Select Xcode in **Settings → Locations → Command Line Tools**. Open Terminal in the repository root and run the following commands.

```sh
./test.command
./build.command
open ./Focale.app
```

The first build downloads [Sparkle 2.11.0](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.0) and checks its SHA-256 digest. The build compiles both bundled Core ML models, produces a universal app and verifies its local signature. Editing requires no network, account or Python runtime. If you have an earlier copy of Focale in this folder, move it elsewhere first to keep it. The build replaces recognized local builds after verifying the bundle.

Run `./package.command` to test and create a DMG, PKG, source archive and SHA-256 manifest in `Distribution/`. Check the files from that directory with `shasum -a 256 -c SHA256-1.1.2.txt`. By default, the app uses ad hoc signing and the PKG is unsigned. See [release checks](Docs/Testing.md#packaging) for Developer ID distribution.

## Updating Focale

If you have 1.1.0, install 1.1.1 manually once. Open the DMG and drag Focale to Applications, or use the PKG installer. For later releases, choose **Focale → Check for Updates…**. The command checks the signed feed on GitHub Releases. You decide whether to download, install and relaunch. If an update is ready while you are editing, choose **Restart Later**, export your work and use **Focale → Restart to Finish Updating…**.

## How it works

The same image pipeline serves the preview, loupe and export. The preview uses a smaller image during interaction. Export starts from the full-resolution source.

- [PortraitEngine](Sources/PortraitEngine.swift) coordinates Vision selection, [depth](Sources/DepthMap.swift), [progressive blur](Sources/ProgressiveBlur.swift) and rendering.
- [Development](Sources/Development.swift) combines [camera and film responses](Sources/PhotoProfiles.swift), [print color](Sources/PrintLook.swift), [textures](Sources/PrintTextures.swift) and [frames](Sources/PrintFrame.swift).
- [SuperResolution](Sources/SuperResolution.swift) processes overlapping tiles. [BatchExport](Sources/BatchExport.swift) prepares each photo separately and numbers duplicate output names.

Focale does not upload photos or collect analytics. The app stores saved styles, favorites and the secret look unlock in local preferences. Manual update requests go to GitHub without photos or editing data. A folder you choose for export may sync through your own storage provider.

## Feedback and license

Hugo Mourlevat maintains Focale. See [Contributing](CONTRIBUTING.md) for issue reports and the change review process.

Only Focale for macOS is open source, under the [MIT License](LICENSE). The iPhone and iPad app is proprietary. The update framework ships with its [Sparkle license](https://github.com/sparkle-project/Sparkle/blob/2.11.0/LICENSE) in the app’s Resources directory. The bundled models have separate terms.

| Model | Purpose | Notice |
| --- | --- | --- |
| [Depth Anything V2 Small](https://github.com/DepthAnything/Depth-Anything-V2) | Monocular depth estimation, Core ML package distributed by Apple | [Apache 2.0](Resources/Depth-LICENSE.txt) |
| [Real-ESRGAN General x4v3](https://github.com/xinntao/Real-ESRGAN/tree/v0.2.5.0) | Local upscaling, converted with the [included script](Tools/convert_super_resolution.py) | [BSD 3-Clause](Resources/SuperResolution-LICENSE.txt) |

Camera and film names describe the inspiration for Focale’s interpretations. The presets are independent of the manufacturers.

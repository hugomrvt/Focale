# Focale

**Make your photos feel like photographs.**

Focale is a free, open-source creative darkroom for Mac. Choose where the focus falls, explore film-inspired colors and finish with textured prints and frames. Editing, depth estimation and upscaling run on your Mac.

No Focale account. No subscription. On-device editing.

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

## New in 1.2.0

On Mac, choose **Import from Photos…** (⌥⌘O) to pick one photo or a batch from Apple Photos. Use **Open Files…** (⌘O) to work directly from a folder. In [Cloud Drives](Docs/Guide.md#open-photos-and-cloud-files), pin a folder in iCloud Drive, Dropbox, Box, Google Drive or OneDrive for quick access.

Open **Looks → Filters** and explore six collections on your photo. Compare Ambre with Neon, then try the grain in Silver 800 or the paper in Cotton Rag. The slider changes the strength of the selected filter. Click the heart to keep it in Favorites on this Mac.

Have a filtered copy of a photo? Open the original, choose **Match…** and select the copy. Focale compares both images locally against 63 filters. [Review the suggestion](Docs/Guide.md#find-a-filter) before applying it.

## One photo, four looks

Open **Looks → Recipes**. Compare your current edit with Mediterranean 94, Tokyo After Dark or Paris in November. Pick any of ten recipes, change the film or paper and save your own version.

![Four previews of a harbor portrait with different cameras, films and print finishes](Docs/Images/recipes.png)

| To keep | Choose | What you get |
| --- | --- | --- |
| An editable Mac project | Save Project… (⌥⌘S) | A `.focale` file with adjustments, mask strokes, crop, export options and a reference to the original. Keep both files together. |
| A look for another photo | Save Recipe… | A `.focalerecipe` file with color, optics, print and portrait settings. The photo, path, focus point, crop and mask stay private. |
| Four labeled previews | Save Contact Sheet… | One PNG containing your photo in four looks. |
| A finished photo | Export a Copy… (⌘S) | A full render at your chosen size. |

## Try your first edit

1. Drag a JPEG, HEIC, PNG or TIFF into Focale. The app detects a subject and looks for embedded depth. If needed, it estimates depth locally.
2. In **Focus**, click the subject or drag a **Radial** focus area. **Background Blur** starts at ƒ/2.8. Try ƒ/5.6 and compare the ferry. Use **Refine Mask** to brush back fine detail. Choose **Done** to return.
3. In **Looks → Cameras**, try **Velvet 400**. Adjust the intensity below the previews or choose **Camera & Film** to change the film. In **Print**, try **Sage** and adjust its frame under **Frame & Texture**.
4. Open **Edit Summary** to review your settings or jump to a tool. Press **⌘3** and drag the divider. Select **No Print** to judge the finish while keeping the camera, film and portrait settings.
5. Choose **Export…** to inspect details with **100% Loupe** and confirm the output size. Select **This Photo** for a copy or explicitly select the batch. **⌘S** always saves one edited copy. Save a project before closing if you want to resume editing.

## Inside the editor

| Workspace | Controls |
| --- | --- |
| Focus | Subject or radial focus, depth progression, three bokeh styles, background adjustments and two mask brushes |
| Looks | 63 filters, local filter matching, ten shareable recipes, 16 camera and film combinations, three additional digital camera profiles, six film stocks, favorites and saved styles |
| Print | Eight paper and color finishes, five frames, grain, motion, dust, scratches and adjustable light effects |
| Develop | Histogram, clipping warnings, light and color, five-point luminance curve, crop, detail, optics, film grain, light leaks and direct flash |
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

Run `./package.command` to test and create a DMG, PKG, source archive and SHA-256 manifest in `Distribution/`. Check the files from that directory with `shasum -a 256 -c SHA256-1.2.0.txt`. By default, the app uses ad hoc signing and the PKG is unsigned. See [release checks](Docs/Testing.md#packaging) for Developer ID distribution.

## Updating Focale

If you have 1.1.0, install the [latest release](https://github.com/hugomrvt/Focale/releases/latest) manually once. Open the DMG and drag Focale to Applications, or use the PKG installer. For later releases, choose **Focale → Check for Updates…**. The command checks the signed feed on GitHub Releases. You decide whether to download, install and relaunch. If an update is ready while you are editing, choose **Restart Later**, export your work and use **Focale → Restart to Finish Updating…**.

## How it works

The same image pipeline serves the preview, loupe and export. The preview uses a smaller image during interaction. Export starts from the full-resolution source.

- [PhotoProject](Sources/PhotoProject.swift) checks the source filename and SHA-256 digest when reopening a project. [PortableRecipe](Sources/PortableRecipe.swift) carries reusable settings between compatible editors.
- [PortraitEngine](Sources/PortraitEngine.swift) coordinates Vision selection, [depth](Sources/DepthMap.swift), [progressive blur](Sources/ProgressiveBlur.swift) and rendering.
- [FilterBrowser](Sources/FilterBrowser.swift) uses the [catalog](Resources/Filters/Catalog.json) and [renderer](Sources/FilterPreset.swift) to preview each filter on the current photo. Each filter lists the steps in rendering order. A recipe stores the filter ID and strength. Favorites stay local.
- [Development](Sources/Development.swift) combines [camera and film responses](Sources/PhotoProfiles.swift), [print color](Sources/PrintLook.swift), [textures](Sources/PrintTextures.swift) and [frames](Sources/PrintFrame.swift).
- [SuperResolution](Sources/SuperResolution.swift) processes overlapping tiles. [BatchExport](Sources/BatchExport.swift) prepares each photo separately and numbers duplicate output names.

Focale does not upload photos or collect analytics. The app stores saved styles, favorites, pinned folder names and bookmarks, the last editing tab and the secret look unlock in local preferences. The system handles authentication to storage providers. Manual update requests go to GitHub without photos or editing data. Your provider may download online-only files and sync copies, projects, recipes or exports you save in its folders.

## Feedback and license

Hugo Mourlevat maintains Focale. See [Contributing](CONTRIBUTING.md) for issue reports and the change review process.

The Essentials collection includes six original experimental 33³ color lookup tables in [Resources/Filters](Resources/Filters). Ambre, Argent, Brume, Cacao, Encre and Neon are creative interpretations.

Only Focale for macOS is open source, under the [MIT License](LICENSE). The iPhone and iPad app is proprietary. The update framework ships with its [Sparkle license](https://github.com/sparkle-project/Sparkle/blob/2.11.0/LICENSE) in the app’s Resources directory. The bundled models have separate terms.

| Model | Purpose | Notice |
| --- | --- | --- |
| [Depth Anything V2 Small](https://github.com/DepthAnything/Depth-Anything-V2) | Monocular depth estimation, Core ML package distributed by Apple | [Apache 2.0](Resources/Depth-LICENSE.txt) |
| [Real-ESRGAN General x4v3](https://github.com/xinntao/Real-ESRGAN/tree/v0.2.5.0) | Local upscaling, converted with the [included script](Tools/convert_super_resolution.py) | [BSD 3-Clause](Resources/SuperResolution-LICENSE.txt) |

Camera and film names describe the inspiration for Focale’s interpretations. The presets are independent of the manufacturers.

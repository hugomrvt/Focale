<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="Docs/Images/Tour/cover-still.webp">
  <img src="Docs/Images/Tour/cover.webp" width="100%" alt="Focale — A creative darkroom for Mac. An alpine portrait moves between the warm Ambre and monochrome Encre filters.">
</picture>

<h1 align="center">Make your photos feel like photographs.</h1>

<p align="center">
  Focale is a free, open-source photo editor for Mac.<br>
  Choose what stays sharp, explore film colors and finish with a textured print.
</p>

<p align="center">
  <strong><a href="https://github.com/hugomrvt/Focale/releases/download/v1.2.0/Focale-1.2.0.dmg">Download for Mac</a></strong> &nbsp;·&nbsp;
  <a href="https://focale.mrvt.app/#workspace">Web demo</a> &nbsp;·&nbsp;
  <a href="Docs/Guide.md">Guide</a>
</p>

<p align="center">macOS 14+ &nbsp;·&nbsp; Apple silicon and Intel<br>No account. No subscription. No photo uploads.</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="Docs/Images/Tour/filters-still.webp">
    <img src="Docs/Images/Tour/filters.webp" width="100%" alt="The Mac editor previews Ambre, Neon, Brume, Encre and Cacao at 80% on the same harbor portrait, with focus held at ƒ/2.8.">
  </picture>
</p>

<p align="center">
  <a href="#install-on-mac">Install</a> &nbsp; · &nbsp;
  <a href="#focus">Focus</a> &nbsp; · &nbsp;
  <a href="#looks">Looks</a> &nbsp; · &nbsp;
  <a href="#develop">Develop</a> &nbsp; · &nbsp;
  <a href="#print">Print</a> &nbsp; · &nbsp;
  <a href="#export">Export</a> &nbsp; · &nbsp;
  <a href="#build-from-source">Build from source</a>
</p>

## Install on Mac

**[Focale 1.2.0](https://github.com/hugomrvt/Focale/releases/tag/v1.2.0)** brings Apple Photos import, pinned cloud folders, 63 filters and Match to the Mac. Both downloads contain the same universal app, signed with Developer ID and notarized by Apple.

- **[Disk image (.dmg)](https://github.com/hugomrvt/Focale/releases/download/v1.2.0/Focale-1.2.0.dmg)** — Open it and drag Focale to Applications.
- **[Installer (.pkg)](https://github.com/hugomrvt/Focale/releases/download/v1.2.0/Focale-1.2.0.pkg)** — Open it and follow the steps in macOS Installer.

Already installed? Choose **Focale → Check for Updates…**. If you’re still editing when the download finishes, choose **Restart Later**, save your work and select **Focale → Restart to Finish Updating…**. If your version has no update command, install either download above.

[Checksums](https://github.com/hugomrvt/Focale/releases/download/v1.2.0/SHA256-1.2.0.txt) · [Latest release](https://github.com/hugomrvt/Focale/releases/latest) · [Changelog](CHANGELOG.md) · [Help](https://focale.mrvt.app/help/)

### Bring one photo

Drag a JPEG, HEIC, PNG or TIFF into the window. To follow along, save the [harbor portrait](Docs/Images/original.jpg) to your Mac, then press **⌘O** in Focale and choose the file.

<p align="center">
  <img src="Docs/Images/Tour/welcome.webp" width="60%" alt="Focale’s welcome screen offers Photos, files, cloud drives and saved projects.">
  <img src="Docs/Images/Tour/drives.webp" width="37%" alt="Cloud Drives lets you browse once or pin a folder from Finder.">
</p>

**Import from Photos…** (⌥⌘O) lets you select one photo or a batch from Apple Photos. Choose where to keep the copies. Your library stays unchanged.

**Cloud Drives…** (⇧⌥⌘O) lets you browse folders available in Finder. Pin a folder from iCloud Drive, Dropbox, Box, Google Drive or OneDrive. [Set up a drive](Docs/Guide.md#open-photos-and-cloud-files) with its provider first.

## Focus

Watch the ferry behind the portrait. As the aperture opens from ƒ/16 to ƒ/2.8, the windows soften while the eyes stay sharp.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="Docs/Images/Tour/focus-still.webp">
    <img src="Docs/Images/Tour/focus.webp" width="100%" alt="The harbor falls out of focus behind the subject as Focale opens the aperture, then returns to the original view.">
  </picture>
</p>

Click the person to set focus or drag a **Radial** area where you want it. Focale uses embedded depth when available and can estimate it on your Mac. Try **Natural**, **Velvet** or **Ring** on the lights along the pier.

<p align="center">
  <img src="Docs/Images/Tour/focus-view.webp" width="49%" alt="Focus inspector showing the aperture scale at ƒ/2.8.">
  <img src="Docs/Images/Tour/mask-view.webp" width="49%" alt="Refine Mask highlights the sharp area in blue, tracing the subject’s hair and jacket.">
</p>

Press **⌘4** to [refine the mask](Docs/Guide.md#set-the-focus). Paint with **Sharp** to recover a strand of hair. Hold **⌥** as you start a stroke to switch brushes for that stroke.

## Looks

Choose **Looks → Filters** to see your own photo across six collections. Try **Ambre** for warm skin, **Neon** for cool shadows or **Encre** for deep black and white. Drag the strength slider and click the heart to keep a favorite.

For a different starting point, choose one of [16 camera and film pairings](Docs/Guide.md#select-a-camera-and-film). Swap among six film stocks while keeping the camera, or try one of three digital profiles. Start with **Pocket CCD** and set the film to **Neutral**.

### Find a look you already love

With the original open, choose **Looks → Filters → Match…** and select an edited copy. Focale compares both images on your Mac, then suggests a filter and strength. You see the result before applying it.

<p align="center">
  <img src="Docs/Images/Tour/match-view.webp" width="440" alt="Match compares the edited copy with a preview and suggests Ambre at 80%.">
</p>

**Try the example.** Save the [original](Docs/Images/original.jpg) and [edited copy](Docs/Images/Tour/ambre-80.png). The copy uses only Ambre at 80%. Match recovered that setting here. For your own images, keep the same crop and orientation. Complex edits may have [no close match](Docs/Guide.md#find-a-filter).

### Compare four directions

Open **Looks → Recipes**. Put your current edit beside three of the ten included recipes. Notice how the light on the water changes between Mediterranean 94 and Tokyo After Dark.

<p align="center">
  <img src="Docs/Images/Tour/recipes-view.webp" width="720" alt="Compare Recipes shows Mediterranean 94, the current edit, Tokyo After Dark and Paris in November in a grid.">
</p>

Choose **Apply Recipe** to keep your framing, focus point and brush strokes. Choose **Save Contact Sheet…** for a labeled PNG of all four previews. You can also [try the recipes in your browser](https://focale.mrvt.app/#recipes).

## Develop

Straighten the horizon, adjust the crop and check the histogram. Use **Light** to recover highlights, then shape the midtones with the five-point luminance curve. Finish with grain, bloom, halation or direct flash.

<p align="center">
  <img src="Docs/Images/Tour/develop-view.webp" width="49%" alt="The Develop inspector shows the histogram, light controls and a warm portrait edit.">
  <img src="Docs/Images/Tour/compare-view.webp" width="49%" alt="A movable divider compares the original harbor portrait with the edited result.">
</p>

Press **⌘3** and drag the divider. Choose **No Filter** or **No Print** to judge one change at a time. Hold **Space** with the photo focused for a quick look at the original. [More comparison options](Docs/Guide.md#compare-the-result)

## Print

See what one finish does to two very different subjects. **Sage** softens the greens and adds paper fibers. **Baryta** turns the snow and skin tones into warm grays. **Sunday** leaves room below the image. **Open Sea** puts both scenes inside a rounded slide.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="Docs/Images/Tour/prints-still.webp">
    <img src="Docs/Images/Tour/prints.webp" width="100%" alt="An alpine valley and a portrait shown together as Sage, Baryta, Sunday and Open Sea prints, each with its own frame.">
  </picture>
</p>

Choose from [eight print finishes](Docs/Guide.md#choose-a-print) and five frames. Open **Frame & Texture** to adjust the paper, dust and scratches. Lower **Print Color** to keep the texture over your existing grade.

<details>
<summary><strong>See the Print inspector and three full-size portrait samples</strong></summary>

![The Print inspector with Sage selected and eight previews of the same photo.](Docs/Images/Tour/print-view.webp)

[Original](Docs/Images/original.jpg) · [Baryta](Docs/Images/baryta.jpg) · [Sage](Docs/Images/sage.jpg) · [Open Sea](Docs/Images/open-sea.jpg)

</details>

## Export

Check hair, eyes and lettering in the **100% Loupe**. Choose **Faithful** for Lanczos resizing with adjustable sharpening. **On-Device AI** can reconstruct detail at 2× or 4×, but it can also change faces and text.

<p align="center">
  <img src="Docs/Images/Tour/detail-view.webp" width="720" alt="The 100% Loupe compares the original face and hair with the edited version at a 2× output size.">
</p>

Export a JPEG or PNG at the original size, at 2× or 4×, or with a custom long edge. Use PNG to preserve transparency. Enlargements are limited to 64 megapixels and 16,384 pixels per side. For a batch, Focale analyzes each photo separately and lets you retry failed exports.

<details>
<summary><strong>See the export settings</strong></summary>

![The export panel shows the file format, output size and enlargement method.](Docs/Images/Tour/export-view.webp)

</details>

| I want to… | Choose | What you keep |
| --- | --- | --- |
| Finish one photo | **Export a Copy…** ⌘S | A rendered image. Your original stays intact. |
| Edit it again later | **Save Project…** ⌥⌘S | A `.focale` file with the edits, mask, crop and export settings. Keep the original with it. |
| Share the look | **Save Recipe…** | A `.focalerecipe` file without the photo, source path, crop, focus point or mask. |
| Finish a set | **Export Batch…** ⇧⌘S | A folder of edited copies. The reference photo’s crop and mask stay with that photo. |

**⌘S exports a copy.** To resume your edit, save a project separately. [Project compatibility](Docs/Guide.md#save-an-editable-project) · [Sharing recipes](Docs/Guide.md#compare-and-share-recipes) · [Export shortcuts](Docs/Guide.md#export-and-reuse)

## Privacy

The Mac app works offline with local files. Focale has no accounts, advertising or analytics. Subject detection, depth estimation, filter matching and upscaling run on your Mac. Focale never uploads your photos.

Favorites, saved styles and pinned folder bookmarks stay on this Mac. A provider can download or sync files in its folders. Manual update checks contact GitHub without sending photos or edits. [Privacy policy](https://focale.mrvt.app/privacy/)

## Build from source

Use a Mac with full Xcode, Swift 6 and the macOS SDK. Select Xcode under **Settings → Locations → Command Line Tools**.

**The build replaces an existing local build of Focale.app.** Move any copy you want to keep out of the repository folder first. Then run these commands from the repository root.

```sh
./test.command
./build.command
open ./Focale.app
```

The first build downloads [Sparkle 2.11.0](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.0) and verifies its SHA-256 digest. The build compiles both Core ML models, produces a universal app and verifies its local signature.

<details>
<summary><strong>Package a local build</strong></summary>

Run `./package.command` to test and create a DMG, PKG, source archive and SHA-256 manifest in `Distribution/`. The default local build uses an ad hoc app signature and an unsigned PKG. See [testing and distribution](Docs/Testing.md#packaging) for Developer ID signing.

</details>

<details>
<summary><strong>Explore the rendering pipeline</strong></summary>

The preview, loupe and export share a rendering pipeline. Interaction uses a smaller preview. Export starts from the full-resolution original.

- [PortraitEngine](Sources/PortraitEngine.swift) coordinates subject selection, [depth](Sources/DepthMap.swift) and [progressive blur](Sources/ProgressiveBlur.swift).
- [FilterBrowser](Sources/FilterBrowser.swift) previews the [catalog](Resources/Filters/Catalog.json). The [filter renderer](Sources/FilterPreset.swift) runs each preset’s steps in order.
- [Development](Sources/Development.swift) combines [camera and film](Sources/PhotoProfiles.swift), [print color](Sources/PrintLook.swift), [textures](Sources/PrintTextures.swift) and [frames](Sources/PrintFrame.swift).
- [PhotoProject](Sources/PhotoProject.swift) checks the source filename and SHA-256 digest. [PortableRecipe](Sources/PortableRecipe.swift) carries reusable settings.
- [SuperResolution](Sources/SuperResolution.swift) processes overlapping tiles. [BatchExport](Sources/BatchExport.swift) prepares each photo separately and numbers duplicate names.

</details>

## Feedback and license

[Hugo Mourlevat](https://github.com/hugomrvt) maintains Focale. [Report an issue](https://github.com/hugomrvt/Focale/issues/new/choose) with a reproducible example. See [Contributing](CONTRIBUTING.md) for the review process.

Focale for macOS is available under the [MIT License](LICENSE). The [iPhone and iPad beta](https://testflight.apple.com/join/XCkRySa4) is proprietary. The browser demo approximates the native editor. [Sparkle](https://github.com/sparkle-project/Sparkle/blob/2.11.0/LICENSE) and the bundled models have separate licenses.

| Model | Purpose | License |
| --- | --- | --- |
| [Depth Anything V2 Small](https://github.com/DepthAnything/Depth-Anything-V2) | Depth estimation with Apple’s Core ML package | [Apache 2.0](Resources/Depth-LICENSE.txt) |
| [Real-ESRGAN General x4v3](https://github.com/xinntao/Real-ESRGAN/tree/v0.2.5.0) | Local upscaling | [BSD 3-Clause](Resources/SuperResolution-LICENSE.txt) |

The sample scenes are synthetic. Focale rendered the edits. The [six original 33³ lookup tables](Resources/Filters), camera profiles and films are creative interpretations independent of the manufacturers.

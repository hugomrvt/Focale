# Testing Focale

Use a Mac with full Xcode and Swift 6. Run commands from the repository root. Tests write to temporary directories. The build and packaging scripts write to the current checkout.

## Local checks

```sh
./test.command Docs/Images/original.jpg
./build.command
codesign --verify --strict --all-architectures Focale.app
xcrun lipo -archs Focale.app/Contents/MacOS/Focale
```

The test script runs once with the upscaler missing, compiles the model packages with Xcode and then runs the full engine suite. Additional image paths are optional. The standard tests use synthetic fixtures. A successful universal build contains both arm64 and x86_64.

| Test file | Coverage |
| --- | --- |
| [EngineTests](../Tests/EngineTests.swift) | Orientation, masking, transparency, undo, unsaved edits, partial and canceled batches, flash fallback, duplicate names and protection of originals |
| [PhotosImportTests](../Tests/PhotosImportTests.swift) | Encoded image preservation, batch import, collision handling, cancellation, project references and edit protection |
| [DriveTests](../Tests/DriveTests.swift) | Pinned folder round trip, missing folder, non-folder and remote URL rejection |
| [FilterTests](../Tests/FilterTests.swift) | 63 filter previews and recipe round trips, six 33³ cubes, sRGB nodes, alpha, PNG, neutral strength, invalid settings and matching on full-size and reduced pairs |
| [ProjectTests](../Tests/ProjectTests.swift) | Project round trip, missing or changed photo, relinking, protected paths, unsupported settings, unsaved work and recipe undo |
| [RecipeTests](../Tests/RecipeTests.swift) | Ten distinct renders, three digital camera responses, private fields, version and range checks, four-image PNG |
| [DepthTests](../Tests/DepthTests.swift) | Embedded and estimated depth, fallback behavior, brush placement and saved styles from older builds |
| [StudioTests](../Tests/StudioTests.swift) | 16 camera recipes, flash, film color, grain, crop geometry and the loupe |
| [PrintTests](../Tests/PrintTests.swift) | Eight prints, all frames, stable textures, transparency and saved print settings |
| [SuperResolutionTests](../Tests/SuperResolutionTests.swift) | Missing models, tile boundaries, odd dimensions, orientation, transparency and size limits |
| [PreviewTests](../Tests/PreviewTests.swift) | Continuous input, last-value rendering and return to full preview quality |
| [ViewerFocusTests](../Tests/ViewerFocusTests.swift) | Missed focus, rotated and cropped coordinates, radial recovery and undo |
| [ExportFeedbackTests](../Tests/ExportFeedbackTests.swift) | Nested mask and export navigation, read-only preview, inline correction from both export commands and saved, mixed, failed and stopped batch reports |

## Manual checks

1. Open the harbor sample and check the boundary between the hair and sky at 100%. Test both subject and radial focus.
2. Select Sage, compare against No Print and change the frame. Check that the crop and focus stay put. Undo and redo the change.
3. Switch between light and dark appearance at 820 × 575 and 1080 × 750. Verify Focus, Looks, Develop, Print, the temporary export panel and keyboard navigation. At either edge of Compare, check the handle stays visible and captions fit their side. Repeat with a narrow crop.
4. Save a style, reopen the app and reapply it. Try a batch with two files of the same name. Confirm that existing files survive.
5. Compare enlarged PNG output to the loupe. Inspect fine text, highlights, tile boundaries and any transparent edges. JPEG compression can change pixels.
6. Edit a photo and try replacing it via Open, Finder and drag and drop. Try ⌘W and ⌘Q too. Choose Keep Editing, then try canceling a save. Check the photo and history. Export a copy and verify that the original command resumes exactly once.
7. With Reduce Motion enabled, repeat launch, focus, favorite and export. Use VoiceOver to move radial focus and the loupe horizontally and vertically. Check that the receipt waits while hovered or focused.
8. Try an invalid long edge from ⌘S with the inspector hidden. Check that Export opens at the field. Cancel a queued depth export and check that completing analysis leaves the save panel closed.
9. With a rotated crop, toggle Mask during a render and attempt a stroke before the new image arrives. Try changing Option mid-stroke. Check the tool indicator and undo history.
10. Open a missing file followed by seven readable photos with long names. Verify the reference position and count, customization of Open, Undo and Redo, and menu access with the toolbar hidden.
11. In Compare, change the left reference, move the divider with the arrows and zoom in. Hide the inspector. Press ⌘4, change brushes, open Export, cancel, then choose Done. Check brush, divider, zoom, focus and inspector restoration.
12. Choose Velvet 400 in Looks and Sage in Print. Remove the frame and confirm the print remains. Cancel a full look. Reset only Light, undo and verify other groups. Relaunch and verify the last editing tab.
13. Confirm This Photo is the default even for eight sources. Select a batch excluding the reference. Verify no reference is written or marked as saved. Stop after a partial failure, retry only failed files and inspect Reveal Last Export.
14. With Show Borders, Increase Contrast and Reduce Transparency, inspect the aperture, thumbnail, loupe, mask legend, divider and keyboard focus. Verify labels with VoiceOver in both appearances.
15. Save a project with a rotated crop, brush strokes and a custom export size. Move the original and relink it. Confirm that a different photo cannot silently replace the source. Save a copy, then close and verify that modified project settings still prompt for a save.
16. Compare four recipes in a compact window. Change a slot, save a PNG contact sheet and inspect the labels. Import a recipe from the browser, cancel and repeat with Apply. Check the crop and mask before and after undo.
17. In Radial, set a 32% radius and ƒ/10.6. Verify one aperture reading with the same decimal separator as the scale. Toggle Background Blur from Edit Summary and from Focus. Confirm the radius and aperture return unchanged. Check Auto at 0% progression and after depth analysis fails. Uniform blur should still allow you to change progression in Auto.
18. Move between tools with the keyboard. Jump from Edit Summary to Camera & Film and Frame & Texture. Filter favorite prints, then browse all cameras. Scroll each gallery with a preset applied and verify the intensity control remains reachable. Reset one modified Develop group and undo.
19. In a compact window, change the mask brush and preview, then press Escape. Check focus returns to the editor. Open Export with an invalid size and then with a batch that excludes the reference. Confirm the loupe never shows a misleading reference image.

20. Select Ambre at 70% with blur off and a neutral camera and film. Export a PNG. Open the unedited source and choose Looks → Filters → Match. Pick the PNG and compare the suggested look and strength. Test cancellation, Apply, undo and a copy with a different crop.
21. Compare No Filter with No Profile or Print. Save a filter recipe and reimport it. Verify the filter ID and strength. Check that the Favorites heart toggles and the slider stays visible when scrolling in a compact window. Repeat with a 1.1.2 recipe.
22. Use ⌥⌘O and select test photos from Apple Photos. Cancel at the picker and destination stages, then import two images. Confirm the new folder, selection order, import collision handling and project reopening. Stop an import while an online-only selection downloads.
23. Open Cloud Drives with ⇧⌥⌘O. Browse once, pin a test folder and reopen it after relaunch. Check the first and last image in a batch after closing the picker. Remove the shortcut and verify the original remains. Repeat on each available provider, including a signed-out provider.

## Packaging

Run `./package.command` in a clean checkout. It runs tests, creates a universal application, compares the unpacked installer payload with that application, verifies the disk image and tests the source ZIP. Review the files in `Distribution/` before sharing them.

The installer targets macOS 14 or newer and installs in Applications. Test the installer separately on a disposable Mac or VM. An architecture check or a Rosetta run alone cannot confirm behavior on physical Intel hardware.

The default build uses local ad hoc signing with an unsigned PKG. For a distribution build set `FOCALE_APPLICATION_IDENTITY` and `FOCALE_INSTALLER_IDENTITY` to the matching Developer ID identities before running `./package.command`. The first run downloads a pinned, checksum-verified Sparkle SDK. CI tests and builds only.

### Secret look

On the welcome screen press ↑ ↑ ↓ ↓ ← → ← → B A with less than 1.8 seconds between keys. Check that the unlock persists on relaunch and that **Looks → Saved → Secret Roll** now includes Afterglow 400. Apply it to a cropped portrait, undo and check that masks and framing have not moved. On a fresh profile verify that typing in a style name field cannot unlock it.

### Direct-download updates

1. Keep the three-component system version, increment `CFBundleVersion` for every release and set `FocaleRelease` to the public label. Sparkle compares build numbers. Preserve the update key and bundle identifier across releases.
2. Notarize both signed installers separately, staple and validate their tickets, then run `zsh Tools/sign-update.sh`. This uses the Sparkle account named after the bundle identifier in the login keychain. It verifies the update image, signs the final DMG and feed with the matching EdDSA key, and refreshes the checksums. Re-run it if the image changes. Never edit a signed feed.
3. Check `shasum -a 256 -c SHA256-1.2.0.txt` from Distribution. Review the tag, feed, DMG, PKG, source archive and manifest. Publication is a separate manual action. Attach the exact files, including `appcast.xml`, to the corresponding GitHub release before marking it latest.
4. On a disposable Mac, use **Check for Updates…** from an earlier updater-enabled build. Verify the proposed version, install, relaunch and check again. Confirm that the app reports no update and no check runs on startup. Inspect **About Focale** and both update dialogs. The labels should show the release version without a parenthesized build number. A missing feed before the first publication is expected.

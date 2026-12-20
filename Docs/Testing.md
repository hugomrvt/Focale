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
| [EngineTests](../Tests/EngineTests.swift) | Orientation, masking, transparency, undo, batch cancellation, duplicate names and protection of originals |
| [DepthTests](../Tests/DepthTests.swift) | Embedded and estimated depth, fallback behavior, brush placement and saved styles from older builds |
| [StudioTests](../Tests/StudioTests.swift) | 16 camera recipes, flash, film color, grain, crop geometry and the loupe |
| [PrintTests](../Tests/PrintTests.swift) | Eight prints, all frames, stable textures, transparency and saved print settings |
| [SuperResolutionTests](../Tests/SuperResolutionTests.swift) | Missing models, tile boundaries, odd dimensions, orientation, transparency and size limits |
| [PreviewTests](../Tests/PreviewTests.swift) | Continuous input, last-value rendering and return to full preview quality |

## Manual checks

1. Open the harbor sample and check the boundary between the hair and sky at 100%. Test both subject and radial focus.
2. Select Sage, compare against No Print and change the frame. Check that the crop and focus stay put. Undo and redo the change.
3. Switch between light and dark appearance. Check the inspector at its minimum window size, including keyboard navigation.
4. Save a style, reopen the app and reapply it. Try a batch with two files of the same name. Confirm that existing files survive.
5. Compare enlarged PNG output to the loupe. Inspect fine text, highlights, tile boundaries and any transparent edges. JPEG compression can change pixels.

## Packaging

Run `./package.command` in a clean checkout. It runs tests, creates a universal application, compares the unpacked installer payload with that application, verifies the disk image and tests the source ZIP. Review the files in `Distribution/` before sharing them.

The installer targets macOS 14 or newer and installs in Applications. Test the installer separately on a disposable Mac or VM. An architecture check or a Rosetta run alone cannot confirm behavior on physical Intel hardware.

The build uses local ad hoc signing. The PKG is unsigned. There is no Apple notarization step. The CI job runs tests and builds only. Publishing a tag, release or binary is a separate manual decision.

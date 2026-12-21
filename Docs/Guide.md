# Editing a portrait in Focale

Start with the [harbor sample](Images/original.jpg) or drag your own photos into the app. Press ⌘O to open them from a folder. The first depth estimate can take a few seconds. With multiple files, the first readable photo becomes the reference. Its position in the selection appears under the photo.

Edits stay in memory. When you replace a photo, close the window or quit, Focale checks for unexported changes. Choose **Keep Editing**, **Export a Copy…** or **Discard Edits**. Canceling a save or encountering an error keeps your edit open. Each continuous brush stroke or slider drag takes one undo step. Saved styles and favorites persist across launches.

For the direct-download edition, choose **Focale → Check for Updates…** to look for a newer signed release. Focale restarts to finish the update. If you are still editing when the download finishes, choose **Restart Later**. After exporting, choose **Focale → Restart to Finish Updating…**. If the update command is missing, install the first updater-enabled release manually.

## Set the focus

Open **Portrait** and click the subject. If Focale misses it, choose **Use Radial Focus Here** (⌘Return) to center the focus area at your click. Drag the area or use the arrow keys to refine its position. When Focale cannot detect a subject on import, it starts with radial focus.

Press ⌘4 for **Mask**. Choose **In Focus** to see the sharp area in blue. Paint with **Sharp** to recover an edge or **Blur** to soften a stray patch of background. Hold ⌥ as you start a stroke to reverse the brush. **Blur Strength** shows the amount of blur from black (sharp) to white (strongest).

![Focale’s mask view with the subject highlighted in blue and the harbor outside the selection](Images/mask.png)

Return to **Edited** with ⌘2. Adjust the aperture between ƒ/1.4 and ƒ/16. Smaller numbers increase blur. With **Depth → Auto**, raise **Progression** to make blur vary more with distance. **Uniform** uses the same blur radius across the background. If depth is unavailable, you can retry analysis or continue with uniform blur.

Under **Bokeh and Background**, try Natural, Velvet or Ring on small bright lights. Switch off **Blur** to keep the original sharpness. Background color and flash adjustments remain available.

## Select a camera and film

In **Styles → Cameras**, start with a thumbnail. The preview uses your current photo. Camera and Film can also be chosen separately. Use Neutral to isolate either setting. A heart saves the preset as a favorite. Use **My Styles → Save Style…** to remember your own settings. After deleting a style, choose **Restore** to recover it before changing the library again or closing the window.

| Family | Presets | Starting point |
| --- | --- | --- |
| Rangefinder | Ink 400, Graphite, Velvet 400, Radiance 100 | Velvet 400 gives skin a warm tone. Try Ink 400 for deep blacks. |
| ’90s Compact | Soft Flash, Snapshot, Neon | Try Neon around bright signs, or Snapshot for stronger flash. |
| Vintage SLR | Solar 200, Silver, Amber | Solar 200 diffuses backlighting. Silver lifts the blacks. |
| Medium Format | Ivory, Horizon, Powder | Horizon softens blues. Powder adds fine grain. |
| Experimental | Keepsake, Darkroom, Chroma | Compare light leaks, soft corners and cross-processed color. |

The film choices are Kodak Portra 400, Kodak Ektar 100, Kodak Gold 200, Kodak Tri-X 400, Ilford HP5 and Cross Process. At full intensity, Tri-X and HP5 make the entire image monochrome. Lower the profile intensity to bring some color back.

## Choose a print

A print adds a finish to the current camera, film and manual adjustments. Choosing another print replaces that finish. **Remove Print** clears the finish. **Remove Profile** in Cameras clears the camera and film while keeping the print.

| Print | Character | Default frame |
| --- | --- | --- |
| Baryta | Warm grays, lifted blacks and gentle highlights | Gallery |
| Sage | Muted greens, paper fibers and red halos | Negative |
| High Noon | Golden light and creamy highlights | No Frame |
| Reportage | High-contrast monochrome and strong grain | Contact Sheet |
| Blue Streak | Cool shadows and a horizontal motion effect | No Frame |
| Sunday | Faded color and a wide bottom margin | Instant |
| Lantern | Plum shadows and orange highlights | Negative |
| Open Sea | Turquoise shadows and rounded corners | Slide |

- **Print Intensity** adjusts the entire finish. At 0% the underlying edit is untouched.
- **Grain and Textures** adjusts print grain, paper, dust and scratches separately. **Shuffle Pattern** moves the marks. Saving a style preserves that pattern.
- **Tone and Motion** controls print color, bloom, halation and motion blur. Lower **Print Color** alone to keep a frame and texture over your existing colors.
- **Frame** overlays the edges of the photo and preserves its dimensions. It can cover transparent pixels in a PNG. Choose **No Frame** or reduce **Frame Width** to protect detail near the edge. For a frame alone, choose it before selecting a print.

## Compare the result

Press ⌘3 and drag the divider. **Original** keeps the crop and removes the edits on the left. **No Profile or Print** removes the camera, film and print while keeping manual adjustments and portrait settings. **No Print** removes just the print. **Uniform Blur** shows how depth progression changes the background.

![Compact comparison view with the No Print reference on the left and Baryta on the right](Images/compare.png)

## Fine-tune the image

**Adjust → Crop** includes rotation, straightening and six aspect choices. The mask remains tied to the original. Check the histogram under **Adjust**. Clipping indicators show lost shadows in blue and highlights in red. They are excluded from exports.

Use **Light** for exposure and tonal range, **Color** for white balance and saturation, and **Luminance Curve** to adjust five points. **Detail** and **Optics** control sharpening, noise, edge softness and fringing. Film grain and print grain add together. If the image looks too coarse, check both controls.

**Lighting → Direct Flash** shows the combined flash strength. Set it to zero to disable flash, or double-click the value to restore the camera default. Flash uses depth when available and falls back to the subject or radial selection.

## Export and reuse

In **Export**, choose JPEG for a compressed sRGB copy or PNG for transparency. JPEG quality starts at 96%. Original size uses the crop dimensions. Choose 2×, 4× or a custom long edge to resize. Try **Faithful** first for faces or fine text. **On-Device AI** can change those details. **100% Loupe** shows the output before JPEG compression.

Press ⌘S to save a copy. If the size is invalid, correct **Long Edge** in Export. During depth analysis, choose **Wait for Depth** to review the result before continuing. Canceling the wait leaves analysis running. **Export Without Depth** uses uniform blur and mask-based flash where needed. Choose **Show in Finder** on the confirmation to reveal your file.

Press ⇧⌘S to export a batch. Focale uses the current style and analyzes each source separately. Crop, selected subject, focus point and brush strokes stay with the reference photo. Repeated output names receive numbers. Stopping a batch preserves finished copies. Check the batch summary for failed files or depth fallbacks.

| Shortcut | Action |
| --- | --- |
| ⌘O / ⌘S / ⇧⌘S | Open photos / export a copy / export a batch |
| ⌘1 / ⌘2 / ⌘3 / ⌘4 | Original / Edited / Compare / Mask |
| Hold Space over the image | Temporarily view the original |
| ⌘Z / ⇧⌘Z | Undo / redo, up to 50 gestures |
| Double-click a slider value | Restore its default |
| ⌘0 / ⌘+ / ⌘− | Fit / zoom in / zoom out |
| ⌥⌘I / ⇧⌘R | Toggle the inspector / reset adjustments |

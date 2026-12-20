# Editing a portrait in Focale

Start with the [harbor sample](Images/original.jpg) or drag your own photos into the app. Press ⌘O to open them from a folder. The first depth estimate can take a few seconds. Adjustments stay in memory while you work. Export a copy before opening another photo or quitting.

## Set the focus

Open **Portrait** and click the subject. If the selection is incomplete, switch to **Radial** and drag the focus area into place. When Focale cannot detect a subject, it starts with radial focus.

Press ⌘4 for **Mask**. Choose **In Focus** to see the sharp area in blue. Paint with **Sharp** to recover an edge or **Blur** to soften a stray patch of background. Hold ⌥ as you start a stroke to reverse the brush. **Blur Strength** shows the amount of blur from black (sharp) to white (strongest).

![Focale’s mask view with the subject highlighted in blue and the harbor outside the selection](Images/mask.png)

Return to **Edited** with ⌘2. Adjust the aperture between ƒ/1.4 and ƒ/16. Smaller numbers increase blur. With **Depth → Auto**, raise **Progression** to make blur vary more with distance. **Uniform** uses the same blur radius across the background. If depth is unavailable, you can retry analysis or continue with uniform blur.

Under **Bokeh and Background**, try Natural, Velvet or Ring on small bright lights. Switch off **Blur** to keep the original sharpness. Background color and flash adjustments remain available.

## Select a camera and film

In **Styles → Cameras**, start with a thumbnail. The preview uses your current photo. Camera and Film can also be chosen separately. Use Neutral to isolate either setting. A heart saves the preset as a favorite. Use **My Styles → Save Style…** to remember your own settings.

| Family | Presets | Starting point |
| --- | --- | --- |
| Rangefinder | Ink 400, Graphite, Velvet 400, Radiance 100 | Velvet 400 gives skin a warm tone. Try Ink 400 for deep blacks. |
| ’90s Compact | Soft Flash, Snapshot, Neon | Try Neon around bright signs, or Snapshot for stronger flash. |
| Vintage SLR | Solar 200, Silver, Amber | Solar 200 diffuses backlighting. Silver lifts the blacks. |
| Medium Format | Ivory, Horizon, Powder | Horizon softens blues. Powder adds fine grain. |
| Experimental | Keepsake, Darkroom, Chroma | Compare light leaks, soft corners and cross-processed color. |

The film choices are Kodak Portra 400, Kodak Ektar 100, Kodak Gold 200, Kodak Tri-X 400, Ilford HP5 and Cross Process. At full intensity, Tri-X and HP5 make the entire image monochrome. Lower the profile intensity to bring some color back.

## Choose a print

A print adds a finish to the current camera, film and manual adjustments. Choosing another print replaces that finish. **Remove** clears the finish. **Remove Profile** in Cameras clears the camera and film while keeping the print.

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

Press ⌘3 and drag the divider. **Original** keeps the crop and removes the edits on the left. **No Profile** removes the camera, film and print while keeping manual adjustments and portrait settings. **No Print** removes just the print. **Uniform Blur** shows how depth progression changes the background.

![Compact comparison view with the No Print reference on the left and Baryta on the right](Images/compare.png)

## Fine-tune the image

**Adjustments → Crop** includes rotation, straightening and six aspect choices. The mask remains tied to the original. Check the histogram under **Adjustments**. Clipping indicators show lost shadows in blue and highlights in red. They are excluded from exports.

Use **Light** for exposure and tonal range, **Color** for white balance and saturation, and **Luminance Curve** to adjust five points. **Detail** and **Optics** control sharpening, noise, edge softness and fringing. Film grain and print grain add together. If the image looks too coarse, check both controls.

**Lighting → Direct Flash** shows the combined flash strength. Set it to zero to disable flash, or double-click the value to restore the camera default. Flash uses depth when available and falls back to the subject or radial selection.

## Export and reuse

In **Export**, choose JPEG for a compressed sRGB copy or PNG for transparency. JPEG quality starts at 96%. Original size uses the crop dimensions. Choose 2×, 4× or a custom long edge to resize. Try **Faithful** first for faces or fine text. **On-Device AI** can change those details. **100% Loupe** shows the output before JPEG compression.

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

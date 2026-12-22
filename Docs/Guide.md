# Editing a portrait in Focale

Start with the [harbor sample](Images/original.jpg) or drag your own photos into the app. Press ⌘O to open them from a folder. The first depth estimate can take a few seconds. With multiple files, the first readable photo becomes the reference. The toolbar shows its filename and position in the selection.

The toolbar switches between **Original**, **Edited** and **Compare**. The inspector opens on **Focus** the first time and remembers the last editing tab. Use **Looks** for recipes and camera presets or **Develop** to crop and adjust light and color. Use **Print** for paper and frames. The **Open** toolbar menu offers Photos, files, drives and projects. Use **View → Customize Toolbar…** to add it back, Undo or Redo.

Open **Edit Summary** at the bottom of the inspector to review the current focus, camera, film, adjustment groups and print. Pick a row to jump to its controls. You can toggle **Background Blur** here or in **Focus**.

When you replace a photo, close the window or quit, Focale checks for unsaved changes. Choose **Keep Editing**, **Save Project…** or **Discard Edits**. For a photo without a project, you can also choose **Export a Copy…**. Canceling a save or encountering an error keeps your edit open. Each continuous brush stroke or slider drag takes one undo step. Saved styles and favorites persist across launches.

For the direct-download edition, choose **Focale → Check for Updates…** to look for a newer signed release. Focale restarts to finish the update. If you are still editing when the download finishes, choose **Restart Later**. After exporting, choose **Focale → Restart to Finish Updating…**. If the update command is missing, install the first updater-enabled release manually.

## Open photos and cloud files

- **Import from Photos…** (⌥⌘O) opens the system photo picker. Select one or more images. Choose a destination for the new **Focale Photos** folder. Focale keeps the files provided by Photos, including any embedded depth, and opens the first readable image. Your library stays unchanged. A new numbered folder keeps earlier imports safe.
- **Open Files…** (⌘O) opens existing files directly. Keep each original available if you save a project. A drive can download online-only files as you open them.
- **Cloud Drives…** (⇧⌥⌘O) lets you use **Browse Files…** once or **Pin Folder…** for quick access. Select the matching drive in the Finder sidebar, then choose a folder that contains photos. Use **Open…** to browse it again. The provider names label shortcuts to folders you choose. Focale never signs in to accounts or scans provider folders.
- To change a pin, use its **…** menu. **Remove Shortcut** removes the local bookmark and leaves all files intact. If a folder moves or a connection expires, reconnect the drive and choose **Change Folder…**.

Enable iCloud Drive in System Settings or install the provider’s Mac app and sign in. If Dropbox, Box, Google Drive or OneDrive is missing from Finder, check that its location is enabled. Some providers allow opening individual files only.

The system picker shares the items you choose. When you pin a folder, the system grants access to that folder. Each device keeps its own pins. For local-only copies, choose a destination outside synced folders. Your provider can upload files saved to its folders.

## Save an editable project

Choose **File → Save Project…** (⌥⌘S) and keep the `.focale` file beside your original. Save again after editing. Focale stores the original filename and a content fingerprint along with the focus selection, mask strokes, crop, development, print and export settings for one photo. Keep the original unchanged. The project excludes the image itself, undo history, batch list and generated depth map.

Choose **File → Open Project…** (⇧⌘O) or drop the file into Focale. If asked, locate the unchanged original. Focale checks its contents and recalculates the subject and depth. A change to the original, even a metadata edit, changes its fingerprint. If you have lost it during a session, restore the original or export a finished copy while the photo is open. Exporting with ⌘S leaves changes to an existing project unsaved.

## Find a filter

1. Open a photo and select **Looks → Filters**. Choose a collection or use the heart above the gallery to see favorites on this device.
2. Select a thumbnail. The strength slider stays visible as you scroll. Remove the filter to keep your camera, print, portrait settings and crop. A recipe or a saved style can replace more than one setting.
3. For a side-by-side comparison on Mac, press ⌘3 and choose **No Filter** for the left image.

**Match…** works from the original photo you opened. Choose an edited copy with the same crop and orientation. A proportional resize is fine. For the clearest comparison, use a copy with one filter and no frame. Focale compares small versions of the pair on your device and estimates which filter and strength best explain the change. It may decline a weak match.

Compare **Your copy** with the suggested result. **Apply Filter** keeps all your other edits. They can change the final appearance. Details such as random grain, blur, local masks and light leaks are harder to match from a single pair. You can also choose another copy or cancel without changing the photo.

## Compare and share recipes

1. In Edited or Compare, open **Looks → Recipes** and click a thumbnail. **Photo → Compare Recipes…** opens the same view. Each of the four menus selects a different preview. **Current Edit** shows your starting point.
2. Select a preview and choose **Apply Recipe** to change the look and portrait settings in one undo step. Your framing, focus point and brush strokes stay in place. Choose **Cancel** to leave the photo as it was.
3. Choose **Save Contact Sheet…** for a screen-size PNG containing the four photos and their labels. Use Export for a full-resolution copy of one edit.

![Recipe comparison showing the current edit beside three other looks](Images/recipes.png)

Use **File → Save Recipe…** to share your own settings. The filename becomes the recipe name. **Save Recipe…** inside the comparison saves the selected preview. A `.focalerecipe` file includes the name you give it, blur settings, film, camera, development and print settings. It omits the photo, filename of the source, paths, brush strokes, focus coordinates, framing and export settings. Choose a name you are happy to share.

Choose **File → Import Recipe…** or drop one recipe into the editor to preview it. You can also use compatible recipes from the web collection. Browser rendering is approximate. Recipes with a filter use version 2 and require Focale 1.2.0 or later. Recipes without a filter use version 1 and still work with Focale 1.1.2. No photo or lookup table travels in the file.

Focale 1.2.0 opens Mac projects from 1.1.2. Save a separate project if you still need the old version. Projects saved in 1.2.0 require the new app.

## Set the focus

Open **Focus** and click the subject. If Focale misses it, choose **Use Radial Focus Here** (⌘Return) to center the focus area at your click. Drag the area or use the arrow keys to refine its position. When Focale cannot detect a subject on import, it starts with radial focus.

Choose **Focus → Refine Mask** or press ⌘4. The inspector opens with **Sharp** selected and **In Focus** showing the sharp area in blue. Paint with **Sharp** to recover an edge or **Blur** to soften a stray patch of background. Hold ⌥ as you start a stroke to reverse the brush. **Blur Strength** shows the amount of blur from black (sharp) to white (strongest).

![Focale’s mask view with the subject highlighted in blue and the harbor outside the selection](Images/mask.png)

Choose **Done** to keep your strokes and return to your previous view, zoom and inspector. Use ⌘Z to undo a stroke. Press ⌘2 for **Edited**. Blur starts at ƒ/2.8. Try ƒ/5.6, then compare the ferry. Adjust the aperture between ƒ/1.4 and ƒ/16. Smaller numbers increase blur. With **Depth → Auto**, raise **Progression** to make blur vary more with distance. **Uniform** uses the same blur radius across the background. If depth is unavailable, you can retry analysis or continue with uniform blur.

Under **Bokeh**, try Natural, Velvet or Ring on small bright lights. Switch off **Background Blur** to keep the original sharpness. Background color and flash adjustments remain available.

## Select a camera and film

In **Looks → Cameras**, start with a thumbnail. The preview uses your current photo. Choose **Camera & Film** to set them separately, then **Camera Presets** to browse again. Use Neutral to isolate either setting. Click a heart on a thumbnail to save a favorite. The heart above the gallery filters favorites separately for cameras and prints. Once you select a preset, its intensity stays below the gallery as you scroll. Use **Looks → Saved → Save Style…** to remember your own settings. After deleting a style, choose **Restore** to recover it before changing the library again or closing the window.

| Family | Presets | Starting point |
| --- | --- | --- |
| Rangefinder | Ink 400, Graphite, Velvet 400, Radiance 100 | Velvet 400 gives skin a warm tone. Try Ink 400 for deep blacks. |
| ’90s Compact | Soft Flash, Snapshot, Neon | Try Neon around bright signs, or Snapshot for stronger flash. |
| Vintage SLR | Solar 200, Silver, Amber | Solar 200 diffuses backlighting. Silver lifts the blacks. |
| Medium Format | Ivory, Horizon, Powder | Horizon softens blues. Powder adds fine grain. |
| Experimental | Keepsake, Darkroom, Chroma | Compare light leaks, soft corners and cross-processed color. |

For early digital color, use the Camera menu with Film set to Neutral. **Pocket CCD** adds crisp edges and cooler shadows. **Night Compact** combines stronger flash with soft corners. **Studio Digital** keeps the corners bright and softens highlights. These are creative interpretations.

The film choices are Kodak Portra 400, Kodak Ektar 100, Kodak Gold 200, Kodak Tri-X 400, Ilford HP5 and Cross Process. At full intensity, Tri-X and HP5 make the entire image monochrome. Lower the profile intensity to bring some color back.

## Choose a print

Choose **Print**. Select a thumbnail to reveal its intensity. Switch to **Frame & Texture** to adjust the finish and back to **Prints** to browse. A print adds a finish to the current camera, film and manual adjustments. Choosing another print replaces that finish. **Remove Print** clears the finish. **Remove Profile** in **Looks → Cameras → Camera & Film** clears the camera and film while keeping the print.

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

Press ⌘3 and drag the divider, or focus the photo and use the left and right arrow keys. **Original** keeps the crop and removes the edits on the left. **No Filter** removes only the selected filter. **No Profile or Print** removes the camera, film and print while keeping the filter, manual adjustments and portrait settings. **No Print** removes just the print. **Uniform Blur** shows how depth progression changes the background.

![Compact comparison view with the No Print reference on the left and Baryta on the right](Images/compare.png)

## Fine-tune the image

**Develop → Crop** includes rotation, straightening and six aspect choices. The mask remains tied to the original. Check the histogram under **Develop**. Clipping indicators show lost shadows in blue and highlights in red. They are excluded from exports.

Use **Light** for exposure and tonal range, **Color** for white balance and saturation, and **Luminance Curve** to adjust five points. **Detail** and **Optics** control sharpening, noise, edge softness and fringing. Film grain and print grain add together. If the image looks too coarse, check both controls.

Adjusted groups show a **Reset** button. Reset affects only that group and takes one undo step. **Reset All** also clears the crop, look and mask.

**Flash → Direct Flash** shows the combined flash strength. Set it to zero to disable flash, or double-click the value to restore the camera default. Flash uses depth when available and falls back to the subject or radial selection.

## Export and reuse

Open **Export…** in the toolbar or File menu. The preview shows the edited photo without the mask, clipping colors or comparison divider. Choose **Cancel** to return to the previous view. With several photos open, **This Photo** is selected first. Select **All … Photos** for a batch. Use **Choose Photos…** or **Change Photos…** for a different selection. Check the photo count on the export button before choosing a destination.

Choose JPEG for a compressed sRGB copy or PNG for transparency. JPEG quality starts at 96%. Original size uses the crop dimensions. Choose 2×, 4× or a custom long edge to resize. Try **Faithful** first for faces or fine text. **On-Device AI** can change those details. Check the dimensions at the bottom of the export panel. Use **100% Loupe** there to inspect the output before JPEG compression.

Press ⌘S to save one edited copy with the current settings, even from Original or Compare. If the size is invalid, correct **Long Edge** in Export. During depth analysis, choose **Wait for Depth** to review the result before continuing. Canceling the wait leaves analysis running. **Export Without Depth** uses uniform blur and mask-based flash where needed. Choose **Show in Finder** on the confirmation to reveal your file. **File → Reveal Last Export** also finds the last successful copy or batch folder until you quit.

Press ⇧⌘S to export a batch. Focale uses the current style and analyzes each source separately. Crop, selected subject, focus point and brush strokes stay with the reference photo. If the selection excludes the reference, its edits remain unsaved. Output dimensions can vary by photo. Repeated output names receive numbers. Stopping a batch preserves finished copies. Check the batch summary for skipped files, failures or depth fallbacks. **Retry Failed Only…** prepares the failed files for another attempt. Skipped and completed photos stay out of this retry.

| Shortcut | Action |
| --- | --- |
| ⌘O / ⌘S / ⇧⌘S | Open photos / export a copy / export a batch |
| ⌘1 / ⌘2 / ⌘3 / ⌘4 | Original / Edited / Compare / Refine Mask |
| Esc | Cancel the active export panel or finish refining the mask |
| Hold Space with the photo focused | Temporarily view the original |
| ⌘Z / ⇧⌘Z | Undo / redo, up to 50 gestures |
| Double-click a slider value | Restore its default |
| ⌘0 / ⌘+ / ⌘− | Fit / zoom in / zoom out |
| ⌥⌘I / ⇧⌘R | Toggle the inspector / reset adjustments |

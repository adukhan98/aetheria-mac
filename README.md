# Aetheria

An interactive wallpaper for macOS, drawn in real time with Swift and Metal. Lead 1,580 starlings across the sky, send ripples through the lake, or click the moon to bring on an eclipse.

[![Aetheria during an eclipse, with glowing lanterns rising over the lake](dist/Aetheria-X-Cover.jpg)](dist/Aetheria-X.mp4)

[Watch or download the 26-second demo](dist/Aetheria-X.mp4) · [View the artwork](Art)

## Run on your Mac

Use an Apple silicon Mac with macOS 14 or later and a Swift 5.10 or newer toolchain. If needed, install the Xcode Command Line Tools with `xcode-select --install`.

```sh
git clone https://github.com/adukhan98/aetheria-mac.git
cd aetheria-mac
./script/build_and_run.sh
```

The script builds and signs `dist/Aetheria.app` locally, then launches it behind your desktop icons. The moon and stars in the menu bar open the controls. Opening the app again while it’s running brings up the same menu. Try **Enter Full Screen** for an uninterrupted view. Press **Esc** or right-click to leave.

## Explore

| Gesture | Result |
|---|---|
| Sweep your pointer across the scene | The starlings bank and turn after it. Pause to let the flock wander. |
| Click open sky | Release a lantern and briefly gather the birds into a heart, infinity sign or spiral. Click again to cycle through the shapes. |
| Hold in the sky | Release a trail of lanterns. |
| Move across the water or click it | Send a wake or a circular ripple through the reflections. |
| Click the moon or sun | Start or reverse an eclipse. |
| Click the maple | Scatter autumn leaves and call the cranes. |
| Click the traveler’s lantern | Send a festival of lights across the lake. |

**Murmuration** lets you hold a particular formation or hide the flock. **Light** lets you keep a favorite time, watch a 36-second day, or follow the Mac’s local clock. The clock uses a seasonal schedule inspired by Toronto and adjusts for local daylight saving time. It does not use location services or calculate exact sunrise and sunset.

**Play 32-Second Showcase** runs a choreographed tour using the live renderer. Click anywhere to stop it early. The app is silent. You can export the showcase with or without music and render five 3024 × 1964 PNGs using the commands below.

## Sharing on X

The [25.6-second film](dist/Aetheria-X.mp4) shows a choreographed pointer driving the wallpaper, with a time lapse, short titles, and a separate score. It contains no desktop captures. The [cover](dist/Aetheria-X-Cover.jpg) comes from the final eclipse.

To render the film again, run `./script/x/build.sh` and then `./script/x/render.sh` from this directory with Metal, the macOS command-line tools, FFmpeg and FFprobe available. The exporter replaces the X video and leaves the running wallpaper alone.

## Desktop behavior

The app sits behind Finder icons on the primary display. Desktop clicks still reach macOS, so clicking the wallpaper may also show or hide windows according to your macOS settings. Full screen keeps gestures inside the scene.

The app runs locally. It uses pointer positions, left clicks and window bounds for interaction and energy management. It does not save your pointer movements or capture screen pixels. Choose **Performance → Energy Saver** to reduce resolution and frame rate. Adaptive mode slows when another window covers most of the scene. The renderer pauses when macOS reports that it is hidden or the display sleeps.

**Quit Aetheria** reveals the original system wallpaper. No login item is added. Reopen the app after a restart.

## Source

The native SwiftPM app uses AppKit and Metal. The artwork and [built-in ImageGen prompts](Art/Prompt.txt) are in Art. The original score is synthesized by script/Score.c.

The Codex **Run** button calls `./script/build_and_run.sh`. With the macOS command-line tools installed, the same script accepts these flags.

- `--verify` builds, launches and checks the process.
- `--check` briefly tests the desktop and full-screen windows, menu, input monitor and pause state, then quits.
- `--export still` renders the five stills.
- `--export movie` renders the silent movie. Move the existing silent movie first to preserve it.

After rendering a silent movie, run `./script/add_score.sh` with FFmpeg installed to create the scored copy.

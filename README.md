# Tidelight for Mac

An interactive ocean wallpaper for macOS. Gulls glide over the waves, the lighthouse follows the changing light, and your pointer leaves a glowing wake at night.

**[Download Tidelight for Mac](https://github.com/SahilGogna/Tidelight/releases/latest/download/Tidelight-Mac.zip)** · [Watch the preview](https://github.com/SahilGogna/Tidelight/releases/latest/download/Tidelight-Preview.mp4) · [Release notes](https://github.com/SahilGogna/Tidelight/releases/latest)

![Tidelight at sunset, with a lighthouse on the cliffs, seabirds overhead and golden reflections on the waves](Docs/Tidelight.jpg)

## Get started

1. Download **Tidelight-Mac.zip** from the release. You’ll need a Mac with Apple silicon or Intel, Metal graphics and macOS 13 or later.
2. Double-click the ZIP in Finder. Move **Tidelight.app** to Applications and open it.
3. Reveal your desktop. **Click the sun** to switch all active displays to Moonrise. **Click the moon** to bring back the last sunny scene. On a first launch at night, the moon takes you to Sunset.

The app is signed locally and has no Apple notarization. macOS may warn you when opening it. Review [Apple’s guidance on opening downloaded apps](https://support.apple.com/en-us/102445) and only proceed if you trust the source. The release includes a SHA-256 checksum for the Mac ZIP.

## Desktop controls

Find the small **gull above two waves** in the menu bar. Click it to open the controls. If the icon is hard to find, open the app again from Finder. **Quit Tidelight** reveals your usual desktop immediately. Tidelight leaves your system wallpaper, lock screen and login items unchanged.

The scene sits behind Finder icons across desktop Spaces. Only the small circle around the sun or moon accepts clicks. A thin ring appears when you hover over it. Leave that spot clear of desktop icons. If an app covers it, reveal the desktop or use the interactive preview.

## How the sky changes

**Follow local time** is on by default. Tidelight uses your Mac’s clock and a fixed daily schedule. It uses no location data.

| Local time | Scene |
| --- | --- |
| 4:45 am to 8:00 am | Dawn, fading into Daylight |
| 8:00 am to 4:00 pm | Daylight |
| 4:00 pm to 8:15 pm | Sunset, fading into Moonrise |
| 8:15 pm to 4:45 am | Moonrise |

While following the clock, a click temporarily changes the sky until the next period in the table. The menu shows the return time. Click the sun or moon again to switch back. Selecting a thumbnail in the menu turns off automatic lighting and keeps your chosen scene until you change it. Switch **Follow local time** back on to resume the schedule.

## Try the scene

- Skim the water with the pointer. Try **Moonrise** to see a blue glow in the wake.
- Move close to a gull to make it bank away. Hover over the lighthouse lantern to brighten the beam.
- Turn up **Wave height** for deeper swells and more whitecaps. **Sky effects** controls the mist, beacon, stars, aurora and glowing crests.
- The diagonal arrows open a separate interactive preview. Closing that window leaves the desktop running.
- The pause button freezes the scene. **Save 8K still** renders a clean 16:9 PNG of the current lighting, waves and birds, without a cursor or transient pointer ripples.

## Display options

Tidelight runs on all connected displays by default. Choose **Main display only** to leave other desktops alone. The app remembers your choices. The default motion state follows the Mac’s Reduce Motion setting at launch.

| Quality | Desktop rendering | Target frame rate |
| --- | --- | --- |
| Energy saver | Up to 1920 pixels on the long edge | 15 fps |
| Native resolution | Each display’s backing pixels, including Retina | 30 fps |
| 8K supersampling | 7680 pixels on the long edge, preserving the screen’s proportions | 30 fps |

Use **Native resolution** for daily use. **8K supersampling** renders at a higher resolution and fits that image to each display, which uses more graphics power and memory. The separate preview window uses its own backing resolution. Low Power Mode and elevated thermal pressure reduce the target to 15 fps. Rendering pauses during display sleep and when macOS reports all surfaces fully covered.

## Files and requirements

Tidelight is a locally signed universal Mac app for macOS 13 or later with Metal. This build was tested on an Apple M1 Max. It has no installer, external runtime, audio, account, network calls or login helper. It uses the current pointer position for effects. Its sun and moon are ordinary local controls that require no global input monitoring or Accessibility permission.

The ocean grid, wind waves, reflections, lighthouse details, atmospheric effects and articulated seabirds render in real time. Three 2079 × 756 painted panoramas supply the distant sky and coastline. The final scene can be rendered at 7680 × 4320. See [Artwork/Prompts.md](Artwork/Prompts.md) for the original artwork and prompts.

## Building from source

Use a Mac with the Apple command line developer tools and a macOS 15 or newer SDK. The following commands start inside the source directory. `make app` places Tidelight.app next to the directory. Quit any running copy before rebuilding.

```sh
make app
make test
make frame
./Build/frame Build/Sunset.png 7680 4320 1 0
./Build/frame verify 1600 900 2 3598 150 1 2
```

The frame tool uses scene numbers 0 for daylight, 1 for sunset, 2 for moonrise and 3 for the demonstration sequence. It accepts an output path or a rendering mode followed by width, height, scene, starting time, frame count, wave height and pointer preset. The `movie` mode writes raw BGRA pixels at 30 frames per second to standard output. Pointer preset 4 draws the demonstration cursor with a simulated sun click at 13.8 seconds and a moon click at 22.95 seconds. The desktop app always uses the Mac’s own cursor.

To test the menu and window integration, run `make test-app` and then `./Build/Test.app/Contents/MacOS/Tidelight --check` from a graphical session. The temporary test app briefly displays the wallpaper, exercises the controls and preview, reports results and exits. It uses a separate bundle identifier.

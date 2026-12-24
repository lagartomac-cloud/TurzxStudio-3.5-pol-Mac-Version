# Turzx Studio

A native macOS monitor and visual layout editor for the **TURZX 3.5-inch Rev. A** USB display. Built with SwiftUI, AppKit and C for Apple Silicon.

| Classic | Performance |
|:---:|:---:|
| ![Classic display with system and disk readings](Screenshots/Classic.png) | ![Performance display with CPU, GPU and memory cards](Screenshots/Performance.png) |

## Compatibility

- Apple Silicon, macOS 14 or later deployment target. Built and tested locally on macOS 27.3. Earlier releases have not been tested.
- Portrait display, 320 × 480 pixels, USB VID:PID `1A86:5722`. Other revisions are unverified.
- The app includes libusb. No Python environment, web server or administrator access is required to run it.

### Tested hardware

| Mac | Memory | Result reported on the physical display |
| --- | ---: | --- |
| Mac mini (M5 Pro) | 64 GB | Display connected and updated successfully. |
| MacBook (M4) | 16 GB | Display detected through a USB-C adapter with a USB-A hub. Hardware details and readings appeared correctly. |

**USB troubleshooting.** If the display stays dark over a direct USB-C connection, try a USB-C hub with a USB-A port and a data-capable USB cable. This worked on the M4 MacBook after the direct connection failed. The cause of the direct connection issue is still unknown. Check **USB detected**, choose **Start monitor**, then look for a recent **Last USB update** in **Diagnostics**.

## Using the app

1. Download the [2.1 DMG](Release-Candidates-2.1/Turzx-Studio-2.1.dmg) and verify it against [SHA256.txt](Release-Candidates-2.1/SHA256.txt). Open the image and drag Turzx Studio into Applications. Local builds use ad hoc signing and are not notarized. macOS may block them.
2. Connect the display and quit other applications that write to it. Choose **Start monitor**. Check **Diagnostics** for the last USB transfer.
3. Choose **Edit layout** and open **Profiles** to start with Classic, Performance or Storage. Drag elements to move them, resize cards from the corner and choose **Save and apply**.
4. Use **File** in the editor to import or export JSON. **Quit** with Command-Q to stop the menu bar process.

Settings and layouts are stored locally. Back up `~/Library/Application Support/Turzx Studio` before switching builds. The public build uses a different bundle identifier from the development edition, so preferences may need to be set again.

The header uses `{machine}`, or combine `{model}`, `{chip}` and `{ram}`. Select a drive explicitly to keep monitoring the same volume. Automatic selection uses the first eligible mounted volume by path.

Memory use is an estimate. Temperature readings depend on available sensors. Power readings require a recent external powermetrics sample. Missing readings can appear as dashes or be hidden.

## Build from source

Use a Mac with Apple Silicon, Xcode or Command Line Tools with a macOS 14+ SDK, and libusb 1.0. Run these commands from the repository root.

```bash
brew install libusb
bash Scripts/build.sh
bash Scripts/test.sh
open "$(cat Build/latest)"
```

Without Homebrew, set `LIBUSB_PATH` to an arm64 libusb dylib before building. The app builds in a temporary directory. Rebuild if the OS removes it.

The tests exercise JSON validation, profile persistence, undo, backup, rendering, RGB565 conversion and simulated USB transfers. They do not send frames to the display. Verify real hardware separately.

## Packaging

Run `bash Scripts/package.sh` after testing. The DMG, ZIP and SHA256.txt go into Releases/. Generated builds are ignored. The [2.1 release candidate folder](Release-Candidates-2.1/) contains the selected DMG, ZIP and checksums. Run `shasum -a 256 -c SHA256.txt` from that folder to check both downloads. Review [third-party notices](THIRD_PARTY_LICENSES.md) and signing before distribution.

## License and credits

No license has been selected for the original application code or artwork. Third-party components retain their own licenses. The original Python workflow referenced [turing-smart-screen-python](https://github.com/mathoudebine/turing-smart-screen-python).

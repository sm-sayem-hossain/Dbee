# Dbee

Ultra-lightweight macOS menu bar per-app volume mixer built with pure Swift, AppKit, and Core Audio Process Taps.

[![Download Dbee.dmg](https://img.shields.io/badge/Download-Dbee.dmg-blue?style=for-the-badge&logo=apple)](https://github.com/sm-sayem-hossain/Dbee/releases/latest/download/Dbee.dmg)

> **Direct link:** [Download Dbee.dmg (Latest)](https://github.com/sm-sayem-hossain/Dbee/releases/latest/download/Dbee.dmg) · [All Releases](https://github.com/sm-sayem-hossain/Dbee/releases)

> **If macOS blocks opening `Dbee.app` after dragging it to Applications:**
> Open **Terminal**, paste this command, and press `Enter`:
> ```bash
> xattr -cr /Applications/Dbee.app
> ```

## Requirements
- **macOS 14.2+** (Sonoma or newer) — Apple Silicon & Intel

## Features
- Native menu bar icon & seamless liquid-glass popover
- Right-click menu bar icon for quick **Restart** & **Quit**
- Custom `WakeSliderView` segmented waveform volume slider (0%–100%) and mute toggle
- 3-tier smart sorting: playing audio > paused/registered audio session > silent open apps
- Smooth exponential gain ramping (fade in/out without clicks/pops)
- Automatic output device switch handling (Speakers / AirPods / Headphones)
- Zero virtual audio driver required (uses macOS 14.2+ `AudioHardwareCreateProcessTap`)
- Minimal RAM & CPU footprint

## Quick Install (Recommended — Zero Warning + Auto-Launch)
```bash
curl -fsSL https://raw.githubusercontent.com/sm-sayem-hossain/Dbee/main/scripts/install.sh | bash
```

## Install via DMG
1. Download `Dbee.dmg` from Releases (or build it with `./scripts/make_dmg.sh`).
2. Open `Dbee.dmg` and drag **Dbee.app** into **Applications**.
3. If macOS shows **“Dbee” Not Opened** (ad-hoc signed, not notarized):
   - Click **Done** (not Move to Trash), then go to **System Settings → Privacy & Security** and click **Open Anyway**, **OR**
   - Run `xattr -cr /Applications/Dbee.app` in Terminal.
4. Launch **Dbee** from Spotlight (`Cmd + Space`) or Applications and allow **System Audio Recording** permission when prompted.
5. Enable **Launch at Login** inside the popover if you want Dbee to start automatically on restart.

## Build from Source
```bash
# Build Dbee.app bundle
./scripts/build_app.sh

# Build distributable Dbee.dmg
./scripts/make_dmg.sh
```

## Contributing
Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) to get started.

## License
Licensed under the [MIT License](LICENSE).

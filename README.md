# Dbee

Ultra-lightweight macOS menu bar per-app volume mixer built with pure Swift, AppKit, and Core Audio Process Taps.

[![Download Dbee.dmg](https://img.shields.io/badge/Download-Dbee.dmg-blue?style=for-the-badge&logo=apple)](https://github.com/sm-sayem-hossain/Dbee/releases/latest/download/Dbee.dmg)

> **Direct link:** [Download Dbee.dmg (Latest)](https://github.com/sm-sayem-hossain/Dbee/releases/latest/download/Dbee.dmg) · [All Releases](https://github.com/sm-sayem-hossain/Dbee/releases)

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

## Install (DMG)
1. Download `Dbee.dmg` from Releases (or build it with `./scripts/make_dmg.sh`).
2. Open `Dbee.dmg` and drag **Dbee.app** into **Applications**.
3. Open **Dbee** from Spotlight (`Cmd + Space`) or Applications.
   - *First launch (ad-hoc signed):* if macOS warns about an unidentified developer, Right-click **Dbee.app** → **Open** (or allow it in **System Settings → Privacy & Security**).
4. Grant **System Audio Recording** permission when prompted.
5. Enable **Launch at Login** inside the popover if you want Dbee to start automatically on restart.

## Build from Source
```bash
# Build Dbee.app bundle
./scripts/build_app.sh

# Build distributable Dbee.dmg
./scripts/make_dmg.sh
```

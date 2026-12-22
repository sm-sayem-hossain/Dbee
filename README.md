# Dbee

Ultra-lightweight macOS menu bar per-app volume mixer built with pure Swift, AppKit, and Core Audio Process Taps.

## Features
- Native menu bar icon & compact popover
- Per-app volume control (0%–100%) and mute toggle for running apps
- Zero virtual audio driver required (uses macOS 14.2+ `AudioHardwareCreateProcessTap`)
- Minimal RAM & CPU footprint (~15–25 MB RAM)

## Build
```bash
./scripts/build_app.sh
```

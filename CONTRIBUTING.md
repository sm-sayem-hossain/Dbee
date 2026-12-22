# Contributing to Dbee

Thanks for your interest in contributing to **Dbee**!

## Requirements
- macOS 14.2+ (Sonoma or newer)
- Xcode Command Line Tools (`xcode-select --install`)

## Local Setup
```bash
git clone https://github.com/sm-sayem-hossain/Dbee.git
cd Dbee
./scripts/build_app.sh
open build/Dbee.app
```

## Making Changes
1. Fork the repository and create a branch (`git checkout -b feat/your-feature`).
2. Keep changes minimal, native (pure Swift/AppKit/Core Audio), and lightweight.
3. Verify the app builds cleanly with `./scripts/build_app.sh`.
4. Commit with a clear message and open a Pull Request.

## Reporting Bugs
Open an [Issue](https://github.com/sm-sayem-hossain/Dbee/issues) with your macOS version, chip (Apple Silicon/Intel), and steps to reproduce.

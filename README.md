<p align="center">
  <img src="docs/images/samatosh-logo.png" alt="Samatosh" width="160" />
</p>

# Samatosh

Native macOS (SwiftUI) controller for **SAMA Q60 i** and **SAMA Q70** AIO cooler LCDs on Hackintosh — Turing / TURZX Rev C USB panels (`CT21INCH` → awake `20080411`, **480×480**).

**Sama** + **Hackintosh** → **Samatosh**.

<p align="center">
  <img src="docs/images/app-screenshot.png" alt="Samatosh app" width="900" />
</p>

[Download v1.0.0](https://github.com/rndllb/Samatosh/releases/tag/v1.0.0) · macOS 14+ (universal)

## Features

- Auto-detect / wake the USB LCD (Q60 & Q70)
- Live CPU / RAM HUD on the round panel
- Bundled themes extracted from SAMA Multi
- Custom images, GIFs, videos + rotate / scale / recolor
- Brightness, screen on/off, solid test patterns
- Menu bar companion

## Build

```bash
cd /Users/randll/Projects/SamaCooler
xcodebuild -scheme SamaCooler -configuration Debug -derivedDataPath build/DerivedData build
cp -R build/DerivedData/Build/Products/Debug/Samatosh.app ~/Applications/
open ~/Applications/Samatosh.app
```

## Hardware notes

| State | Serial / port |
|---|---|
| Sleep bridge | `/dev/cu.usbmodemCT21INCH*` |
| Awake panel | `/dev/cu.usbmodem20080411*` |

| Product | Screen | Protocol |
|---|---|---|
| SAMA Q60 i | 480×480 round | Turing Rev C (`0x0E10`) |
| SAMA Q70 | 480×480 round (2.8″ IPS) | Same Rev C / SAMA Monitor |

Pump and fan curves stay on the motherboard headers; this app drives the LCD only.

## Brand

App icon: white hexagon + spark on azure gradient. UI accent `#0D7BDC`.

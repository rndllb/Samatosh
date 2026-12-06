# Windows SAMA Multi vs Samatosh (macOS) — feature gap

Source of truth: strings / forms in `/tmp/sama-msi-extract/SAMA.exe` (`ImgAdjustForm`, `VideoAdjustForm`, `ThemeEditForm`, ThemeShop, sensor datatype enums).

## Now on Mac (this pass)

| Windows control | Mac status |
|---|---|
| Rotate 0/90/180/270 (`RotateRadio_*`, `rotateLcd`) | Done |
| Flip H/V (`imgFlip`, rotate flip) | Done |
| Zoom (`ZoomSlider`, `zoom_rate`) | Done |
| Pan / offset X/Y | Done |
| Fill / Fit / Stretch (`FillVideo` + scale modes) | Done |
| Brightness / contrast / saturation / hue recolor | Done |
| Tint + strength, backdrop color, media opacity | Done |
| GIF / video speed | Done |
| Video import + mute loop (`AppVideoPath`, mp4/mov) | Done |
| Custom still + GIF library | Done |
| Panel brightness + live push FPS | Done |
| Basic HUD: CPU / RAM / temp + accent | Done (toggleable) |

## Still missing vs Windows

### Theme editor (`ThemeEditForm`)
- Full DIY layout editor (drag widgets onto 480×480)
- Graph types: Chart, ArchBar, Clock ring segments (`ClockStart/EndPercentage`, `ClockOffset`, revert)
- Per-widget fonts (add/install/upload fonts, size, spacing, bold, alignment, color)
- Custom text labels
- Bar direction / fill / gradient colors (`BarB/F/GrColor`, Archbar block/round/revert)
- Multi-page / album themes (`mutipage`, ImageModeFlip / album flips 180)
- Theme pack export/import matching Windows turtheme tooling

### Sensor widgets (`T_DataType_*`)
- GPU: load, temp, clock, fan, power, VRAM, voltage, model string
- CPU: clock, voltage, model string (beyond load/temp)
- Fans: CPU fan, case fan 1/2, pump fan (LibreHardwareMonitor-style indices)
- Network: NIC select, up/down speed
- Disk / storage usage
- Weather (`CityWeatherCode`)
- Date / time clock face widgets
- DDR / memory detail beyond %

### Device / storage
- SD / TF card file browser (`SdUsed/Total/Valid`, path SD img/video)
- Direct upload of media/fonts/themes to device storage (`uploadTips*`, 120MB limit messaging)
- Device manager multi-device pages (`MainPageMultiDevice`, DevManage)
- On-device shuffle / repeat playlist modes (`JsonSD_Shuffle`, `JsonSD_Repeat`)

### Online / shop
- Theme Shop browse / like / install / upload / rankings
- Account / nickname / credit flows

### Other Windows UI
- Screen flip as whole LCD orientation separate from media rotate
- Crop rects (`cropRect*`) as explicit crop UI (Mac uses zoom+pan instead)
- Fan-synced video / PA video manage
- Brand skins (Alpha / JONSBO / ProArtist / Lanbogini pages)

## Priority for next Mac work
1. More sensors (GPU via IOKit/Metal where possible; fans where SMC exposes them)
2. Lightweight widget layout (place CPU/GPU/RAM/temp text + ring) without full ThemeEditForm
3. Explicit crop UI if zoom/pan feels insufficient
4. Device SD upload only if Q60 firmware exposes the same mass-storage opcodes as Windows

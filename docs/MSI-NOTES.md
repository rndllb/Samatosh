# SAMA Multi MSI notes

Source: `/Users/randll/Downloads/SAMA_Multi_Eng.msi` (CAB payload).

## Findings

- Main binary: `SAMA.exe` (.NET) with Turzx branding (`ThemeRes480` = 2.1/2.8").
- Uses `RJCP.SerialPortStream` + `LibUsbDotNet` (serial/USB).
- Theme packs are `turtheme*` blobs with embedded PNG stills (not a proprietary GPU opcode stream).
- Q60 panel on this Mac: sleep `1a86:ca21` / `CT21INCH`, awake `1d6b:0121` / `20080411`.
- HELLO returns `chs_5inch.dev1_rom1.89` even on the round 480×480 (known Turing quirk); drive as 2" class (`0x0E10`) with **BGRA** full frames.
- **Q70** (2.8″ 480×480 IPS, magnetic module) uses the same SAMA Monitor download as Q60 and the same Rev C wake/serial class — treated as a twin profile in `PanelProfile`.

No Q60/Q70-specific wire opcodes beyond stock Turing Rev C were required for v1.

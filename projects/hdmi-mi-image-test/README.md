# HDMI MI Image Test

## Overview

This TangMega138K Pro Dock demo outputs a static image over HDMI. A JPEG-derived memory image is stored in a Gowin ROM/PROM, copied into an RGB565 framebuffer, scaled to a 640x480 output stream, and transmitted through the SVO HDMI encoder.

The demo is isolated from SFP and Ethernet logic so it can be used as a focused HDMI bring-up and image-memory validation project.

## Hardware and Tools

- TangMega138K Pro Dock board.
- HDMI monitor and cable.
- Gowin EDA with GW5AST-138 support.
- Python 3.8+ for generating `.mem` and `.mi` image files.

## Project Layout

```text
hdmi-mi-image-test/
|-- src/                    # HDL, constraints, GAO debug config, Gowin IP
|-- tools/                  # Image conversion utility and sample files
|-- impl/                   # Gowin generated implementation outputs
|-- hdmi_mi_test.gprj       # Gowin project file
|-- run_all.tcl             # Optional Gowin build script
`-- README.md
```

## Build

1. Open `hdmi_mi_test.gprj` in Gowin EDA.
2. Run synthesis.
3. Run place-and-route.
4. Generate the bitstream.
5. Program the generated file from `impl/pnr/` to the board.

## Regenerating Image Memory

Use the Python converter to create a Gowin-compatible `.mem` and `.mi` file:

```powershell
python .\tools\jpeg_to_mem.py `
  "C:\path\to\image.jpg" `
  ".\src\gowin_rom\jpeg_65536.mem" `
  --output-mi ".\src\gowin_rom\jpeg_65536.mi"
```

After generating the file, update the Gowin PROM IP configuration so the memory initialization file points to:

```text
src/gowin_rom/jpeg_65536.mi
```

Regenerate the PROM IP output and rebuild the project.

## Debug

GAO configuration:

```text
src/hdmi_mi_test.rao
```

Useful signals:

- `dbg_pll_lock`
- `dbg_hdmi_resetn`
- `dbg_issue_count`
- `dbg_write_count`
- `dbg_load_done`

Expected image-load count is `38400` bytes for the 160x120 RGB565 source frame.

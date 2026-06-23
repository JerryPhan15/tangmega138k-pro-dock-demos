# SVO HDMI Dual Output Demo

## Overview

This TangMega138K Pro Dock demo is an SVO-based HDMI reference design. It creates pixel and TMDS clocks using Gowin PLL/CLKDIV IP and drives two HDMI outputs from the same video generation path.

The project is useful for validating HDMI clocking, reset sequencing, SVO encoder integration, and dual-output board routing.

## Hardware and Tools

- TangMega138K Pro Dock board.
- One or two HDMI monitors.
- Gowin EDA with the correct GW5AST-138 device/package selected.

## Project Layout

```text
svo-hdmi-dual-output/
|-- src/                    # RTL, SVO HDMI modules, PLL/CLKDIV IP, constraints
|-- impl/                   # Gowin generated implementation outputs
|-- hdmi.gprj               # Gowin project file
|-- hdmi.fs.7z              # Preserved packaged bitstream/archive
`-- README.md
```

## Main Files

| File | Description |
|---|---|
| `src/top.v` | Top-level dual HDMI integration |
| `src/svo_hdmi.v` | HDMI video source and SVO integration |
| `src/hdmi/` | SVO HDMI encoder and helper modules |
| `src/gowin_pll/` | Gowin PLL IP |
| `src/gowin_clkdiv/` | Gowin CLKDIV IP |
| `src/hdmi.cst` | Pin constraints |
| `src/hdmi.sdc` | Timing constraints |

## Build

1. Open `hdmi.gprj` in Gowin EDA.
2. Verify the device/package matches the board revision.
3. Run synthesis, place-and-route, and bitstream generation.
4. Program the generated output from `impl/pnr/`.

## Expected Behavior

After reset release and PLL lock, the design drives both HDMI output ports. The debug LED indicates reset/PLL state according to the logic in `src/top.v`.

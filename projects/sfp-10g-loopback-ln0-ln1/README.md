# SFP 10G Loopback Lane 0 to Lane 1 Demo

## Overview

This TangMega138K Pro Dock demo validates the SFP/SFP+ SerDes path with PRBS7 traffic and loopback-style lane checking. The project instantiates Gowin SerDes IP, generates PRBS7 data, receives the returned stream, and drives LEDs/debug signals to indicate link and data status.

The folder name reflects the original lane-0/lane-1 loopback test intent. Confirm the exact optical loopback wiring or module configuration before programming the board.

## Hardware and Tools

- TangMega138K Pro Dock board.
- Compatible SFP/SFP+ module, loopback module, or cable setup.
- Gowin EDA with GW5AST-138 support.
- Optional GAO debug workflow for captured internal status.

## Project Layout

```text
sfp-10g-loopback-ln0-ln1/
|-- src/                    # Top-level RTL, PRBS modules, SerDes IP, constraints
|-- IMAGE/                  # Preserved setup or measurement screenshots
|-- impl/                   # Gowin generated implementation outputs
|-- fpga_project.gprj       # Gowin project file
`-- README.md
```

## Main Files

| File | Description |
|---|---|
| `src/top.v` | Top-level SFP loopback test integration |
| `src/prbs7_gen.v` | PRBS7 generator |
| `src/prbs7_chk.v` | PRBS7 checker |
| `src/prbs7_single_channel.v` | Single-channel PRBS wrapper |
| `src/serdes/serdes.v` | Gowin SerDes IP wrapper |
| `src/fpga_project.cst` | Pin constraints |
| `src/fpga_project.sdc` | Timing constraints |
| `src/fpga_project.rao` | GAO debug configuration |

## Build

1. Open `fpga_project.gprj` in Gowin EDA.
2. Confirm the selected GW5AST-138 device and package match the physical board.
3. Run synthesis, place-and-route, and bitstream generation.
4. Program the board and observe link/status LEDs.

## Validation

Use the LEDs and GAO configuration to verify:

- SerDes PLL lock,
- CDR lock,
- word alignment,
- PRBS checker lock and error status.

Generated implementation reports and bitstreams are preserved under `impl/`.

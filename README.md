# TangMega138K Pro Dock Demo Collection

This repository contains FPGA demonstration projects for the TangMega138K Pro Dock board family. The demos are organized as independent project folders so each Gowin project can be opened, built, tested, and documented without relying on legacy folder names.

## Repository Layout

```text
Demo_OneKiwi/
|-- projects/
|   |-- chacha20-poly1305-aead/
|   |-- counter-a-to-b-sfp-rgmii/
|   |-- hdmi-mi-image-test/
|   |-- sfp-10g-loopback-ln0-ln1/
|   |-- svo-hdmi-dual-output/
|   `-- udp-rgmii-jpeg-stream/
`-- README.md
```

## Project Index

| Project | Purpose | Main Project File |
|---|---|---|
| `chacha20-poly1305-aead` | ChaCha20-Poly1305 AEAD RTL and simulation-oriented round-trip verification | `ChaCha20_core.gprj` |
| `counter-a-to-b-sfp-rgmii` | Two-board SFP link demo: Board A transmits counter packets, Board B receives and forwards data over RGMII/UDP | `board_a_tx/board_a_tx.gprj`, `board_b_rx/board_b_rx.gprj` |
| `hdmi-mi-image-test` | Standalone HDMI image output from Gowin ROM/PROM image memory | `hdmi_mi_test.gprj` |
| `sfp-10g-loopback-ln0-ln1` | SFP lane loopback and PRBS7 link validation demo | `fpga_project.gprj` |
| `svo-hdmi-dual-output` | SVO-based dual HDMI output reference demo | `hdmi.gprj` |
| `udp-rgmii-jpeg-stream` | JPEG over UDP/RGMII loopback between PC and FPGA | `udp_rgmii_send.gprj` |

## Common Requirements

- TangMega138K Pro Dock board or compatible TangMega138K hardware.
- Gowin EDA with support for the GW5AST-138 device family.
- Board-specific cables and peripherals required by each demo, such as HDMI display, CAT5E Ethernet cable, SFP/SFP+ module, or a second board.
- Python 3.8+ for demos that include PC-side tools.

## Documentation Standard

Every project folder includes an English `README.md` with:

- project purpose and expected hardware,
- source and artifact layout,
- build entry point,
- basic run or validation steps,
- known notes and constraints.

Generated Gowin folders such as `impl/`, simulator folders such as `work/`, and local tool environments are preserved where they existed, but they should be treated as generated artifacts unless a project README says otherwise.

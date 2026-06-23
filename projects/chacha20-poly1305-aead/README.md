# ChaCha20-Poly1305 AEAD Demo

## Overview

This project contains Verilog RTL and simulation support for a ChaCha20-Poly1305 authenticated encryption demo. The round-trip testbench encrypts a plaintext message, checks the ciphertext and tag against the RFC 8439 AEAD vector, decrypts the ciphertext, verifies the tag, and confirms that the recovered plaintext matches the original input.

The project is included in the TangMega138K Pro Dock demo collection as a cryptographic RTL reference. It is primarily simulation-oriented; check the selected Gowin device before using it as a board bitstream project.

## Hardware and Tools

- Target board family: TangMega138K Pro Dock.
- FPGA family: Gowin GW5AST-138.
- EDA: Gowin EDA for project management and synthesis.
- Simulator: ModelSim or QuestaSim is recommended for the provided `.do` scripts.

## Project Layout

```text
chacha20-poly1305-aead/
|-- src/                    # Verilog RTL and testbenches
|-- docs/                   # Preserved development notes
|-- artifacts/              # Preserved review/output artifacts
|-- impl/                   # Gowin generated implementation outputs
|-- work/                   # Simulator/generated workspace
|-- msim/                   # ModelSim/QuestaSim support files
|-- ChaCha20_core.gprj      # Gowin project file
`-- schematic_aead.pdf      # AEAD block-level schematic/reference
```

## Main Files

| File | Description |
|---|---|
| `src/chacha20_core.v` | ChaCha20 block function core |
| `src/chacha20_qr.v` | ChaCha quarter-round implementation |
| `src/poly1305_core.v` | Poly1305 authentication core |
| `src/aead_top.v` | Encryption-side AEAD integration |
| `src/aead_decrypt_top.v` | Decryption and tag verification integration |
| `src/tb_aead_roundtrip.v` | Round-trip simulation testbench |
| `src/run_roundtrip.do` | ModelSim/QuestaSim batch script |

## Simulation

From `src/`, run the round-trip script in ModelSim or QuestaSim:

```tcl
do run_roundtrip.do
```

Expected behavior:

- encryption output matches the RFC 8439 AEAD ciphertext and tag,
- decryption reports a valid tag,
- recovered plaintext matches the original plaintext,
- the negative test with a modified tag fails authentication.

## Build Notes

Open `ChaCha20_core.gprj` in Gowin EDA if synthesis is required. The current project file targets a GW5AST-138 device variant; verify the exact TangMega138K Pro Dock part number and package before generating a deployable bitstream.

## Status

- RTL source is present.
- Round-trip testbench is present.
- Terminal-based simulation was not rerun during repository cleanup because simulator executables were not confirmed in the local shell.
# chacha20-poly1305-aead

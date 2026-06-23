# Counter A-to-B SFP/RGMII Demo

## Overview

This is a two-board TangMega138K Pro Dock demonstration. Board A sends framed counter data over an SFP serial link. Board B receives the serial stream, aligns and validates the packet data, stores the payload in local framebuffer memory, and forwards validated packets to a PC over Gigabit Ethernet using RGMII/UDP.

The demo is useful for validating SFP link bring-up, software byte alignment, packet framing, CRC checking, clock-domain crossing, and Ethernet forwarding.

## Hardware and Tools

- Two TangMega138K Pro Dock boards.
- SFP/SFP+ optical modules or a compatible direct attach setup.
- Ethernet connection from Board B to a PC.
- Gowin EDA with GW5AST-138 support.
- Wireshark or a UDP receiver on the PC for Ethernet validation.

## Project Layout

```text
counter-a-to-b-sfp-rgmii/
|-- board_a_tx/             # Board A transmitter Gowin project
|-- board_b_rx/             # Board B receiver and Ethernet-forwarder Gowin project
|-- picture/                # Captured screenshots and visual notes
|-- SYSTEM_OVERVIEW.md      # Preserved legacy system notes
`-- README.md
```

## Data Path

```text
Board A
  counter payload -> packet formatter -> whitening -> SFP SerDes

Board B
  SFP SerDes -> byte rotation recovery -> de-whitening -> packet parser
             -> CRC check -> framebuffer -> RGMII UDP transmitter -> PC
```

## Build

Build each board separately:

1. Open `board_a_tx/board_a_tx.gprj` in Gowin EDA.
2. Run synthesis, place-and-route, and bitstream generation.
3. Program Board A.
4. Open `board_b_rx/board_b_rx.gprj`.
5. Run synthesis, place-and-route, and bitstream generation.
6. Program Board B.

## PC Validation

Board B sends UDP packets to the PC. Configure the PC Ethernet adapter according to the values used in `board_b_rx/src/eth_udp_tx.v`.

The preserved system notes describe the expected default receiver port as `22136` (`0x5678`) and the expected PC IP as `192.168.0.1`. Confirm the constants in source before testing.

Wireshark filter:

```text
udp.port == 22136
```

## Status and Notes

- Board A and Board B are independent Gowin projects.
- Generated `impl/` folders are preserved.
- The demo assumes stable SFP signal detect, PLL lock, CDR lock, and byte alignment before packet validation.

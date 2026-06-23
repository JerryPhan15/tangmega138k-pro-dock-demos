# Board B RX Project

Board B is the SFP receiver and Ethernet forwarding side of the Counter A-to-B demo. It receives the serial stream from Board A, performs software byte alignment and de-whitening, validates packet framing and CRC, then sends received payloads to a PC through RGMII/UDP.

## Entry Points

| File | Description |
|---|---|
| `board_b_rx.gprj` | Gowin project file |
| `src/top_boardB.v` | Top-level module for Board B |
| `src/rx_word_align.v` | Byte-rotation recovery and de-whitening |
| `src/sfp_rx_fsm.v` | Packet parser and CRC validation |
| `src/eth_udp_tx.v` | UDP/Ethernet transmit path |
| `src/rgmii_tx.v` | RGMII transmit interface |

## Build

Open `board_b_rx.gprj` in Gowin EDA and run synthesis, place-and-route, and bitstream generation. Program this output to the receiver board.

## Expected Role

Board B should report stable SerDes lock and alignment, then transmit validated packet data to the PC over Ethernet. Use Wireshark or a UDP receiver to inspect the forwarded data.

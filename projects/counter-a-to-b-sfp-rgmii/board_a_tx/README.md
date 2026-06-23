# Board A TX Project

Board A is the SFP transmitter side of the Counter A-to-B demo. It generates counter payload data, frames it, applies XOR whitening, and drives lane 0 through the Gowin SerDes wrapper.

## Entry Points

| File | Description |
|---|---|
| `board_a_tx.gprj` | Gowin project file |
| `src/top_boardA.v` | Top-level module for Board A |
| `src/sfp_tx_fsm.v` | Packet framing and payload generator |
| `src/crc16.v` | CRC-16 helper |
| `src/sfp_serdes_boardA_wrapper.v` | SerDes integration wrapper |

## Build

Open `board_a_tx.gprj` in Gowin EDA and run synthesis, place-and-route, and bitstream generation. Program this output to the transmitter board.

## Expected Role

After reset release, Board A trains the link with an idle pattern, then sends framed counter packets over SFP lane 0.

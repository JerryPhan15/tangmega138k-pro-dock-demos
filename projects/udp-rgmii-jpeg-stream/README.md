# UDP RGMII JPEG Stream Demo

## Overview

This TangMega138K Pro Dock demo transfers JPEG frames between a PC and the FPGA over Gigabit Ethernet. A PC-side Python sender splits a JPEG file into UDP packets. The FPGA receives the stream through RGMII, performs UDP/application parsing and majority-vote byte recovery, stores the JPEG frame in block RAM, then sends the frame back to the PC over UDP.

The demo validates a full PC-to-FPGA-to-PC data path using Ethernet, packet parsing, frame buffering, and UDP retransmission.

## Hardware and Tools

- TangMega138K Pro Dock board with RGMII Ethernet PHY.
- CAT5E or better Ethernet cable connected directly to a PC.
- PC Ethernet adapter capable of 1 Gbps.
- Gowin EDA with GW5AST-138 support.
- Python 3.8+.
- Optional: Wireshark for packet inspection.

## Project Layout

```text
udp-rgmii-jpeg-stream/
|-- src/                         # HDL, constraints, Gowin IP, GAO config
|-- nhan_filetho_python/          # PC-side Python sender/receiver utilities
|-- impl/                         # Gowin generated implementation outputs
|-- udp_rgmii_send.gprj           # Gowin project file
|-- run_syn_stream.tcl            # Synthesis script
|-- run_all_stream.tcl            # Full build script
|-- PROJECT_DOCS.md               # Preserved legacy technical notes
`-- README.md
```

## Network Defaults

| Endpoint | IP | MAC | UDP Port |
|---|---|---|---|
| FPGA | `192.168.3.2` | `11:45:14:19:19:81` | `32768` |
| PC | `192.168.3.3` | adapter dependent | `32768` |

Configure the PC Ethernet adapter with a static IP on the same subnet. On Windows, a static ARP entry may be required before sending packets to the FPGA MAC address.

Example:

```bat
netsh interface ipv4 add neighbors "Ethernet" 192.168.3.2 11-45-14-19-19-81
```

Replace `Ethernet` with the actual adapter name.

## Build

GUI flow:

1. Open `udp_rgmii_send.gprj` in Gowin EDA.
2. Run synthesis.
3. Run place-and-route.
4. Generate the bitstream.
5. Program the generated output from `impl/pnr/`.

Script flow:

```powershell
gw_sh .\run_syn_stream.tcl
gw_sh .\run_all_stream.tcl
```

## Run

Start the receiver first:

```powershell
cd .\nhan_filetho_python
python .\jpeg_rx_view.py --verbose
```

Then send a JPEG frame:

```powershell
cd .\nhan_filetho_python
python .\jpeg_udp_stream_sender.py --file .\test_anh_640x480.jpg --fps 1
```

Expected result:

- the board receives a valid JPEG frame,
- the heartbeat LED behavior changes after frame reception,
- the PC receiver reports good frames,
- `fpga_return.jpg` or another configured output file is written.

## Main HDL Blocks

| File | Description |
|---|---|
| `src/top.sv` | Top-level integration |
| `src/rgmii_rx_to_gmii.sv` | RGMII RX to GMII byte conversion |
| `src/udp_jpeg_rx_loader.sv` | Ethernet/IP/UDP/application parser and byte recovery |
| `src/rx_stream_fifo.sv` | RX stream buffering |
| `src/fifo_to_frame_writer.sv` | JPEG marker detection and RAM write control |
| `src/jpeg_frame_ram.sv` | Dual-port JPEG frame RAM wrapper |
| `src/GMII_send.sv` | UDP/Ethernet transmit frame builder |
| `src/crc.v` | Ethernet CRC32 helper |

## Notes

- Maximum JPEG frame size is 64 KiB.
- The transport uses repeated bytes and packet redundancy to improve tolerance to packet or bit errors during demo testing.
- Generated implementation outputs are preserved in `impl/`.

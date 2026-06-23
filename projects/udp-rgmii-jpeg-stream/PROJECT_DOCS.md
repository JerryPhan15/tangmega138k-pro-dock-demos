# UDP RGMII JPEG Stream — Tài liệu Dự án

> Hệ thống truyền ảnh JPEG qua UDP/Gigabit Ethernet trên FPGA Gowin GW5AST-138B

---

## 1. Tổng quan (Overview)

Dự án triển khai một pipeline truyền ảnh JPEG tốc độ cao giữa PC và FPGA qua chuẩn Gigabit Ethernet 1000BASE-T:

- **PC → FPGA:** Python gửi file JPEG phân mảnh thành các gói UDP, mỗi byte được lặp lại 5 lần (error correction), mỗi gói lặp 10 lần để chống mất gói.
- **FPGA xử lý:** Nhận gói UDP, giải mã majority-voting phục hồi byte gốc, ghi vào frame RAM 64 KB.
- **FPGA → PC:** Sau khi nhận đủ 1 frame JPEG hợp lệ, FPGA tự động gửi lại frame về PC qua Ethernet ở tốc độ ~900 Mbps.
- **PC nhận:** Python thu gói UDP, ghép lại thành file JPEG, hiển thị hoặc lưu file.

| Thông số | Giá trị |
|---|---|
| Target FPGA | Gowin GW5AST-138B (TangMega-138K PRO) |
| Giao diện PHY | RGMII 1000 Mbps |
| Clock hệ thống | 50 MHz vào, PLL → 125 MHz |
| Frame buffer | 64 KB Dual-Port Block SRAM |
| Kích thước JPEG tối đa | 64 KB |
| Throughput quan sát | ~900 Mbps |
| UDP Port | 32768 (0x8000) |
| EDA Toolchain | Gowin EDA (GowinSyn + P&R) |
| HDL | SystemVerilog 2017 |

---

## 2. Kiến trúc hệ thống (System Architecture)

```
┌─────────────────────────────────────────────────────────────┐
│                          PC Side                            │
│                                                             │
│  jpeg_udp_stream_sender.py          jpeg_rx_view.py        │
│  ┌─────────────────────┐            ┌──────────────────┐   │
│  │  Đọc file JPEG      │            │  Nhận UDP packets│   │
│  │  Phân mảnh 1461B/pkt│            │  Ghép lại JPEG   │   │
│  │  Lặp byte ×5        │            │  Hiển thị/Lưu    │   │
│  │  Lặp gói ×10        │            └──────────────────┘   │
│  └──────────┬──────────┘                    ↑              │
│             │ UDP → 192.168.3.2:32768        │ UDP          │
└─────────────┼────────────────────────────────┼─────────────┘
              │ CAT5E (direct cable)            │
              ↓                                 │
┌─────────────────────────────────────────────────────────────┐
│                        FPGA Side                            │
│                                                             │
│  RGMII PHY RX                              RGMII PHY TX    │
│       ↓                                         ↑          │
│  rgmii_rx_to_gmii                         GMII2RGMII       │
│  (IDDR nibble deserialize)                (ODDR nibble)     │
│       ↓                                         ↑          │
│  udp_jpeg_rx_loader ──────────────────→  GMII_send         │
│  (Ethernet/IP/UDP parser)               (Frame builder)    │
│  (Majority-vote decode ×5)              (CRC32, IPG)       │
│       ↓                                         ↑          │
│  rx_stream_fifo (2KB, 32-bit)          jpeg_frame_ram ─────┘
│       ↓                                (64KB DPRAM)
│  fifo_to_frame_writer                       ↑
│  (JPEG marker detect: FFD8/FFD9)            │
│  (Write to frame RAM)  ─────────────────────┘
│
│  GMII_pll: 50 MHz → 125 MHz
│  pll_init: Dynamic PLL tuning
└─────────────────────────────────────────────────────────────┘
```

### Luồng dữ liệu chi tiết

```
PC sends JPEG                     FPGA receives
─────────────                     ─────────────
JPEG bytes                        Ethernet frame
  │                                     │
  ▼ ×5 repeat each byte          Ethernet/IP/UDP headers validated
UDP packet (up to 1472B payload)        │
  │                               Magic 0xA55A detected
  ▼ ×10 send same packet          App header parsed:
Ethernet frame sent                  frame_id, pkt_id, offset,
  │                                  frame_len, last_pkt, payload_len
  ▼                                     │
RGMII PHY                        Majority-vote (3/5) decode
                                         │
                                  Write to rx_stream_fifo
                                         │
                                  fifo_to_frame_writer
                                    detects FFD8 (header)
                                    detects FFD9 (EOI)
                                         │
                                  jpeg_frame_ram (64KB)
                                         │
                                  frame_ready_toggle
                                         │
                                  GMII_send reads RAM
                                  Builds UDP packets
                                  Sends back to PC
```

---

## 3. Cấu hình mạng (Network Configuration)

| Thiết bị | IP | MAC | Port |
|---|---|---|---|
| FPGA | 192.168.3.2 | 11:45:14:19:19:81 | 32768 |
| PC | 192.168.3.3 | *(dynamic)* | 32768 |

- Kết nối trực tiếp bằng cáp CAT5E (không qua switch/router)
- Tắt firewall trên PC trước khi chạy
- EtherType: 0x0800 (IPv4)
- IP Protocol: 0x11 (UDP)
- TTL: 64

---

## 4. Cấu trúc thư mục (Directory Structure)

```
udp_rgmii_send_file_jpeg_stream/
│
├── PROJECT_DOCS.md                         ← File tài liệu này
├── README.md                               ← Ghi chú ngắn (tiếng Trung)
├── IP set.png                              ← Ảnh cấu hình mạng
│
├── udp_rgmii_send.gprj                     ← Gowin project file chính
├── udp_rgmii_send.gprj.user               ← User settings
├── run_syn_stream.tcl                      ← Script synthesis
├── run_all_stream.tcl                      ← Script build đầy đủ
│
├── src/                                    ← HDL source files
│   ├── top.sv                              ← Module top-level (440 dòng)
│   ├── top.cst                             ← Pin constraints
│   ├── GMII_send.sv                        ← TX engine (383 dòng)
│   ├── rgmii_rx_to_gmii.sv                 ← RGMII→GMII converter (86 dòng)
│   ├── udp_jpeg_rx_loader.sv               ← UDP parser + error correction (362 dòng)
│   ├── fifo_to_frame_writer.sv             ← FIFO → RAM writer (87 dòng)
│   ├── rx_stream_fifo.sv                   ← FIFO wrapper (35 dòng)
│   ├── jpeg_frame_ram.sv                   ← Dual-port RAM wrapper (36 dòng)
│   ├── crc.v                               ← CRC32 Ethernet (65 dòng)
│   ├── pll_init.v                          ← PLL tuning sequencer (221 dòng)
│   │
│   ├── gowin_ddr/                          ← IP: ODDR output registers
│   │   ├── GMII2RGMII.ipc / .v / .vo      ← DDR nibble converter
│   │
│   ├── gowin_pll/                          ← IP: Phase-Locked Loop
│   │   ├── GMII_pll.ipc / .v / _mod.v     ← 50 MHz → 125 MHz PLL
│   │
│   ├── gowin_fifo/fifo_top/                ← IP: Synchronous FIFO
│   │   ├── jpeg_rx_fifo_ip.ipc / .v       ← 2048×32-bit FIFO
│   │
│   ├── gowin_dp/                           ← IP: Dual-port BRAM
│   │   ├── jpeg_frame_ram_ip.ipc / .v     ← 64KB frame buffer
│   │
│   ├── gowin_rom/                          ← IP: ROM (không dùng trong build hiện tại)
│   │   ├── jpeg_65536.mem                 ← Dữ liệu JPEG mẫu
│   │
│   └── udp_stream_rx_debug.gao            ← Debug signal capture config
│
├── nhan_filetho_python/                   ← PC-side Python tools
│   ├── jpeg_udp_stream_sender.py          ← Gửi JPEG → FPGA (279 dòng)
│   ├── jpeg_rx_view.py                    ← Nhận JPEG ← FPGA (291 dòng)
│   ├── jpeg_to_mem.py                     ← Chuyển JPEG → .mem format
│   ├── test_small.jpg                     ← Ảnh test nhỏ
│   ├── test_anh_640x480.jpg               ← Ảnh test 640×480
│   ├── frame.jpg / fpga_return.jpg        ← Kết quả test loopback
│   └── jpeg.mem / jpeg_65536.mi           ← Memory dumps
│
└── impl/                                  ← Build outputs (tự sinh)
    ├── gwsynthesis/udp_rgmii_send.vg      ← Netlist sau synthesis
    ├── pnr/udp_rgmii_send.bin             ← Bitstream lập trình FPGA
    ├── pnr/udp_rgmii_send.fs              ← Flash bitstream
    └── gao/                               ← Debug analyzer outputs
```

---

## 5. Mô tả module HDL

### 5.1 `top.sv` — Module top-level

**Vai trò:** Tích hợp toàn bộ hệ thống, quản lý clock domain, điều phối tín hiệu.

**Các tín hiệu giao tiếp ngoài:**

| Tín hiệu | Hướng | Mô tả |
|---|---|---|
| `sys_clk` | Input | Clock hệ thống 50 MHz (pin P16) |
| `rst_n` | Input | Reset tích cực thấp (pin G16, nút S3) |
| `rgmii_rxd[3:0]` | Input | RGMII RX data nibble |
| `rgmii_rx_ctl` | Input | RGMII RX control |
| `rgmii_rxc` | Input | RGMII RX clock |
| `rgmii_txd[3:0]` | Output | RGMII TX data nibble |
| `rgmii_tx_ctl` | Output | RGMII TX enable |
| `rgmii_txc` | Output | RGMII TX clock (125 MHz DDR) |
| `phy_rst_n` | Output | PHY reset (active low, pin E17) |
| `led` | Output | Heartbeat LED (pin L20) |

**Các module được khởi tạo:**

```
top
├── GMII_pll           → 50 MHz clk_in → clk_125 (125 MHz)
├── pll_init           → Điều chỉnh ICP/LPF của PLL động
├── rgmii_rx_to_gmii   → Giải tuần tự RGMII nibble → GMII byte
├── udp_jpeg_rx_loader → Parse Ethernet/IP/UDP, giải mã error correction
├── rx_stream_fifo     → Buffer 2KB giữa RX và frame writer
├── fifo_to_frame_writer → Ghi dữ liệu từ FIFO vào frame RAM
├── jpeg_frame_ram     → Dual-clock DPRAM 64KB lưu JPEG
├── GMII_send          → Xây dựng và gửi Ethernet frame
└── GMII2RGMII         → Chuyển GMII byte → RGMII nibble DDR
```

**Đặc điểm:**
- PHY reset: delay 1,000,000 chu kỳ clock sau khi power-on
- Đồng bộ cross-clock-domain bằng toggle/pulse synchronizer
- 16 debug counter signals
- LED nhấp nháy: chậm khi chờ frame, nhanh khi có frame_ready

---

### 5.2 `GMII_send.sv` — TX Ethernet Frame Builder

**Vai trò:** Đọc JPEG từ frame RAM, đóng gói thành Ethernet/IP/UDP, gửi ra GMII.

**State machine (12 trạng thái):**

```
IDLE → LOAD_RAM → LOAD_WAIT → LOAD_LATCH → LOAD_CHECK
     → LOAD_WRITE → PACKET_HEAD → SEND_MAC → SEND_HEADER
     → SEND_DATA → SEND_CRC → DELAY → (quay lại PACKET_HEAD)
```

**Cấu trúc Ethernet frame gửi đi:**

```
[ Preamble 7B ][ SFD 1B ][ DST MAC 6B ][ SRC MAC 6B ][ EtherType 2B ]
[ IP Header 20B ][ UDP Header 8B ][ App Header 11B ][ JPEG Payload ≤1461B ]
[ CRC32 4B ]
```

**App Header (11 bytes):**

| Field | Size | Mô tả |
|---|---|---|
| `frame_id` | 4 bytes | ID của frame JPEG hiện tại |
| `pkt_id` | 2 bytes | Số thứ tự gói trong frame |
| `padding` | 2 bytes | 0x0000 |
| `frame_len` | 2 bytes | Tổng kích thước JPEG (bytes) |
| `last_pkt` | 1 byte | 1 = gói cuối của frame |

**Tham số cố định trong code:**
- IP Checksum: 0x6DBB (hardcoded cho header cố định)
- Payload tối đa: 1472 bytes UDP, 1461 bytes JPEG data
- IPG (Inter-Packet Gap): 32 chu kỳ 125 MHz
- Internal buffer: 2048-byte SDP BRAM (Gowin primitive)

---

### 5.3 `rgmii_rx_to_gmii.sv` — RGMII RX Deserializer

**Vai trò:** Chuyển đổi tín hiệu RGMII 4-bit DDR thành GMII 8-bit.

**Nguyên lý hoạt động:**
- Dùng primitive IDDR của Gowin để lấy mẫu tại cả 2 sườn xung clock
- Rising edge: bits [3:0] của GMII byte
- Falling edge: bits [7:4] của GMII byte
- Phát hiện SFD (0xD5) để căn chỉnh nibble (hỗ trợ cả 2 cấu hình nibble swap)

```
RGMII rxd[3:0] ──IDDR──┐
                       ├── Assemble 8-bit GMII byte
RGMII rxd[3:0] ──IDDR──┘
```

---

### 5.4 `udp_jpeg_rx_loader.sv` — UDP Parser + Error Correction

**Vai trò:** Parser đầy đủ 4 lớp Ethernet/IP/UDP/Application với cơ chế sửa lỗi.

**State machine:**

```
IDLE → ETH (14B) → IP (20B) → UDP (8B) → APP (magic detect)
     → PAYLOAD (data) → SKIP (gói không hợp lệ)
```

**Kiểm tra hợp lệ:**
- EtherType = 0x0800 (IPv4)
- IP Protocol = 0x11 (UDP)
- Destination MAC = 11:45:14:19:19:81
- Destination IP = 192.168.3.2
- Destination Port = 32768
- Magic number = 0xA55A

**Cơ chế Error Correction (Majority Voting):**

Mỗi byte payload được lặp 5 lần trên đường truyền:

```
Byte gốc: B
Trên dây:  B B B B B  (5 lần)

Hàm add_repeat_counts(): cộng dồn từng bit qua 5 lần
Hàm majority_decode(): nếu bit_count[i] >= 3 → bit[i] = 1
```

**Định dạng ghi vào FIFO (32-bit):**

```
[31:26] = 6'b0 (unused)
[25]    = frame_last_byte (byte cuối cùng của frame)
[24]    = payload_last_byte (byte cuối của packet payload)
[23:8]  = address[15:0] (vị trí trong frame RAM)
[7:0]   = payload_data (byte dữ liệu đã giải mã)
```

---

### 5.5 `fifo_to_frame_writer.sv` — FIFO → Frame RAM Writer

**Vai trò:** Đọc dữ liệu từ FIFO, ghi vào frame RAM, phát hiện JPEG markers.

**Logic phát hiện JPEG:**

| Marker | Điều kiện phát hiện |
|---|---|
| `FFD8` (SOI) | address=0x0000 có 0xFF và address=0x0001 có 0xD8 |
| `FFD9` (EOI) | 2 byte liên tiếp là 0xFF, 0xD9 ở bất kỳ vị trí nào |

**Frame completion:**
- Cả `jpeg_header_ok` AND `jpeg_tail_ok` phải đúng
- Sau đó phát `frame_ready_toggle` để thông báo cho TX engine

**Bù trễ FIFO:** 2 chu kỳ clock delay khi đọc FIFO

---

### 5.6 `rx_stream_fifo.sv` — FIFO Wrapper

**Vai trò:** Bọc IP core FIFO với interface chuẩn.

| Tham số | Giá trị |
|---|---|
| WIDTH | 32 bits |
| ADDR_WIDTH | 11 bits |
| Depth | 2048 entries |
| IP Core | `jpeg_rx_fifo_ip` (Gowin FIFO) |

---

### 5.7 `jpeg_frame_ram.sv` — Dual-Port Frame Buffer

**Vai trò:** Lưu trữ 1 frame JPEG hoàn chỉnh trong BSRAM.

| Tham số | Giá trị |
|---|---|
| Dung lượng | 64 KB (65536 × 8-bit) |
| Port A | Write (clock RX) |
| Port B | Read (clock 125 MHz TX) |
| IP Core | `jpeg_frame_ram_ip` (Gowin DPRAM) |

---

### 5.8 `crc.v` — CRC32 Ethernet Checksum

**Vai trò:** Tính CRC32 theo chuẩn Ethernet FCS.

- **Polynomial:** 0x04C11DB7 (chuẩn IEEE 802.3)
- **Xử lý:** 8 bits/clock, combinational logic
- **Init:** 0xFFFFFFFF
- **Output:** Đảo bit (inverted)
- **Kích hoạt:** enable signal trong quá trình gửi frame

---

### 5.9 `pll_init.v` — PLL Dynamic Tuning Sequencer

**Vai trò:** Điều chỉnh tham số ICP/LPF của PLL Gowin PLL_ADV để đạt lock ổn định.

- Input: 50 MHz → mục tiêu: 1500 MHz VCO → /6 = 250 MHz → /2 = 125 MHz
- State machine duyệt qua 16 entries ROM cấu hình
- Theo dõi 6-bit lock signature
- Output: `ICPSEL[5:0]`, `LPFRES[2:0]`, `O_RST`, `O_LOCK`

---

## 6. IP Cores Gowin

| IP Core | File | Cấu hình |
|---|---|---|
| PLL_ADV | `gowin_pll/GMII_pll.v` | 50 MHz → 125 MHz, dynamic ICP/LPF |
| FIFO | `gowin_fifo/jpeg_rx_fifo_ip.v` | 2048 depth, 32-bit, dual-clock |
| DPRAM | `gowin_dp/jpeg_frame_ram_ip.v` | 64KB, 8-bit, dual-clock, BSRAM |
| ODDR | `gowin_ddr/GMII2RGMII.v` | 4× ODDR, GMII→RGMII nibble |

---

## 7. Python Utilities

### 7.1 `jpeg_udp_stream_sender.py` — Gửi JPEG từ PC tới FPGA

**Sử dụng:**

```bash
# Gửi ảnh mặc định (test_small.jpg) tới FPGA
python jpeg_udp_stream_sender.py

# Gửi ảnh khác với tốc độ 5 fps
python jpeg_udp_stream_sender.py --file my_image.jpg --fps 5

# Tùy chọn đầy đủ
python jpeg_udp_stream_sender.py \
    --file test_anh_640x480.jpg \
    --dst-ip 192.168.3.2 \
    --dst-port 32768 \
    --src-ip 192.168.3.3 \
    --fps 1.0 \
    --byte-repeat 5 \
    --packet-repeat 10 \
    --allow-large
```

**Các tùy chọn:**

| Option | Default | Mô tả |
|---|---|---|
| `--file` | test_small.jpg | File JPEG cần gửi |
| `--dst-ip` | 192.168.3.2 | IP của FPGA |
| `--dst-port` | 32768 | UDP port đích |
| `--src-ip` | 192.168.3.3 | IP của PC |
| `--fps` | 1.0 | Số frame/giây |
| `--byte-repeat` | 5 | Số lần lặp mỗi byte (error correction) |
| `--packet-repeat` | 10 | Số lần lặp mỗi gói |
| `--allow-large` | False | Cho phép JPEG > 64 KB |

**Kiểm tra trước khi gửi:**
- Xác nhận file là JPEG hợp lệ (0xFFD8...0xFFD9)
- Kích thước ≤ 64 KB (trừ khi dùng `--allow-large`)
- Kiểm tra ARP table: FPGA MAC phải reachable

---

### 7.2 `jpeg_rx_view.py` — Nhận và hiển thị JPEG từ FPGA

**Sử dụng:**

```bash
# Nhận và hiển thị real-time
python jpeg_rx_view.py

# Chỉ lưu file, không hiển thị
python jpeg_rx_view.py --no-view --output result.jpg

# Tùy chọn đầy đủ
python jpeg_rx_view.py \
    --bind-ip 0.0.0.0 \
    --port 32768 \
    --output fpga_return.jpg \
    --verbose
```

**Các tùy chọn:**

| Option | Default | Mô tả |
|---|---|---|
| `--bind-ip` | 0.0.0.0 | Interface lắng nghe |
| `--port` | 32768 | UDP port lắng nghe |
| `--output` | fpga_return.jpg | File lưu JPEG nhận được |
| `--no-view` | False | Tắt hiển thị GUI |
| `--verbose` | False | In chi tiết mỗi gói |

**Display backends (theo thứ tự ưu tiên):**
1. OpenCV (`cv2`)
2. Pillow + Tkinter

**Thống kê hiển thị:** `good_frames` (frame hợp lệ), `bad_packets` (gói lỗi)

---

### 7.3 `jpeg_to_mem.py` — Chuyển JPEG sang định dạng .mem

**Sử dụng:**

```bash
python jpeg_to_mem.py input.jpg output.mem
```

Xuất ra file text: mỗi dòng 1 byte dưới dạng hex (dùng để nạp vào Gowin ROM IP).

---

## 8. Cơ chế sửa lỗi (Error Correction)

### 8.1 Byte Repetition × 5

Mỗi byte dữ liệu JPEG được gửi lặp lại 5 lần trên mạng:

```
Original: 0xA7 = 1010 0111
On wire:  A7 A7 A7 A7 A7  (5 copies)
```

### 8.2 Packet Repetition × 10

Mỗi gói UDP được gửi 10 lần. FPGA nhận gói đầu tiên hợp lệ, bỏ qua các bản sao.

### 8.3 Majority Voting Decode

Trong `udp_jpeg_rx_loader.sv`:

```systemverilog
// Cộng dồn 5 bản sao
function add_repeat_counts(bit [7:0] data, bit [2:0] counts[8]);
    for (int i = 0; i < 8; i++)
        if (data[i]) counts[i]++;
endfunction

// Phục hồi byte: bit = 1 nếu xuất hiện >= 3/5 lần
function majority_decode(bit [2:0] counts[8]) returns bit [7:0];
    for (int i = 0; i < 8; i++)
        result[i] = (counts[i] >= 3) ? 1'b1 : 1'b0;
endfunction
```

**Khả năng chịu lỗi:** Phục hồi đúng nếu ≤ 2/5 bản sao bị lỗi.

---

## 9. Hướng dẫn Build (Build Instructions)

### 9.1 Yêu cầu

- Gowin EDA 1.9.9+ (cài đặt và kích hoạt license)
- Python 3.8+, với các thư viện: `socket`, `struct`, `argparse`
- Tùy chọn: `opencv-python` hoặc `Pillow` để xem ảnh

### 9.2 Build bằng Gowin EDA GUI

1. Mở Gowin EDA
2. File → Open Project → chọn `udp_rgmii_send.gprj`
3. Tools → Run All (hoặc Run Synthesis rồi Run P&R)
4. Bitstream xuất ra: `impl/pnr/udp_rgmii_send.bin`

### 9.3 Build bằng TCL Script

```bash
# Chỉ synthesis
gw_sh run_syn_stream.tcl

# Synthesis + P&R đầy đủ
gw_sh run_all_stream.tcl
```

### 9.4 Nạp FPGA

```bash
# Dùng Gowin Programmer
# File: impl/pnr/udp_rgmii_send.bin
# Hoặc: impl/pnr/udp_rgmii_send.fs  (cho flash programming)
```

---

## 10. Hướng dẫn chạy (Run Instructions)

### 10.1 Cấu hình mạng PC

```bash
# Thiết lập IP tĩnh cho PC
# Windows: Control Panel → Network → IPv4 → Static
IP:      192.168.3.3
Subnet:  255.255.255.0
Gateway: (để trống)

# Tắt Windows Firewall hoặc mở port UDP 32768
```

> **QUAN TRỌNG — Static ARP (bắt buộc trên Windows):**
>
> Script sender tự động kiểm tra ARP table trước khi gửi. Nếu chưa có entry, nó sẽ báo lỗi và từ chối gửi. Chạy lệnh sau **một lần** với quyền Administrator (mở CMD/PowerShell as Admin):
>
> ```bat
> netsh interface ipv4 add neighbors "Ethernet" 192.168.3.2 11-45-14-19-19-81
> ```
>
> Thay `"Ethernet"` bằng tên interface mạng thực tế của máy bạn (kiểm tra bằng `ipconfig`).
> Xác nhận bằng lệnh: `arp -a 192.168.3.2` — phải thấy `11-45-14-19-19-81 static`.

### 10.2 Kết nối phần cứng

1. Cắm cáp CAT5E trực tiếp PC ↔ FPGA (không qua switch)
2. Cấp nguồn cho board TangMega-138K PRO
3. Nạp bitstream vào FPGA
4. Nhấn nút S3 nếu cần reset

### 10.3 Chạy test loopback

**Terminal 1 (nhận trước):**
```bash
cd nhan_filetho_python
python jpeg_rx_view.py --verbose
```

**Terminal 2 (gửi sau):**
```bash
cd nhan_filetho_python
python jpeg_udp_stream_sender.py --file test_anh_640x480.jpg --fps 1
```

**Quan sát:**
- LED trên board sẽ thay đổi tần số nhấp nháy khi nhận được frame
- Terminal nhận hiển thị thống kê good_frames
- File `fpga_return.jpg` được lưu khi nhận thành công

---

## 11. Cấu hình Pin (Pin Constraints)

File: [src/top.cst](src/top.cst)

| Tín hiệu | Pin | Voltage | Ghi chú |
|---|---|---|---|
| `sys_clk` | P16 | 3.3V | Clock 50 MHz |
| `rst_n` | G16 | 3.3V | Nút S3 |
| `rgmii_txd[0]` | K21 | 3.3V | TX data bit 0 |
| `rgmii_txd[1]` | J21 | 3.3V | TX data bit 1 |
| `rgmii_txd[2]` | L19 | 3.3V | TX data bit 2 |
| `rgmii_txd[3]` | K18 | 3.3V | TX data bit 3 |
| `rgmii_tx_ctl` | J24 | 3.3V | TX enable |
| `rgmii_txc` | H24 | 3.3V | TX clock |
| `rgmii_rxd[0]` | B26 | 3.3V | RX data bit 0 |
| `rgmii_rxd[1]` | C26 | 3.3V | RX data bit 1 |
| `rgmii_rxd[2]` | D26 | 3.3V | RX data bit 2 |
| `rgmii_rxd[3]` | E26 | 3.3V | RX data bit 3 |
| `rgmii_rx_ctl` | C22 | 3.3V | RX control |
| `rgmii_rxc` | C23 | 3.3V | RX clock (từ PHY) |
| `phy_rst_n` | E17 | 3.3V | Reset PHY |
| `phy_clk` | E18 | 3.3V | Clock ref cho PHY |
| `led` | L20 | 3.3V | Heartbeat LED |

---

## 12. Trạng thái dự án (Project Status)

| Hạng mục | Trạng thái |
|---|---|
| HDL Design | Hoàn thành |
| Synthesis | Hoàn thành (`impl/gwsynthesis/udp_rgmii_send.vg`) |
| Place & Route | Hoàn thành (`impl/pnr/udp_rgmii_send.bin`) |
| Timing Closure | Cảnh báo "FMAX not satisfied" (xem ghi chú) |
| Loopback Test | Thành công (`fpga_resend_test_final.jpg`) |
| Throughput đo được | ~900 Mbps |
| Python Tools | Hoàn thành và test được |

### Ghi chú timing

> Công cụ P&R báo cáo "FMAX not satisfied" nhưng hệ thống vẫn hoạt động ở tốc độ 1000M thực tế. Wireshark có thể phân tích gói nhưng sẽ bị chậm do lưu lượng cao (~900 Mbps). Khuyến nghị: bật port listener trên PC trước khi kiểm tra.

### Các file test kết quả

| File | Mô tả |
|---|---|
| `nhan_filetho_python/test_small.jpg` | Ảnh test nhỏ (input) |
| `nhan_filetho_python/test_anh_640x480.jpg` | Ảnh test 640×480 (input) |
| `nhan_filetho_python/fpga_resend_test.jpg` | Kết quả loopback test |
| `nhan_filetho_python/fpga_resend_test_final.jpg` | Kết quả test cuối cùng |
| `nhan_filetho_python/fpga_return.jpg` | JPEG nhận từ FPGA (tự ghi đè khi chạy) |

---

## 13. Thông số kỹ thuật tóm tắt

| Thông số | Giá trị |
|---|---|
| FPGA Device | GW5AST-138B (TangMega-138K PRO) |
| System Clock | 50 MHz → 125 MHz (PLL ×30, /6, /2) |
| PHY Interface | RGMII 1000BASE-T |
| Ethernet Speed | 1 Gbps |
| Throughput thực tế | ~900 Mbps |
| Frame Buffer | 64 KB BSRAM |
| RX FIFO | 2 KB (2048 × 32-bit) |
| Max JPEG Size | 65,536 bytes (64 KB) |
| Error Correction | Byte ×5, Majority vote 3/5 |
| Packet Redundancy | ×10 per packet |
| UDP Payload Max | 1,472 bytes |
| JPEG Data/Packet | 1,461 bytes |
| App Header | 11 bytes (frame_id, pkt_id, offset, len, last) |
| CRC | CRC32 IEEE 802.3 |
| HDL Standard | SystemVerilog 2017 |
| EDA | Gowin EDA |
| Python Version | 3.8+ |

---

*Tài liệu được tạo tự động từ phân tích mã nguồn — 2026-06-10*

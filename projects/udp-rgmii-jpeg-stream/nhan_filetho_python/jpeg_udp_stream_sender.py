import argparse
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
try:
    sys.stdout.reconfigure(line_buffering=True)
except Exception:
    pass

MAGIC = 0xA55A
FPGA_IP = "192.168.3.2"
FPGA_PORT = 32768
PC_IP = "192.168.3.3"
FPGA_MAC = "11-45-14-19-19-81"

UDP_PAYLOAD_MAX = 1472
HEADER_FMT = "!HIHIIBH"
HEADER_SIZE = struct.calcsize(HEADER_FMT)
BYTE_REPEAT_DEFAULT = 5
PACKET_REPEAT_DEFAULT = 10

# The current FPGA frame RAM is 64 KiB addressed by 16-bit byte addresses.
FPGA_FRAME_RAM_BYTES = 65536


def is_jpeg(data: bytes) -> bool:
    return len(data) >= 4 and data[:2] == b"\xff\xd8" and data[-2:] == b"\xff\xd9"


def default_jpeg_path() -> Path:
    small = SCRIPT_DIR / "test_small.jpg"
    if small.exists():
        return small
    return SCRIPT_DIR / "test_anh_640x480.jpg"


def parse_args():
    parser = argparse.ArgumentParser(
        description="Send one JPEG repeatedly to FPGA over UDP."
    )
    parser.add_argument(
        "jpeg",
        nargs="?",
        default=str(default_jpeg_path()),
        help="JPEG file path. Default: test_small.jpg beside this script.",
    )
    parser.add_argument("--dst-ip", default=FPGA_IP, help="FPGA IP address")
    parser.add_argument("--dst-port", type=int, default=FPGA_PORT, help="FPGA UDP port")
    parser.add_argument(
        "--src-ip",
        default=PC_IP,
        help="PC Ethernet IP to bind. Default: 192.168.3.3.",
    )
    parser.add_argument(
        "--fps",
        type=float,
        default=1.0,
        help="Frame repeat rate. Use 0 for no frame delay.",
    )
    parser.add_argument(
        "--packet-gap",
        type=float,
        default=0.001,
        help="Delay between UDP packets in seconds.",
    )
    parser.add_argument("--start-frame-id", type=int, default=0)
    parser.add_argument(
        "--count",
        type=int,
        default=0,
        help="Number of frames to send. 0 means send forever.",
    )
    parser.add_argument(
        "--allow-large",
        action="store_true",
        help="Allow JPEG files larger than the current 64 KiB FPGA frame RAM.",
    )
    parser.add_argument(
        "--skip-arp-check",
        action="store_true",
        help="Send even if the Windows ARP table does not contain the FPGA MAC.",
    )
    parser.add_argument(
        "--byte-repeat",
        type=int,
        default=BYTE_REPEAT_DEFAULT,
        help="Repeat each JPEG byte this many times on the wire. Must match FPGA BYTE_REPEAT.",
    )
    parser.add_argument(
        "--packet-repeat",
        type=int,
        default=PACKET_REPEAT_DEFAULT,
        help="Send each UDP chunk this many times so a skipped RX packet does not leave a hole in RAM.",
    )
    return parser.parse_args()


def build_packet(
    frame_id: int,
    pkt_id: int,
    frame_len: int,
    offset: int,
    payload: bytes,
    byte_repeat: int,
):
    last_pkt = 1 if offset + len(payload) >= frame_len else 0
    encoded_payload = bytes(
        repeated for value in payload for repeated in [value] * byte_repeat
    )
    header = struct.pack(
        HEADER_FMT,
        MAGIC,
        frame_id & 0xFFFFFFFF,
        pkt_id & 0xFFFF,
        frame_len & 0xFFFFFFFF,
        offset & 0xFFFFFFFF,
        last_pkt,
        len(payload) & 0xFFFF,
    )
    encoded_header = header[:2] + bytes(
        repeated for value in header[2:] for repeated in [value] * byte_repeat
    )
    return encoded_header + encoded_payload, last_pkt


def arp_has_fpga_entry(dst_ip: str, expected_mac: str) -> bool:
    try:
        result = subprocess.run(
            ["arp", "-a"],
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
        )
    except Exception:
        return False

    expected_mac = expected_mac.lower()
    for line in result.stdout.lower().splitlines():
        if dst_ip in line and expected_mac in line:
            return True
    return False


def main():
    args = parse_args()
    jpeg_path = Path(args.jpeg).expanduser().resolve()

    if not jpeg_path.exists():
        raise SystemExit(f"JPEG file not found: {jpeg_path}")

    data = jpeg_path.read_bytes()
    if not is_jpeg(data):
        raise SystemExit(
            f"Not a valid JPEG marker stream: head={data[:2].hex()} tail={data[-2:].hex()}"
        )

    if args.byte_repeat < 1 or args.byte_repeat > 15:
        raise SystemExit("--byte-repeat must be in range 1..15.")

    if args.packet_repeat < 1 or args.packet_repeat > 15:
        raise SystemExit("--packet-repeat must be in range 1..15.")

    frame_len = len(data)
    if frame_len > FPGA_FRAME_RAM_BYTES and not args.allow_large:
        raise SystemExit(
            f"JPEG too large for current FPGA RAM: {frame_len} bytes > {FPGA_FRAME_RAM_BYTES} bytes.\n"
            f"Use a smaller JPEG, or pass --allow-large only after increasing FPGA RAM."
        )

    if not args.skip_arp_check and not arp_has_fpga_entry(args.dst_ip, FPGA_MAC):
        raise SystemExit(
            f"Missing static ARP entry for FPGA {args.dst_ip} -> {FPGA_MAC}.\n"
            "Without this, Windows only sends ARP requests and no UDP packet appears in Wireshark.\n\n"
            "Open CMD or PowerShell as Administrator, then run:\n"
            f'  netsh interface ipv4 delete neighbors "Ethernet" {args.dst_ip}\n'
            f'  netsh interface ipv4 add neighbors "Ethernet" {args.dst_ip} {FPGA_MAC}\n\n'
            "Then verify:\n"
            "  arp -a\n\n"
            "If you really want to send anyway, add: --skip-arp-check"
        )

    encoded_header_size = 2 + (HEADER_SIZE - 2) * args.byte_repeat
    jpeg_payload_max = (UDP_PAYLOAD_MAX - encoded_header_size) // args.byte_repeat
    if jpeg_payload_max <= 0:
        raise SystemExit("byte repeat setting leaves no room for JPEG payload.")

    packets_per_frame = (frame_len + jpeg_payload_max - 1) // jpeg_payload_max
    frame_period = 0.0 if args.fps <= 0 else 1.0 / args.fps

    dst = (args.dst_ip, args.dst_port)
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        if args.src_ip:
            sock.bind((args.src_ip, 0))
        sock.connect(dst)
    except OSError as exc:
        sock.close()
        raise SystemExit(
            f"Cannot open UDP sender socket: {exc}\n"
            f"Check that your Ethernet adapter IP is {args.src_ip}."
        ) from None

    frame_id = args.start_frame_id & 0xFFFFFFFF
    sent_frames = 0

    local_ip, local_port = sock.getsockname()
    print(f"JPEG file          : {jpeg_path}")
    print(f"JPEG length        : {frame_len} bytes")
    print(f"UDP app header     : {HEADER_SIZE} logical bytes, {encoded_header_size} encoded bytes")
    print(f"Byte repeat        : {args.byte_repeat}x")
    print(f"Packet repeat      : {args.packet_repeat}x")
    print(f"JPEG bytes/packet  : {jpeg_payload_max} bytes")
    print(f"Packets/frame      : {packets_per_frame} logical, {packets_per_frame * args.packet_repeat} UDP datagrams")
    print(f"Destination        : {args.dst_ip}:{args.dst_port}")
    print(f"Local UDP socket   : {local_ip}:{local_port}")
    print(f"FPGA static ARP    : {args.dst_ip} -> {FPGA_MAC}")
    print("Press Ctrl+C to stop.\n")

    try:
        while args.count == 0 or sent_frames < args.count:
            t0 = time.perf_counter()

            pkt_id = 0
            for offset in range(0, frame_len, jpeg_payload_max):
                payload = data[offset : offset + jpeg_payload_max]
                packet, _ = build_packet(
                    frame_id,
                    pkt_id,
                    frame_len,
                    offset,
                    payload,
                    args.byte_repeat,
                )
                for repeat_idx in range(args.packet_repeat):
                    try:
                        sock.send(packet)
                    except OSError as exc:
                        raise SystemExit(
                            f"UDP send failed at frame_id={frame_id}, pkt_id={pkt_id}, repeat={repeat_idx}: {exc}"
                        ) from None

                    if sent_frames == 0 and pkt_id == 0 and repeat_idx == 0:
                        print(
                            f"first packet sent   : bytes={len(packet)} "
                            f"magic=0x{MAGIC:04X} frame_id={frame_id} pkt_id=0 "
                            f"payload={len(payload)}"
                        )

                    if args.packet_gap > 0:
                        time.sleep(args.packet_gap)

                pkt_id += 1

            print(
                f"sent frame_id={frame_id} packets={pkt_id} "
                f"udp_datagrams={pkt_id * args.packet_repeat} len={frame_len}"
            )
            frame_id = (frame_id + 1) & 0xFFFFFFFF
            sent_frames += 1

            elapsed = time.perf_counter() - t0
            if frame_period > elapsed:
                time.sleep(frame_period - elapsed)

    except KeyboardInterrupt:
        print("\nstopped")
    finally:
        sock.close()


if __name__ == "__main__":
    main()

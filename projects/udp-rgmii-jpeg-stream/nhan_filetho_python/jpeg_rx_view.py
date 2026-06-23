import argparse
import io
import socket
import struct
import sys
import time
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
try:
    sys.stdout.reconfigure(line_buffering=True)
except Exception:
    pass

UDP_PORT = 32768
UDP_PAYLOAD_SIZE = 1472

# FPGA TX custom header:
# byte 0..3 = frame_id, byte 4..5 = pkt_id, byte 6..9 = frame_len, byte 10 = last_pkt.
HEADER_FMT = "!IHIB"
HEADER_SIZE = struct.calcsize(HEADER_FMT)
JPEG_PAYLOAD_PER_PACKET = UDP_PAYLOAD_SIZE - HEADER_SIZE


class Cv2Viewer:
    def __init__(self, window_name):
        import cv2
        import numpy as np

        self.cv2 = cv2
        self.np = np
        self.window_name = window_name

    def show(self, jpeg_bytes: bytes) -> bool:
        image_array = self.np.frombuffer(jpeg_bytes, dtype=self.np.uint8)
        frame = self.cv2.imdecode(image_array, self.cv2.IMREAD_COLOR)
        if frame is None:
            raise ValueError("cv2.imdecode failed")
        self.cv2.imshow(self.window_name, frame)
        return (self.cv2.waitKey(1) & 0xFF) != ord("q")

    def pump(self) -> bool:
        return (self.cv2.waitKey(1) & 0xFF) != ord("q")

    def close(self):
        self.cv2.destroyAllWindows()


class PillowViewer:
    def __init__(self, window_name):
        from PIL import Image, ImageTk
        import tkinter as tk

        self.Image = Image
        self.ImageTk = ImageTk
        self.root = tk.Tk()
        self.root.title(window_name)
        self.label = tk.Label(self.root)
        self.label.pack()
        self.tk_image = None

    def show(self, jpeg_bytes: bytes) -> bool:
        image = self.Image.open(io.BytesIO(jpeg_bytes)).convert("RGB")
        self.tk_image = self.ImageTk.PhotoImage(image)
        self.label.configure(image=self.tk_image)
        self.root.update_idletasks()
        self.root.update()
        return True

    def pump(self) -> bool:
        self.root.update_idletasks()
        self.root.update()
        return True

    def close(self):
        try:
            self.root.destroy()
        except Exception:
            pass


def choose_viewer(window_name: str, disabled: bool):
    if disabled:
        return None

    try:
        return Cv2Viewer(window_name)
    except Exception:
        pass

    try:
        return PillowViewer(window_name)
    except Exception:
        return None


def is_valid_jpeg(data: bytes) -> bool:
    return len(data) >= 4 and data[:2] == b"\xff\xd8" and data[-2:] == b"\xff\xd9"


def parse_args():
    parser = argparse.ArgumentParser(
        description="Receive JPEG frames sent back by FPGA over UDP."
    )
    parser.add_argument("--bind-ip", default="0.0.0.0", help="Local bind IP")
    parser.add_argument("--port", type=int, default=UDP_PORT, help="UDP listen port")
    parser.add_argument(
        "--output",
        default=str(SCRIPT_DIR / "fpga_return.jpg"),
        help="Output JPEG path",
    )
    parser.add_argument("--window", default="FPGA JPEG RX", help="Display window title")
    parser.add_argument("--no-view", action="store_true", help="Save only, do not display")
    parser.add_argument(
        "--strict-size",
        action="store_true",
        help="Drop packets that are not exactly 1472 bytes.",
    )
    parser.add_argument(
        "--verbose",
        action="store_true",
        help="Print every UDP packet received from FPGA for debugging.",
    )
    return parser.parse_args()


def try_rebuild(frame_state):
    last_pkt_id = frame_state["last_pkt_id"]
    if last_pkt_id is None:
        return None

    expected_count = last_pkt_id + 1
    if len(frame_state["packets"]) < expected_count:
        return None

    for pkt_id in range(expected_count):
        if pkt_id not in frame_state["packets"]:
            return None

    frame_bytes = b"".join(frame_state["packets"][pkt_id] for pkt_id in range(expected_count))
    return frame_bytes[: frame_state["frame_len"]]


def main():
    args = parse_args()
    output_path = Path(args.output).expanduser().resolve()
    output_path.parent.mkdir(parents=True, exist_ok=True)

    viewer = choose_viewer(args.window, args.no_view)

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        sock.bind((args.bind_ip, args.port))
    except OSError as exc:
        if getattr(exc, "winerror", None) == 10048:
            raise SystemExit(
                f"UDP port {args.port} is already in use.\n"
                "Close the old receiver terminal, or run this PowerShell command to find it:\n"
                f"  Get-NetUDPEndpoint -LocalPort {args.port} | Select LocalAddress,LocalPort,OwningProcess\n"
                "Then stop the old python process before running receiver again."
            ) from None
        raise
    sock.settimeout(0.2)

    frames = {}
    good_frames = 0
    bad_packets = 0
    last_heartbeat = time.monotonic()

    print(f"Listening          : {args.bind_ip}:{args.port}")
    print(f"Output             : {output_path}")
    print(f"Expected UDP size  : {UDP_PAYLOAD_SIZE} bytes")
    print(f"Header size        : {HEADER_SIZE} bytes")
    print(f"Payload per packet : {JPEG_PAYLOAD_PER_PACKET} bytes")
    print("Press Ctrl+C or q in the image window to stop.\n")

    try:
        while True:
            try:
                packet, addr = sock.recvfrom(4096)
            except socket.timeout:
                now = time.monotonic()
                if now - last_heartbeat >= 3.0:
                    print("waiting for FPGA UDP packets...")
                    last_heartbeat = now

                if viewer is not None:
                    try:
                        if not viewer.pump() and good_frames > 0:
                            break
                    except Exception:
                        # Keep receiving even if the display backend closes before data arrives.
                        viewer = None
                continue

            if len(packet) < HEADER_SIZE:
                bad_packets += 1
                continue

            if args.strict_size and len(packet) != UDP_PAYLOAD_SIZE:
                bad_packets += 1
                if args.verbose:
                    print(f"drop packet from={addr[0]} len={len(packet)} expected={UDP_PAYLOAD_SIZE}")
                continue

            frame_id, pkt_id, frame_len, last_pkt = struct.unpack(
                HEADER_FMT, packet[:HEADER_SIZE]
            )
            payload = packet[HEADER_SIZE:]
            last_heartbeat = time.monotonic()

            if args.verbose:
                print(
                    f"rx packet from={addr[0]}:{addr[1]} len={len(packet)} "
                    f"frame_id={frame_id} pkt_id={pkt_id} frame_len={frame_len} "
                    f"last={last_pkt} payload={len(payload)}"
                )

            if frame_len == 0 or frame_len > 0xFFFF:
                bad_packets += 1
                if args.verbose:
                    print(f"drop bad frame_len={frame_len}")
                continue

            frame_state = frames.setdefault(
                frame_id,
                {
                    "frame_len": frame_len,
                    "packets": {},
                    "last_pkt_id": None,
                    "source": addr,
                },
            )

            if frame_state["frame_len"] != frame_len:
                frames[frame_id] = {
                    "frame_len": frame_len,
                    "packets": {},
                    "last_pkt_id": None,
                    "source": addr,
                }
                frame_state = frames[frame_id]

            frame_state["packets"][pkt_id] = payload
            if last_pkt == 1:
                frame_state["last_pkt_id"] = pkt_id

            frame_bytes = try_rebuild(frame_state)
            if frame_bytes is None:
                continue

            if not is_valid_jpeg(frame_bytes):
                print(
                    f"bad JPEG frame_id={frame_id} packets={frame_state['last_pkt_id'] + 1} "
                    f"len={len(frame_bytes)} head={frame_bytes[:2].hex()} tail={frame_bytes[-2:].hex()}"
                )
                del frames[frame_id]
                continue

            output_path.write_bytes(frame_bytes)
            good_frames += 1

            print(
                f"OK frame_id={frame_id} packets={frame_state['last_pkt_id'] + 1} "
                f"len={len(frame_bytes)} from={addr[0]} saved={output_path.name}"
            )

            if viewer is not None:
                try:
                    if not viewer.show(frame_bytes):
                        break
                except Exception as exc:
                    print(f"viewer failed, continue save-only: {exc}")
                    viewer = None

            for old_id in list(frames.keys()):
                if old_id <= frame_id:
                    del frames[old_id]

    except KeyboardInterrupt:
        pass
    finally:
        sock.close()
        if viewer is not None:
            viewer.close()
        print(f"\nreceived good frames={good_frames}, bad packets={bad_packets}")


if __name__ == "__main__":
    main()

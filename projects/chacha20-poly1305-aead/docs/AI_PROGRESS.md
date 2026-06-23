# Nhật ký tiến độ AI

## Mục tiêu
- Thêm demo round-trip ChaCha20-Poly1305 trên ModelSim/QuestaSim: plaintext -> encrypt -> ciphertext/tag -> decrypt/verify -> plaintext khôi phục.
- Giữ các module gốc làm tham chiếu/instance, chỉ thêm file mới khi có thể.
- Cập nhật file này liên tục để AI/model khác có thể tiếp quản nếu cần.

## Đã làm
- Xác nhận workspace chính hiện tại sau khi đổi tên/chuyển thư mục: `C:\Users\ADMIN\OneDrive\Desktop\KLTN`; project chính nằm trong `C:\Users\ADMIN\OneDrive\Desktop\KLTN\KLTN`.
- Đọc prompt yêu cầu từ file đính kèm.
- Tìm thấy source Verilog trong `ChaCha20_Poly1350/src`.
- Ghi nhận `git` không có trong PATH, nên không thể dùng `git status` để kiểm tra thay đổi.
- Đọc `tb_aead_top.v`, `aead_top.v`, `poly1305_core.v`, `chacha20_core.v`.
- Xác định testbench encrypt hiện tại tự điều phối ChaCha20/Poly1305 và dùng công thức đổi byte `cc_keystream[(15 - i/4)*32 + (i%4)*8 +: 8]`.
- Tạo `ChaCha20_Poly1350/src/aead_decrypt_top.v`.
- Tạo `ChaCha20_Poly1350/src/tb_aead_roundtrip.v`.
- Tạo `ChaCha20_Poly1350/src/run_roundtrip.do`.
- Cập nhật `run_roundtrip.do` để compile cả `aead_top.v` cùng các module cũ và file mới.
- Kiểm tra PATH: không tìm thấy `iverilog`, `verilator`, `vlog`, `vsim`, nên chưa chạy được compile/mô phỏng thật từ terminal này.
- Trace tay luồng chính:
  - Encrypt sinh Poly key bằng ChaCha20 counter=0, sinh ciphertext bằng counter=1 và 2.
  - Poly1305 encrypt/decrypt cùng nạp AAD 12 byte + pad, ciphertext 114 byte thành 8 block 16 byte, rồi length block `{64'd114, 64'd12}`.
  - Decrypt so sánh tag trước; nếu đúng mới chạy ChaCha20 counter=1 và 2 để khôi phục 64 + 50 byte plaintext.
  - Test âm tính lật 1 bit tag và kỳ vọng `tag_valid=0`, `auth_failed=1`, `plaintext_valid=0`.
- Rà lại tiêu chí đối chiếu RTL AEAD: round-trip plaintext khớp là cần thiết nhưng chưa đủ, vì encrypt/decrypt có thể cùng sai theo một cách giống nhau.
- Cập nhật `tb_aead_roundtrip.v` để có golden ciphertext/tag theo RFC 8439 section 2.8.2 và so sánh output encrypt với RFC trước khi chạy decrypt.
- Cập nhật `run_roundtrip.do` để đưa `ciphertext_expected_bus` và `tag_expected_bus` lên Wave cạnh output RTL.

## Đang làm
- Hoàn tất phần bàn giao và hướng dẫn chạy ModelSim.

## Sẽ làm tiếp
- Trên máy có ModelSim/QuestaSim: mở simulator, `cd` vào `ChaCha20_Poly1350/src`, chạy `do run_roundtrip.do`.
- Nếu ModelSim báo lỗi compile/runtime, dùng nhật ký này và console log để sửa tiếp.

## Ghi chú kỹ thuật ban đầu
- Prompt yêu cầu Wave GUI, có nhóm signal rõ ràng và `run -all`.
- Prompt ưu tiên không sửa các module gốc đang hoạt động đúng, trừ khi phát hiện sai rõ ràng với RFC vector.
- Sẽ giới hạn module decrypt ở vector demo RFC 8439: AAD 12 byte, ciphertext/plaintext 114 byte. Giới hạn này phù hợp prompt và giảm rủi ro off-by-one.
- `aead_decrypt_top.v` xác thực tag trước rồi mới giải mã; khi tag sai, `auth_failed=1`, `plaintext_valid=0`, `plaintext_out=0`.
- Không có khái niệm "output key" trong AEAD để so với "input key". Key là secret input dùng chung cho encrypt/decrypt; tiêu chí đúng chuẩn là ciphertext/tag khớp golden vector RFC, tag verify đúng, plaintext recovered khớp plaintext gốc.

## File đã tạo/sửa
- Tạo mới: `ChaCha20_Poly1350/src/aead_decrypt_top.v`
- Tạo mới: `ChaCha20_Poly1350/src/tb_aead_roundtrip.v`
- Tạo mới: `ChaCha20_Poly1350/src/run_roundtrip.do`
- Tạo mới/cập nhật: `AI_PROGRESS.md`

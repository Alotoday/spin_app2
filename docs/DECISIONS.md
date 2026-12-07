# Quyết định dự án

> Sổ ghi quyết định của Product Owner (Thuận), được chốt qua thảo luận trong Claude chat. Claude Code local đọc file này để biết hướng đi hiện tại. Khi một quyết định ở đây mâu thuẫn với `CLAUDE.md` hoặc tài liệu cũ, **quyết định mới nhất ở đây được ưu tiên**. Quyết định mới thêm lên đầu, có ghi ngày.

## 2026-12-07

### 1. Giữ API cấu hình dùng chung + trang Admin ("AdHub")

- Một API + admin panel quản lý **nhiều app**, theo từng app và từng nền tảng (Android/iOS).
- Bật/tắt quảng cáo: toàn app, theo định dạng (rewarded, interstitial, banner, app open, native), theo từng ad unit.
- Giới hạn tần suất (frequency cap), quản lý phiên bản (cập nhật tuỳ chọn / bắt buộc, min version), xem trước và rollback cấu hình.
- Bản thiết kế nháp: https://claude.ai/artifact/JDePxYHWcXrY9XCcNfhLjb (còn 5 câu hỏi mở, chưa trả lời).

### 2. App luôn nhúng sẵn Ad Unit ID thật làm dự phòng

- Mỗi app **luôn nhúng Ad Unit ID AdMob thật** trong code làm fallback.
- Server lỗi, không phản hồi hoặc trả `ads.units` rỗng **không bao giờ được làm tắt quảng cáo**; chỉ lệnh tắt tường minh từ admin mới tắt.
- Thay thế quy tắc cũ trong `CLAUDE.md` "Không hardcode Ad Unit ID production làm fallback".
- LuckyRound có thể phát hành ngay khi đã nhúng ID thật, **không cần chờ AdHub**.

### 3. Google Play trước, App Store sau — tuân thủ chính sách cả hai store

- Không đóng khung kiểu cờ bạc/may rủi ăn tiền; điểm **không đổi được ra tiền** hay vật phẩm có giá trị.
- Quảng cáo thưởng phải do người dùng chủ động bấm xem.
- Consent: UMP (GDPR) + luật quyền riêng tư các bang Mỹ; iOS cần ATT.
- Có privacy policy, `app-ads.txt` trên website nhà phát triển, độ tuổi 12+.

### 4. Thị trường Mỹ + Việt Nam, mục tiêu tối đa doanh thu quảng cáo

- Rewarded là nguồn chính; interstitial tại điểm dừng tự nhiên, có giới hạn tần suất; adaptive banner; app open; AdMob mediation; tuỳ chọn IAP "gỡ quảng cáo".
- **Bỏ chính sách 1 rewarded/phiên**, thay bằng cho xem nhiều lần có giới hạn (cap) — thay thế ghi chú "one-load/one-show là chính sách có chủ đích" trong `CLAUDE.md`.

### 5. Có thể đổi chủ đề app — CHƯA chốt

- Ứng viên: "vòng quay quyết định" nhiều chủ đề (ăn gì, xem gì, chơi gì, truth-or-dare...).
- Chủ đề, tên mới và package mới **chưa quyết định**.
- Package name phải chốt **trước lần upload Play đầu tiên** (không đổi được sau đó). Chỉ đổi tên repo sau khi chọn xong tên.

### 6. Quy trình làm việc

- Claude chat (project "huongnguyenads"): thảo luận, chốt quyết định, viết tài liệu này và prompt.
- Claude Code local: toàn bộ việc triển khai code/thiết kế.

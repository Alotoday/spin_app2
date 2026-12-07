# Quyết định dự án

> Sổ ghi quyết định của Product Owner (Thuận), được chốt qua thảo luận trong Claude chat. Claude Code local đọc file này để biết hướng đi hiện tại. Khi một quyết định ở đây mâu thuẫn với `CLAUDE.md` hoặc tài liệu cũ, **quyết định mới nhất ở đây được ưu tiên**. Quyết định mới thêm lên đầu, có ghi ngày.

## 2026-12-07 (bổ sung, chốt đặc tả)

> Các mục dưới đây **thay thế** mục 1, 4, 5 của phần 2026-12-07 bên dưới ở chỗ mâu thuẫn. Đặc tả chi tiết: `docs/SPEC-APP.md`, `docs/SPEC-ADHUB.md`, `docs/PRIVACY-POLICY-DRAFT.md`.

### 7. Chủ đề app: vòng quay quyết định nhiều chủ đề — ĐÃ CHỐT
- Giữ tên **LuckyRound** và package **`com.alotoday.luckyround`**.
- **App đã có trên Google Play** → bản làm lại phát hành như **bản cập nhật** (tăng `versionCode`, cùng upload key, chuyển dữ liệu người dùng cũ, staged rollout). Không cần closed test 12 người × 14 ngày.
- 8 màn + 4 hộp thoại; 5 chủ đề có sẵn (Ăn gì, Xem gì, Chơi gì, Thật hay Thách, Có/Không), nội dung khác nhau theo ngôn ngữ (VI gần gũi Việt Nam, EN kiểu Mỹ); 4 chế độ quay (Bình thường, Loại trừ, Chọn nhiều, Chia đội).
- Một màn quay dùng chung thay 4 màn trùng lặp; bỏ `liquid_glass`; thiết kế phẳng nhiều màu, bottom nav Trang chủ / Lịch sử / Cài đặt.

### 8. Quảng cáo: chỉ Rewarded + Interstitial
- **Không banner, không native, không IAP gỡ quảng cáo** (thay mục 4). App Open có code nhưng mặc định tắt.
- Mặc định (đổi được từ xa): interstitial mỗi 3 lượt quay, cách nhau ≥ 60s, ≤ 10/ngày, không trong 60s đầu phiên và không trong ngày cài đặt; rewarded +3 điểm, ≤ 20/ngày; quay tốn 1 điểm; 5 điểm miễn phí/ngày.
- Hết điểm và hết lượt rewarded → vẫn cho quay (có interstitial theo cap). Người dùng không bao giờ bị kẹt.
- 5 vòng quay tự tạo miễn phí, mỗi chỗ thêm mở bằng 1 rewarded. Một số skin mở bằng rewarded.
- Chia sẻ: chỉ ảnh kết quả có logo + link store.

### 9. AdHub: PHP + MySQL trên shared hosting, một admin, dùng lại được cho nhiều dự án
- AdHub **trung lập với app**: chỉ có quảng cáo, phiên bản, bảo trì, key-value tự do, thống kê chung, privacy policy, app-ads.txt.
- **Không hardcode domain**: domain/base URL, DB, admin nằm trong `config.php`; có trình cài đặt và hướng dẫn cài lên hosting mới. Mặc định dùng `api.huongnguyenads.com`.
- App: base URL API cấu hình được (`--dart-define=API_BASE_URL`, mặc định `https://api.huongnguyenads.com`), nằm ở một chỗ duy nhất.
- Cấu hình xuất bản ra **file JSON tĩnh** (công khai), có nháp → xem trước → xuất bản → lịch sử/rollback. Sự kiện thống kê có rate limit chống spam.
- Remote chỉ được **ghi đè** ad unit ID khi cùng publisher ID; lỗi/thiếu cấu hình luôn rơi về ID nhúng.

### 10. Thứ tự làm
- App trước (chạy bằng cấu hình nhúng), AdHub sau. Cấu hình/telemetry trong app phải chạy êm khi server chưa có.

### Câu hỏi còn mở 2026-12-07 (Claude Code dùng giá trị đề xuất cho tới khi PO trả lời)

| # | Câu hỏi | Đề xuất |
|---|---|---|
| Q1 | Bản đang chạy trên Play là version nào, đang lấy cấu hình từ Firebase hay `POST /api/v1/config`? Bản cũ có lưu vòng quay tự tạo không? | Giữ `/api/v1/config` sống tới khi đa số đã cập nhật; chuyển điểm/ngôn ngữ/giao diện |
| Q2 | Điểm cho bản cài mới (`initial_points`)? | 10 |
| Q3 | Quay chủ đề có sẵn có tốn điểm như vòng tự tạo? | Có, mọi vòng như nhau |
| Q4 | Skin mở bằng rewarded là vĩnh viễn hay 24 giờ? | Vĩnh viễn |
| Q5 | Thống kê ẩn danh gửi cho mọi người dùng hay chỉ người đã đồng ý consent? | Gửi cho mọi người (mã ngẫu nhiên, không dùng cho quảng cáo), khai báo rõ trong privacy policy và Data safety |
| Q6 | "Website nhà phát triển" trên Play Console là gì? `app-ads.txt` phải nằm ở gốc domain đó | Đặt website là `https://huongnguyenads.com` và đặt `app-ads.txt` ở gốc domain đó |
| Q7 | Tên nhà phát triển và email liên hệ ghi trong privacy policy? | Lấy đúng tên + email hiển thị trên Play Console |
| Q8 | AdHub để repo riêng? | Repo riêng `Alotoday/adhub` (private) |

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

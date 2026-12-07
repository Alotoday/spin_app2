<!-- ai-team-framework: feature backlog — cap nhat lai 2026-12-07 theo source hien tai (HEAD f43bf70) -->
# Feature Backlog — Tính năng làm dở / chưa kết nối

- **Cập nhật lần cuối:** 2026-12-07, đối chiếu source `production` @ `f43bf70`. Bản gốc: Gate 1 (2026-07-28).
- Đây là các tính năng **có code một phần** hoặc **không truy cập được**, khác với bug — xem `backlog-bugs.md` cho lỗi.

## 1. `system_config` — chỉ còn là bước khởi tạo dữ liệu, không có màn hình

`lib/features/system_config/repositories/system_config_repository.dart` giờ chỉ `seedInitialUserData()` từ `AppDefaults` cho cài đặt mới (điểm 3, ngôn ngữ, theme). Không có UI. Đề xuất: coi đây là data layer, không phải tính năng dở — có thể đóng mục này nếu PO đồng ý.

## 2. `YesNoSpinWheelScreen` — code đầy đủ (395 dòng) nhưng không truy cập được

`lib/features/yesno/screen/yes_no_spin_screen.dart` — không có route nào trỏ tới. Là nơi duy nhất dùng `OCLiquidGlass*` (xem BUG-M12). Cần quyết định: (a) thêm nút trên Home, hoặc (b) loại bỏ cùng code liquid glass chết.

## 3. Kiếm điểm khi hết điểm — đã có luồng, nhưng bị giới hạn

Đã triển khai lại ở Gate 3: `PointScreen` + `ButtonAdsWidget(isReward: true)` → dialog xác nhận → xem Rewarded → +1 điểm trong `onUserEarnedReward`. Giới hạn hiện tại: chỉ 1 quảng cáo/phiên (D-06) và release chưa có ad unit (D-03) → trên thực tế người dùng hết điểm vẫn bị kẹt. Cần PO quyết định cơ chế lâu dài (nới giới hạn có cap/cooldown, điểm miễn phí theo ngày, ...).

## 4. Lưu tuỳ chỉnh vòng quay — không persist

`CustomizeScreen` sửa tên/màu mục, thay đổi chỉ sống trong State của màn quay hiện tại; thoát màn là mất. Không có key SharedPreferences nào cho danh sách mục. Cần xác nhận hành vi mong muốn.

## 5. Lưu thống kê spin — không persist

`_statistics`/`_totalSpins` ở film/food/activity reset mỗi lần mở lại màn hình; không có lưu trữ lịch sử.

## 6. Theme — chưa áp dụng động

`MyApp` cứng `themeMode: ThemeMode.system`; `USER_THEME` (giờ lấy từ `AppDefaults`/lựa chọn người dùng, không còn từ xa) chỉ dùng để chọn ảnh nền. Mỗi màn đọc `_themeCode` một lần lúc khởi tạo (BUG-N3).

## 7. Nền tảng iOS — chưa cấu hình

Thiếu cấu hình AdMob iOS (`GADApplicationIdentifier`, SKAdNetwork, ATT) — xem BUG-C2. Hoãn có chủ đích từ Gate 2. Khi đưa iOS vào phạm vi: cấu hình Info.plist, publisher iOS riêng (không dùng publisher Android làm fallback), chạy thử thiết bị thật.

## 8. AdMob Remote Config API — đã tích hợp phần lõi, còn phần mở rộng

**Đã làm (Gate 3):** `POST /api/v1/config` (config theo `app_code`/`platform`/`installation_id`), cache last-known-good, validate, `ads.units`, `ads.enabled`/`access.status`, `app_update` (off/none/optional/force).

**Chưa làm:**
- Áp dụng `cooldown_sec` / `daily_cap` / `session_cap` (đã parse, chưa dùng).
- Telemetry `POST /api/v1/events/batch` (đã khai báo endpoint, chưa gọi).
- Play Integrity (`integrity_token` cố ý không gửi).

## 9. (mới) Quảng cáo Rewarded bản release — chờ cấu hình server

Code sẵn sàng; thiếu Rewarded Ad Unit phía Admin/AdMob (D-03 trong `backlog-bugs.md`).

## Không tính vào backlog tính năng

home, film, food (nhạc), activity, customize, user_point, stats, app_update — hoàn chỉnh về chức năng chính; bug/rủi ro riêng ở `backlog-bugs.md`.

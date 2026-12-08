# Đặc tả app LuckyRound (bản làm lại "Vòng quay quyết định")

> Trạng thái: **bản đặc tả v1, chốt 2026-12-07**. Nguồn quyết định: `docs/DECISIONS.md`.
> Người đọc chính: Claude Code local (triển khai). Mục "Câu hỏi còn mở" cuối file liệt kê điểm chưa chốt; khi chưa có câu trả lời, dùng **giá trị đề xuất** ghi kèm.
> Hợp đồng JSON cấu hình từ xa nằm ở `docs/SPEC-ADHUB.md` mục 5.

## 1. Tổng quan

- Tên: **LuckyRound**, package **`com.alotoday.luckyround`** (giữ nguyên). Flutter, **Android trước**, iOS sau.
- App dùng lại package đã đăng ký trên Google Play → `versionCode` phải lớn hơn mọi bản đã từng upload, ký bằng đúng upload key hiện tại. Bản cũ và API cũ đã bỏ (PO xác nhận 2026-12-07): **không cần tương thích ngược** với `/api/v1/config`.
- Ý tưởng: **vòng quay quyết định nhiều chủ đề** — giúp người dùng chọn nhanh "ăn gì, xem gì, chơi gì...", tạo vòng quay riêng, nhiều chế độ quay.
- Thị trường: Mỹ + Việt Nam. Ngôn ngữ: `en`, `vi`. Độ tuổi: 12+.
- Doanh thu: chỉ **Rewarded + Interstitial** (App Open có code nhưng mặc định tắt). **Không banner, không native.**
- Offline-first: mọi tính năng chạy không cần mạng (trừ quảng cáo). Cấu hình từ xa chỉ để tinh chỉnh.

## 2. Thay đổi so với code hiện tại

- Bỏ 4 màn quay trùng lặp (`food`, `film`, `activity`, `yesno`, `customize`) → **một màn quay dùng chung** nhận dữ liệu vòng quay.
- Bỏ UI `liquid_glass` → thiết kế **phẳng, nhiều màu, vui tươi**, hỗ trợ sáng/tối.
- Điều hướng: **bottom nav 3 tab: Trang chủ / Lịch sử / Cài đặt**. Màn quay, tạo vòng quay, kiếm điểm là màn đẩy (push) lên trên.
- Giữ và tái sử dụng: `ConsentGateway` (UMP), `AdUnitResolver`, cache cấu hình, `installation_id`, `easy_localization`, `store_launcher`.
- Xoá hẳn client `POST /api/v1/config` và model schema v1 → thay bằng đọc JSON tĩnh schema v2 (mục 9). Không giữ code tương thích.

## 3. Danh sách màn hình

| # | Màn | Quảng cáo |
|---|---|---|
| 1 | Splash + consent | Không (App Open nếu bật từ xa) |
| 2 | Onboarding 3 trang + chọn ngôn ngữ | Không |
| 3 | Trang chủ | **Không** |
| 4 | Màn quay (dùng chung) | Interstitial sau lượt quay theo cap |
| 5 | Tạo / sửa vòng quay | Rewarded để mở khoá skin / thêm vòng quay |
| 6 | Lịch sử + thống kê đơn giản | Không |
| 7 | Kiếm điểm | Rewarded (người dùng bấm) |
| 8 | Cài đặt | Không |

Hộp thoại: **Hết điểm**, **Cập nhật app** (tuỳ chọn/bắt buộc), **Mở khoá skin**, **Xác nhận xoá**. Thêm màn **Bảo trì** (khi bật từ xa).

### 3.1 Splash + consent
- Hiện logo ≤ 2 giây trong khi: đọc dữ liệu local, đọc cache cấu hình, chạy **UMP consent** (form GDPR ở EEA/UK, US state regulations ở Mỹ). Chỉ gọi `MobileAds.initialize()` và tải quảng cáo **sau** khi `canRequestAds()` true.
- Tải cấu hình từ xa chạy nền, **không chặn** vào app (timeout 4 giây).
- Nếu cấu hình (cache hoặc mới) báo cập nhật bắt buộc → hộp thoại bắt buộc. Bảo trì → màn bảo trì.
- Lần đầu mở → Onboarding; ngược lại → Trang chủ.

### 3.2 Onboarding
- Trang 1: chọn ngôn ngữ (mặc định theo ngôn ngữ máy, `vi` nếu máy tiếng Việt, ngược lại `en`) + giới thiệu "Không biết chọn gì? Quay đi!".
- Trang 2: chủ đề có sẵn + tự tạo vòng quay.
- Trang 3: điểm (nhận miễn phí mỗi ngày, xem quảng cáo để có thêm) — ghi rõ **điểm chỉ dùng trong app, không có giá trị quy đổi**.
- Nút "Bỏ qua" và "Bắt đầu". Người dùng cũ cập nhật lên (mục 11) **không** thấy onboarding.

### 3.3 Trang chủ
- Thanh trên: tên app, **số điểm** + nút **"+"** (mở Kiếm điểm).
- Lưới **5 chủ đề có sẵn**: Ăn gì?, Xem gì?, Chơi gì?, Thật hay Thách, Có/Không. Mỗi ô có icon + màu riêng.
- Mục **"Vòng quay của tôi"**: danh sách ngang vòng quay tự tạo + ô "Tạo mới"; giữ lâu để sửa/nhân bản/xoá.
- Mục **"Gần đây"**: 5 vòng quay mở gần nhất.
- **FAB "+"**: tạo vòng quay mới.
- Banner nhỏ "Nhận 5 điểm miễn phí hôm nay" khi chưa nhận (không phải quảng cáo).

### 3.4 Màn quay (dùng chung)
Đầu vào: một `Wheel` (có sẵn hoặc tự tạo).
- Hiện vòng quay, tên, số điểm, nút **QUAY** to, chọn **chế độ** (chip): Bình thường, Loại trừ, Chọn nhiều, Chia đội.
- Nút sửa (với vòng quay có sẵn → "Lưu thành vòng quay của tôi" rồi sửa bản sao).
- Bấm QUAY: kiểm tra điểm (mục 6) → trừ điểm → quay (thời lượng theo cài đặt vòng quay, âm thanh tick, rung nhẹ khi dừng) → popup kết quả.
- Popup kết quả: hiệu ứng **confetti**, kết quả to; nút **Quay lại**, **Bỏ mục này** (chỉ chế độ Bình thường; bỏ tạm thời trong phiên), **Chia sẻ** (mục 3.4.2), **Đóng**.
- Sau khi đóng popup → bộ đếm interstitial (mục 7). Interstitial **chỉ hiện sau khi đóng popup**, không bao giờ giữa lúc quay.
- Ghi lịch sử mỗi lượt quay.

#### 3.4.1 Chế độ quay
- **Bình thường**: chọn 1 mục, xác suất theo trọng số.
- **Loại trừ**: mục trúng bị loại khỏi vòng; quay tới khi còn 1 → "Người/món cuối cùng". Mỗi lượt quay tốn điểm như thường. Nút "Làm lại" khôi phục danh sách.
- **Chọn nhiều**: chọn N (2 → số mục − 1) mục khác nhau trong 1 lượt (1 lần trừ điểm); hiệu ứng quay 1 lần rồi hiện danh sách.
- **Chia đội**: chọn số đội (2–6), chia ngẫu nhiên đều các mục; hiện thẻ từng đội (1 lần trừ điểm). Bỏ qua trọng số.
- Chế độ Có/Không chỉ có Bình thường.

#### 3.4.2 Chia sẻ
- Tạo **ảnh** (PNG, 1080×1350) gồm: tên vòng quay, kết quả, logo app, dòng "Get LuckyRound on Google Play" + link store (hoặc QR). Chia sẻ qua share sheet hệ thống (`share_plus`). Không chia sẻ text/link vòng quay.

### 3.5 Tạo / sửa vòng quay
- Tên (bắt buộc, ≤ 40 ký tự), danh sách mục (2–30 mục, mỗi mục ≤ 40 ký tự): thêm, sửa, xoá, kéo sắp xếp, nhập nhanh nhiều dòng.
- Mỗi mục: **màu** (tự gán theo bảng màu, đổi được) và **trọng số** 1–10 (mặc định 1; ẩn trong "Nâng cao").
- **Skin vòng quay**: 8 skin; 3 miễn phí, 5 khoá — mở bằng **1 rewarded / skin** (hộp thoại Mở khoá skin). Mở khoá **vĩnh viễn** (đã chốt).
- Âm thanh quay: bật/tắt + 3 kiểu tiếng.
- Thời lượng quay: 2–10 giây (mặc định 4).
- Nút **Lưu**, **Nhân bản**, **Xoá** (hộp thoại xác nhận).
- Giới hạn: **5 vòng quay tự tạo miễn phí**; tạo vòng thứ 6 trở đi → hộp thoại "Xem 1 quảng cáo để mở thêm 1 chỗ" (chỗ mở thêm là vĩnh viễn; xoá vòng quay không mất chỗ).

### 3.6 Lịch sử
- Danh sách lượt quay mới nhất trước: vòng quay, chế độ, kết quả, thời gian. Lọc theo vòng quay. Xoá từng mục / xoá tất cả.
- Thống kê đơn giản theo vòng quay đã chọn: số lượt quay, tần suất từng kết quả (thanh ngang).
- Giữ tối đa **500 bản ghi** (xoá cũ nhất khi vượt).

### 3.7 Kiếm điểm
- Thẻ **"Nhận miễn phí hôm nay"**: +`daily_free_points` (5), mỗi ngày lịch 1 lần (theo giờ máy).
- Thẻ **"Xem quảng cáo +3 điểm"**: hiện "Còn X/20 lượt hôm nay". Nút chỉ bật khi quảng cáo đã tải xong (hiện "Đang tải..." khi chưa). Cộng điểm **chỉ trong callback `onUserEarnedReward`**.
- Hết lượt rewarded → nút xám "Hết lượt hôm nay, quay lại ngày mai" + giải thích vẫn quay được khi hết điểm (mục 6).
- Dòng chú thích: "Điểm chỉ dùng để quay trong app, không quy đổi thành tiền hay quà."

### 3.8 Cài đặt
Ngôn ngữ (EN/VI), Giao diện (Theo hệ thống/Sáng/Tối), Âm thanh, Rung, **Tuỳ chọn quyền riêng tư** (mở lại form UMP, chỉ hiện khi `privacyOptionsRequirementStatus == required`), Chính sách quyền riêng tư (mở trình duyệt tới **trang có sẵn của PO**; URL đặt trong hằng `PRIVACY_POLICY_URL` ở `lib/config/app_config.dart`, link PO sẽ gửi sau — chưa có thì để TODO, chặn phát hành), Điều khoản (ẩn nếu PO không có trang), Đánh giá app (in-app review), Góp ý (mở email), Phiên bản (version name + build).

### 3.9 Hộp thoại
- **Hết điểm**: "Bạn đã hết điểm" + nút **Xem quảng cáo +3** (nếu còn lượt và đã tải) + **Nhận miễn phí hôm nay** (nếu chưa nhận) + **Đóng**. Khi đã hết lượt rewarded hôm nay: nút **"Quay tiếp"** (xem mục 6).
- **Cập nhật**: tuỳ chọn (Cập nhật / Để sau, nhắc lại sau 3 ngày) hoặc bắt buộc (chỉ nút Cập nhật, không đóng được, back không thoát). Hiện ghi chú theo ngôn ngữ.
- **Mở khoá skin**: xem trước skin + "Xem 1 quảng cáo để mở khoá vĩnh viễn".
- **Xác nhận xoá**: vòng quay / lịch sử.
- **Bảo trì**: toàn màn, thông điệp theo ngôn ngữ, nút "Thử lại".

## 4. Chủ đề có sẵn (nội dung theo ngôn ngữ)

- Nội dung chủ đề có sẵn **khác nhau theo ngôn ngữ app**: `vi` dùng món/phim/hoạt động gần gũi Việt Nam; `en` dùng nội dung kiểu Mỹ. Đổi ngôn ngữ → chủ đề có sẵn đổi theo (vòng quay tự tạo giữ nguyên).
- Lưu dạng asset JSON: `assets/themes/vi.json`, `assets/themes/en.json`; mỗi chủ đề 12–20 mục, có id cố định để lịch sử không vỡ.
- Ví dụ `vi`: Ăn gì? (Phở, Bún bò, Cơm tấm, Bánh mì, Lẩu, Gỏi cuốn, Bún chả, Hủ tiếu, Cơm gà, Mì Quảng, Bánh xèo, Pizza...). `en`: What to eat? (Pizza, Burger, Tacos, Sushi, Fried chicken, Salad, BBQ, Pasta, Ramen, Sandwich, Chinese takeout, Steak...).
- **Thật hay Thách**: 2 vòng con (Thật / Thách), nội dung **lành mạnh cho 12+** (không rượu bia, tình dục, nguy hiểm, bắt nạt).
- **Có/Không**: 2 mục cố định, có thể thêm "Có thể".
- Claude Code soạn đầy đủ nội dung; Product Owner duyệt trước khi phát hành.

## 5. Dữ liệu lưu cục bộ

Dùng `shared_preferences` cho giá trị đơn và **một file JSON** (hoặc `hive`/`sqflite` nếu Claude Code thấy cần) cho vòng quay + lịch sử.

```
Wheel { id (uuid), name, items: [ {id, label, color, weight} ], skinId, soundId, soundOn,
        spinDurationSec, isBuiltIn, builtInKey?, createdAt, updatedAt, lastOpenedAt }
SpinRecord { id, wheelId, wheelName, mode, results: [string], teams?: [[string]], at }
Economy { points, lastDailyClaimDate, rewardedTodayCount, rewardedCountDate }
AdCounters { firstOpenDate, interstitialToday, interstitialDate, lastInterstitialAt,
             actionsSinceInterstitial, appOpenToday, lastAppOpenAt }
Unlocks { skins: [skinId], extraWheelSlots: int }
Prefs { language, themeMode, soundOn, hapticsOn, onboardingDone, updateSnoozedUntil }
```
Mọi ngày dùng **ngày lịch theo giờ máy** (`yyyy-MM-dd`).

## 6. Kinh tế điểm

Giá trị mặc định (nhúng trong app, đổi được từ xa qua `settings`):

| Key | Mặc định | Ý nghĩa |
|---|---|---|
| `initial_points` | 10 | Điểm cho **bản cài mới** |
| `spin_cost` | 1 | Điểm mỗi lượt quay |
| `daily_free_points` | 5 | Nhận miễn phí mỗi ngày |
| `reward_points` | 3 | Mỗi rewarded |
| `free_custom_wheels` | 5 | Số vòng quay tự tạo miễn phí |

Mọi vòng quay (chủ đề có sẵn và tự tạo) đều tốn `spin_cost` như nhau.

Luồng bấm QUAY:
1. Đủ điểm → trừ `spin_cost`, quay.
2. Không đủ điểm → hộp thoại Hết điểm.
3. Không đủ điểm **và** đã dùng hết `max_per_day` rewarded hôm nay (hoặc quảng cáo tắt từ xa / không có consent quảng cáo) → vẫn cho quay **miễn phí**; các lượt này tính vào bộ đếm interstitial như thường. Không bao giờ để người dùng bị kẹt không quay được.
4. Quảng cáo rewarded không tải được (lỗi mạng/no fill) → sau 1 lần thử thất bại, cho phép "Quay tiếp" miễn phí lượt đó.

Điểm không bao giờ âm; không có cơ chế mua/đổi điểm.

## 7. Quảng cáo

### 7.1 Ad unit ID
- **Nhúng sẵn ID thật** cho Android (Rewarded, Interstitial, App Open) trong `lib/config/ad_ids.dart`; debug build dùng ID test của Google.
- Quy tắc chọn ID (giữ logic `AdUnitResolver`):
  - `master_enabled:false` hoặc `{format}.enabled:false` từ cấu hình hợp lệ → **không tải** định dạng đó.
  - `unit_id` hợp lệ và **cùng publisher ID** với ID nhúng → dùng `unit_id` từ xa.
  - Ngược lại (rỗng, sai định dạng, khác publisher, không có cấu hình, server lỗi) → dùng **ID nhúng**.
- Release thiếu ID Rewarded thật = **lỗi chặn phát hành**.

### 7.2 Rewarded
- Chỉ hiện khi **người dùng bấm** nút ghi rõ phần thưởng ("Xem quảng cáo +3 điểm", "Mở khoá skin", "Mở thêm 1 vòng quay").
- Tải trước khi vào màn Kiếm điểm / mở hộp thoại; tải lại ngay sau khi hiện xong. Cho phép xem nhiều lần trong phiên (bỏ quy tắc 1 lần/phiên cũ), tổng ≤ `caps.rewarded.max_per_day` (20) — áp cho mọi mục đích rewarded cộng lại.
- Phần thưởng chỉ trao trong `onUserEarnedReward`.

### 7.3 Interstitial
- Điểm kích hoạt duy nhất: **sau khi đóng popup kết quả** của một lượt quay (một "action").
- Hiện khi **tất cả** điều kiện đúng (mặc định):
  - `actionsSinceInterstitial >= every_n_actions` (3);
  - `now - lastInterstitialAt >= min_interval_sec` (60);
  - `interstitialToday < max_per_day` (10);
  - đã qua `session_grace_sec` (60) kể từ khi mở phiên;
  - nếu `skip_first_day` → không hiện vào **ngày cài đặt** (`firstOpenDate` = hôm nay);
  - không vừa xem rewarded trong 60 giây.
- Hiện xong → reset `actionsSinceInterstitial`, tải sẵn quảng cáo kế tiếp. Không có quảng cáo sẵn → bỏ qua, không chờ.

### 7.4 App Open (mặc định tắt)
- Có code, chỉ chạy khi cấu hình từ xa bật: khi app quay lại từ nền sau ≥ 30 giây, theo cap `min_interval_sec`/`max_per_day`, bỏ qua phiên đầu tiên; không hiện khi đang mở rewarded/interstitial.

### 7.5 Consent
- UMP trước mọi request quảng cáo; xử lý cả EEA/UK và các bang Mỹ (bật "US state regulations" message trong AdMob → Privacy & messaging).
- Không có consent → `canRequestAds()` false → không tải quảng cáo; app vẫn dùng đầy đủ (luồng mục 6 bước 3).
- Chưa làm ATT (iOS sau).

## 8. Đa ngôn ngữ

- `easy_localization`, file `lib/l10n/en.json`, `vi.json`. Không còn chuỗi cứng trong UI.
- Test kiểm tra 2 file có cùng tập key.

## 9. Cấu hình từ xa

- URL: `{API_BASE_URL}/cfg/luckyround/android.json` (schema v2, xem `SPEC-ADHUB.md` mục 5).
- **`API_BASE_URL` cấu hình được**, không hardcode rải rác: đọc từ `--dart-define=API_BASE_URL=...`, mặc định `https://api.huongnguyenads.com`. Nằm ở **một chỗ duy nhất** (`lib/config/app_config.dart`). `APP_CODE` cũng vậy (mặc định `luckyround`).
- Tải khi mở app (nền, timeout 4s) và khi quay lại từ nền nếu cache quá `ttl_sec`. Dùng `If-None-Match`/ETag.
- Lưu bản hợp lệ gần nhất (last-known-good). Bản mới sai schema → bỏ qua, giữ cache.
- Thứ tự ưu tiên giá trị: cấu hình từ xa hợp lệ → cache → mặc định nhúng trong app. Từng key thiếu → dùng mặc định của key đó.
- **Giai đoạn 1 (phát hành trước AdHub)**: app chạy với mặc định nhúng; client cấu hình đã có code nhưng URL chưa có file → 404 → dùng mặc định. Không được hiện lỗi cho người dùng.

## 10. Thống kê gửi về AdHub

- Theo `SPEC-ADHUB.md` mục 6: 1 bản tóm tắt / phiên (ngày, version code, country theo locale, lang, first_open_date, đếm req/show/fail mỗi định dạng). Không gửi gì khác.
- Gửi cho **mọi người dùng** (không phụ thuộc consent quảng cáo, đã chốt) khi `telemetry.enabled` true; lưu hàng đợi cục bộ tối đa 7 ngày; lỗi thì thử lại lần mở sau (≤ 3 lần).
- Hành vi trước khi có AdHub: hàng đợi bị bỏ sau 7 ngày, không ảnh hưởng app.

## 11. Chuyển dữ liệu người dùng cũ (nhẹ, phòng trường hợp máy còn bản cũ)

Bản cũ đã bỏ nên không cần chuyển dữ liệu phức tạp. Chỉ làm bước nhỏ dưới đây để máy nào còn cài bản cũ cập nhật lên không bị mất điểm; không chuyển vòng quay tuỳ chỉnh cũ.


- Phát hiện người dùng cũ: có key `USER_POINT` (hoặc bất kỳ key cũ nào) trong SharedPreferences và chưa có cờ `migrated_v2`.
- Giữ nguyên **điểm** cũ (`USER_POINT`), **ngôn ngữ** (`USER_LANGUAGE`), **giao diện** (`USER_THEME`). Không cộng `initial_points` cho họ.
- Đặt `firstOpenDate` = **ngày hôm qua** (để không bị coi là "ngày đầu"), `onboardingDone = true`.
- Giữ `installation_id` cũ nếu có (`REMOTE_CONFIG_INSTALLATION_ID`).
- Xoá cache cấu hình cũ (`REMOTE_CONFIG_*` khác installation id) và key không còn dùng. Đặt `migrated_v2 = true`. Chạy 1 lần, có test.

## 12. Tuân thủ chính sách store

- Không dùng từ ngữ/hình ảnh cờ bạc: không "jackpot", "bet", "casino", "win money", không xèng/xu vàng kiểu casino. Gọi là "điểm", "lượt quay".
- Điểm không quy đổi tiền/quà; ghi rõ ở Onboarding và Kiếm điểm.
- Rewarded luôn do người dùng chủ động; interstitial không bất ngờ (chỉ sau khi đóng kết quả), không đặt gần nút bấm.
- Play Console: Content rating 12+ (IARC), Target audience 13+ (không chọn nhóm trẻ em để không vào Families policy), Ads = Có, cập nhật **Data safety** (mục 13), link privacy policy.
- Play Console → Website nhà phát triển: `https://huongnguyenads.com`; `app-ads.txt` phải có tại `https://huongnguyenads.com/app-ads.txt`.
- Target SDK theo yêu cầu Play hiện hành (API 35+ khi phát hành).

## 13. Data safety (gợi ý khai báo)

- Thu thập: **Device or other IDs** (Advertising ID – AdMob; installation ID ngẫu nhiên – thống kê), **App interactions / diagnostics** ở mức tổng hợp (đếm quảng cáo), **Approximate location**: không (country lấy từ locale). Mục đích: Advertising, Analytics. Chia sẻ với: Google (AdMob).
- Dữ liệu mã hoá khi truyền (HTTPS). Không có tài khoản → không cần xoá tài khoản; người dùng xoá dữ liệu bằng gỡ app.
- Claude Code đối chiếu lại với SDK thực tế trước khi điền.

## 14. Thứ tự triển khai app

1. Dọn kiến trúc: model `Wheel`, kho lưu cục bộ, màn quay dùng chung, bottom nav, theme sáng/tối mới; xoá màn trùng lặp và `liquid_glass`.
2. Chủ đề có sẵn EN/VI, tạo/sửa vòng quay, 4 chế độ quay, lịch sử.
3. Kinh tế điểm + Kiếm điểm + hộp thoại.
4. Quảng cáo (ID nhúng, rewarded nhiều lần có cap, interstitial theo cap, App Open tắt) + consent.
5. Cấu hình từ xa schema v2 + telemetry (chạy được khi chưa có server).
6. Chuyển dữ liệu người dùng cũ, chia sẻ ảnh, cài đặt, cập nhật/bảo trì.
7. i18n đủ key, test, build release AAB, tăng `versionCode`, phát hành theo **staged rollout** (vd 10% → 50% → 100%) trên Production.

Tiêu chí hoàn thành: toàn bộ test qua; không còn chuỗi cứng; chạy offline đầy đủ; bản cài mới và bản cập nhật từ bản store đều đúng điểm; không có quảng cáo nào hiện ngoài quy tắc mục 7.

## 15. Câu hỏi còn mở (dùng giá trị đề xuất cho tới khi PO trả lời)

Xem bảng tổng hợp trong `docs/DECISIONS.md`, mục "Câu hỏi còn mở 2026-12-07".

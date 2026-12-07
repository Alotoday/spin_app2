# Đặc tả AdHub (API cấu hình + trang Admin dùng chung)

> Trạng thái: **bản đặc tả v1, chốt 2026-12-07**. Nguồn quyết định: `docs/DECISIONS.md`.
> Người đọc chính: Claude Code local (triển khai). Mục "Câu hỏi còn mở" ở cuối liệt kê những điểm chưa chốt; khi chưa có câu trả lời, dùng **giá trị đề xuất** được ghi kèm.
> Thứ tự triển khai: **app làm trước** (cấu hình nhúng sẵn, phát hành bản cập nhật trên Google Play), AdHub làm sau.

## 1. Mục tiêu và phạm vi

AdHub là **một bộ code PHP dùng lại được**, cài lên bất kỳ shared hosting nào, để quản lý cấu hình quảng cáo/phiên bản cho **nhiều app** (mỗi app có Android và iOS).

AdHub **không biết gì về nghiệp vụ riêng của từng app** (điểm, vòng quay...). Nó chỉ có các tính năng chung:

1. Quản lý app và nền tảng.
2. Quảng cáo: master off, ad unit + bật/tắt theo từng định dạng, giới hạn tần suất.
3. Phiên bản: bản mới nhất, bản tối thiểu, cập nhật tuỳ chọn/bắt buộc.
4. Chế độ bảo trì.
5. Thiết lập tự do dạng key-value cho từng app (app tự hiểu ý nghĩa).
6. Nháp → xem trước JSON → xuất bản ra file JSON tĩnh; lịch sử + rollback.
7. Thống kê chung (DAU, cài mới, retention D1/D7, quảng cáo request/show/fail).
8. Nhật ký thao tác (audit log).
9. Trang chính sách quyền riêng tư theo từng app và file `app-ads.txt`.

Ngoài phạm vi v1: nhiều tài khoản admin/phân quyền, A/B test, override theo quốc gia, kéo doanh thu từ AdMob API, push notification.

## 2. Công nghệ và yêu cầu hosting

- PHP **8.1+** (PDO MySQL, `json`, `mbstring`, `openssl`), MySQL 5.7+/MariaDB 10.3+.
- **Không dùng framework nặng, không cần Composer trên server** (shared hosting thường không có SSH). Nếu dùng thư viện, commit thư mục `vendor/` hoặc dùng PHP thuần.
- Giao diện admin: HTML render phía server + CSS gọn (có thể dùng một file CSS như Pico/Bootstrap tải sẵn, không phụ thuộc CDN), JS tối thiểu.
- Không cần cron bắt buộc. Việc định kỳ (dọn dữ liệu cũ) chạy "lười" khi admin đăng nhập; nếu hosting có cron thì có thêm `cron.php` tuỳ chọn.
- Chạy được khi website nằm trong thư mục con hoặc ở gốc domain.

### 2.1 Không hardcode domain (bắt buộc)

Mọi thông tin theo từng nơi cài đặt nằm trong **một file cấu hình** `config.php` (tạo từ `config.sample.php`, không commit lên git):

| Khoá | Ví dụ | Ghi chú |
|---|---|---|
| `base_url` | `https://api.huongnguyenads.com` | Dùng để sinh mọi URL tuyệt đối (link JSON, privacy policy) |
| `db_host`, `db_name`, `db_user`, `db_pass`, `db_prefix` | | `db_prefix` cho phép nhiều bản cài dùng chung 1 DB |
| `admin_username`, `admin_password_hash` | | Hash bằng `password_hash()`; trình cài đặt sinh sẵn |
| `app_secret` | chuỗi ngẫu nhiên 32+ byte | Ký session/CSRF, băm installation_id |
| `timezone` | `Asia/Ho_Chi_Minh` | Múi giờ chốt "ngày" trong thống kê |
| `site_name`, `contact_email` | | Hiện trong trang privacy policy |
| `public_dir` | `public/` | Thư mục chứa JSON tĩnh xuất bản |
| `app_ads_txt_path`, `root_domain` | `/home/.../public_html/app-ads.txt`, `huongnguyenads.com` | Nơi ghi `app-ads.txt` ở gốc domain website nhà phát triển (mục 8) |

- Có **trình cài đặt** `install.php`: kiểm tra phiên bản PHP/extension, quyền ghi thư mục, nhập thông tin DB và admin, tạo bảng, ghi `config.php`, sau đó tự khoá (xoá hoặc tạo file `install.lock`).
- Có `docs/INSTALL.md` trong repo AdHub: hướng dẫn upload lên hosting mới (cPanel), trỏ domain/subdomain, chạy cài đặt, bật HTTPS.

### 2.2 Cấu trúc thư mục đề xuất

```
adhub/
  public/              # document root của domain
    index.php          # router admin + API
    .htaccess          # rewrite, chặn truy cập file nhạy cảm, header cache cho JSON
    assets/
    cfg/               # JSON tĩnh xuất bản: cfg/{app_code}/{platform}.json
    app-ads.txt        # sinh từ admin
  src/                 # code PHP (ngoài document root nếu hosting cho phép)
  migrations/          # file SQL đánh số
  config.sample.php
  install.php
  docs/INSTALL.md
```

Repo: **repo riêng `Alotoday/adhub`** (private) — đã chốt. Đặc tả này là nguồn ban đầu; khi tạo repo, copy file này sang `docs/SPEC.md` của repo đó.

## 3. Mô hình dữ liệu (MySQL, mọi bảng có `db_prefix`)

- `apps`: `id`, `code` (slug duy nhất, vd `luckyround`), `name`, `status` (active/archived), `created_at`.
- `app_platforms`: `id`, `app_id`, `platform` (android/ios), `bundle_id` (package/bundle), `admob_app_id` (**chỉ để tham chiếu**; app luôn hardcode), `store_url`, `enabled`.
- `config_drafts`: `app_platform_id`, `data` (JSON của toàn bộ cấu hình đang sửa), `updated_at`.
- `config_versions`: `id`, `app_platform_id`, `version` (số tăng dần), `data` (JSON đã xuất bản), `published_at`, `note`.
- `kv_settings`: nằm trong `data` của draft (không tách bảng) để xuất bản nguyên khối.
- `privacy_pages`: `app_id`, `lang` (en/vi), `content_md`, `updated_at`.
- `audit_log`: `id`, `at`, `ip`, `action`, `target`, `diff` (JSON trước/sau).
- `login_attempts`: `ip`, `at`, `success`.
- Thống kê: xem mục 7.

## 4. Trang Admin

Một tài khoản admin duy nhất (trong `config.php`).

### 4.1 Đăng nhập
- Form username/password, CSRF token, session cookie `HttpOnly`, `Secure`, `SameSite=Lax`.
- Khoá: sai **5 lần trong 15 phút** theo IP → khoá IP 15 phút. Ghi `login_attempts`.
- Đăng xuất; session hết hạn sau 12 giờ không hoạt động.

### 4.2 Danh sách app
- Bảng: tên, code, nền tảng (Android/iOS), trạng thái cấu hình (đã xuất bản v?, có nháp chưa xuất bản), DAU hôm qua.
- Thêm/sửa/lưu trữ (archive) app. `code` không sửa được sau khi đã xuất bản lần đầu (vì app dùng nó trong URL).

### 4.3 Chi tiết một app + nền tảng — các tab

**a) Thông tin**: package/bundle ID, AdMob App ID (tham chiếu, có ghi chú "phải trùng với ID nhúng trong app"), link store, bật/tắt nền tảng.

**b) Quảng cáo**
- `master_enabled` (công tắc tổng). Tắt = app không tải bất kỳ quảng cáo nào.
- Mỗi định dạng **Rewarded, Interstitial, App Open**: `enabled` + `unit_id`.
  - Validate `unit_id` theo mẫu `^ca-app-pub-\d{16}/\d{10}$`; cảnh báo nếu publisher ID khác các unit còn lại hoặc khác AdMob App ID.
  - Để trống `unit_id` = app dùng ID nhúng sẵn (không phải tắt).
- Giới hạn tần suất (chỉ là con số; app tự đếm trên máy):
  - Interstitial: `every_n_actions` (3), `min_interval_sec` (60), `max_per_day` (10), `session_grace_sec` (60), `skip_first_day` (true).
  - Rewarded: `max_per_day` (20).
  - App Open: `min_interval_sec` (14400), `max_per_day` (3), `skip_first_session` (true).

**c) Phiên bản**
- `latest_version_code`, `latest_version_name`, `min_version_code`.
- Quy tắc app: `build < min_version_code` → **cập nhật bắt buộc**; `build < latest_version_code` → **gợi ý cập nhật** (có nút "Để sau", nhắc lại sau 3 ngày).
- Ghi chú cập nhật EN/VI.

**d) Bảo trì**
- `enabled`, thông điệp EN/VI. Bật = app hiện màn hình bảo trì chặn sử dụng (vẫn cho mở Cài đặt → Chính sách).
- Cảnh báo đỏ khi bật vì app offline-first; chỉ dùng khi thật cần.

**e) Thiết lập tự do (key-value)**
- Danh sách `key` (slug `^[a-z0-9_]{1,40}$`), `type` (int/float/bool/string), `value`. Tối đa 50 key/app.
- AdHub không hiểu ý nghĩa; app tự đọc. Ví dụ cho LuckyRound xem `SPEC-APP.md` mục 9.

**f) Xuất bản**
- Mọi thay đổi ở b–e ghi vào **nháp**.
- Nút "Xem trước": hiện JSON đúng như sẽ xuất bản + diff so với bản đang chạy.
- Nút "Xuất bản" (bắt buộc nhập ghi chú ngắn): tạo `config_versions` mới, ghi **file JSON tĩnh** `public/cfg/{app_code}/{platform}.json` theo kiểu ghi file tạm rồi `rename()` (atomic).
- Lịch sử: danh sách version, xem JSON, nút **Rollback** (= xuất bản lại nội dung version cũ thành version mới).

**g) Thống kê** (mục 7) và **h) Chính sách quyền riêng tư** (mục 8).

### 4.4 Nhật ký thao tác
- Ghi mọi đăng nhập, thêm/sửa app, xuất bản, rollback, sửa privacy policy. Xem dạng bảng, lọc theo app. Giữ 365 ngày.

## 5. Hợp đồng JSON cấu hình (schema v2)

URL công khai (không cần auth):

```
GET {base_url}/cfg/{app_code}/{platform}.json
```

- Là file tĩnh do Apache phục vụ → nhanh, chịu tải tốt trên shared hosting.
- `.htaccess`: `Cache-Control: public, max-age=300`, bật `ETag`/`Last-Modified`, gzip; `Access-Control-Allow-Origin: *` không cần.
- App và nền tảng bị tắt/archived → file bị xoá → 404 → app dùng cache/mặc định.

```json
{
  "schema": 2,
  "app": "luckyround",
  "platform": "android",
  "version": 12,
  "published_at": "2026-12-20T08:00:00Z",
  "ttl_sec": 21600,
  "ads": {
    "master_enabled": true,
    "rewarded":     { "enabled": true,  "unit_id": "ca-app-pub-xxxxxxxxxxxxxxxx/yyyyyyyyyy" },
    "interstitial": { "enabled": true,  "unit_id": "" },
    "app_open":     { "enabled": false, "unit_id": "" },
    "caps": {
      "interstitial": { "every_n_actions": 3, "min_interval_sec": 60, "max_per_day": 10, "session_grace_sec": 60, "skip_first_day": true },
      "rewarded":     { "max_per_day": 20 },
      "app_open":     { "min_interval_sec": 14400, "max_per_day": 3, "skip_first_session": true }
    }
  },
  "update": {
    "latest_version_code": 5,
    "latest_version_name": "1.2.0",
    "min_version_code": 3,
    "store_url": "https://play.google.com/store/apps/details?id=com.alotoday.luckyround",
    "notes": { "en": "Bug fixes", "vi": "Sửa lỗi" }
  },
  "maintenance": { "enabled": false, "message": { "en": "", "vi": "" } },
  "settings": { "initial_points": 10, "reward_points": 3, "daily_free_points": 5, "spin_cost": 1 },
  "telemetry": { "enabled": true, "endpoint": "{base_url}/api/v2/events" }
}
```

Quy tắc bắt buộc phía app (lặp lại trong `SPEC-APP.md`):
- `schema` khác 2 → bỏ qua, giữ cache.
- `unit_id` rỗng hoặc sai định dạng → dùng ID nhúng sẵn. **Chỉ `enabled:false` hoặc `master_enabled:false` mới tắt quảng cáo.**
- `unit_id` phải có cùng publisher ID (`ca-app-pub-XXXXXXXXXXXXXXXX`) với ID nhúng sẵn, nếu không → bỏ qua (chống trường hợp server bị chiếm quyền đổi sang ID của kẻ khác).
- Thiếu key nào thì dùng mặc định trong app cho key đó.
- `telemetry.endpoint` sinh từ `base_url` khi xuất bản.

## 6. API sự kiện (thống kê)

```
POST {base_url}/api/v2/events
Content-Type: application/json
```

App gửi **1 bản tóm tắt cho mỗi phiên** (gửi khi phiên sau mở app, hoặc khi app vào nền; gom tối đa 20 phiên/lần):

```json
{
  "app": "luckyround",
  "platform": "android",
  "iid": "uuid-v4-ngau-nhien-cua-ban-cai",
  "sessions": [
    {
      "date": "2026-12-20",
      "app_version_code": 5,
      "country": "VN",
      "lang": "vi",
      "first_open_date": "2026-12-18",
      "ads": {
        "rewarded":     { "req": 4, "show": 3, "fail": 1 },
        "interstitial": { "req": 5, "show": 4, "fail": 0 },
        "app_open":     { "req": 0, "show": 0, "fail": 0 }
      }
    }
  ]
}
```

- `country`: lấy từ locale thiết bị (không dùng GeoIP, shared hosting thường không có). `iid`: UUID ngẫu nhiên tạo khi cài, không gắn với quảng cáo ID hay thông tin cá nhân.
- Server **băm** `iid` bằng HMAC(`app_secret`) trước khi lưu; không lưu IP sau khi xử lý rate limit.
- Phản hồi: `204` khi nhận; `400` sai định dạng; `429` vượt giới hạn. App không retry quá 3 lần, bỏ dữ liệu cũ hơn 7 ngày.

Telemetry gửi cho **mọi người dùng** (đã chốt), kể cả khi không đồng ý consent quảng cáo, vì chỉ là mã ngẫu nhiên không dùng cho quảng cáo; privacy policy và Data safety phải ghi rõ.

Chống spam (config công khai, không có API key):
- Kích thước body tối đa 16 KB, tối đa 20 phiên/request.
- Rate limit theo IP: 30 request/giờ (lưu tạm bảng `rate_limits` hoặc file), vượt → 429.
- `app`+`platform` phải tồn tại và đang bật; giá trị đếm bị cắt ở 0–500; `date` trong khoảng ±2 ngày so với hôm nay (theo `timezone`) và không trước `first_open_date`.
- Trùng lặp: mỗi (`iid_hash`, `date`) chỉ cộng DAU 1 lần (khoá duy nhất).

## 7. Thống kê

Bảng lưu trữ:
- `stat_install_days`: (`app_platform_id`, `iid_hash`, `day`) khoá duy nhất, + `first_open_date`, `country`, `version_code`. Giữ **35 ngày** rồi xoá (đủ để tính D7 và 30 ngày DAU).
- `stat_daily`: (`app_platform_id`, `day`, `country`, `version_code`) → `dau`, `new_users`, và các cột `rw_req/rw_show/rw_fail`, `it_req/...`, `ao_req/...`. Cộng dồn khi nhận sự kiện (`INSERT ... ON DUPLICATE KEY UPDATE`). Giữ lâu dài.
- `stat_retention`: (`app_platform_id`, `cohort_day`) → `cohort_size`, `d1`, `d7`. Tính từ `stat_install_days` khi admin mở trang thống kê (cache kết quả cho ngày đã đủ dữ liệu).

Giao diện:
- Bộ lọc: app, nền tảng, khoảng ngày (7/30/90), quốc gia, phiên bản.
- Biểu đồ đường DAU + cài mới theo ngày; bảng top quốc gia, phân bố phiên bản.
- Bảng retention theo cohort ngày (D1%, D7%).
- Quảng cáo theo định dạng: request, show, fail, **show rate = show/request**, show/DAU.
- Ghi chú trên trang: "Số liệu ước lượng từ app, không phải báo cáo chính thức của AdMob."

## 8. Privacy policy và app-ads.txt

- Mỗi app có trang công khai: `{base_url}/privacy/{app_code}` (mặc định theo `Accept-Language`, có nút EN/VI, hoặc `?lang=vi`).
- Nội dung soạn bằng Markdown trong admin, mẫu ban đầu lấy từ `docs/PRIVACY-POLICY-DRAFT.md`; tự thay `{app_name}`, `{contact_email}`, `{updated_date}`.
- Tương tự có `{base_url}/terms/{app_code}` (điều khoản sử dụng ngắn).
- `app-ads.txt`: admin nhập nội dung (dòng `google.com, pub-XXXXXXXXXXXXXXXX, DIRECT, f08c47fec0942fa0`).
  - AdMob tìm file ở **gốc domain "Website nhà phát triển"** khai báo trên Play Console. Đã chốt website là `https://huongnguyenads.com` → file phải có tại `https://huongnguyenads.com/app-ads.txt` (không phải trên subdomain `api.`).
  - `config.php` có khoá `app_ads_txt_path` (đường dẫn tuyệt đối tới document root của domain gốc trên cùng hosting, vd `/home/user/public_html/app-ads.txt`). Có giá trị → AdHub ghi file vào đó khi lưu. Để trống → AdHub chỉ hiện nội dung + nút tải về để admin tự upload.
  - Trang admin kiểm tra và báo xanh/đỏ: tải `https://{root_domain}/app-ads.txt` và so khớp nội dung.

## 9. Tương thích với bản cũ

**Không cần tương thích ngược** (PO xác nhận 2026-12-07: bản cũ đã bỏ). Không giữ `POST /api/v1/config`, không cần đọc dữ liệu từ API/DB cũ; AdHub có thể cài đè sạch lên `api.huongnguyenads.com`.

## 10. Bảo mật

- Mọi truy vấn dùng PDO prepared statement; escape output HTML.
- CSRF token cho mọi form POST trong admin.
- `.htaccess` chặn truy cập `src/`, `migrations/`, `config.php`, `*.sql`, `.git`.
- Bắt buộc HTTPS (redirect HTTP→HTTPS khi `base_url` là https).
- Header: `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: same-origin` cho trang admin.
- Có nút "Xuất bản lại tất cả JSON" (khi đổi `base_url` hoặc chuyển hosting).

## 11. Thứ tự triển khai AdHub

1. Khung dự án, `config.php`, trình cài đặt, đăng nhập, audit log.
2. Quản lý app/nền tảng; tab Quảng cáo, Phiên bản, Bảo trì, Key-value; nháp → xem trước → xuất bản JSON; lịch sử/rollback.
3. Privacy policy, terms, app-ads.txt.
4. API sự kiện + thống kê.
5. `docs/INSTALL.md`, thử cài trên hosting thật, trỏ app sang URL thật.

Tiêu chí hoàn thành: cài mới trên một hosting trống trong < 15 phút theo INSTALL.md; xuất bản/rollback tạo đúng file JSON; app LuckyRound đọc được JSON và đổi hành vi theo; gửi 1.000 phiên giả lập không làm sai số liệu và không vượt giới hạn hosting.

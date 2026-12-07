---
name: ai-team-mode
description: Giúp Team Lead chọn chế độ Lean/Standard/Full và xác định teammate nào thực sự cần thiết trước khi spawn, theo giới hạn số teammate hoạt động cùng lúc của framework. Dùng trước khi spawn bất kỳ teammate nào.
---

<!-- ai-team-framework:generated -->
# ai-team-mode

## Quy tắc chọn mode

| Dấu hiệu yêu cầu | Mode | Giới hạn teammate hoạt động cùng lúc |
|---|---|---|
| Sửa lỗi nhỏ, 1-2 file, không đổi API/kiến trúc | Lean | Team Lead + tối đa 1 teammate |
| Tính năng thông thường, phạm vi rõ, không đổi kiến trúc lớn | Standard | Team Lead + tối đa 3 teammate |
| Thay đổi kiến trúc, bảo mật trọng yếu, chuẩn bị release, nhiều vai trò phải phối hợp qua lại | Full | Team Lead + tối đa 5 teammate |

## Quy trình chọn

1. Đọc yêu cầu Product Owner, xác định: số file/thư mục bị ảnh hưởng ước tính, có đổi API/kiến trúc không, có liên quan bảo mật/release không.
2. Chọn mode thấp nhất phù hợp — không mặc định Full. Nếu không chắc, chọn Lean/Standard trước, nâng lên nếu trong quá trình phát hiện phạm vi lớn hơn dự kiến (ghi lý do vào `decision-log.md`).
3. Xác định chính xác agent type nào cần spawn — không spawn "cho đủ bộ" (ví dụ task chỉ đổi UI thì không cần backend-developer). Chỉ spawn `ui-ux-designer` (optional specialist) khi có màn hình/user flow mới, UX chưa rõ, chưa có mockup/specification, thay đổi lớn navigation, hoặc Product Owner yêu cầu design review — không spawn cho backend-only/migration/sửa logic nhỏ không ảnh hưởng UI/giao diện đã có specification được duyệt (chi tiết: `docs/roles.md`). ui-ux-designer tính vào cùng giới hạn teammate của mode đã chọn, không cộng thêm.
4. Ghi mode đã chọn vào `.ai-team/project-state.json` (`mode` field).

## Vòng đời teammate

- Một teammate hoàn thành hết task của mình phải chuyển **idle** (không tạo việc giả để giữ nó bận) hoặc bị Team Lead `TaskStop`/yêu cầu shutdown nếu không còn task nào phù hợp trong `TaskList`.
- Trước khi spawn thêm một teammate mới, kiểm tra `TaskList`/`SendMessage` xem có teammate cùng agent type đang idle có thể nhận việc tiếp không, tránh spawn trùng.
- Không spawn teammate chỉ để thử nghiệm framework — việc đó thuộc phạm vi smoke test riêng (`examples/smoke-test-agent-team.md`), chỉ chạy khi Product Owner yêu cầu tường minh.

## Tiết kiệm context/token

- Không quét toàn bộ repository để "hiểu context" trước khi chọn mode — chỉ cần đọc phần liên quan trực tiếp đến yêu cầu.
- Tóm tắt lý do chọn mode trong 2-3 câu khi báo cáo Product Owner, không cần giải thích dài dòng.

## Token Profile (v1.2.2) — trần chặt hơn đè lên bảng trên

Nếu `.ai-team/token-profile.json` tồn tại và hợp lệ, field `max_teammates` của nó là **trần chặt hơn, không bao giờ lỏng hơn** bảng Lean=1/Standard=3/Full=5 ở trên (không tính Team Lead): `economy`→1 (=Lean), `balanced`→**2** (chặt hơn Standard=3 gốc), `deep`→5 (=Full). Mode gốc (Lean/Standard/Full) vẫn được chọn theo đúng quy trình ở trên; token-profile chỉ siết thêm khi đang có hiệu lực. Chi tiết đầy đủ (graph-first budget, quy tắc vượt ngân sách, override profile): skill `ai-team-token-profile`.

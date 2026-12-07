---
name: ai-team-gate
description: Chạy quy trình một trong 4 approval gate của AI Dev Team Framework (product spec, architecture, implementation/quality, release) - tạo báo cáo, cập nhật project-state.json và approvals.json, dừng chờ Product Owner phê duyệt. Dùng khi Team Lead cần mở, nộp, hoặc xử lý phản hồi cho một gate.
---

<!-- ai-team-framework:generated -->
# ai-team-gate

Skill này chuẩn hoá vòng đời một gate theo state machine tại `docs/approval-gates.md` của framework gốc (đã copy tóm tắt state machine ở dưới). Dùng tham số truyền vào lời gọi skill để biết đang xử lý gate nào và hành động nào (`open` | `submit` | `apply-feedback`).

## State machine (nhắc lại)

```
draft -> awaiting_owner_approval -> approved -> completed
awaiting_owner_approval -> revision_requested -> draft (lặp lại)
```

**Bất biến quan trọng nhất: chỉ Product Owner được chuyển `awaiting_owner_approval` -> `approved`.** Team Lead không bao giờ tự đặt gate thành `approved`.

## Hành động `open` (bắt đầu làm việc trên một gate)

1. Đọc `.ai-team/project-state.json` — xác nhận gate trước đó (nếu có) đã ở trạng thái `approved` hoặc `completed`. Nếu chưa, dừng và báo lỗi — không mở gate kế tiếp khi gate trước chưa được duyệt.
2. Đọc `.ai-team/approvals.json` — nếu gate hiện tại đã có entry với status khác `revision_requested`/không tồn tại, không tạo trùng, tiếp tục entry đó.
3. Tạo/cập nhật entry gate với `status: "draft"`.
4. Giao task cho teammate liên quan (xem `docs/roles.md` để biết agent type nào ứng với gate nào). **Bắt buộc**: subject của mỗi `TaskCreate` phải bắt đầu bằng tag `[gate:N] ` đúng số gate đang mở (ví dụ `[gate:2] Thiết kế API contract`) — hook `TaskCreated` đọc đúng tag này để chặn task tạo nhầm gate hoặc tạo khi gate trước chưa duyệt; thiếu tag bị chặn ngay cả khi gate hiện tại hợp lệ.

## Hành động `submit` (nộp báo cáo gate để chờ duyệt)

1. Xác nhận báo cáo Markdown đã tồn tại tại `.ai-team/reports/gate-<n>-<timestamp>.md` và đầy đủ nội dung yêu cầu của gate đó (xem `docs/approval-gates.md`).
2. Cập nhật entry trong `.ai-team/approvals.json`: `status: "awaiting_owner_approval"`, `report_path`, `submitted_at`.
3. Cập nhật `.ai-team/project-state.json`: `current_gate`, `gate_status`.
4. Trình bày tóm tắt báo cáo cho Product Owner (ngắn gọn, trỏ vào file đầy đủ) và **dừng lại** — không tạo thêm task nào thuộc gate kế tiếp cho đến khi có phản hồi.

## Hành động `apply-feedback` (xử lý phản hồi Product Owner)

1. Nếu Product Owner đồng ý: cập nhật `.ai-team/approvals.json` entry sang `status: "approved"`, ghi `approved_at`, `approved_by: "product-owner"`. Ghi một dòng vào `.ai-team/decision-log.md` xác nhận việc phê duyệt.
2. Nếu Product Owner yêu cầu sửa: cập nhật entry sang `status: "revision_requested"`, ghi nguyên văn phản hồi vào `feedback` field của entry **và** vào `.ai-team/decision-log.md`. Quay lại hành động `open` cho gate này sau khi sửa xong (không làm lại phần Product Owner đã xác nhận đúng).
3. Sau khi mọi công việc của gate đã bàn giao xong (task liên quan đã `completed`), cập nhật entry sang `status: "completed"`.

## Ràng buộc

- Không được gọi hành động `apply-feedback` với kết quả `approved` nếu người gọi không phải là phản hồi trực tiếp, rõ ràng bằng lời của Product Owner trong hội thoại hiện tại. Không suy đoán sự đồng ý.
- Không tạo task (`TaskCreate`) thuộc gate N+1 khi gate N chưa `approved` — hook `TaskCreated` sẽ chặn việc này ở tầng runtime, nhưng skill phải tự kiểm tra trước để tránh bị hook chặn giữa chừng gây lãng phí.

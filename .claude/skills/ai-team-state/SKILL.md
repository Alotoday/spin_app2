---
name: ai-team-state
description: Đọc và cập nhật an toàn các file trạng thái của AI Dev Team Framework (.ai-team/project-state.json, approvals.json, decision-log.md, task-checkpoints.md). Dùng khi cần đồng bộ trạng thái, resume sau gián đoạn, hoặc ghi checkpoint sau một task.
---

<!-- ai-team-framework:generated -->
# ai-team-state

## Khi bắt đầu hoặc resume một phiên Team Lead

Đọc theo đúng thứ tự (xem đầy đủ lý do tại `docs/coordination-protocol.md` mục "Tiếp tục sau gián đoạn"):

1. `.ai-team/project-state.json`
2. `.ai-team/approvals.json`
3. `.ai-team/task-checkpoints.md`
4. `git status` và `git diff` (đối chiếu với checkpoint)
5. Xác minh teammate hiện tại còn hoạt động hay không trước khi giả định có thể giao việc tiếp

Nếu checkpoint nói một task đã `completed` nhưng `git diff`/`git status` không phản ánh thay đổi tương ứng, **không tự động tin checkpoint** — báo cáo mâu thuẫn cho Product Owner.

## Ghi checkpoint sau mỗi task hoàn thành

Thêm một dòng vào `.ai-team/task-checkpoints.md` ngay khi một task chuyển `completed` (không dồn lại cuối phiên), **trước khi** `TaskUpdate status=completed` — hook `TaskCompleted` đọc đúng định dạng này, neo ở đầu dòng:

```
- [x] task_id: <exact-id> | owner: <owner> | evidence: <evidence>
```

`<exact-id>` phải khớp **chính xác** (phân biệt hoa/thường, không phải substring) với `task_id` thật của task đó (đúng giá trị hiện trong `TaskList`/`TaskGet`). `<evidence>` ghi rõ các kiểm tra đã chạy và kết quả (formatter/analyzer/test/build/...). Thiếu `owner`/`evidence`, hoặc sai định dạng, hook sẽ chặn hoàn thành. Không còn dùng field `gate`/`agent_type` trong dòng checkpoint — gate của task nằm trong tag `[gate:N]` ở đầu subject lúc `TaskCreate` (xem `.claude/skills/ai-team-gate/SKILL.md`), không phải ở checkpoint.

Nếu có kiểm tra fail nhưng task vẫn được đánh dấu completed do lý do hợp lệ (hiếm, cần Team Lead xác nhận rõ), ghi rõ lý do đó trong `<evidence>`.

## Cập nhật project-state.json

Trường bắt buộc: `current_gate`, `gate_status`, `mode` (lean|standard|full), `active_teammates` (danh sách agent type đang chạy), `updated_at`. Xem schema mẫu tại `.ai-team/project-state.json` (được khởi tạo từ `project-state.json.template` lúc cài đặt).

## Ghi quyết định vào decision-log.md

Mỗi quyết định kiến trúc/nghiệp vụ quan trọng, mỗi phản hồi phê duyệt của Product Owner đều phải có một entry: thời điểm, nội dung quyết định, lý do, ai quyết định. Không ghi tiểu tiết vụn vặt (ví dụ đổi tên biến) — chỉ ghi quyết định có ảnh hưởng đến hướng đi.

## Ràng buộc tiết kiệm token

Không đọc lại toàn bộ `decision-log.md`/`task-checkpoints.md` nếu file đã dài — chỉ đọc phần liên quan đến gate/task hiện tại (dùng `Grep`/`tail` thay vì `Read` toàn file khi file lớn).

# RentFlow — Chỉnh sửa hợp đồng và Production deploy

Ngày cập nhật: 30/12/2026

## Trạng thái

**IMPLEMENTED — TESTED — BACKEND DEPLOYED TO PRODUCTION**

## Phạm vi đã triển khai

- Owner có thể chỉnh sửa giá thuê tháng, ngày kết thúc và ghi chú của hợp đồng đang hiệu lực từ trang Chi tiết hợp đồng.
- UI có trạng thái lưu, chặn nhấn lặp, kiểm tra ngày kết thúc và tải lại chi tiết sau khi lưu.
- Flutter gọi `PATCH /api/contracts/:id/terms` qua Clean Architecture; không ghi trực tiếp Firestore và không fallback khi API lỗi.
- Backend xác thực Owner, kiểm tra hợp đồng/phòng/nhà/hồ sơ thuê/khóa phòng trong transaction, xác nhận snapshot hiện tại để chặn ghi đè thay đổi đồng thời, và ghi audit before/after.
- Snapshot các hóa đơn đã phát hành không bị sửa. Giá thuê mới áp dụng cho kỳ phát hành sau.
- Manager, Owner khác, hợp đồng không còn hiệu lực hoặc hợp đồng lưu trữ bị từ chối.
- Firestore Rules không thay đổi; Client SDK vốn không được phép cập nhật trực tiếp Contracts.

## Kiểm thử

- Backend Emulator full suite: **82/82 PASS**, gồm sửa hợp đồng, retry idempotent, stale snapshot conflict, quyền Owner/Manager, không sửa invoice snapshot và hai cập nhật đồng thời.
- Flutter full suite: **194/194 PASS**.
- `flutter analyze`: PASS.
- `node --check` cho routes/controller/service/repository thay đổi: PASS.
- `git diff --check`: PASS.
- Staging deployment readiness: `ready`, `environment=staging`; PATCH không token trả 401 và không ghi dữ liệu.
- Production deployment readiness qua Vercel CLI: `ready`, `environment=production`; PATCH không token trả `AUTH_TOKEN_REQUIRED` và không ghi dữ liệu.
- Không thực hiện sửa hợp đồng thật trên Production.

## Deploy

- Vercel Staging deployment: `dpl_4oW2wgdwsfHVoR5XUEStXzTmhXsC`.
- Vercel Production deployment: `dpl_ARXagW5xVnpSvsXM57JWGaRmzd7K`.
- Production URL: `https://rentflow-backend-production.vercel.app`.
- SHA-256 manifest của `backend/package.json`, lockfile, `src/` và `api/` lúc deploy: `f9e0c22d12dd1285121e4ba640e7268022aa82c625acacc9200b0c71f6ab7098`.
- Ruleset và Rules không thay đổi.

## Giới hạn nghiệm thu

Đã xác minh Backend Production readiness và từ chối request thiếu Firebase token. Chưa gửi request sửa hợp đồng đã xác thực tới Production vì thao tác đó sẽ thay đổi dữ liệu nghiệp vụ thật. UI integration đã được compile và Flutter regression PASS; acceptance chỉnh sửa qua tài khoản Owner trên Simulator/Production chưa thực hiện trong lượt này.

## Hotfix UI ngày 30/12/2026

- Simulator từng hiện assertion Flutter `InheritedElement.debugDeactivated` (`_dependents.isEmpty`). Log hệ thống không cung cấp stack trace Dart chi tiết.
- Chuyển form chỉnh sửa từ `StatefulBuilder` sang `_EditContractDialog` có state riêng; dialog nay sở hữu và dispose controller theo lifecycle widget. Cubit được lấy trước khi mở dialog, tránh phụ thuộc context cũ sau thao tác bất đồng bộ.
- Thêm test AppRouter/page-level cho mở, sửa, lưu và đóng dialog mà không ném exception.
- Full Flutter suite sau hotfix: **195/195 PASS**; `flutter analyze`: PASS; `git diff --check`: PASS.
- Đã build/chạy lại Flutter Production trên iPhone 17 Pro bằng cấu hình mặc định (`FIREBASE_ENV=production`, Firebase project `rentflow-2026`, Backend Production). Flutter VM service khởi động, không ghi nhận exception mới trong log phiên chạy.
- Backend và Rules không thay đổi trong hotfix này, nên deployment ID/Ruleset giữ nguyên.

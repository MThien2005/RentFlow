# PayOS Production operations and incident handling

Cập nhật: 30/12/2026

## Trạng thái hiện tại

- Backend Vercel Production: deployment `dpl_BGLUG1YykKmeDtS5H55YTEKhRurV`, trạng thái READY.
- Source manifest SHA-256: `04cc964342ae0e7103ec1869e77ad10fc6851e4d2dbd84626b4fc9db4a774719`.
- `GET /api/health/ready`: Firestore ready, `environment=production`, writes enabled.
- `GET /api/health/payos`: keyring, webhook callback, return URL và cancel URL đều được cấu hình (chỉ trả boolean).
- Chưa kết nối payOS Owner Production. Chưa đăng ký webhook, tạo link hoặc giao dịch Production.
- Owner xác minh kênh: tối đa 5 lần/Owner/60 giây; hủy checkout: tối đa 10 lần/Owner+hóa đơn/60 giây qua Firestore. IP-wide limiter chung còn theo từng Vercel instance.
- Firestore Rules không thay đổi. Ruleset đang live `340dbb1e-3018-4c96-a32d-30c5d80a9951`, SHA-256 `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`.
- Chưa deploy Rules candidate `11213f...` dù 131/131 PASS: candidate yêu cầu `contract_id` trên lời mời Tenant; kiểm tra Production chỉ đọc tìm thấy 1 lời mời `PENDING` legacy không có trường này. Không sửa hoặc xóa lời mời đó.
- Backup Rules nguyên byte: `docs/firebase/backups/rentflow-2026-340dbb1e-3018-4c96-a32d-30c5d80a9951-20261230T143053Z.rules` (metadata JSON cùng tên).

## Cấu hình Hosting

Năm biến sau nằm ở Vercel Production Secrets, không nằm trong Flutter, Firestore hoặc Git:

- `PAYOS_CREDENTIAL_ACTIVE_KEY_ID`
- `PAYOS_CREDENTIAL_KEYRING_JSON`
- `PAYOS_WEBHOOK_BASE_URL`
- `PAYOS_RETURN_URL`
- `PAYOS_CANCEL_URL`

Keyring chứa khóa AES 256 bit mã hóa riêng credentials của từng Owner. Giữ nguyên các key ID cũ khi còn document được mã hóa bằng khóa đó. Khi xoay khóa, thêm khóa mới vào keyring trước, chuyển `ACTIVE_KEY_ID`, sau đó mã hóa lại dữ liệu theo kế hoạch; không xóa khóa cũ trước khi kiểm kê và xác minh toàn bộ ciphertext. Không sao chép key hoặc credentials giữa Staging và Production.

## Kết nối Owner

1. Owner mở **Thiết lập thanh toán online** trong ứng dụng Production.
2. Owner nhập Client ID, API Key và Checksum Key trực tiếp trên thiết bị.
3. Backend lưu tạm envelope AES-GCM đã mã hóa, gọi payOS `confirm-webhook`, xác minh probe có chữ ký rồi mới đánh dấu kết nối thành công.
4. Trước khi xác nhận, kiểm tra với Owner rằng webhook của kênh này có thể chuyển sang RentFlow. PayOS có thể cập nhật/ghi đè webhook đang dùng cho kênh đó. Chỉ tiếp tục trên kênh dành cho RentFlow hoặc sau khi Owner xác nhận thay đổi callback là chủ đích.
5. Kết nối thành công không tự bật checkout nếu Owner chưa bật chức năng.

Không đưa credentials vào chat, email, issue, log hoặc source. Không dùng khoản thanh toán thật để thử kết nối.

## Luồng thanh toán

1. Tenant đăng nhập Firebase; Flutter gửi ID token tới `POST /api/payments/invoices/:invoiceId/checkout`.
2. Backend xác minh token, tra hồ sơ nghiệp vụ và phạm vi Tenant, đọc hóa đơn/số dư và khóa một payment order theo hóa đơn trong Firestore transaction.
3. Backend tạo order qua SDK chính thức; amount lấy từ số dư Firestore, không lấy từ payload của Tenant. Nếu provider timeout, order cũ được giữ để đối soát; không tạo order khác một cách mù quáng.
4. Tenant mở checkout URL/QR do payOS trả về. URL phải là HTTPS host được allowlist.
5. Webhook cần HMAC hợp lệ, SDK verification và trạng thái payment request do Backend truy vấn trực tiếp từ payOS. Redirect return/cancel không phải bằng chứng tiền đã thanh toán.
6. Firestore transaction khử trùng provider reference rồi cập nhật `Invoices`, `PaymentTransactions`, `ContractBillingSummaries`, `PayOSPaymentOrders`, `PayOSInvoiceLocks` và notifications. Giao dịch vượt số dư hoặc số liệu provider không khớp được lưu trạng thái cần đối soát; không tự cộng vào hóa đơn, không tự hoàn tiền.

## API nhanh

| Method và path | Vai trò | Ghi chú |
|---|---|---|
| `GET /api/health/payos` | Public | Chỉ boolean cấu hình, không có bí mật |
| `GET /api/payments/owner-channel` | Owner | Trạng thái kết nối và thông tin ngân hàng đã che theo nghiệp vụ; không trả credentials |
| `PUT /api/payments/owner-channel` | Owner | Kết nối/xác minh kênh; có side effect đăng ký webhook |
| `PATCH /api/payments/owner-channel` | Owner | Bật/tắt checkout |
| `DELETE /api/payments/owner-channel` | Owner | Ngắt kênh; orders đang tồn tại vẫn giữ được snapshot mã hóa để reconcile |
| `POST /api/payments/invoices/:id/checkout` | Tenant | Tạo hoặc tái sử dụng một order duy nhất |
| `GET /api/payments/invoices/:id/status` | Tenant | Đối soát trạng thái với payOS |
| `POST /api/payments/invoices/:id/cancel-checkout` | Owner | Chỉ mở khóa khi provider xác nhận trạng thái kết thúc |
| `POST /api/payments/payos/webhooks/:ownerId` | payOS | Chữ ký + provider-state verification |

Các request nghiệp vụ cần Firebase Bearer token trừ callback payOS; webhook dùng xác thực chữ ký riêng.

## Xử lý sự cố

### Tenant đã chuyển khoản nhưng hóa đơn chưa cập nhật

1. Không yêu cầu Tenant chuyển lại và không tạo payment link mới.
2. Ghi lại invoice ID và order code; không đưa bearer token hoặc credentials vào ticket.
3. Xem Vercel Runtime Logs theo `requestId`/event. Chỉ dùng event code/status đã được sanitize; không bật log request body.
4. Gọi API status qua app hoặc Backend đã xác thực; Backend truy vấn trạng thái payOS.
5. Đối chiếu `PayOSPaymentOrders`, `PayOSInvoiceLocks`, `PaymentTransactions`, `Invoices`, summary và notification bằng Admin read-only.
6. Nếu có provider transaction nhưng amount/order binding hoặc số dư không khớp, giữ nguyên `SUCCESS_UNALLOCATED`/`RECONCILIATION_REQUIRED`, xử lý theo quy trình đối soát thủ công. Không sửa invoice thành PAID bằng console/script, không tạo giao dịch giả, không hoàn tiền tự động.
7. Nếu webhook trả 5xx, giữ trạng thái chờ và để payOS retry; theo dõi request id, xác minh lại provider state bằng Backend. Không replay thủ công một body không xác thực.

### Checkout đang khóa hóa đơn

Không xóa lock trong Firestore. Dùng thao tác **Hủy yêu cầu thanh toán** của Owner; Backend gọi payOS cancel, truy vấn lại trạng thái và chỉ giải phóng khi provider xác nhận `CANCELLED`, `EXPIRED` hoặc `FAILED`. Nếu trạng thái chưa chắc chắn, giữ lock để ngăn tiền mặt và online ghi nhận đúp.

### Không kết nối được Owner channel

Kiểm tra boolean `/api/health/payos`, callback HTTPS route và Vercel log đã sanitize. Kiểm tra đúng project/deployment trước khi Owner thử lại. Không yêu cầu Owner gửi credentials cho đội hỗ trợ. Không bấm connect lặp nhiều lần khi provider chưa xác định kết quả; giữ yêu cầu pending để tránh đổi webhook lần nữa.

## Kiểm thử và giới hạn bằng chứng

- Staging order `492243288`: giao dịch thật 10.000 VND đã được payOS xác minh thành công trước lần nghiệm thu cuối.
- Staging AppRouter: Owner iPhone 17 Pro và Tenant iPhone 17 đều đọc cùng hóa đơn PAID, 10.000 đã trả, 0 còn lại, online method và một PaymentTransaction. Không tạo giao dịch mới trong nghiệm thu này.
- Auth/Firestore Emulator candidate Rules: 131/131; Backend: 79/79; Flutter: 193/193; AppRouter Owner/Tenant trên hai Simulator PASS; `flutter analyze`, Node syntax check, `npm audit --omit=dev --audit-level=low`, `git diff --check` đều PASS.
- Không có Production Owner channel để thử. Chưa có giao dịch Production; việc kết nối Owner Production cần thao tác có chủ đích do tác động đăng ký webhook.

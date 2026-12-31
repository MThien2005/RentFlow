# RentFlow payOS security audit — final implementation review

Ngày: 30/12/2026  
Phạm vi: Flutter payment flow, Backend routes/services/repositories, Firestore Rules baseline và candidate, Vercel Production health, dependency audit, Staging real-payment evidence và AppRouter acceptance. Đây là review source và regression có kiểm soát, không phải chứng nhận bảo mật tuyệt đối.

## Kết luận

Không phát hiện lỗ hổng Critical hoặc High trong các đường payOS đã triển khai. Không phát hiện bypass đăng nhập, cross-owner/tenant trong các test đã chạy, giả mạo số tiền qua payload, ghi thanh toán trùng trong replay, hoặc cập nhật invoice từ redirect URL.

Production Backend được deploy và keyring được cấu hình, nhưng chưa có Owner channel Production. Chưa đăng ký/chuyển webhook cho Owner Production, chưa tạo payment link và chưa giao dịch thật trên Production. Không tính phần này là nghiệm thu provider Production.

## Các phát hiện và mức độ

### P-01 — Rate limiting tổng quát chạy trong bộ nhớ từng Vercel instance

- **Mức:** Medium (API4, tiêu thụ tài nguyên/abuse resilience; không làm sai số dư trực tiếp).
- **Vị trí:** `backend/src/middlewares/rate-limit.middleware.js` (`Map` trong process); `backend/src/repositories/payos.repository.js` (`reserveCheckout`, `consumePersistentRateLimit`).
- **Nguyên nhân:** limiter IP tổng quát không chia sẻ giữa serverless instances. Checkout, status, Owner channel verification, và checkout cancellation hiện đã có giới hạn bền vững Firestore; limiter IP tổng quát vẫn không phải quota toàn deployment.
- **Ảnh hưởng:** Có thể tăng tải API giữa nhiều isolates; code hiện tại vẫn bảo vệ idempotency và không tạo nhiều order active cho một hóa đơn.
- **Khắc phục/giới hạn:** Thêm giới hạn bền vững cho xác minh kênh (5/Owner/60 giây) và hủy checkout (10/Owner+hóa đơn/60 giây), ngoài checkout/status controls. Không thêm Redis/dịch vụ trả phí; cần shared IP quota trước khi tăng tải.

### P-02 — Kết nối Owner payOS có tác động thay callback của kênh

- **Mức:** Medium (rủi ro vận hành/tích hợp ngoài hệ thống).
- **Vị trí:** `backend/src/services/payos.service.js` trong `connectOwnerChannel`; `lib/features/payment/presentation/pages/owner_payment_setup_page.dart` cảnh báo trước thao tác.
- **Nguyên nhân:** payOS `confirmWebhook` thêm/cập nhật webhook cho channel nên có thể thay callback cũ.
- **Ảnh hưởng:** Tích hợp khác dùng cùng channel có thể không nhận webhook.
- **Giảm thiểu:** UI yêu cầu Owner xác nhận cảnh báo; Production chưa kết nối kênh. Chỉ dùng channel dành cho RentFlow hoặc xác nhận đổi callback có chủ đích.

### P-03 — Khoản provider xác nhận nhưng không thể phân bổ tự động cần người xử lý

- **Mức:** Low (vận hành tài chính, fail-closed).
- **Vị trí:** `backend/src/repositories/payos.repository.js`, `applyProviderSnapshot`.
- **Nguyên nhân:** provider totals mismatch, giao dịch lớn hơn số dư, hoặc hóa đơn đã hủy.
- **Ảnh hưởng:** Hóa đơn không tự chuyển PAID; transaction evidence được giữ `SUCCESS_UNALLOCATED`, Owner nhận reconciliation notice. Không hoàn tiền tự động.
- **Khắc phục:** Dùng quy trình đối soát/read-only hướng dẫn trong `docs/production/payos-production-operations.md`; không sửa trạng thái bằng Admin script.

## Kiểm soát đã xác minh trong source và test

- **Auth/function authorization:** routes dùng Firebase token middleware và business-user resolver; Owner-only channel/cancel, Tenant-only checkout/status. Runtime lỗi IAM/provider được phân biệt với token bị từ chối trong middleware.
- **BOLA/cross-scope:** Backend lấy Owner, Tenant và hóa đơn từ AuthUidMappings/Users/Firestore, không tin role, ownerId, amount hay invoice status từ client. Integration tests có Owner/Tenant scope và từ chối ID ngoài phạm vi.
- **Credentials:** Mỗi Owner có document `OwnerPayOSChannels/{ownerId}`; credentials AES-256-GCM ciphertext, random IV, authentication tag và AAD chứa version/keyId/ownerId. Keyring chỉ ở Vercel Secret. DTO Owner không trả khóa. Test tamper, wrong key/owner và invalid key fail closed.
- **Webhook:** HMAC-SHA256 canonical verification dùng `timingSafeEqual`; SDK verifier và truy vấn trạng thái payment request authoritative từ payOS đều được gọi. Signed connection probe chỉ đánh dấu pending verification, không ghi giao dịch tài chính. Redirect return/cancel không xác nhận kết quả.
- **Replay/idempotency:** payment document ID được tạo từ hash của orderCode + provider reference. Replay lấy snapshot cũ nhưng transaction phát hiện payment document tồn tại; không cấp khoản lần hai. Provider create timeout tái sử dụng order code và reconcile thay vì submit order mới.
- **Race/overpayment:** thanh toán tiền mặt kiểm tra active payOS lock trong transaction; webhook cập nhật invoice/summary/payment/order/lock trong transaction. Provider payment vượt balance hoặc mismatch được lưu unallocated, không cộng quá số còn lại. Test cash-vs-webhook race và amount mismatch PASS.
- **Cancel/late webhook:** hủy checkout chỉ đóng lock khi payOS xác nhận trạng thái terminal; nếu chưa chắc chắn thì giữ lock. Webhook đến sau khi invoice CANCELLED không tự cấp tiền vào invoice, giữ transaction để đối soát.
- **Rules:** Client SDK bị chặn ghi payment order/lock/channel/PaymentTransactions và dữ liệu billing được chuyển sang Backend theo candidate regression. Production Rules không đổi trong lượt này vì baseline live khác candidate.
- **Logging/data:** log payment chỉ giữ request ID, status, sanitized code/stage; credentials, token, request body và checksum không log. Health trả boolean cấu hình.
- **Runtime/dependencies:** request body có giới hạn, provider timeout, retry tạo order tắt; `npm audit --omit=dev --audit-level=low`: 0 advisory tại thời điểm kiểm tra.

## Bằng chứng regression

- Flutter: **193/193 PASS**.
- Backend trên fresh Auth/Firestore Emulator: **79/79 PASS**.
- Firestore Rules candidate exact hash `11213f94609b4477ce379796132b982ed3c4663089a19843cbb4e08e52224de2`: **131/131 PASS**.
- Owner AppRouter trên iPhone 17 Pro: PASS; Tenant AppRouter trên iPhone 17: PASS; cả hai cùng đọc invoice Staging đã thanh toán 10.000 VND, 0 còn lại, phương thức online và không cho Tenant thanh toán lại.
- `flutter analyze`, `node --check` toàn bộ `backend/src` + `backend/test`, `git diff --check`: PASS.
- Rules suite được chạy bằng `firebase emulators:exec` từ config chỉ rõ candidate. Lượt chạy trước đó trên emulator có state cũ gây email trùng không được tính; fresh run 131/131 PASS.

## Production integrity

Production Backend deployment `dpl_BGLUG1YykKmeDtS5H55YTEKhRurV`, source manifest SHA-256 `04cc964342ae0e7103ec1869e77ad10fc6851e4d2dbd84626b4fc9db4a774719`. Readiness 200; payOS readiness bốn boolean true; return/cancel 200; unauthenticated Owner channel 401. Deployment ID and alias were verified through Vercel; no unsigned webhook request was issued after this deploy.

Ruleset live `340dbb1e-3018-4c96-a32d-30c5d80a9951`, SHA-256 `faa75cc0332115c3990b22b0b4cc9b7f642e61a97c9b7c23006f0f5405462538`; exact-byte backup có tại `docs/firebase/backups/`. Candidate `11213f...` passed 131 tests but requires `contract_id` for new/claimed Tenant invitations; a read-only Production inventory found one pending legacy invitation without that field. Candidate Rules were held to avoid stranding it; no Production document was changed.

Production keyring và callback config được lưu bằng Vercel Secrets. Chưa kết nối Owner channel; không chuyển webhook từ Staging, không có Production payment/order hoặc write nghiệp vụ. Real provider end-to-end chỉ có trên Staging order `492243288`.

## Giới hạn

- Không thử provider Production vì không có Owner channel và không được tạo giao dịch tiền thật.
- Chưa quan sát chuyển trạng thái từ UNPAID sang PAID trong một phiên Production; Staging transaction thật đã được xác minh trước đó, final UI read acceptance trên hai Simulator đọc trạng thái PAID hiện tại.
- Rate limiter IP toàn cục vẫn per-instance như P-01; sensitive payment flow có thêm persistent transaction limits/locks.
- Không có khẳng định hệ thống “bảo mật tuyệt đối”; việc audit này không thay cho pentest bên ngoài hoặc đánh giá vận hành/payOS Production.

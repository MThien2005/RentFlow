# Thanh lý hợp đồng qua Hybrid API

Tài liệu này mô tả phần thanh lý hợp đồng chạy trên Firebase Emulator. Backend
hiện bị khóa ở project `demo-rentflow`; chưa có cấu hình Production.

## Các lớp xử lý

```text
Flutter Page
  -> ContractTerminationCubit
  -> GetContractTerminationPreview / SubmitContractTermination
  -> ContractTerminationApiRepository
  -> HybridContractTerminationRepository
  -> ContractTerminationApiDataSource (Firebase ID token + HTTP)
  -> Express route
  -> authenticate middleware
  -> authorization middleware (AuthUidMappings -> Users)
  -> controller
  -> ContractTerminationService (validate request, derive Owner, hash request)
  -> ContractRepository (Firestore Admin transaction)
```

- `backend/src/routes/contract.routes.js`: khai báo hai đường dẫn API và yêu cầu
  đăng nhập, hồ sơ RentFlow đang hoạt động, vai trò Owner.
- `backend/src/controllers/contract-termination.controller.js`: nhận request,
  gọi service và chuyển lỗi nghiệp vụ thành HTTP status cùng mã lỗi.
- `backend/src/services/contract-termination.service.js`: kiểm tra định dạng
  dữ liệu, tiền cọc, ngày, lựa chọn hóa đơn và xác định `ownerId` từ hồ sơ đã
  xác thực. Request không được cung cấp Owner ID hoặc trạng thái thanh toán.
- `backend/src/repositories/contract.repository.js`: đọc dữ liệu Firestore thật;
  transaction kiểm tra lại trạng thái hiện tại, tổng thanh toán, hóa đơn nháp,
  summary, phòng và khóa phòng trước khi ghi kết thúc hợp đồng, giải phóng phòng,
  cập nhật summary và tạo thông báo Tenant.
- `lib/features/contract/domain/`: hợp đồng repository API, preview entity và
  use case. Domain không phụ thuộc `HttpClient`.
- `lib/features/contract/data/datasources/contract_termination_api_data_source.dart`:
  lấy Firebase ID token hiện tại, gửi Authorization Bearer, áp timeout và đổi lỗi
  mạng/HTTP thành lỗi hiển thị được. Không log token.
- `lib/features/contract/data/repositories/hybrid_contract_termination_repository.dart`:
  triển khai domain contract bằng datasource.
- `lib/app/rentflow_app.dart` và `lib/app/router/app_router.dart`: cấu hình API
  repository trong DI và truyền use case cho màn hình hiện có.

## API

### Preview

```http
GET /api/contracts/:id/termination-preview
Authorization: Bearer <Firebase ID Token>
```

Trả `success`, một snapshot rút gọn của hợp đồng/phòng/người thuê, danh sách hóa
đơn (loại, kỳ, trạng thái, tổng, đã trả, còn lại), `canTerminate` và `blockers`.

### Terminate

```http
POST /api/contracts/:id/terminate
Authorization: Bearer <Firebase ID Token>
Content-Type: application/json
```

Body gồm ngày dọn đi, lý do/ghi chú, các số tiền tiền cọc, xác nhận hoàn tiền
thực tế, lựa chọn hóa đơn tất toán và ID hóa đơn tất toán nếu đã chọn. Backend
không coi quyết định hoặc ID đó là bằng chứng đã thanh toán; nó đọc lại hóa đơn.

HTTP 401 là token thiếu/sai; 403 là hồ sơ hoặc vai trò không được phép; 404
không xác nhận sự tồn tại của hợp đồng ngoài Owner; 409 là điều kiện dữ liệu
không đạt hoặc hợp đồng đã kết thúc bởi request khác. Retry cùng nội dung sau
khi transaction thành công được trả idempotent; retry khác nội dung bị conflict.

## Chạy và kiểm tra trên Emulator

1. Chạy Auth/Firestore Emulator với `firebase.contract-termination.emulator.json`.
2. Seed demo theo `docs/testing/contract-termination-emulator-demo.md`.
3. Chạy backend tại `127.0.0.1:3000` với project `demo-rentflow` và host emulator
   `127.0.0.1:9199`/`127.0.0.1:8099`.
4. Chạy Flutter với `FIREBASE_EMULATORS=true`,
   `CONTRACT_BILLING_SUMMARIES=true` và
   `API_BASE_URL=http://127.0.0.1:3000`.
5. Đăng nhập tài khoản Owner demo, mở một hợp đồng D01, preview điều kiện rồi
   thanh lý. Tenant demo đọc lịch sử hợp đồng/thông báo từ cùng Firestore.

Development/test startup từ chối nếu project hoặc hai Emulator host không
đúng. Production source dùng ADC, từ chối Emulator host và project demo, nhưng
chưa được triển khai. Không đổi project ID để kết nối Production.

## Rules và giới hạn triển khai

`firestore.hybrid.contract-termination.proposed.rules` là Rules ứng viên riêng
cho Emulator. Bản hiện tại chặn Client SDK cập nhật `Contracts` (bao gồm thanh
lý), ghi `Invoices`, `InvoiceDetails`, `PaymentTransactions`, và audit/pointer
xóa hóa đơn. Contract creation vẫn dùng đường Client SDK được Rules kiểm tra
và tạo summary trong cùng thao tác. Các thao tác billing/termination đã chuyển
phải đi qua Backend. Rules đọc invoice vẫn giới hạn Owner/Manager/Tenant; DRAFT
không hiển thị cho Tenant.

SHA-256 candidate hiện tại: `866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.
Bản Rules trước khi chuyển billing ghi Backend được giữ nguyên byte tại
`firestore.hybrid.contract-termination.pre-backend-billing.rules` (SHA-256
`4906879f06f307bb98e01c9e74cae0ec785a18c65e3f13380b16596a5c0ecc01`). Source
Rules giảm từ 187.628 xuống 146.606 bytes; đây chỉ là kích thước source, không
phải executable.

Candidate cũ đo được **280.138 executable bytes**. Candidate hiện tại được đo
qua Firebase Rules API bằng Ruleset và Release probe có tên riêng, không thay
Release `cloud.firestore`: **219.741 executable bytes**, giảm **60.397 bytes**
và còn **36.259 bytes** so với giới hạn 256.000. Probe Release/Ruleset đã được
xóa sau phép đo; Ruleset và Release Production trước/sau phép đo đều giữ
nguyên. SHA-256 candidate được xác minh trước phép đo là
`866ab36b33020dd76c59c6fc3ed568e88bf22824f6a3497bff2adb87826d6ae8`.

Admin SDK vượt qua Firestore Rules nên Backend phải kiểm tra lại mọi điều kiện
quyền, quan hệ dữ liệu và công thức trong transaction. Invoice issuance,
unpaid deletion, cash payment và termination được thực hiện qua HTTPS Backend;
Rules chặn các đường ghi Client SDK tương ứng. API lỗi không kích hoạt
fallback.

Production cutover đã hoàn thành ngày 2026-12-29. Production defaults bật
summary-backed billing và Hybrid API. Staging (`FIREBASE_ENV=staging`) và
Emulator (`FIREBASE_EMULATORS=true`) mặc định tắt hai cờ này và không có
Backend URL ngầm định; startup từ chối URL Production nếu hai môi trường này
bị cấu hình nhầm. Rules, ContractBillingSummaries và Backend được triển khai/
xác minh theo checkpoint trong
[`hybrid-production-cutover.md`](hybrid-production-cutover.md). Client cũ
không được phép phát hành, xóa hoặc xác nhận thanh toán trực tiếp sau khi
Rules chặn các đường ghi; cần phân phối bản Flutter tương thích. Sau Hybrid
write, không rollback về Rules cho phép legacy writes; tạm dừng Backend và
fix-forward.

# Tenant chưa liên kết và hóa đơn tất toán — 29/12/2026

## Kết quả

Đã sửa Backend để phân biệt Tenant profile với tài khoản đăng nhập:

- `tenant_id` là ID hồ sơ trong `Tenants` và bắt buộc phải khớp Tenant ID trên
  hợp đồng đang hiệu lực.
- `tenant_user_id` là ID document trong `Users`, có thể `null` khi hồ sơ chưa
  liên kết. Backend không nhận giá trị này làm căn cứ từ client.
- Khi hồ sơ đã liên kết, transaction đọc `Tenants`, `Users` và
  `AuthUidMappings`, kiểm tra role TENANT, trạng thái ACTIVE và mapping UID rồi
  mới lấy `Users` document ID làm `tenant_user_id` lưu trên invoice/details.
- Hồ sơ `UNLINKED`/`PENDING` chỉ được chấp nhận nếu `user_id` không có giá trị.
  Invoice thường và FINAL_SETTLEMENT vẫn được lập; thông báo Tenant không được
  tạo. Owner vẫn nhận thông báo, thanh toán và thanh lý vẫn dùng quan hệ hợp
  đồng/profile.
- Các request thanh toán/hóa đơn không phụ thuộc vào Tenant có tài khoản.
  Hành trình Tenant liên kết sau này đọc hóa đơn lịch sử theo từng Tenant
  profile và Owner; metadata tài khoản `null` được hỗ trợ. Direct document read
  vẫn kiểm tra hồ sơ đã liên kết, hợp đồng, Owner và quan hệ tài khoản.

## Nguyên nhân được xác minh

Firebase/Firestore không gây lỗi này. Vercel CDN request log cho ba
`POST /api/billing/invoices` trên deployment cũ `dpl_4og9gLipp64fpqU2zsVhjb8WGwpp`
ghi nhận HTTP 400. Request log không lưu response body. Runtime log cho chính
deployment đó không còn được giữ trong Hobby retention. Mã lỗi response không
thể phục hồi từ log Vercel.

Trong source của Backend trước sửa, `BillingService.issueInvoice` gọi
`assertId(invoice.tenant_user_id)` trước khi vào repository/transaction. Vì
Tenant profile chưa liên kết nên giá trị đúng là `null`; bước xác thực ID từ
chối trước bất kỳ thao tác Firestore nào. Chuỗi lỗi người dùng thấy
`tenant_user_id không hợp lệ` khớp với nhánh validation này. Không có bằng
chứng request đó đã tạo invoice/details/summary/notification; không đọc hoặc
thay đổi dữ liệu nghiệp vụ Production để điều tra.

## Tiền thuê

Tính tiền 24–29/12 gồm cả ngày đầu và ngày cuối: 6 ngày. Với tiền thuê tháng
6.500.000đ và tháng 12 có 31 ngày, `ACTUAL_DAYS` cho kết quả
`floor(6.500.000 × 6 / 31) = 1.258.064đ`. `InvoiceRentCalculator.suggestedMethod`
chọn ngày thực tế cho kỳ không đủ tháng; Owner vẫn chọn được `FULL_MONTH`.
Backend tính lại khoảng thời gian từ hợp đồng, kỳ và ngày dọn đi rồi xác nhận
snapshot/line amount trước transaction phát hành. Các invoice lịch sử không bị
sửa.

## Triển khai và kiểm chứng

- Vercel Staging project: deployment `dpl_7fNBKvvc5cjXahZ58fXpQngr1gy9`, READY,
  alias `rentflow-backend-staging.vercel.app`; GET readiness trả
  `environment=staging`, Firestore `ready`, writes enabled.
- Staging Owner AppRouter trên iPhone 17 Pro: PASS với Firebase Staging và
  HTTPS Backend; `/api/auth/me` và termination preview qua giao diện/test
  harness thành công. Staging acceptance của invoice replacement/payment
  fixture cũng PASS. Acceptance test tái dùng invoice ID cố định và chỉ tạo
  invoice nếu fixture chưa tồn tại; vì vậy không khẳng định lần chạy này đã
  phát hành invoice mới trên Staging. Việc phát hành mới được xác nhận qua
  Backend Emulator suite và Owner AppRouter Emulator suite.
- Staging Tenant AppRouter trên iPhone 17: PASS.
- Vercel Production project: deployment `dpl_GU8V7VmCprPzGWFBLCAUuDFaSBav`,
  READY và alias `rentflow-backend-production.vercel.app`.
- Production GET `/api/health/ready`: HTTP 200, `environment=production`,
  Firestore `ready`, `writesEnabled=true`. Không gọi API tạo invoice/payment/
  termination và không ghi Firestore Production.
- Backend manifest SHA-256 tại thời điểm deploy:
  `1f54bcaf8ae651c7be0e881dbd75c16e913e52eb9e769a73d0924cac24e6a959`.
- Backend Emulator suite: **38/38 PASS**, gồm invoice thường/tất toán cho
  profile chưa liên kết, profile đã liên kết, spoof `tenant_user_id`, payment,
  idempotency, summary và termination notification gating.
- Tenant Invoice Rules candidate: **4/4 PASS**; Owner read-only Rules:
  **3/3 PASS**. Rules candidate SHA-256 vẫn
  `37d70034d393c5d861be5c0bcbfb2ecc1d997bb7d42c476fc9be6e6dccdaff01`.
- Owner invoice AppRouter trên iPhone 17 Pro + Emulator: PASS, invoice thường,
  FINAL_SETTLEMENT, duplicate denial và Client SDK write denial.
- Tenant invoice AppRouter trên iPhone 17 + Emulator: **4 PASS, 2 SKIPPED**.
  Hai test còn skip bởi guard lịch sử `LEGACY_PAYMENT_RULES` và
  `BILLING_SHARED_INVOICE`; test mới Tenant liên kết sau khi invoice phát hành
  PASS.
- Flutter suite gần nhất: **174/174 PASS**. `flutter analyze` và
  `git diff --check`: PASS.

## Giới hạn Production còn phải kiểm tra trực tiếp

Vercel Hobby không còn runtime entries cho deployment cũ trong thời gian của
ba HTTP 400, nên không thể lấy mã validation từ log. Nguồn code cũ và thông
báo app đủ xác định nhánh validation, nhưng bản sửa chưa được kiểm chứng bằng
một request có Firebase ID token Owner Production trên deployment mới. Hiện
Simulator được build/đăng nhập bằng Staging để acceptance, và không dùng lại
hay trích xuất token Production. Vì vậy chưa kết luận được
`/api/auth/me` hoặc `termination-preview` qua phiên Owner Production sau deploy;
readiness chỉ chứng minh process và Firestore dependency hoạt động.

Không deploy Firestore Rules, không migration, không thay đổi Production data.
Không cần deploy Rules cho hotfix Backend này.

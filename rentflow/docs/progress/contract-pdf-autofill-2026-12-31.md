# Checkpoint: tự điền hợp đồng PDF

Ngày cập nhật: 31/12/2026

## Trạng thái

- Implementation Flutter/Backend hoàn tất; API `POST /api/contracts/:id/documents/generate` chạy end-to-end.
- AppRouter acceptance Staging trên iPhone 17 Pro: PASS; dùng phiên Owner Staging, Firebase/Firestore Staging và Backend HTTPS thật, tạo file, mở preview.
- Backend Staging: `dpl_4yUSDFcc3wGatC7rpUBgFFRkVa2h`; request tạo PDF gần nhất trả HTTP 200.
- Backend Production: `dpl_DGdnNZTR8uADZNLXf3BgT8heh5Hz`; deploy sau khi acceptance Staging và regression PASS. Readiness đã xác minh `environment=production`, Firestore ready, writes enabled.
- Không sửa Firestore Rules/schema và không ghi dữ liệu nghiệp vụ Production.
- Flutter Production mặc định đang được chạy trên iPhone 17 Pro và iPhone 17; xem tình trạng phiên ở phần cuối checkpoint.

## Đã hoàn thành

- Đọc `lib/ARCHITECTURE.md`, schema Contract/Property/Room/Tenant và route/DI hiện hữu.
- Backend xác thực bằng middleware hiện hành, giới hạn Owner, lấy dữ liệu chỉ từ Contract liên kết và transaction đọc Firestore để đối chiếu owner/property/room/tenant.
- Backend nhận PDF tối đa 2 MiB, giới hạn 20 trang; PDF scan/OCR, PDF ký số hoặc file không hợp lệ bị chặn. Chỉ điền trường nhận diện chắc chắn; tên/giá trị không vừa hoặc nhãn mơ hồ được giữ lại cho Owner xem lại.
- Chọn nhà/phòng/hợp đồng, lưu một mẫu riêng theo Firebase Auth UID trong app sandbox, tạo PDF, hiển thị trường cần xem lại, mở bằng viewer hệ điều hành và chia sẻ/lưu qua sheet OS.
- Đầu ra và mẫu không được lưu lên Firestore/Storage hay filesystem Vercel dài hạn. Không ghi PII/PDF vào log.
- Có PDF fixture tổng hợp, endpoint HTTP integration test với Auth+Firestore Emulator, kiểm tra Owner khác/Manager/Tenant và Contract không bị thay đổi.
- Render PDF hai trang tổng hợp với PDFKit và đã kiểm tra trực quan cả hai trang; label không bị che/chồng lên dữ liệu.

## Test gần nhất

- Backend toàn suite trên `demo-rentflow` Auth+Firestore Emulator: 95/95 PASS.
- Flutter full suite: 203/203 PASS.
- AppRouter Staging Owner trên iPhone 17 Pro: PASS; dropdown chọn nhà/phòng/hợp đồng, gọi endpoint Staging HTTPS, tạo PDF và mở trang preview. Vercel log ghi POST route trả 200.
- Readiness Backend Staging: PASS, `environment=staging`, Firestore ready.
- Readiness Backend Production sau deploy: PASS, `environment=production`, Firestore ready.
- `flutter analyze`: PASS, không có issue.
- `node --check src/services/contract-document.service.js`: PASS.
- `git diff --check`: PASS.
- `npm audit --omit=dev --audit-level=high`: PASS, 0 vulnerabilities.
- Fixture PDF hai trang được render và kiểm tra trực quan ở lượt trước; không chứa dữ liệu cá nhân thật.

## Tình trạng Simulator và việc còn lại

- iPhone 17 Pro: `flutter run` Production mặc định đã khởi chạy; runtime log xác nhận `project=rentflow-2026` và phiên Owner đã khôi phục.
- iPhone 17: `flutter run` Production mặc định đã khởi chạy trong phiên terminal riêng; screenshot xác nhận Tenant dashboard và hợp đồng hiện tại đã hiển thị.
- Không chạy generation trên Production vì không chọn tài liệu/hợp đồng thật hoặc tạo file từ dữ liệu người dùng Production. Production đã xác minh readiness/deployment; functional PDF generation đã nghiệm thu qua Staging.
- Không cần migration, Rules deploy hay dữ liệu thử nghiệm. Không commit/push.

## File thay đổi chính

- Backend: `backend/src/repositories/contract-document.repository.js`, `backend/src/services/contract-document.service.js`, `backend/src/controllers/contract-document.controller.js`, `backend/src/routes/contract.routes.js`, `backend/src/app.js`, dependency manifest/lock và integration/unit tests.
- Flutter: feature `lib/features/contract_document/**`, `lib/app/rentflow_app.dart`, `lib/app/router/app_router.dart`, generated plugin registrants, `pubspec.yaml`/`pubspec.lock`, widget test.
- Staging-only acceptance: `integration_test/staging_live_session_acceptance_test.dart` và `integration_test/fixtures/contract-template-synthetic.pdf`.
- Tài liệu: `docs/architecture/contract-pdf-autofill.md`.

## Deployment và source fingerprints

- Staging deployment: `dpl_4yUSDFcc3wGatC7rpUBgFFRkVa2h`.
- Production deployment: `dpl_DGdnNZTR8uADZNLXf3BgT8heh5Hz`.
- SHA-256 `backend/src/services/contract-document.service.js`: `a19fb7d9f43090eea7b1c233b4b0d2d44cd2bc0cd9a57cde0d4e74b8a7dff070`.
- SHA-256 `backend/package-lock.json`: `ac0f147c054907b71aaf74a20b49bd0417ce1d019ea03169acf3e9e00400e8db`.
- Vercel workspace link đã được phục hồi về `rentflow-backend-staging`; file tạm `.env.local` do Vercel CLI sinh ra đã bị xóa.


## Cập nhật khắc phục nhận diện và căn chỉnh (2026-12-31)

### Implementation hiện tại

- Parser thêm alias tiếng Việt và xử lý Unicode/whitespace/punctuation với offset map về text PDF gốc; nhận nhiều trường trên cùng một dòng và nhãn/colon/dotted placeholder bị PDF.js tách item.
- Gỡ alias chung `người thuê` để tránh lấy nhầm tiêu đề Bên B làm họ tên. Giữ phân loại section A/B.
- Mask vùng placeholder thu hẹp; vị trí ghi dùng tỷ lệ glyph đo từ text gốc để không che nhãn hoặc đơn vị. Baseline lấy từ PDF.js. Không hardcode tọa độ theo mẫu.
- API response có `X-RentFlow-Pdf-Field-Statuses`; Flutter hiển thị “Kết quả nhận diện” và các trường cần Owner rà soát. Thiếu dữ liệu/không có vị trí/không đủ chỗ được phân loại riêng; không tự ghi bổ sung vào Firestore.
- Các trường chỉ được điền từ quan hệ Contract → Tenant/Room/Property đã xác minh. `hometown` không được xem là địa chỉ thường trú; đơn giá utility chỉ lấy từ snapshot hợp đồng nếu có. Không lấy Tenant hiện tại của phòng thay cho Tenant thuộc hợp đồng lịch sử.

### Kết quả mới xác minh

- Backend tests: 97/97 PASS (Auth + Firestore Emulator `demo-rentflow`).
- Flutter tests: 203/203 PASS.
- Flutter analyze: PASS; `git diff --check`: PASS.
- Backend contract PDF focused tests: 12/12 PASS.
- AppRouter Staging trên iPhone 17: PASS. Test xác nhận app dùng Firebase project `rentflow-staging-2026`, đăng nhập Owner Staging, đọc contract fixture, chọn property/room/contract, gọi Backend HTTPS, nhận PDF và mở preview. Không tạo/sửa document nghiệp vụ.
- Vercel Staging deployment chứa parser/status changes: `dpl_7ViB35voPZgEc6dUaAzkauvRtTi5`, `READY`; readiness hiện tại `environment=staging`, Firestore `ready`, writes enabled. Source fingerprint local `backend/src/services/contract-document.service.js`: `1041f9cc99655c68312d85417949c1e5742a541d1effaa76cec21365a9ebd269`.
- Fixture synthetic nhiều trang đã render và kiểm tra trực quan; nhãn/đơn vị và nội dung điền không chồng lấn trong fixture. Kết quả này không chứng minh căn chỉnh/font của mẫu 5 trang thật.

### Blocker nghiệm thu mẫu thật và Production

Không tìm thấy file PDF 5 trang Owner đã dùng trong thư mục dự án, Downloads, Desktop hoặc Documents. AppRouter acceptance hiện dùng `integration_test/fixtures/contract-template-synthetic.pdf`, không phải mẫu thật. Chưa nhận được đường dẫn file hoặc `contract_id` Production. Vì vậy chưa thể xác minh các trường cụ thể, dữ liệu Firestore của đúng hợp đồng, render đủ năm trang, không lẫn người thuê giữa hợp đồng cùng phòng, hoặc font/alignment trên chính mẫu. Chưa đọc dữ liệu Production và không deploy thay đổi parser lên Production.

Tiếp tục sau khi Owner cung cấp đường dẫn PDF 5 trang trên Mac và `contract_id` đang thử. Khi có, chỉ đọc contract/property/room/tenant liên quan ở Production; không log PII, không sửa dữ liệu. Tạo bản fixture đã ẩn danh, kiểm thử ba hợp đồng/contract lịch sử và render toàn bộ trang. Chỉ cân nhắc deploy Production sau các bước đó PASS. Rules/schema/Production data không đổi trong lượt này.

# Authentication: trạng thái chuẩn bị triển khai

> Tài liệu lịch sử của giai đoạn trước, không phản ánh trạng thái hiện tại.
> Xem [AUTH_IMPLEMENTATION_REPORT.md](AUTH_IMPLEMENTATION_REPORT.md) để biết
> trạng thái triển khai và kết quả kiểm thử mới nhất.

## Kết luận

**Chưa sẵn sàng deploy.** Functions mới là prototype chạy cục bộ; ứng dụng
Flutter vẫn dùng `MockAuthRepository`, chưa kết nối các callable. Chưa có
kiểm thử đầu-cuối Flutter với emulator hoặc Firebase production. Không deploy,
không thay đổi Rules hay dữ liệu production trong đợt kiểm tra này.

## Cập nhật lần tiếp theo

- Theo chấp thuận của người dùng, mapping được tạo mới có thêm
  `registration_request_hash`, SHA-256 của UID, email, role server gán và dữ
  liệu đăng ký sau khi bỏ khoảng trắng ở hai đầu tên/số điện thoại. Hash không
  chứa mật khẩu, nhưng vẫn là dữ liệu giả danh; cần bảo vệ và đánh giá chính
  sách lưu giữ. Mapping cũ không có hash không được miễn giới hạn.
- Retry được miễn lượt khi token/email hợp lệ, request chỉ chứa các field cho
  phép và hash, mapping, profile, trạng thái tài khoản cùng hồ sơ Tenant
  (nếu có) khớp và hợp lệ. Request thay đổi hoặc hồ sơ không nhất quán không
  được miễn. Các giới hạn và việc lấy IP production vẫn cần xác minh như dưới.
- Emulator Node 22: 13/13 test đạt, gồm 12 retry Owner đồng thời không thay đổi
  bộ đếm, request thêm role bị từ chối, request thay đổi bị giới hạn, hồ sơ
  Tenant/mapping sai bị từ chối, và giới hạn đồng thời. Chưa kiểm thử toàn bộ
  tình huống end-to-end Tenant hoặc lỗi mạng.
- Đã thêm `cloud_functions` 5.6.2 và các data source Firebase Auth/Functions,
  cùng repository thử nghiệm. Repository thử nghiệm chỉ chấp nhận access
  `OWNER`; Tenant/Manager bị từ chối, chưa có màn hình chờ. Nó **chưa được
  đăng ký trong ứng dụng**; đăng ký, xác minh email, khôi phục phiên, điều hướng
  và reset password chưa được nối vào Cubit/UI. Không xem các lớp này là hoàn
  chỉnh hoặc sẵn sàng production.
- `flutter analyze` đạt, `flutter test` đạt 63 test; ba test repository mới dùng
  fake, không phải Firebase Emulator. Test widget hiện có báo cảnh báo chạm
  ngoài màn hình. Chưa chạy Flutter Auth với Emulator.

## Môi trường và dependencies

- Node.js 22.23.5 và npm 10.9.9 từ bản cài trong thư mục phiên; không thay
  đổi Node mặc định của máy. `functions/package.json` khai báo Node 22.
- `firebase-admin` 14.5.1, `firebase-functions` 7.4.0; override
  `@firebase/database-compat` 2.1.7 để tương thích Node 22.
- Chạy Firebase CLI bằng Node 22 trực tiếp: lệnh `firebase` cài bằng Homebrew
  có shebang trỏ tới Node mặc định và nếu chạy trực tiếp sẽ dùng Node 26.
- Flutter bổ sung `cloud_functions` 5.6.2; chưa kết nối vào luồng ứng dụng.

## Callable prototype

Các callable `registerOwner`, `registerTenant`, `getMyProfile` yêu cầu Firebase
ID token hợp lệ, tài khoản không bị vô hiệu hóa và email đã xác minh.
Đăng ký lấy UID/email từ Auth, role cố định theo callable. Profile được tạo
bằng transaction; mapping `AuthUidMappings/{uid}` chứa `user_document_id`,
`user_id`, `created_at`. Tenant tạo với `user_id` trỏ Users document ID và
`link_status = PENDING`. Retry không ghi đè profile; dữ liệu trùng hoặc mapping
không nhất quán bị từ chối. Manager không có quyền truy cập nghiệp vụ qua
prototype; Tenant `LINKED` cũng bị từ chối cho đến khi xác minh liên kết thật.

Giới hạn đăng ký dùng collection `AuthRegistrationLimits`: IP 10/15 phút,
email 3/30 phút, UID 3/10 phút. Không có giới hạn tổng toàn hệ thống. Retry đủ điều kiện được miễn theo cập
nhật ở trên; các request khác vẫn bị tính giới hạn.

## Kết quả kiểm tra

- Auth, Firestore và Functions Emulator của `demo-rentflow`, Node 22:
  `npm test` đạt 12/12. Đã kiểm tra retry và đăng ký đồng thời cùng UID,
  mapping thiếu/không nhất quán, tenant pending, profile bị khóa/thiếu, đầu vào
  không hợp lệ, xác minh email, giới hạn và một trường hợp đồng thời.
- `npm audit`: 0 lỗ hổng được báo cáo; `node --check` thành công cho source và
  test JavaScript.
- `flutter analyze`: không có lỗi; `flutter test`: 60 test đạt. Các test này
  không chứng minh Flutter Auth hoạt động với Firebase.
- `git diff --check`: đạt. Không kiểm thử Android/iOS kết nối Auth thật.
- Lần chạy đầu dùng Node 26 và thất bại callable không được tính là bằng chứng
  Node 22. Emulator có cảnh báo metadata lookup, nhưng các test sau đó đều đạt.

## Vấn đề còn chặn

1. Flutter chưa nối data source Firebase Auth/Functions, đăng ký, xác minh
   email, khôi phục phiên, quên mật khẩu hoặc điều hướng theo access backend.
   Các màn hình và guard hiện tại vẫn dùng logic demo, không được xem là
   cơ chế phân quyền production.
2. Chưa có luồng Manager đổi mật khẩu an toàn hoặc xác minh assignment thật;
   chưa có xác minh liên kết Tenant. Không bật truy cập nghiệp vụ cho các
   trường hợp này.
3. Chưa xác minh cách lấy IP thực đáng tin cậy qua proxy Cloud Functions
   production. Emulator thiếu `request.ip` và dùng loopback riêng cho
   `demo-rentflow`; test này không chứng minh giới hạn IP production hiệu quả.
4. ID giới hạn là SHA-256 của email/IP/UID, chỉ là giả danh chứ không phải
   bí mật; `expires_at` không tự xóa dữ liệu nếu chưa cấu hình TTL. Cần xác
   định chính sách lưu giữ, TTL và bảo vệ truy cập trước deploy.
5. Chưa kiểm thử đầy đủ các lỗi mạng, Firestore thất bại sau tạo Auth, retry
   request gián đoạn, Tenant qua callable, và tất cả luồng Flutter yêu cầu.
   Chưa đánh giá toàn diện quy tắc phân quyền cho các API nghiệp vụ tương lai.
6. Các hồ sơ mẫu hiện có có thể trùng UID hoặc thiếu field; prototype từ chối
   các trạng thái không nhất quán. Không migration hay sửa dữ liệu hiện có.

## File prototype

- `functions/index.js`, `functions/profile_service.js`,
  `functions/registration_limits.js`: callable, profile và giới hạn đăng ký.
- `functions/package.json`, `functions/package-lock.json`, `functions/.gitignore`.
- `functions/firebase.emulator.json`, `functions/test/firestore.emulator.rules`:
  chỉ cấu hình và Rules cho emulator, không phải Rules production.
- `functions/test/callable.test.js`, `functions/test/profile_service.test.js`,
  `functions/test/registration_limits.test.js`.
- `lib/ARCHITECTURE.md`: mô tả prototype và trạng thái mock.

## Trước và sau khi triển khai

Trước deploy cần hoàn thiện các mục chặn, kiểm thử end-to-end trên emulator,
xác nhận cấu hình Firebase Auth email/password, email xác minh, Functions
region/runtime, IAM service account, Firestore indexes/TTL và chính sách chi
phí/lưu giữ; rà soát schema mẫu và Security Rules hiện hành mà không tự nới
quyền. Chỉ triển khai sau khi được người dùng cho phép.

Sau deploy, với tài khoản kiểm thử được người dùng cho phép, xác nhận email,
đăng ký Owner/Tenant, đối chiếu Auth, Users, AuthUidMappings và Tenants; kiểm
tra đăng xuất/đăng nhập, từ chối tài khoản khóa, Tenant chờ liên kết, Manager
chưa có assignment, lỗi mạng và giới hạn. Không dùng tài khoản thật hoặc ghi
dữ liệu production khi chưa được cho phép.

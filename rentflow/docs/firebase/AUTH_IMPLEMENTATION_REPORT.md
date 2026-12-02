# Báo cáo triển khai Firebase Authentication

> Báo cáo lịch sử của phương án Functions. Flutter Auth hiện đang chuyển sang
> phương án Spark/Firestore trực tiếp; trạng thái mới và điều kiện triển khai
> xem [báo cáo production](AUTH_PRODUCTION_REPORT.md).

## Trạng thái

Owner và Tenant PENDING đã chạy qua Flutter thực tế trên iOS Simulator với
Auth, Firestore và Functions Emulator của `demo-rentflow`. Đây chưa phải xác
nhận sẵn sàng production: các giới hạn và kiểm thử còn thiếu được nêu bên dưới.
Không deploy, không sửa Firestore Rules production, không migration và không
ghi hoặc sửa dữ liệu Firebase production.

## Luồng đã nối

- Flutter dùng `FirebaseAuthRepository` qua data source và Cubit; mock chỉ
  được inject trong test. Widget không ghi Users, Tenants hoặc AuthUidMappings.
- Đăng ký Owner/Tenant tạo Auth account và gửi email xác minh. Trong cùng
  phiên, Flutter tự kiểm tra email mỗi 5 giây; khi đã xác minh, làm mới token
  và gọi callable tương ứng, rồi lấy `getMyProfile`, không yêu cầu nhập lại
  hoặc nhấn hoàn tất. Role và UID lấy từ backend, không lấy từ tab đăng nhập.
  Nếu callable thất bại, tài khoản Auth không bị xóa và thông tin đăng ký
  được giữ trong bộ nhớ để thử lại; sau khi khởi động lại cần nhập lại thông
  tin. Nếu hồ sơ đã tồn tại, retry phải khớp request ban đầu.
- `registerOwner` tạo Users và mapping trong transaction. `registerTenant`
  tạo thêm Tenants với `user_id` trỏ Users document ID và `link_status` là
  `PENDING`. Tenant pending chỉ thấy màn hình chờ, không được vào route thuê.
- Đăng nhập và khôi phục phiên kiểm tra email và gọi backend trước khi cấp
  quyền; thiếu hồ sơ đưa về trạng thái hoàn tất đăng ký, mapping sai hoặc tài
  khoản bị khóa bị từ chối. Đã nối gửi lại email xác minh, gửi email đặt lại
  mật khẩu và đăng xuất. Khi đăng xuất lỗi, quyền trong ứng dụng bị thu hồi và
  báo lỗi; phiên Firebase có thể vẫn tồn tại.
- Backend chưa xác minh liên kết Tenant hoặc assignment Manager; cả Tenant
  LINKED lẫn Manager đều chưa được phép vào nghiệp vụ qua Firebase Auth.
  Dashboard Owner và các feature khác vẫn dùng dữ liệu mock.

## Callable và giới hạn

`registerOwner`, `registerTenant` và `getMyProfile` là callable region
`us-central1`: yêu cầu Firebase ID token hợp lệ, user không bị vô hiệu hóa và
email đã xác minh. Hai callable đăng ký chỉ nhận họ tên/số điện thoại; role
được cố định phía server. Backend kiểm tra trạng thái profile và mapping,
không ghi đè profile xung đột. `getMyProfile` từ chối mapping thiếu hoặc sai.

Giới hạn đăng ký: IP 10/15 phút, email 3/30 phút, UID 3/10 phút. Retry thành
công cùng UID, cùng callable và fingerprint chỉ được miễn sau khi mapping và
profile hợp lệ được kiểm tra. Mapping mới có `registration_request_hash` theo
thỏa thuận; mapping cũ thiếu hash không được miễn giới hạn. Collection
`AuthRegistrationLimits` lưu các lượt và `expires_at`.

## Chạy Emulator

Cần Flutter, iOS Simulator hoặc Android Emulator, Java và Node 22. Với Node 22
đã có trên máy, gọi Firebase CLI bằng chính Node 22 (không gọi wrapper nếu
wrapper có shebang trỏ sang phiên bản khác):

```sh
node --version  # phải là 22.x
node /opt/homebrew/bin/firebase emulators:exec \
  --project demo-rentflow --config functions/firebase.emulator.json \
  --only firestore,auth,functions \
  'npm --prefix functions test'
```

Ports: Auth `9099`, Firestore `8089`, Functions `5009`. Chạy Flutter chỉ
trong khi các emulator đang chạy, ví dụ:

```sh
flutter test integration_test/owner_auth_emulator_test.dart \
  integration_test/owner_auth_ui_emulator_test.dart \
  -d <ios-simulator-id> --dart-define=FIREBASE_EMULATORS=true
```

Android Emulator cần thêm `--dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2`.
Cấu hình này chỉ dành cho phát triển; nếu không bật cờ emulator, ứng dụng dùng
cấu hình Firebase mặc định. Không chạy kiểm thử với project thật. Native iOS
có thể tự khởi tạo default app, nên code emulator dùng named app
`rentflow-demo`. Test dùng các tài khoản `example.invalid` và chỉ ghi vào
emulator; test thao tác Firestore emulator trực tiếp để dựng trạng thái lỗi,
không mở Rules production.

## Kết quả kiểm thử

| Nhóm | Kết quả và phạm vi |
| --- | --- |
| Node | Node 22.23.5, npm 10.9.9; Functions emulator xác nhận dùng Node 22. Node mặc định máy là 26 và không dùng cho kết quả này. `npm install --engine-strict` đã đạt ở giai đoạn trước; `npm audit` 0 lỗ hổng được báo cáo; `node --check` đạt cho source và test. |
| Functions Emulator | 13/13 đạt: callable Owner, token/email, retry đồng thời và bộ đếm, request đổi role/dữ liệu, profile/UID trùng, mapping và Tenant không nhất quán, Tenant PENDING, trạng thái khóa, ba ngưỡng và request đồng thời. Một số ca Tenant được kiểm thử trực tiếp service trên Firestore Emulator, không phải qua callable. |
| Flutter iOS + Emulator | 3/3 đạt: kiểm thử repository Owner gồm thiếu profile, retry, đăng nhập, tài khoản khóa, mapping sai và Functions không kết nối; Owner và Tenant qua UI/Cubit tự hoàn tất sau xác minh, không nhập lại; xác nhận không tạo Users trước xác minh và kiểm tra Users/Tenants trong Firestore Emulator; vào Dashboard Owner hoặc màn hình Tenant PENDING, dựng lại widget để khôi phục và chặn route Tenant dashboard. |
| Flutter | `flutter analyze` sạch; `flutter test` 70/70 đạt. Test widget hiện có cảnh báo một lần tap ChoiceChip ngoài màn hình; không tính cảnh báo là kiểm chứng tương tác đó. |
| Git | `git diff --check` đạt cho tracked diff; không bao gồm các file chưa được Git theo dõi. |

Test fake về lỗi và sign-out không thay thế kiểm thử Emulator. Chưa kiểm thử
Android, khôi phục sau đóng/mở toàn bộ process, token hết hạn/revoked thực tế,
gửi lại email qua UI, email trùng qua Emulator, hoặc lỗi Auth mạng. Chưa mô
phỏng Firestore ghi thất bại sau tạo Auth rồi khôi phục hoàn toàn qua Flutter;
chưa kiểm chứng retry Tenant qua callable Flutter và số lượng documents sau
retry. Gửi reset được kiểm tra trên Emulator, chưa kiểm tra phát email thực.

## File và dependency liên quan

- `lib/core/network/firebase_environment.dart`, `lib/main.dart`,
  `lib/app/rentflow_app.dart`, `lib/app/router/app_router.dart`,
  `lib/app/router/app_routes.dart`: khởi tạo, DI và điều hướng.
- `lib/features/auth/data/datasources/firebase_auth_data_source.dart`,
  `auth_functions_data_source.dart`, `data/repositories/firebase_auth_repository.dart`:
  Firebase SDK và callable. `mock_auth_repository.dart` được giữ cho test.
- `lib/features/auth/domain/entities/auth_user.dart`,
  `domain/repositories/auth_repository.dart`, `domain/usecases/manage_auth_session.dart`,
  `presentation/bloc/auth_cubit.dart`, `auth_state.dart`,
  `presentation/pages/login_page.dart`, và các widget login/registration:
  contract, trạng thái và UI.
- `functions/index.js`, `profile_service.js`, `registration_limits.js`,
  `package.json`, `package-lock.json`, `firebase.emulator.json`,
  `test/`: callable, transaction, rate limit và test. Rules trong `functions/test`
  chỉ dành cho emulator.
- `integration_test/owner_auth_emulator_test.dart`,
  `integration_test/owner_auth_ui_emulator_test.dart`,
  `test/features/auth/`, `test/widget_test.dart`,
  `test/features/manager/manager_flow_test.dart`: kiểm thử và inject mock.
- `pubspec.yaml`, `pubspec.lock`, `ios/Podfile.lock`, Android debug manifest
  và plugin registrants: dependency/cấu hình chạy. `lib/ARCHITECTURE.md` và
  báo cáo này ghi lại trạng thái. Các thay đổi khác đã có trong worktree được
  bảo toàn, không mặc định thuộc phạm vi Auth.
- Flutter bổ sung `cloud_functions` 5.6.2 và SDK `integration_test`;
  `firebase_core` 3.15.2, `firebase_auth` 5.7.0, `cloud_firestore` 5.6.12
  đã có. Backend dùng `firebase-admin` 14.5.1, `firebase-functions` 7.4.0,
  override `@firebase/database-compat` 2.1.7 để hỗ trợ Node 22.

## Rủi ro và việc chưa triển khai

1. Chưa xác minh IP client đáng tin cậy qua proxy Cloud Functions production;
   không coi rate limit IP đã được chứng minh an toàn. Cần xác minh chống giả
   IP, shared proxy, chi phí và các giới hạn chịu tải.
2. Hash email/IP/UID chỉ giả danh, không phải bí mật. `expires_at` không tự
   xóa nếu chưa cấu hình TTL; cần chính sách lưu giữ, quyền truy cập và TTL.
3. Admin SDK bỏ qua Rules: mỗi API nghiệp vụ tương lai phải kiểm tra quyền
   backend riêng. Route guard và mock permission không phải ranh giới bảo mật.
   Manager provisioning, đổi mật khẩu lần đầu, assignment và Tenant linking
   chưa triển khai; không bật truy cập nghiệp vụ cho các trường hợp này.
4. Profile mẫu có thể trùng UID hoặc thiếu/sai mapping và field; hệ thống sẽ
   từ chối khi không nhất quán. Không tự migration; cần đánh giá dữ liệu và
   thống nhất cách xử lý trước khi chạy trên Firebase thật.
5. Hoàn tất các kiểm thử còn thiếu ở trên, kiểm tra race phiên và trải nghiệm
   lỗi trên thiết bị thật trước khi coi là sẵn sàng production.

## Chuẩn bị và kiểm thử sau deploy

Chỉ deploy sau khi được người dùng cho phép và xử lý các điểm chặn. Kiểm tra
Firebase Auth email/password, project/app ID Android/iOS, vùng Functions,
Node 22, IAM service account, Firestore indexes/TTL, Rules hiện hành, chi phí,
thông báo email và chính sách bảo vệ/lưu giữ dữ liệu. Xác minh lại ảnh hưởng
của schema và dữ liệu mẫu trước khi cho phép ghi.

Sau deploy, chỉ với tài khoản kiểm thử và dữ liệu được cho phép: xác minh
email, đăng ký và retry Owner/Tenant, đối chiếu Users/mapping/Tenants, kiểm tra
đăng nhập/đăng xuất/khôi phục, tài khoản khóa, Tenant chờ, Manager bị chặn,
lỗi mạng và giới hạn. Không dùng tài khoản thật hoặc ghi production nếu chưa
có chấp thuận riêng.

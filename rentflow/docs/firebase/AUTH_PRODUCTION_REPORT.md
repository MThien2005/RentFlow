# Báo cáo Firebase Auth production

## Owner self-registration — Rules đã deploy và setting đã bật

Ngày 01/12/2026, sau khi chủ dự án cho phép dùng mapping khớp thay cho UID
block và xác nhận tạm dừng các thao tác đồng thời, đã:

1. Đọc `rentflow-2026`, Firestore `(default)` tại `asia-southeast1`: 3 Users,
   3 reservation khớp, 2 UID block khớp; User còn lại có mapping khớp
   `user_document_id`, `user_id` và UID. Không phát hiện trùng email sau
   chuẩn hóa hoặc trùng UID. Hai User không có mapping vẫn được bảo vệ bằng
   UID block; không tạo mapping hoặc sửa User cũ.
2. Tạo `AuthRegistrationSettings/owner` với `enabled: false` bằng transaction
   và điều kiện document chưa tồn tại. Đối chiếu lại Users, chỉ mục và setting
   trước deploy; chúng không đổi.
3. Chạy `firebase deploy --project rentflow-2026 --config
   firebase.spark.emulator.json --only firestore:rules --non-interactive`:
   CLI xác nhận compile và release thành công. Đọc release và ruleset qua
   Firebase Rules API xác nhận nội dung khớp chính xác `firestore.rules`.
4. Đối chiếu lại snapshot và bật Owner bằng transaction với precondition
   `updateTime` của setting. Một lượt đọc độc lập sau đó xác nhận Owner
   `true`, Tenant vẫn `true`, Rules khớp, 3 Users và các chỉ mục bảo vệ
   không đổi so với trước triển khai.

Không tạo tài khoản test hay hồ sơ production mới, không thay đổi Users,
Tenant setting, chỉ mục cũ, dữ liệu nghiệp vụ, billing hoặc Functions. Các
thao tác ghi trong lần này chỉ là Rules release và Owner setting; chưa đối
chiếu độc lập toàn bộ dữ liệu nghiệp vụ trước/sau, nên không thể khẳng định
không có thay đổi bởi bên khác. Hai lượt đọc cũng không chứng minh tuyệt đối
không có ghi đồng thời; việc tạm dừng được chủ dự án xác nhận.

Rules Emulator: 10/10 test đạt; công cụ rollout Emulator: 1/1 đạt. Test xác
nhận riêng mapping tồn tại chặn tạo Owner mới cùng UID. Lần chạy đầu của
suite kết hợp thất bại do hai file test dùng chung Emulator chạy song song;
đã chạy nối tiếp. Một lần sau đó assertion kiểm tra update không đổi giá trị
thất bại vì Emulator không đổi updateTime cho no-op; đã sửa fixture để thực
sự thay đổi document và chạy lại thành công. Các kết quả này không chứng
minh đăng ký Owner thật trên production: vẫn cần người dùng đăng ký bằng
email được phép, xác minh và kiểm tra Auth cùng Firestore. Dashboard và
nghiệp vụ vẫn dùng mock, Rules không mở quyền dữ liệu nghiệp vụ.

Công cụ [owner_spark_rollout.js](../../scripts/owner_spark_rollout.js) chỉ
cho phép hai project chỉ định, kiểm tra fingerprint dữ liệu, Rules hash,
UID block hoặc mapping khớp và precondition setting. Không chạy lại các pha
ghi khi Owner đã bật. Test:

```sh
firebase emulators:exec --project demo-rentflow --config firebase.spark.emulator.json --only firestore,auth 'node --test --test-concurrency=1 integration_test/spark_owner_rollout_test.js integration_test/spark_rules_test.js'
```

## Kiểm tra trước deploy Owner — ban đầu dừng vì thiếu UID block

Lần kiểm tra chỉ đọc ngày 01/12/2026 xác nhận project `rentflow-2026`,
database `(default)`, vùng `asia-southeast1`. Hai lượt đọc toàn bộ Users,
chỉ mục và settings cho cùng kết quả; điều này không chứng minh không có
thao tác quản trị đồng thời giữa các lần đọc.

- Có 3 Users; không phát hiện email trùng sau chuẩn hóa chữ thường, UID trùng
  hoặc định danh không hợp lệ.
- Có 3 email reservation khớp 3 Users. Có 2 UID block khớp; **1 User thiếu
  UID block**. Có 1 mapping khớp và 2 Users không có mapping; không tự tạo
  mapping cho họ.
- `AuthRegistrationSettings/tenant.enabled` là `true`; setting Owner chưa
  tồn tại tại thời điểm đọc.
- Theo điều kiện chủ dự án yêu cầu mọi User đều có UID block, đã dừng: không
  tạo hoặc sửa chỉ mục, không tạo setting Owner, không deploy Rules, không
  thay đổi Users hay dữ liệu nghiệp vụ. Chưa thực hiện kiểm tra sau deploy
  vì không deploy.

Luồng Tenant hiện tại tạo reservation và mapping cho tài khoản mới nhưng
không tạo `AuthLegacyUidBlocks`; mapping và profile đã tồn tại cũng bị Rules
local kiểm tra trước khi tạo profile. Tuy nhiên điều này không đáp ứng điều
kiện UID block cho **mọi** User trong yêu cầu lần này. Cần chủ dự án quyết
định cách xử lý thiếu sót trước khi triển khai, không tự sửa production. Chủ
dự án sau đó cho phép dùng mapping khớp thay cho UID block; xem kết quả ở trên.

## Owner tự đăng ký — thay đổi local trước khi triển khai

- Đã sửa Rules và luồng Flutter hiện tại, không dùng Cloud Functions. Sau khi
  xác minh email, Owner tự khai báo được tạo nguyên tử `Users/{uid}` (role
  `OWNER`, status `ACTIVE`, `phone_number` là chuỗi rỗng),
  `AuthUidMappings/{uid}` và `AuthEmailReservations/{email viết thường}`.
  Không tạo `Owners` hay `Tenants` cho Owner. Tenant vẫn dùng cùng batch cũ,
  bao gồm `Tenants` có `link_status: PENDING`.
- Files thay đổi trong lần này: `firestore.rules`,
  `lib/features/auth/data/datasources/firestore_auth_data_source.dart`,
  `lib/features/auth/data/repositories/firebase_auth_repository.dart`,
  `lib/features/auth/presentation/bloc/auth_cubit.dart`,
  `lib/features/auth/presentation/widgets/registration_form.dart`,
  `lib/features/auth/presentation/widgets/registration_pending_form.dart`,
  `test/features/auth/auth_session_cubit_test.dart`,
  `test/features/auth/firebase_auth_repository_test.dart`,
  `integration_test/spark_rules_test.js`,
  `integration_test/owner_auth_emulator_test.dart`,
  `integration_test/owner_auth_ui_emulator_test.dart`, `lib/ARCHITECTURE.md`
  và báo cáo này.
- Rules local yêu cầu token email đã xác minh, UID/email khớp, document và
  chỉ mục chưa tồn tại, dữ liệu nhất quán trong cùng batch và trạng thái
  ACTIVE. Client không thể cập nhật/xóa role hay status; Tenant hiện hữu
  không thể đăng ký lại thành Owner với cùng UID. Đăng ký Owner có khóa riêng
  `AuthRegistrationSettings/owner.enabled`: thiếu hoặc khác `true` sẽ từ chối.
  Không thay đổi setting Tenant. Retry chỉ chấp nhận profile hiện có khi role,
  UID, email, tên, điện thoại và trạng thái khớp.
- Owner là vai trò **tự khai báo**, không chứng minh quyền sở hữu bất động
  sản. Người có email khác có thể tạo Auth account mới và tự khai báo Owner;
  Rules không thể xác định cùng một người là Tenant ở tài khoản khác.
  Firebase Auth quota không thay thế rate limit phía server. Token đã phát
  hành không cho Rules kiểm tra tức thời Auth account bị vô hiệu hóa.
- Không có quyền nghiệp vụ Firestore mới: Rules vẫn deny mọi collection
  nghiệp vụ. Dashboard Owner và các tính năng nghiệp vụ vẫn dùng mock; chưa
  thể quản lý tài sản thực, kể cả tài sản của chính Owner, và không nên coi
  dữ liệu hiển thị là dữ liệu thật hoặc đã được phân vùng theo Owner.
- Đã chạy Firestore Rules Emulator 9/9; Flutter tests 72/72 (có cảnh báo tap
  ngoài màn hình từ test cũ), `flutter analyze` không lỗi. iOS Simulator với
  Auth/Firestore Emulator: 3 test UI (Owner tự đăng ký, Owner cấp thủ công,
  Tenant) và 2 test repository (Owner, Tenant) đạt. Kiểm tra xác minh email,
  retry, đăng nhập, đăng xuất, khôi phục, chặn nâng quyền và truy cập hồ sơ
  người khác; truy cập nghiệp vụ bị từ chối cho cả chủ sở hữu. Test đầu tiên
  của repository từng lỗi khởi tạo Firebase hai lần; đã sửa setup và chạy lại
  đạt. Không có kiểm thử production hay tài khoản production test trong lần
  này. Mọi document kiểm thử đều ở `demo-rentflow`.
- Tại thời điểm báo cáo local này, Rules chưa deploy và Owner chưa được bật
  trên production. Lần đó không ghi
  production, không đổi Users cũ, Rules production, billing hoặc Functions.
  Khảo sát chỉ đọc gần nhất trong lần này thấy 3 Users; đây là ảnh chụp tại
  thời điểm đọc, không khẳng định nguồn gốc của document thứ ba hoặc trạng
  thái sau đó. Trước khi deploy/bật Owner, phải đối chiếu lại
  toàn bộ Users và chỉ mục bảo vệ, tạm dừng thay đổi quản trị đồng thời, và
  kiểm tra riêng trạng thái tenant đang hoạt động. Không dùng lại script
  `prepare_spark_legacy.js --apply/--verify`: script giả định đúng 2 Users
  và setting Tenant chưa bật. Kết quả triển khai mới nhất nằm ở mục đầu báo cáo.

Các lệnh kiểm thử:

```sh
firebase emulators:exec --project demo-rentflow --config firebase.spark.emulator.json --only firestore,auth 'node --test integration_test/spark_rules_test.js'
flutter analyze
```

Flutter unit tests chạy bằng Dart SDK test tool cho `test/`. Integration chạy
trên iOS Simulator bằng `flutter drive --no-pub -d <simulator-id>
--dart-define=FIREBASE_EMULATORS=true --driver=test_driver/integration_test.dart
--target=<integration-test>` với từng target
`integration_test/owner_auth_ui_emulator_test.dart` và
`integration_test/owner_auth_emulator_test.dart`. Driver tạm dùng
`integrationDriver()` từ `package:integration_test/integration_test_driver.dart`
và đã được xóa sau kiểm thử.

## Trạng thái Spark production trước thay đổi Owner local

Flutter Auth dùng Firebase Authentication và Firestore SDK trực tiếp; không
gọi Cloud Functions. Phương án bên dưới các mục lịch sử là kết quả cũ và
không mô tả luồng đang được phát triển. Rules Spark đã deploy riêng lên
production; đăng ký Tenant đã được bật sau phê duyệt và đối chiếu. Tại thời
điểm báo cáo trước, chưa tạo tài khoản hay hồ sơ người dùng production để
kiểm thử, chưa bật billing, chưa deploy Functions và chưa xác minh luồng đăng
ký production.

**Cập nhật:** sau khi chủ dự án cho phép ghi dữ liệu bảo vệ và xác nhận tạm
dừng thao tác quản trị đồng thời, đã tạo 2 reservation, 2 UID block và setting
`enabled: false` trên production. Không tạo tài khoản test hoặc document
người dùng mới, không sửa Users cũ. Sau phê duyệt riêng, đã deploy Rules;
CLI xác nhận thành công và Rules đang hoạt động khớp file local. Sau khi
đối chiếu và được phê duyệt riêng, đã bật `enabled: true`.

### Thiết kế

- Tenant xác minh email rồi tạo đồng thời `Users/{uid}`,
  `AuthUidMappings/{uid}`, `Tenants/{uid}` và
  `AuthEmailReservations/{email viết thường}` bằng một batch. Rules yêu cầu
  các document chưa tồn tại, dữ liệu nhất quán, email đúng token, role
  `TENANT`, account status `ACTIVE`, Tenant `PENDING` và các timestamp là
  server timestamp. Rules không cho client cập nhật hoặc xóa các document.
  `Tenants.user_id` là Users document ID. `user_id`, `tenant_id` và document
  ID của các Tenant mới dùng UID; hồ sơ cũ không bị thay đổi.
- Rules production trước đợt deploy Owner từ chối tạo Owner. Quản trị viên phải xác minh danh tính, kiểm tra
  trùng email/UID, tạo Auth account và xác nhận email theo quy trình được
  phê duyệt; sau đó tạo profile OWNER và mapping bằng quyền quản trị. Việc
  cấp Owner phải bảo vệ cả email và UID trong các chỉ mục trước khi có thể
  bật đăng ký Tenant; không tự liên kết với Users cũ. Đây là quy trình thủ
  công, chưa được thực hiện trên production.
- Chỉ mục email sử dụng email thường làm document ID, không cho client đọc
  hay cập nhật. Email trong đường dẫn là dữ liệu cá nhân: quản trị viên phải
  kiểm soát quyền IAM, log và chính sách lưu giữ. Rules mặc định khóa đăng ký
  nếu `AuthRegistrationSettings/tenant` không tồn tại hoặc `enabled != true`.
  `AuthLegacyUidBlocks/{uid}` chặn UID của hồ sơ cũ, không tạo mapping.
- Đã đọc hai Users production chỉ để kiểm tra email và UID: cả hai hợp lệ,
  không trùng khi chuẩn hóa email; một UID trùng document ID. Không in các
  giá trị cá nhân, không sửa hoặc liên kết các document.
- Đăng nhập và khôi phục đọc mapping/profile từ server, từ chối tài khoản
  không ACTIVE, mapping không khớp, email không khớp hoặc Tenant không
  PENDING. Không dùng role của tab đăng nhập. Trước thay đổi local, đăng ký
  Owner qua app bị từ chối trước khi tạo Auth account. Draft chỉ ở bộ nhớ cho
  đến khi xác minh xong.

### Điều kiện bắt buộc trước khi bật

1. Chủ dự án phải phê duyệt riêng việc tạo chỉ mục bảo vệ trên production.
   Không bật đăng ký trong khi chuẩn bị. Quản trị viên cần đọc lại **toàn bộ**
   Users, xác nhận project/database, chuẩn hóa và kiểm tra email/UID, dừng
   mọi thao tác quản trị có thể tạo hoặc sửa Users trong quá trình chuẩn bị.
   Chủ dự án đã phê duyệt và xác nhận tạm ngừng thao tác quản trị cho bước
   tạo chỉ mục; phải duy trì việc tạm ngừng đến khi đối chiếu và mở đăng ký.
2. Với **mỗi** Users hiện có, tạo reservation theo email chuẩn hóa và block
   theo UID bằng quyền quản trị, không sửa Users hoặc tạo AuthUidMappings cho
   hồ sơ cũ. Đối chiếu độc lập mọi chỉ mục với dữ liệu gốc trước khi bật
   `AuthRegistrationSettings/tenant.enabled`. Chỉ mục không đầy đủ hoặc bị
   thay đổi ngoài Rules khiến bảo đảm chống trùng không còn đúng.
3. Với mọi hồ sơ mới do quản trị viên tạo sau này, phải bảo vệ email/UID
   trước hoặc cùng thao tác cấp hồ sơ; nếu không, Rules không thể phát hiện
   hồ sơ không được lập chỉ mục. Thay đổi email, xử lý xung đột và thu hồi
   Owner cần quy trình quản trị riêng. Không tự xóa reservation.
4. Rules đã được deploy riêng sau kiểm thử và phê duyệt. Setting đã được bật
   sau khi đối chiếu chỉ mục và nhận phê duyệt riêng.

### Kế hoạch chuẩn bị production — kiểm tra lại 01/12/2026

Đã đọc toàn bộ Users qua IAM, xác minh database
`projects/rentflow-2026/databases/(default)` ở `asia-southeast1`: có 2
document; email chuẩn hóa, UID và document ID đều không trùng, một UID trùng
document ID. Trước khi ghi, cả bốn đường dẫn chỉ mục và setting chưa tồn tại.
Sau khi được phê duyệt, đã ghi chúng bằng một transaction, setting là false.
Hai phép đối chiếu chỉ đọc sau ghi xác nhận đủ 2 reservation và 2 UID block
đúng UID, setting false, hai Users vẫn khớp snapshot và không có mapping cho
hai UID cũ. Sau deploy, đọc lại xác nhận Rules đang hoạt động khớp
`firestore.rules`, truy cập Users không xác thực trả HTTP 403 và chỉ mục cùng
setting false vẫn hợp lệ. Sau khi bật đăng ký, phép đọc độc lập xác nhận
Users cũ không đổi, bốn chỉ mục khớp, `enabled: true` và Rules khớp file đã
test. Không in email hoặc UID cá nhân trong báo cáo. Kết quả là ảnh chụp tại
thời điểm đọc, không bảo đảm dữ liệu không đổi.

Trong suốt quá trình từ đối chiếu đến khi bật đăng ký, chủ dự án cần tạm
dừng và phối hợp với các quản trị viên khác để không:

- Tạo, sửa hoặc xóa Users qua Console, Admin SDK, script, job, import/restore,
  backend hay bất kỳ tài khoản IAM nào khác.
- Tạo/sửa/xóa `AuthEmailReservations`, `AuthLegacyUidBlocks` hoặc
  `AuthRegistrationSettings/tenant`, kể cả thao tác cấp Owner.
- Thay đổi Firestore Rules, cơ chế tạo hồ sơ hoặc liên kết tài khoản. Tạm
  ngừng thay đổi email/UID của các tài khoản liên quan và hướng dẫn người
  dùng chưa đăng ký cho đến khi mở đăng ký.

Các bản đọc độc lập và transaction không chứng minh mọi quản trị viên đã
dừng; chủ dự án đã xác nhận tạm dừng trước khi ghi. Việc duy trì tạm dừng
đến lúc mở đăng ký và mọi thay đổi sau đó vẫn cần phối hợp vận hành.

Từ thư mục dự án, với Node 22 và Firebase CLI đã đăng nhập:

```sh
# Chỉ đọc; chỉ dùng khi chưa có document bảo vệ. Lưu fingerprint từ output.
FIREBASE_CLI_PATH="$(command -v firebase)" node scripts/prepare_spark_legacy.js --project rentflow-2026

# Chỉ chạy sau khi được phê duyệt cụ thể và đã dừng các thao tác ở trên.
FIREBASE_CLI_PATH="$(command -v firebase)" node scripts/prepare_spark_legacy.js --project rentflow-2026 --apply --confirm-no-concurrent-writes --expected-fingerprint <FINGERPRINT_TỪ_BƯỚC_ĐỌC>

# Đã chạy trước khi bật đăng ký; --verify yêu cầu setting vẫn false.
FIREBASE_CLI_PATH="$(command -v firebase)" node scripts/prepare_spark_legacy.js --project rentflow-2026 --verify --expected-fingerprint <FINGERPRINT_TỪ_BƯỚC_ĐỌC>

# Đã chạy sau khi được phê duyệt deploy Rules riêng.
firebase deploy --project rentflow-2026 --config firebase.spark.emulator.json --only firestore:rules
```

Các bước dry-run, apply và deploy Rules đã hoàn tất; không chạy lại apply.
Thay placeholder
bằng fingerprint từ dry-run được lưu trong phiên làm việc, không bao gồm dấu
`< >`. Nếu mất fingerprint, dừng và đối chiếu lại riêng, không bỏ qua bước
kiểm tra. Công cụ
đọc lại Users trong transaction, kiểm tra đúng 2 Users và fingerprint, không
ghi đè nếu chỉ mục/setting đã tồn tại, sau đó tạo **nguyên tử** 2 reservation,
2 UID block và setting `enabled: false`. Chỉ mục có `firebase_uid` và
`created_at`; không ghi Users hoặc AuthUidMappings. Sau commit, công cụ đối
chiếu các document và đọc lại Users; chế độ `--verify` kiểm tra lại độc lập.
Nếu commit mất kết nối hoặc trạng thái không rõ, không thử ghi lại hay mở
đăng ký trước khi quản trị viên kiểm tra trực tiếp.

Sau khi đối chiếu thành công và được phê duyệt riêng, trường
`AuthRegistrationSettings/tenant.enabled` đã được đổi sang `true` với
precondition theo phiên bản document và được đọc xác nhận. Công cụ chuẩn bị
không có chức năng bật setting; chế độ `--verify` chỉ phù hợp khi setting
false và không được dùng như kiểm tra trạng thái đã bật. Các thao tác quản
trị tạo/sửa Users sau này bắt buộc phải duy trì chỉ mục bảo vệ phù hợp.

### Đăng ký Tenant trên điện thoại sau khi được mở

1. Dùng bản ứng dụng cấu hình production `rentflow-2026`, không truyền
   `FIREBASE_EMULATORS=true`. Sau khi cắm và cấp quyền cho điện thoại, có thể
   xem thiết bị bằng `flutter devices` rồi chạy `flutter run -d <device-id>`.
   Chọn **Người thuê**, chọn **Đăng ký ngay**, nhập
   họ tên, email thử nghiệm được chủ dự án cho phép, số điện thoại và mật
   khẩu. Không chia sẻ mật khẩu trong báo cáo.
2. Xác minh email trong hộp thư, quay lại ứng dụng đang mở và chờ ứng dụng tự
   hoàn tất. Kết quả mong đợi là **Chờ liên kết hợp đồng**, không phải
   Dashboard nghiệp vụ. Nếu đã đóng ứng dụng, đăng nhập lại và chọn Người
   thuê khi hoàn tất thông tin.
3. Trong Firebase Console của đúng project, xác minh Auth account có UID và
   email đã xác minh. Trong Firestore `(default)`, kiểm tra `Users/{uid}` là
   `TENANT`, `ACTIVE`; `AuthUidMappings/{uid}.user_document_id == uid`;
   `Tenants/{uid}.user_id == uid`, `link_status == PENDING`; và
   `AuthEmailReservations/{email viết thường}.firebase_uid == uid`.
   Không đăng email, UID hoặc mật khẩu lên báo cáo công khai.
4. Đăng xuất, đăng nhập lại, mở lại ứng dụng và kiểm tra vẫn ở trạng thái
   chờ. Khi lỗi hoặc thiếu document, dừng để kiểm tra, không tạo mapping thủ
   công cho hồ sơ cũ. Chưa thực hiện đăng ký thử trên production.

### Kiểm thử và giới hạn

- Rules: `firebase emulators:exec --project demo-rentflow --config
  firebase.spark.emulator.json --only firestore,auth 'node --test
  integration_test/spark_rules_test.js'`: 6/6 đạt. Gồm ghi đồng thời, UID/email
  cũ, batch thiếu, email chưa xác minh, giả role/UID/email/trạng thái liên kết,
  khóa mặc định và chặn sửa/đọc hồ sơ người khác. Test hai UID cùng email dùng
  token mô phỏng chỉ trên Emulator; không chứng minh token như vậy được Auth
  production cấp.
- Công cụ chuẩn bị: cùng Emulator, chạy `node --test
  integration_test/spark_legacy_preparation_test.js`: 2/2 đạt, gồm dry-run,
  phát hiện thay đổi/trùng UID, chỉ mục đã có, tạo atomically với setting
  false, xác minh lại, phát hiện chỉ mục sai và chặn nhầm project. Đây không
  thay thế việc dừng các thao tác quản trị production.
- Flutter integration: cùng Emulator, `flutter test --dart-define=FIREBASE_EMULATORS=true
  -d <iOS-simulator> integration_test/owner_auth_emulator_test.dart
  integration_test/owner_auth_ui_emulator_test.dart`: 3/3 đạt, gồm Tenant,
  khôi phục, đăng nhập lại, giới hạn route và Owner được cấp bằng fixture quản
  trị Emulator. Đây không phải kiểm thử production.
- `flutter analyze` đạt. `flutter test` đạt 72/72; một widget test cũ cảnh báo
  tap ChoiceChip ngoài vùng hiển thị.
- Không có giới hạn đăng ký IP/email/UID phía server như Functions cũ; Firebase
  Auth có quota riêng nhưng không thay thế chính sách đó. Rules không thể
  kiểm tra trạng thái vô hiệu hóa Auth theo thời gian thực cho token đã cấp;
  cần quy trình thu hồi và vô hiệu hóa hồ sơ. Không coi ứng dụng/client hay
  bộ đệm phiên là lớp bảo vệ dữ liệu nghiệp vụ: Rules hiện deny toàn bộ nghiệp
  vụ ngoài Auth, và các dashboard vẫn dùng mock. Cần rà soát riêng trước khi
  cấp quyền truy cập dữ liệu nghiệp vụ.
- Chưa có tài khoản test production được cho phép, chưa kiểm tra document mới
  hoặc đăng nhập thực tế trên production. Không bật billing.

## Lịch sử phương án Functions (không còn là luồng Flutter hiện tại)

## Trạng thái: chưa triển khai production

Chưa deploy Functions, chưa tạo tài khoản hoặc document kiểm thử production,
chưa thay đổi Rules, IAM, billing hay API, chưa migration hoặc xóa dữ liệu.
Không có tài khoản kiểm thử production được chỉ định và chưa xác nhận document
đăng ký mới. Không thể kết luận luồng production đã hoạt động.

**Cảnh báo dữ liệu:** lần khảo sát trước ghi nhận 4 Users; hai phép đọc độc lập
hiện tại (liệt kê hết trang và aggregation count) đều trả về 2 Users. So sánh
document ID với [khảo sát trước](FIRESTORE_SCHEMA_AUDIT.md#5-uid-và-users) cho
thấy còn 2 trong 4 document cũ, 2 document cũ không được trả về và không có
document Users khác. Các phép đọc chỉ phản ánh thời điểm kiểm tra; chưa biết
thời điểm hoặc nguyên nhân thay đổi. Chủ dự án đã xác nhận thay đổi số lượng
là chủ ý; tuy vậy không thể khẳng định cả 4 document vẫn tồn tại. Không tự
phục hồi, tạo lại hoặc thay đổi document.

Người dùng đã chọn không yêu cầu backup. Không có bản sao lưu Firestore hoàn
tất được xác nhận; CLI không liệt kê backup hay lịch backup. Việc không thấy
backup không chứng minh không tồn tại export khác. PITR đang tắt.

## Các file thực hiện hoặc cập nhật

- `lib/core/network/firebase_environment.dart`, `lib/main.dart`,
  `lib/firebase_options.dart`: khởi tạo Firebase và tách môi trường.
- `lib/features/auth/data/datasources/`, `lib/features/auth/data/repositories/`,
  `lib/features/auth/domain/`, `lib/features/auth/presentation/`,
  `lib/app/rentflow_app.dart`, `lib/app/router/`: Auth repository, Cubit,
  trạng thái xác minh và điều hướng theo profile backend.
- `functions/index.js`, `functions/profile_service.js`,
  `functions/registration_limits.js`, `functions/test/`: callable, kiểm tra
  profile, giới hạn và kiểm thử.
- `firebase.json`: khai báo `functions.source` là `functions`.
- `integration_test/owner_auth_emulator_test.dart`,
  `integration_test/owner_auth_ui_emulator_test.dart`: kiểm thử Flutter với
  Emulator; `test/features/auth/`: kiểm thử unit/widget liên quan.
- Báo cáo này; các cấu hình Android/iOS và kiến trúc được giữ trong source
  hiện tại.

## Luồng và sửa lỗi

- Auth chạy ứng dụng dùng `FirebaseAuthRepository`, không dùng MockRepository.
  Auth Emulator được bật riêng bằng `FIREBASE_EMULATORS=true` trong debug,
  sử dụng project `demo-rentflow`; mặc định là production `rentflow-2026`.
  Auth, Firestore và Functions dùng cùng Firebase app; region `us-central1`.
- Owner/Tenant tạo Firebase Auth account, nhận email xác minh. Khi email được
  xác minh, thông tin đăng ký còn trong bộ nhớ được gửi tới callable tương
  ứng; backend lấy UID/email từ Auth, quyết định role, sau đó transaction tạo
  Users và AuthUidMappings. Tenant đồng thời tạo Tenants với `user_id` là
  Users document ID và `link_status = PENDING`. Sau đó Flutter gọi
  `getMyProfile` trước khi điều hướng. Tenant PENDING chỉ thấy màn hình chờ.
- Bỏ nhánh tự bổ sung mapping cho Users cũ thiếu mapping; profile hoặc mapping
  không nhất quán bị từ chối, không tự liên kết tài khoản cũ. Kiểm tra email
  trùng không phân biệt hoa/thường, kể cả UID khác. Retry chỉ được miễn lượt
  khi fingerprint và toàn bộ hồ sơ tương ứng nhất quán; request khác không
  được miễn. Không ghi đè profile cũ.
- Kiểm tra trùng email đọc toàn bộ trường email của Users trong transaction
  theo phương án người dùng đã chấp thuận. Cách này tăng chi phí đọc,
  contention và hạn chế mở rộng; kết quả Emulator không chứng minh hiệu năng
  hay bảo đảm chống race trên production.
- Khi đăng nhập/khôi phục phiên, Flutter tải lại Auth user và yêu cầu profile
  hợp lệ; đăng xuất gọi Firebase Auth. Quên mật khẩu không tiết lộ tài khoản
  có tồn tại. Nếu ứng dụng đóng trước khi hoàn tất đăng ký, draft trong bộ
  nhớ mất và cần đăng nhập lại, nhập thông tin để tiếp tục.
- Manager và liên kết Tenant thực sự chưa triển khai. Dashboard nghiệp vụ hiện
  vẫn dùng dữ liệu mock; kết quả Auth không chứng minh nghiệp vụ production.

## Kiểm tra production chỉ đọc

| Hạng mục | Kết quả |
| --- | --- |
| Project | `rentflow-2026`; CLI không có active project alias, nên lệnh production phải chỉ định `--project rentflow-2026`. |
| Android/iOS | FlutterFire options, Android `google-services.json` và iOS `GoogleService-Info.plist` ghi đúng project; runtime production chưa được kiểm thử. |
| Firestore | `(default)`, Standard/Native, `asia-southeast1`; hiện đọc được 2 Users, khác 4 trong khảo sát trước. |
| Auth | Email/Password bật. Chưa tạo hoặc sử dụng tài khoản test production. |
| Rules | Rules đang triển khai deny-all đối với đọc/ghi client; không thay đổi Rules. Functions dùng Admin SDK. |
| Billing và API | Billing báo `enabled: false`; Cloud Functions, Cloud Build, Cloud Run và Artifact Registry API báo `DISABLED`; Firestore API `ENABLED`. Không tự bật API hay billing. |
| Functions | Code khai báo runtime Node 22 và ba callable region `us-central1`. `firebase functions:list --project rentflow-2026 --debug` trả HTTP 403 `SERVICE_DISABLED`; chưa xác nhận danh sách Functions đang deploy. Không có Functions nào được triển khai trong đợt này. |
| IAM | `testIamPermissions` ở cấp project trả quyền list/create/update Functions, enable services và get project cho tài khoản CLI. Đây không chứng minh đủ quyền service account, build, deploy hoặc billing. |
| TTL | Field metadata `AuthRegistrationLimits.expires_at` không trả `ttlConfig`; `firestore:indexes` không liệt kê field override. Chưa thiết lập chính sách TTL/lưu giữ hay xác minh quyền truy cập collection. |
| Secrets | Source Functions không khai báo `defineSecret` hoặc `secrets`; chưa xác minh đầy đủ cấu hình môi trường production. |

## Kiểm thử

| Lệnh/phạm vi | Kết quả |
| --- | --- |
| `dart format` các file Dart thay đổi trong đợt | Đạt, không có thay đổi định dạng. |
| `flutter analyze` | Đạt, không có issue. |
| `flutter test` | 70/70 đạt; một test widget cũ cảnh báo tap ChoiceChip ngoài vùng hiển thị. |
| `firebase emulators:exec --project demo-rentflow --config functions/firebase.emulator.json --only firestore,auth,functions 'npm --prefix functions test'` với Node 22 | 16/16 đạt, gồm retry, mapping thiếu/sai, trùng email và đăng ký đồng thời trên Emulator. |
| Cùng lệnh Emulator, chạy `flutter test --dart-define=FIREBASE_EMULATORS=true -d <iOS-simulator> integration_test/owner_auth_emulator_test.dart integration_test/owner_auth_ui_emulator_test.dart` | 3/3 đạt trên iOS Simulator với Auth/Firestore/Functions Emulator thật: Owner đăng ký, xác minh, retry, đăng nhập, logout, restore và lỗi; Tenant đăng ký PENDING, restore, đăng nhập lại và chặn Owner/tenant dashboard. |
| `git diff --check` | Đạt. |

Các email test Emulator được tạo tạm dưới `example.invalid`; không có tài
khoản test production, không ghi mật khẩu và không dùng Emulator làm bằng
chứng production. Kiểm thử mất mạng ở mức Functions không khả dụng, không
chứng minh mọi trường hợp ngắt mạng thực tế.

## Các việc còn chặn

1. Billing/API đang tắt. Bật Blaze/billing hoặc tài nguyên có thể phát sinh
   phí cần quyết định riêng của chủ dự án; không thực hiện tự động. Kiểm tra
   lại danh sách Functions, IAM chi tiết, App Check và cấu hình triển khai sau
   khi có điều kiện.
2. Chưa chứng minh `request.rawRequest.ip` phản ánh IP client đáng tin cậy qua
   proxy/ingress production. Không coi IP rate limit là an toàn; cần xác minh
   kiến trúc ingress, hành vi chống giả mạo và phương án tin cậy trước deploy.
   [Tài liệu Google](https://docs.cloud.google.com/functions/docs/reference/headers)
   mô tả `X-Forwarded-For` như một chuỗi proxy nhưng không xác nhận cấu hình
   proxy tin cậy thực tế của project này.
   Hash IP/email/UID chỉ là giả danh. Chưa xác minh TTL, quyền và chính sách
   lưu giữ dữ liệu rate limit.
3. Chỉ sau khi xử lý các điều kiện trên và được xác nhận deploy, lệnh dự kiến
   chọn đúng ba callable, không deploy toàn project:

   ```sh
   firebase deploy --project rentflow-2026 --only functions:registerOwner,functions:registerTenant,functions:getMyProfile
   ```

   Lệnh chưa chạy và có thể yêu cầu cấu hình/billing hoặc tài nguyên bổ sung.
4. Cần hai email kiểm thử riêng được chủ dự án cho phép và xác minh được
   trước khi tạo Auth account/document. Chưa kiểm thử Owner/Tenant,
   đăng nhập, đăng xuất, khôi phục phiên hay quên mật khẩu production; chưa có
   document mới để đối chiếu trên Console hoặc bằng lệnh đọc.

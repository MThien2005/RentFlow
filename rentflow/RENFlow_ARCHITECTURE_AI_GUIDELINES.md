# RentFlow -- Architecture & AI Development Guidelines

> **Mục đích:** Tài liệu này là quy ước kiến trúc chính của dự án
> RentFlow. AI khi đọc mã nguồn hoặc tạo/sửa code phải tuân thủ các
> nguyên tắc dưới đây. Nếu cấu trúc code hiện tại khác tài liệu, hãy
> kiểm tra code thực tế trước, nêu rõ khác biệt và đề xuất thay đổi;
> không tự ý tạo một kiến trúc thứ hai.

## 1. Tổng quan dự án

RentFlow là ứng dụng quản lý nhà trọ/phòng cho thuê, xây dựng bằng
**Flutter/Dart**, sử dụng **Firebase** (Firebase Authentication, Cloud
Firestore và các dịch vụ Firebase phù hợp khác) làm nền tảng backend
hiện tại.

Hệ thống có ba nhóm người dùng:

-   **Owner (Chủ sở hữu):** Quản lý các nhà thuộc quyền sở hữu, phòng,
    người thuê, hợp đồng, dịch vụ, hóa đơn, thanh toán, phân công
    Manager, sửa chữa, thông báo và báo cáo.
-   **Manager (Người quản lý):** Vận hành các nhà được Owner phân công
    và chỉ thực hiện nghiệp vụ trong phạm vi quyền được cấp.
-   **Tenant (Người thuê):** Theo dõi phòng đang thuê, hợp đồng, hóa
    đơn, thanh toán, chỉ số điện nước, thông báo và gửi yêu cầu sửa
    chữa.

Các nguyên tắc nghiệp vụ và phân quyền phải được tôn trọng trong mọi
tầng. Không được chỉ ẩn nút trên giao diện rồi xem đó là bảo mật đầy đủ.

## 2. Kiến trúc được sử dụng

Tên kiến trúc tổng thể:

**Feature-based Clean Architecture + BLoC/Cubit + Repository Pattern**

Đây là sự kết hợp của các cách tổ chức và mẫu thiết kế có vai trò khác
nhau:

  -----------------------------------------------------------------------
  Thành phần                          Vai trò
  ----------------------------------- -----------------------------------
  Feature-based Architecture          Tổ chức mã nguồn theo từng chức
                                      năng nghiệp vụ (feature).

  Clean Architecture                  Tách trách nhiệm thành
                                      Presentation, Domain và Data.

  BLoC/Cubit                          Quản lý trạng thái giao diện và
                                      điều phối yêu cầu từ UI đến Domain.

  Repository Pattern                  Tách nghiệp vụ khỏi cách truy
                                      xuất/lưu trữ dữ liệu cụ thể.
  -----------------------------------------------------------------------

Không gọi BLoC/Cubit hoặc Repository Pattern là các tầng của Clean
Architecture. Chúng được sử dụng bên trong cấu trúc kiến trúc này.

## 3. Cấu trúc thư mục chuẩn

Cấu trúc mục tiêu:

``` text
lib/
├── app/
│   ├── router/
│   └── theme/
│
├── core/
│   ├── constants/
│   ├── errors/
│   ├── utils/
│   ├── network/
│   └── widgets/
│
├── features/
│   ├── auth/
│   │   ├── data/
│   │   │   ├── datasources/
│   │   │   ├── models/
│   │   │   └── repositories/
│   │   ├── domain/
│   │   │   ├── entities/
│   │   │   ├── repositories/
│   │   │   └── usecases/
│   │   └── presentation/
│   │       ├── bloc/                 # hoặc cubit/
│   │       ├── pages/
│   │       └── widgets/
│   │
│   ├── user/
│   ├── house/
│   ├── room/
│   ├── renter/
│   ├── contract/
│   ├── service/
│   ├── bill/
│   ├── payment/
│   ├── maintenance/
│   └── notification/
│
└── main.dart
```

Mỗi feature có thể có các thư mục con `data/`, `domain/` và
`presentation/` theo đúng nhu cầu. Không cần tạo các file/thư mục rỗng
chỉ để làm cho cấu trúc trông đầy đủ.

Ví dụ cấu trúc chi tiết feature `room`:

``` text
features/room/
├── data/
│   ├── datasources/
│   │   └── room_remote_data_source.dart
│   ├── models/
│   │   └── room_model.dart
│   └── repositories/
│       └── room_repository_impl.dart
│
├── domain/
│   ├── entities/
│   │   └── room.dart
│   ├── repositories/
│   │   └── room_repository.dart
│   └── usecases/
│       ├── get_rooms_usecase.dart
│       ├── get_room_detail_usecase.dart
│       ├── create_room_usecase.dart
│       ├── update_room_usecase.dart
│       └── delete_room_usecase.dart
│
└── presentation/
    ├── bloc/                         # hoặc cubit/
    │   ├── room_bloc.dart
    │   ├── room_event.dart
    │   └── room_state.dart
    ├── pages/
    │   ├── room_page.dart
    │   ├── room_detail_page.dart
    │   └── room_form_page.dart
    └── widgets/
        ├── room_card.dart
        └── room_status_badge.dart
```

Có thể dùng Cubit thay cho BLoC. Chọn một cách phù hợp với độ phức tạp
của feature và giữ nhất quán trong feature đó; không tạo đồng thời Bloc
và Cubit cho cùng một luồng nếu không có lý do rõ ràng.

## 4. Trách nhiệm của từng tầng

### 4.1 Presentation

**Mục đích:** Hiển thị giao diện, nhận thao tác người dùng, phản ánh
trạng thái và gọi nghiệp vụ thông qua BLoC/Cubit.

Thành phần:

-   `pages/`: Các màn hình hoàn chỉnh, kết hợp nhiều widget.
-   `widgets/`: Các thành phần giao diện nhỏ hoặc có thể tái sử dụng.
-   `bloc/` hoặc `cubit/`: Nhận yêu cầu từ UI, gọi Use Case, quản lý
    trạng thái và phát trạng thái mới.

Quy tắc:

1.  Page/Widget chỉ tập trung vào giao diện và tương tác UI.
2.  Page/Widget gửi yêu cầu đến Bloc/Cubit; không gọi Firestore hoặc
    Firebase trực tiếp.
3.  Bloc/Cubit gọi Use Case thuộc Domain; không gọi DataSource hoặc
    Repository Implementation.
4.  Bloc/Cubit quản lý các trạng thái như `Initial`, `Loading`,
    `Loaded`, `Error` hoặc các trạng thái cụ thể phù hợp với nghiệp vụ.
5.  Không đặt các quy tắc nghiệp vụ phức tạp hoặc truy vấn dữ liệu trong
    Widget.
6.  Widget có thể tương tác với Bloc/Cubit thông qua các cơ chế như
    `BlocProvider`, `context.read`, `BlocBuilder`, `BlocListener` hoặc
    `BlocConsumer` khi dùng package `flutter_bloc`.

### 4.2 Domain

**Mục đích:** Chứa các quy tắc nghiệp vụ cốt lõi, độc lập với Flutter và
Firebase.

Thành phần:

-   `entities/`: Đối tượng nghiệp vụ, ví dụ `Room`, `House`, `Renter`,
    `Contract`, `Bill`, `Payment`.
-   `repositories/`: Các hợp đồng (abstract class/interface) mô tả khả
    năng truy cập dữ liệu mà nghiệp vụ cần.
-   `usecases/`: Mỗi Use Case đại diện cho một hành động nghiệp vụ cụ
    thể.

Quy tắc:

1.  Domain không import Flutter UI, Firebase SDK, Firestore hoặc các lớp
    thuộc Data.
2.  Use Case gọi Repository abstraction được khai báo trong Domain.
3.  Các quy tắc như kiểm tra điều kiện chuyển trạng thái phòng, tính
    lượng điện/nước tiêu thụ, tính tổng hóa đơn hoặc điều kiện thanh lý
    hợp đồng phải được đặt ở Domain hoặc lớp nghiệp vụ phù hợp, không
    nhồi vào Widget.
4.  Entity mô tả dữ liệu và khái niệm nghiệp vụ; không đồng nhất Entity
    với JSON/Firestore Model.
5.  Không tạo Use Case hình thức nếu hành động quá đơn giản và dự án đã
    có quy ước khác; tuy nhiên mọi truy cập dữ liệu vẫn phải đi qua
    abstraction phù hợp.

### 4.3 Data

**Mục đích:** Thực hiện việc lấy, lưu, cập nhật, xóa và chuyển đổi dữ
liệu từ nguồn bên ngoài.

Thành phần:

-   `datasources/`: Giao tiếp trực tiếp với Firebase/Firestore hoặc API.
-   `models/`: Mô hình dữ liệu theo cấu trúc lưu trữ/trao đổi; chuyển
    đổi từ và sang Entity.
-   `repositories/`: Các lớp triển khai Repository abstraction của
    Domain.

Quy tắc:

1.  Chỉ DataSource được phép chứa chi tiết gọi Firebase/Firestore cho
    feature tương ứng.
2.  `RepositoryImpl` triển khai interface Repository trong Domain và
    điều phối DataSource, chuyển đổi Model ↔ Entity, xử lý lỗi dữ liệu.
3.  Không để Presentation gọi DataSource hoặc Firebase trực tiếp.
4.  Không để Domain phụ thuộc vào Firebase.
5.  Khi thay Firebase bằng REST API/Spring Boot trong tương lai, ưu tiên
    thay đổi DataSource và Repository Implementation; hạn chế ảnh hưởng
    Domain và Presentation.

## 5. Hướng phụ thuộc và luồng xử lý

### 5.1 Hướng phụ thuộc

``` text
Presentation  ───────►  Domain  ◄───────  Data
   Page                 UseCase           RepositoryImpl
   Widget               Entity            DataSource
   Bloc/Cubit           Repository        Model
```

-   Presentation phụ thuộc Domain.
-   Data phụ thuộc các abstraction của Domain để triển khai Repository.
-   Domain không phụ thuộc Presentation, Data hoặc Firebase.
-   Không tạo chiều gọi ngược từ Domain sang Data Implementation.

### 5.2 Luồng đọc dữ liệu: Xem danh sách phòng

``` text
Owner mở RoomPage
       |
       v
RoomPage / Widget
       |
       v
RoomBloc hoặc RoomCubit
       |
       v
GetRoomsUseCase
       |
       v
RoomRepository (Domain interface)
       ^
       |
RoomRepositoryImpl (Data)
       |
       v
RoomRemoteDataSource
       |
       v
Cloud Firestore
       |
       v
RoomModel -> Room Entity
       |
       v
UseCase trả kết quả
       |
       v
Bloc/Cubit phát RoomLoaded
       |
       v
Page/Widget hiển thị danh sách phòng
```

Trình tự:

1.  Owner mở màn hình danh sách phòng.
2.  Page yêu cầu Bloc/Cubit tải dữ liệu.
3.  Bloc/Cubit phát trạng thái Loading và gọi `GetRoomsUseCase`.
4.  Use Case gọi phương thức của `RoomRepository`.
5.  `RoomRepositoryImpl` gọi `RoomRemoteDataSource`.
6.  DataSource truy vấn Firestore.
7.  Dữ liệu được chuyển thành Model, sau đó thành Entity.
8.  Kết quả trả về Use Case, rồi Bloc/Cubit.
9.  Bloc/Cubit phát `Loaded` hoặc `Error`.
10. UI cập nhật theo trạng thái mới.

### 5.3 Luồng ghi dữ liệu: Thêm phòng

``` text
RoomFormPage
    -> RoomBloc/Cubit
    -> CreateRoomUseCase
    -> RoomRepository (interface)
    -> RoomRepositoryImpl
    -> RoomRemoteDataSource
    -> Firestore
```

Trước khi ghi, hệ thống phải kiểm tra dữ liệu đầu vào và các điều kiện
nghiệp vụ. Ví dụ: phòng phải gắn với một nhà hợp lệ; mã phòng không được
trùng trong phạm vi quy định; người thực hiện phải có quyền thêm phòng
tại nhà đó. Việc kiểm tra quan trọng về quyền phải được thực thi ở
backend/security rules, không chỉ ở UI.

## 6. Repository Pattern

Repository là ranh giới giữa nghiệp vụ và cách truy xuất dữ liệu.

Ví dụ:

-   Domain khai báo `abstract class RoomRepository`.
-   Data triển khai `RoomRepositoryImpl implements RoomRepository`.
-   `RoomRepositoryImpl` sử dụng `RoomRemoteDataSource` để làm việc với
    Firestore.

Use Case chỉ biết Repository abstraction, không biết Firebase được gọi
như thế nào. Không đặt `FirebaseFirestore.instance` trong Page, Widget,
Bloc/Cubit, Entity hoặc Use Case.

## 7. Quy ước đặt tên

Dùng `snake_case` cho tên file Dart và hậu tố thể hiện vai trò:

  Loại                        Ví dụ
  --------------------------- ------------------------------------------------------
  Page                        `room_page.dart`, `room_detail_page.dart`
  Widget                      `room_card.dart`, `room_status_badge.dart`
  Bloc/Cubit                  `room_bloc.dart`, `room_cubit.dart`
  Event                       `room_event.dart`
  State                       `room_state.dart`
  Entity                      `room.dart`
  Model                       `room_model.dart`
  Repository abstraction      `room_repository.dart`
  Repository implementation   `room_repository_impl.dart`
  DataSource                  `room_remote_data_source.dart`
  Use Case                    `get_rooms_usecase.dart`, `create_room_usecase.dart`

Tên class dùng `PascalCase`, tên biến và hàm dùng `camelCase`. Đặt tên
theo nghiệp vụ cụ thể, tránh tên chung chung như `DataManager`,
`CommonService` nếu không thể hiện rõ trách nhiệm.

## 8. Quy tắc nghiệp vụ và phân quyền RentFlow

Mọi feature phải tuân thủ phạm vi truy cập:

-   **Owner:** Chỉ truy cập và quản lý nhà, phòng và dữ liệu thuộc quyền
    sở hữu của mình.
-   **Manager:** Chỉ truy cập các nhà được Owner phân công và chỉ thực
    hiện nhóm thao tác được cấp quyền.
-   **Tenant:** Chỉ truy cập dữ liệu cá nhân, phòng đang thuê, hợp đồng,
    hóa đơn, thanh toán và các thông tin liên quan được phép xem.

Các quy tắc quan trọng:

1.  Không tin tưởng `ownerId`, `managerId`, `tenantId`, `houseId` hoặc
    `roomId` do client gửi lên nếu chưa xác minh quyền sở hữu/phạm vi
    truy cập.
2.  Kiểm tra quyền ở backend hoặc Firebase Security Rules cho các thao
    tác đọc/ghi nhạy cảm. Kiểm tra ở UI chỉ nhằm cải thiện trải nghiệm,
    không thay thế bảo mật.
3.  Manager mất phân công thì không còn quyền truy cập nhà đó; lịch sử
    thao tác trước đây vẫn được giữ.
4.  Không xóa vĩnh viễn nhà/phòng/người thuê/hợp đồng/hóa đơn/giao dịch
    đã phát sinh dữ liệu cần bảo toàn. Ưu tiên ngừng hoạt động, lưu trữ
    hoặc trạng thái phù hợp theo nghiệp vụ.
5.  Không chuyển phòng đang có hợp đồng hiệu lực thành phòng trống.
6.  Khi thay đổi giá thuê hoặc đơn giá dịch vụ, phải bảo toàn giá trị đã
    áp dụng cho hợp đồng/hóa đơn của kỳ trước.
7.  Chỉ số điện/nước cần hợp lệ; lượng tiêu thụ được xác định từ chỉ số
    hiện tại trừ chỉ số kỳ trước. Chỉ số bất thường phải được kiểm tra
    trước khi tính phí.
8.  Theo quy trình nghiệp vụ hiện tại, Tenant thanh toán toàn bộ hóa đơn
    trong một lần; không ghi nhận thanh toán một phần. Chỉ chuyển hóa
    đơn sang đã thanh toán khi giao dịch được xác nhận hợp lệ và đúng số
    tiền.
9.  Không sửa/xóa lịch sử thanh toán hoặc dữ liệu tài chính đã phát sinh
    theo cách làm mất dấu vết đối chiếu.
10. Các thay đổi quan trọng cần lưu người thực hiện, thời điểm và thông
    tin trước/sau khi thay đổi khi nghiệp vụ yêu cầu.

Nếu tài liệu nghiệp vụ và code hiện tại có điểm chưa thống nhất, hãy chỉ
ra khác biệt và hỏi người dùng trước khi tự thay đổi quy tắc.

## 9. Xử lý lỗi và trạng thái

-   Dùng cơ chế lỗi thống nhất của dự án; không nuốt lỗi bằng `catch`
    rỗng.
-   Data chuyển lỗi kỹ thuật từ Firebase/API thành dạng lỗi phù hợp với
    ứng dụng.
-   Bloc/Cubit chuyển kết quả thành trạng thái UI phù hợp.
-   UI hiển thị thông báo dễ hiểu; không để lộ stack trace, token, thông
    tin xác thực hoặc dữ liệu nhạy cảm.
-   Phân biệt trạng thái đang tải, thành công, danh sách rỗng và thất
    bại.
-   Không coi danh sách rỗng là lỗi nếu nghiệp vụ cho phép chưa có dữ
    liệu.

## 10. Dependency Injection và khởi tạo

Các phụ thuộc như DataSource, Repository Implementation, Use Case và
Bloc/Cubit nên được khởi tạo tập trung thông qua cơ chế Dependency
Injection/Provider phù hợp với dự án.

-   Không khởi tạo Firestore lặp lại tùy tiện trong nhiều lớp.
-   Không tạo Repository Implementation trực tiếp bên trong Widget.
-   Ưu tiên inject abstraction vào Use Case và inject Use Case vào
    Bloc/Cubit.
-   Tuân thủ cơ chế DI đã có trong codebase; không tự thêm một thư viện
    DI khác nếu chưa có yêu cầu.

## 11. Quy tắc bắt buộc dành cho AI khi làm việc với dự án

Khi được yêu cầu thêm tính năng, sửa lỗi hoặc refactor, AI phải:

1.  **Đọc cấu trúc hiện tại trước:** Kiểm tra các feature liên quan,
    router, DI, theme, quy ước state và các lớp dùng chung.
2.  **Xác định đúng feature:** Đặt code vào feature tương ứng; tránh gom
    toàn bộ nghiệp vụ vào một thư mục chung.
3.  **Giữ đúng ranh giới tầng:** UI ở Presentation, quy tắc nghiệp vụ ở
    Domain, Firebase/API ở Data.
4.  **Không truy cập Firebase trực tiếp từ UI hoặc Bloc/Cubit.**
5.  **Không đặt nghiệp vụ cốt lõi trong Widget.**
6.  **Không để Domain import Firebase, Flutter UI hoặc Data
    Implementation.**
7.  **Dùng Repository abstraction:** Use Case gọi interface thuộc
    Domain; Data cung cấp implementation.
8.  **Quản lý state rõ ràng:** Có trạng thái loading, success/empty và
    error phù hợp; không cập nhật UI bằng cách sửa dữ liệu tùy tiện
    ngoài state management.
9.  **Bảo vệ phân quyền:** Xác minh vai trò, quyền và phạm vi dữ liệu;
    không dựa riêng vào việc ẩn nút hoặc lọc danh sách ở client.
10. **Tái sử dụng code hợp lý:** Dùng `core/` cho thành phần thật sự
    dùng chung; không đưa logic riêng của một feature vào `core/`.
11. **Hạn chế thay đổi ngoài phạm vi:** Không tự ý đổi cấu trúc
    database, tên collection/field, package, router hoặc quy tắc nghiệp
    vụ khi yêu cầu không đề cập.
12. **Không bịa API hoặc cấu trúc:** Nếu chưa rõ schema, method, package
    hoặc quy tắc hiện có, hãy kiểm tra code và hỏi lại khi cần.
13. **Giữ tương thích:** Khi sửa một interface/model, tìm và cập nhật
    các nơi đang sử dụng để tránh làm hỏng feature khác.
14. **Báo cáo sau khi thực hiện:** Nêu file đã tạo/sửa, trách nhiệm từng
    file, luồng xử lý và các điểm cần người dùng kiểm tra.
15. **Không tự nhận đã chạy test/build:** Chỉ nói đã kiểm tra khi thực
    sự thực hiện được; nếu chưa chạy, phải ghi rõ.

### Checklist trước khi hoàn thành một feature

-   [ ] Code nằm đúng feature.
-   [ ] Page/Widget chỉ xử lý UI và tương tác.
-   [ ] Bloc/Cubit gọi Use Case, không gọi Firebase trực tiếp.
-   [ ] Use Case thuộc Domain.
-   [ ] Repository abstraction nằm trong Domain.
-   [ ] Repository implementation và DataSource nằm trong Data.
-   [ ] Model được chuyển đổi sang Entity phù hợp.
-   [ ] Có xử lý loading, success/empty và error.
-   [ ] Có kiểm tra quyền ở tầng bảo vệ dữ liệu phù hợp.
-   [ ] Không làm mất lịch sử nghiệp vụ/tài chính.
-   [ ] Đã kiểm tra các nơi bị ảnh hưởng bởi thay đổi.

## 12. Nguyên tắc ưu tiên

Khi có xung đột, ưu tiên theo thứ tự:

1.  Yêu cầu cụ thể mới nhất của người dùng.
2.  Quy tắc nghiệp vụ RentFlow đã được người dùng xác nhận.
3.  Kiến trúc và quy ước trong tài liệu này.
4.  Cấu trúc/mẫu code đang được áp dụng nhất quán trong codebase.

Không tự suy diễn một quy tắc nghiệp vụ mới. Nếu có nhiều cách triển
khai hợp lý nhưng ảnh hưởng đến database, bảo mật, luồng nghiệp vụ hoặc
kiến trúc hiện tại, hãy trình bày lựa chọn và hỏi trước khi thay đổi.

------------------------------------------------------------------------

**Tóm tắt cần tuân thủ:** RentFlow được tổ chức theo feature; mỗi
feature phân chia Presentation -- Domain -- Data. Presentation dùng
BLoC/Cubit để quản lý state và gọi Use Case. Domain chứa Entity, Use
Case và Repository abstraction. Data triển khai Repository, dùng
DataSource để giao tiếp Firebase/API và chuyển đổi Model ↔ Entity. Không
để UI/Bloc/Cubit truy cập Firebase trực tiếp, không để Domain phụ thuộc
Firebase, và luôn kiểm tra quyền truy cập theo Owner -- Manager --
Tenant.

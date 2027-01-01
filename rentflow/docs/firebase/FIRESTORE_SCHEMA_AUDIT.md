# Khảo sát Firestore và đặc tả schema RentFlow

**Thời điểm:** 30/11/2026, giờ Việt Nam. **Project:** `rentflow-2026`; database Firestore `(default)`.

## 1. Tổng quan Firebase

- Flutter Android và iOS dùng cấu hình project `rentflow-2026`; Firebase Core đã khởi tạo trên iOS Simulator. `firebase_auth` và `cloud_firestore` đã được cài, nhưng ứng dụng vẫn dùng repository mock cho Auth và các feature nghiệp vụ.
- Authentication có bật email/mật khẩu. Đã đọc được **3 tài khoản Auth thuộc project mặc định**, không tài khoản nào được trả về với `disabled=true`. Không đăng nhập, tạo hoặc sửa tài khoản.
- Firestore là Native/Standard; Rules đang triển khai từ chối mọi thao tác client. Danh sách index CLI trả về không có composite index hay field override; điều này không xác định chính sách index mặc định cho từng field.
- Kết quả Firestore bên dưới được đọc bằng **IAM của Firebase CLI**, không phải quyền client; Admin SDK/IAM không chịu cùng Firestore Security Rules. Không lấy password hash, token, email hay số điện thoại để đưa vào báo cáo.

## 2. Phạm vi và phương pháp

Đã liệt kê toàn bộ collection gốc qua API, đọc hết các trang của từng collection và kiểm tra subcollection tại tất cả 26 document: không thấy subcollection, không có lỗi đọc. Các lần đọc là các yêu cầu riêng, **không phải một snapshot nhất quán**; dữ liệu có thể thay đổi đồng thời. Firestore không hiển thị collection rỗng không có document trong cách liệt kê này. Không thể loại trừ collection ẩn dưới document cha không tồn tại. Không có collection gốc tên `Houses` hoặc tên thể hiện lời mời; chưa chứng minh toàn hệ thống không có giải pháp lời mời bên ngoài Firestore.

Đã kiểm tra Auth ở phạm vi project mặc định bằng field mask chỉ lấy UID/trạng thái vô hiệu hóa. Chưa khảo sát tài khoản trong Identity Platform tenant riêng, nếu có. Đã đối chiếu [kiến trúc](../../lib/ARCHITECTURE.md), source hiện tại và [tài liệu nghiệp vụ](../../../Nghie%CC%A3%CC%82p%20vu%CC%A3%20%28full%29.docx). Khảo sát chỉ đọc; không thay đổi code, Rules, tài khoản hoặc dữ liệu.

**Quy ước:** `S` = string, `T` = timestamp, `I` = integer, `B` = boolean, `M` = map, `N` = null. Kiểu và số lượng là dữ liệu **quan sát**, không xác nhận mọi kiểu/enum hợp lệ. `Required` của tất cả field trong bảng schema là **chưa xác minh**, kể cả khi có mặt ở mọi document. Các ý nghĩa là diễn giải theo tên và liên kết quan sát, không thay thế đặc tả nghiệp vụ. Không in giá trị cá nhân; ID kỹ thuật được giữ theo yêu cầu.

## 3. Kết quả collection gốc

| Collection | Document | Phạm vi liên quan |
|---|---:|---|
| Users | 4 | Hồ sơ tài khoản |
| ManagerAssignments | 1 | Phân công Manager |
| AssignmentPermissions | 2 | Quyền theo phân công |
| Properties | 1 | Bất động sản |
| Rooms | 3 | Phòng |
| Tenants | 1 | Hồ sơ thuê |
| Contracts | 1 | Hợp đồng |
| ContractMembers | 1 | Thành viên hợp đồng |
| ActivityLogs | 1 | Nhật ký |
| AppliedServices | 1 | Dịch vụ áp dụng |
| InvoiceDetails | 1 | Chi tiết hóa đơn |
| Invoices | 1 | Hóa đơn |
| MaintenanceRequests | 1 | Yêu cầu sửa chữa |
| NotificationRecipients | 1 | Người nhận thông báo |
| Notifications | 1 | Thông báo |
| PaymentTransactions | 1 | Thanh toán |
| Services | 1 | Dịch vụ |
| UtilityRates | 2 | Giá điện/nước |
| UtilityReadings | 1 | Chỉ số điện/nước |
| **Tổng** | **26** | **19 collection** |

## 4. Schema thực tế theo collection

Trong các bảng sau, mọi hàng đều có **Source: hiện có, theo document đã đọc; Required: chưa xác minh**. Cột tham chiếu nêu đích khớp quan sát hoặc dấu `?` nếu mới là suy luận tên trường. Giá trị `N` không cho biết kiểu khi field có giá trị. Các ID trong §5–8 và phụ lục cho biết tập document được dùng; mọi document trong cùng collection có tập field được liệt kê dưới đây, ngoại trừ khác biệt kiểu đã ghi.

### 4.1 Users — document ID riêng; 4 document

| Field | Kiểu | Tham chiếu | Ý nghĩa quan sát/diễn giải |
|---|---|---|---|
| `account_status` | S | — | Trạng thái tài khoản |
| `created_at` | T | — | Thời điểm tạo |
| `email` | S | — | Email hồ sơ |
| `firebase_uid` | S | Auth UID, 3/4 khớp | Liên kết danh tính |
| `full_name` | S | — | Họ tên |
| `phone_number` | S | — | Số điện thoại |
| `role` | S | — | Vai trò |
| `updated_at` | T | — | Thời điểm cập nhật |
| `user_id` | S | Chưa xác minh | ID nghiệp vụ, khác document ID ở cả 4 |

### 4.2 ManagerAssignments — 1 document

| Field | Kiểu | Tham chiếu | Ý nghĩa |
|---|---|---|---|
| `assigned_at` | T | — | Thời điểm phân công |
| `assigned_by` | S | `Users` document ID và UID đều khớp trong mẫu | Người phân công |
| `assignment_status` | S | — | Trạng thái phân công |
| `created_at` | T | — | Thời điểm tạo |
| `manager_id` | S | `Users` document ID và UID đều khớp trong mẫu | Manager |
| `property_id` | S | `Properties` document ID | Bất động sản được giao |
| `updated_at` | T | — | Thời điểm cập nhật |

### 4.3 AssignmentPermissions — 2 document

| Field | Kiểu | Tham chiếu | Ý nghĩa |
|---|---|---|---|
| `assignment_id` | S | `ManagerAssignments` document ID | Phân công |
| `can_create` | B | — | Cờ tạo |
| `can_delete` | B | — | Cờ xóa |
| `can_update` | B | — | Cờ cập nhật |
| `can_view` | B | — | Cờ xem |
| `function_group` | S | — | Nhóm chức năng |
| `permission_id` | S | Trùng document ID trong 2/2 mẫu | ID quyền |

### 4.4 Properties — 1 document

| Field | Kiểu | Tham chiếu | Ý nghĩa |
|---|---|---|---|
| `address` | S | — | Địa chỉ |
| `contact_info` | M | — | Thông tin liên hệ; quan sát có `email:S`, `phone_number:S` |
| `created_at` | T | — | Thời điểm tạo |
| `note` | S | — | Ghi chú |
| `owner_id` | S | `Users` document ID và UID đều khớp trong mẫu | Chủ sở hữu |
| `property_name` | S | — | Tên bất động sản |
| `property_status` | S | — | Trạng thái |
| `updated_at` | T | — | Thời điểm cập nhật |

### 4.5 Rooms — 3 document

| Field | Kiểu | Tham chiếu | Ý nghĩa |
|---|---|---|---|
| `area` | I | — | Diện tích; đơn vị chưa xác minh |
| `base_rent` | I | — | Giá thuê cơ bản |
| `created_at` | T | — | Thời điểm tạo |
| `note` | S | — | Ghi chú |
| `property_id` | S | `Properties` document ID | Bất động sản chứa phòng |
| `room_number` | S | — | Số/mã phòng |
| `room_status` | S | — | Trạng thái |
| `updated_at` | T | — | Thời điểm cập nhật |

### 4.6 Tenants — 1 document

| Field | Kiểu | Tham chiếu | Ý nghĩa |
|---|---|---|---|
| `created_at` | T | — | Thời điểm tạo |
| `email` | S | — | Email hồ sơ thuê |
| `full_name` | S | — | Tên người thuê |
| `identity_info` | M | — | Thông tin định danh; mẫu là map rỗng |
| `phone_number` | S | — | Số điện thoại |
| `tenant_id` | S | Được `Contracts` và `ContractMembers` tham chiếu trong mẫu | ID nghiệp vụ, khác document ID |
| `updated_at` | T | — | Thời điểm cập nhật |
| `user_id` | S | `Users` document ID và UID đều khớp trong mẫu | Liên kết tài khoản |

Không có `firebase_uid` hoặc `room_id` trong document quan sát. Không suy ra chúng bị cấm ở những document khác.

### 4.7 Contracts — 1 document

| Field | Kiểu | Tham chiếu | Ý nghĩa |
|---|---|---|---|
| `contract_status` | S | — | Trạng thái hợp đồng |
| `created_at` | T | — | Thời điểm tạo |
| `created_by` | S | `Users` document ID và UID đều khớp | Người tạo |
| `deposit_amount` | I | — | Tiền cọc |
| `end_date` | T | — | Ngày kết thúc |
| `monthly_rent` | I | — | Tiền thuê tháng |
| `move_in_date` | T | — | Ngày vào ở |
| `move_out_date` | N | — | Ngày rời đi; kiểu có giá trị chưa xác minh |
| `note` | S | — | Ghi chú |
| `representative_tenant_id` | S | `Tenants.tenant_id` | Người thuê đại diện |
| `room_id` | S | `Rooms` document ID | Phòng |
| `signed_at` | T | — | Thời điểm ký |
| `start_date` | T | — | Ngày bắt đầu |
| `tenant_id` | S | `Tenants.tenant_id` | Người thuê |
| `updated_at` | T | — | Thời điểm cập nhật |

Không quan sát thấy `contract_id`, `property_id` hay `owner_id` trong document. Document ID được các collection khác tham chiếu. [TenantContractModel](../../lib/features/tenant/contract/data/models/tenant_contract_model.dart) hiện đọc `contract_id` từ map; không thể dùng trực tiếp với document này mà không có mapping document ID.

### 4.8 ContractMembers — 1 document

| Field | Kiểu | Tham chiếu | Ý nghĩa |
|---|---|---|---|
| `contract_id` | S | `Contracts` document ID | Hợp đồng |
| `created_at` | T | — | Thời điểm tạo |
| `joined_at` | T | — | Thời điểm tham gia |
| `left_at` | N | — | Thời điểm rời; kiểu có giá trị chưa xác minh |
| `owner_id` | S | `Users` document ID và UID đều khớp | Owner |
| `role` | S | — | Vai trò thành viên |
| `tenant_id` | S | `Tenants.tenant_id` | Người thuê |
| `updated_at` | T | — | Thời điểm cập nhật |

### 4.9 Các collection liên quan khác

Mỗi hàng dưới đây là một field hiện có. Document ID thực tế ở phụ lục; quy tắc tạo ID **chưa xác minh**. Như §4, Required chưa xác minh và Source là hiện có. `Users/doc hoặc UID` nghĩa là cả hai cùng khớp mẫu, chưa xác định reference chuẩn.

| Collection | Field | Kiểu | Reference / ý nghĩa |
|---|---|---|---|
| ActivityLogs | `action` | S | Hành động |
| ActivityLogs | `created_at` | T | Thời điểm tạo |
| ActivityLogs | `description` | S | Mô tả |
| ActivityLogs | `log_id` | S | ID nhật ký, khớp document ID |
| ActivityLogs | `new_value` | M | Giá trị mới; mẫu gồm `request_id:S`, `request_status:S`, `room_id:S` |
| ActivityLogs | `old_value` | N | Giá trị cũ, kiểu khi khác null chưa xác minh |
| ActivityLogs | `property_id` | S | Properties/doc |
| ActivityLogs | `user_id` | S | Users/doc hoặc UID |
| AppliedServices | `effective_from` | T | Bắt đầu hiệu lực |
| AppliedServices | `effective_to` | N | Kết thúc hiệu lực, kiểu khi khác null chưa xác minh |
| AppliedServices | `price` | I | Giá áp dụng |
| AppliedServices | `property_id` | S | Properties/doc |
| AppliedServices | `room_id` | S | Rooms/doc |
| AppliedServices | `service_id` | S | Services/doc |
| InvoiceDetails | `amount` | I | Thành tiền |
| InvoiceDetails | `contract_id` | S | Contracts/doc |
| InvoiceDetails | `description` | S | Mô tả |
| InvoiceDetails | `fee_type` | S | Loại phí |
| InvoiceDetails | `invoice_detail_id` | S | ID chi tiết, khớp document ID |
| InvoiceDetails | `invoice_id` | S | Invoices/doc |
| InvoiceDetails | `quantity` | I | Số lượng |
| InvoiceDetails | `service_id` | S | Services/doc |
| InvoiceDetails | `tenant_id` | S | Tenants/`tenant_id` |
| InvoiceDetails | `unit_price` | I | Đơn giá |
| InvoiceDetails | `utility_reading_id` | N | Chỉ số liên quan? Reference và kiểu khi khác null chưa xác minh |
| Invoices | `billing_period` | S | Kỳ hóa đơn |
| Invoices | `cancellation_reason` | N | Lý do hủy, kiểu khi khác null chưa xác minh |
| Invoices | `confirmed_by` | S | Users/doc hoặc UID |
| Invoices | `created_at` | T | Thời điểm tạo |
| Invoices | `due_date` | T | Hạn thanh toán |
| Invoices | `invoice_id` | S | ID hóa đơn, khớp document ID |
| Invoices | `invoice_status` | S | Trạng thái hóa đơn |
| Invoices | `issued_at` | T | Thời điểm phát hành |
| Invoices | `room_id` | S | Rooms/doc |
| Invoices | `tenant_id` | S | Tenants/`tenant_id` |
| Invoices | `total_amount` | I | Tổng tiền |
| MaintenanceRequests | `completed_at` | N | Thời điểm hoàn tất, kiểu khi khác null chưa xác minh |
| MaintenanceRequests | `created_at` | T | Thời điểm tạo |
| MaintenanceRequests | `description` | S | Mô tả |
| MaintenanceRequests | `image_url` | S | Đường dẫn ảnh |
| MaintenanceRequests | `manager_id` | S | Users/doc hoặc UID |
| MaintenanceRequests | `property_id` | S | Properties/doc |
| MaintenanceRequests | `request_id` | S | ID yêu cầu, khớp document ID |
| MaintenanceRequests | `request_status` | S | Trạng thái yêu cầu |
| MaintenanceRequests | `resolution_note` | S | Ghi chú xử lý |
| MaintenanceRequests | `room_id` | S | Rooms/doc |
| MaintenanceRequests | `tenant_id` | S | Tenants/`tenant_id` |
| MaintenanceRequests | `title` | S | Tiêu đề |
| NotificationRecipients | `delivery_status` | S | Trạng thái gửi |
| NotificationRecipients | `notification_id` | S | Notifications/doc |
| NotificationRecipients | `read_at` | N | Thời điểm đọc, kiểu khi khác null chưa xác minh |
| NotificationRecipients | `user_id` | S | Users/doc hoặc UID |
| Notifications | `content` | S | Nội dung |
| Notifications | `created_at` | T | Thời điểm tạo |
| Notifications | `created_by` | S | Users/doc hoặc UID |
| Notifications | `notification_id` | S | ID thông báo, khớp document ID |
| Notifications | `notification_type` | S | Loại thông báo |
| Notifications | `property_id` | N | Property liên quan? Reference và kiểu khi khác null chưa xác minh |
| Notifications | `related_entity_id` | S | ID đối tượng liên quan; reference chưa xác minh |
| Notifications | `related_entity_type` | S | Loại đối tượng liên quan |
| Notifications | `room_id` | S | Rooms/doc |
| Notifications | `title` | S | Tiêu đề |
| PaymentTransactions | `amount` | I | Số tiền |
| PaymentTransactions | `confirmed_at` | T | Thời điểm xác nhận |
| PaymentTransactions | `created_at` | T | Thời điểm tạo |
| PaymentTransactions | `invoice_id` | S | Invoices/doc |
| PaymentTransactions | `paid_at` | T | Thời điểm thanh toán |
| PaymentTransactions | `payment_method` | S | Phương thức |
| PaymentTransactions | `reference_code` | S | Mã tham chiếu thanh toán |
| PaymentTransactions | `transaction_id` | S | ID giao dịch, khớp document ID |
| PaymentTransactions | `transaction_status` | S | Trạng thái giao dịch |
| Services | `created_at` | T | Thời điểm tạo |
| Services | `created_by` | S | Users/doc hoặc UID |
| Services | `description` | S | Mô tả |
| Services | `owner_id` | S | Users/doc hoặc UID |
| Services | `price` | I | Giá |
| Services | `pricing_type` | S | Phương thức tính giá |
| Services | `service_name` | S | Tên dịch vụ |
| Services | `updated_at` | T | Thời điểm cập nhật |
| UtilityRates | `created_by` | S | Users/doc hoặc UID |
| UtilityRates | `effective_from` | T | Bắt đầu hiệu lực |
| UtilityRates | `effective_to` | N | Kết thúc hiệu lực, kiểu khi khác null chưa xác minh |
| UtilityRates | `property_id` | S | Properties/doc |
| UtilityRates | `unit` | S | Đơn vị |
| UtilityRates | `unit_price` | I | Đơn giá |
| UtilityRates | `utility_type` | S | Loại tiện ích |
| UtilityReadings | `billing_period` | S | Kỳ tính |
| UtilityReadings | `confirmed_at` | T | Thời điểm xác nhận |
| UtilityReadings | `confirmed_by` | S | Users/doc hoặc UID |
| UtilityReadings | `current_reading` | I | Chỉ số hiện tại |
| UtilityReadings | `image_url` | S | Đường dẫn ảnh |
| UtilityReadings | `note` | S | Ghi chú |
| UtilityReadings | `previous_reading` | I | Chỉ số trước |
| UtilityReadings | `property_id` | S | Properties/doc |
| UtilityReadings | `reading_status` | S | Trạng thái chỉ số |
| UtilityReadings | `recorded_at` | T | Thời điểm ghi |
| UtilityReadings | `recorded_by` | S | Users/doc hoặc UID |
| UtilityReadings | `room_id` | S | Rooms/doc |
| UtilityReadings | `utility_type` | S | Loại tiện ích |

Không quan sát thấy `contract_id` ở document Invoices. Các ý nghĩa là diễn giải theo tên, chưa xác nhận nghiệp vụ.

## 5. UID và Users

| Document ID | Role quan sát | Status | UID = document ID | `user_id` = document ID | UID khớp Auth |
|---|---|---|---|---|---|
| `OoHpcOzh44D7AHU1TLuk` | OWNER | ACTIVE | Không | Không | Không |
| `SVbtuRMjz2PXZHkUsPDZ8L9GBsg2` | MANAGER | ACTIVE | Có | Không | Có |
| `iwnurFb4LKYTXyjbYiNqvgie9hs2` | OWNER | ACTIVE | Có | Không | Có |
| `qqBqOFL67lQDMM24hUNCjYxkqB42` | TENANT | ACTIVE | Có | Không | Có |

Tất cả 4 có `firebase_uid` và `role`; không thấy UID hoặc `user_id` trùng. Cả 3 Auth UID mặc định có một Users tương ứng; 1 Users không khớp Auth. Đây là kết quả tại thời điểm đọc, không kết luận hồ sơ đó giả hay cần xóa. Không có bảo đảm duy nhất trên Firestore chỉ từ việc không thấy trùng.

Quyết định mới: **Users document ID là ID riêng, `firebase_uid` liên kết Auth, mỗi UID tối đa một hồ sơ**. Ba document hiện có ID bằng UID vẫn tương thích nếu coi đó là giá trị trùng hợp/di sản; không cần đổi ngay. `user_id` là một ID nghiệp vụ khác trong dữ liệu, nhưng nơi cấp phát và vai trò chính thức chưa xác minh. Nhiều tham chiếu Users đang trùng đồng thời document ID và UID nên chưa phân biệt được đích chuẩn.

## 6. ManagerAssignments

- Document `C9uh2qa3aASZk1hW2ndT__SVbtuRMjz2PXZHkUsPDZ8L9GBsg2`: `ACTIVE`; cả ba thời gian `assigned_at`, `created_at`, `updated_at` có kiểu timestamp.
- `manager_id` khớp document Users role MANAGER; `property_id` khớp Properties; `assigned_by` khớp Users role OWNER và bằng `owner_id` của property trong mẫu. Vì document ID hai Users cũng bằng UID, không chứng minh được field tham chiếu UID hay document ID.
- Không có tham chiếu mồ côi hoặc cặp `manager_id` + `property_id` trùng trong dữ liệu đã đọc. Không thấy Manager được giao nhiều property hoặc property có nhiều Manager: chỉ có **một** phân công.
- Cấu trúc một document/cặp **có khả năng biểu diễn** nhiều–nhiều, nhưng mẫu không chứng minh việc tạo, uniqueness, lịch sử hay quyền hoạt động đúng ở quy mô nhiều–nhiều. Cần xác nhận quy tắc ID, trạng thái và tái phân công.

## 7. AssignmentPermissions

Hai document cùng tham chiếu assignment trên:

| Document ID | Nhóm quan sát | view | create | update | delete |
|---|---|---:|---:|---:|---:|
| `C9uh2qa3aASZk1hW2ndT__SVbtuRMjz2PXZHkUsPDZ8L9GBsg2__MAINTENANCE` | MAINTENANCE | true | true | true | false |
| `C9uh2qa3aASZk1hW2ndT__SVbtuRMjz2PXZHkUsPDZ8L9GBsg2__ROOM_MANAGEMENT` | ROOM_MANAGEMENT | true | true | true | false |

Các cờ đều boolean, ID quyền bằng document ID, không có tham chiếu mồ côi hoặc cặp assignment/nhóm trùng trong mẫu. Đây là **quyền lưu**, không chứng minh quyền hiệu lực vì chưa kiểm thử backend/Rules. Không có document permission khác cho assignment; không thể kết luận các nhóm nghiệp vụ khác được phép hay cấm nếu chưa chốt quy tắc mặc định. Chưa có assignment bị thu hồi để kiểm tra quyền tồn dư.

## 8. Properties, Rooms, Tenants và Contracts

- Property `C9uh2qa3aASZk1hW2ndT` có `owner_id` khớp Users OWNER; trạng thái quan sát `ACTIVE`. Đây là collection thể hiện bất động sản trong dữ liệu hiện có; không thấy `Houses`.
- Rooms `CjgfLbQSxsqfUkyEfFqX`, `QHcn0igs3uMQuDB8nkhv`, `zgEWzY4Kj4S4R6zgQrfZ` đều trỏ property trên; trạng thái quan sát gồm `AVAILABLE` (2) và `OCCUPIED` (1). Không thấy cặp property/số phòng trùng. Không có field Tenant hay Contract trực tiếp; liên kết quan sát đi qua Contracts.
- Tenant `3lvLuTquZcrNvwfSqkHe` liên kết Users TENANT qua `user_id` khớp cả document ID lẫn UID; `tenant_id` là ID nghiệp vụ khác document ID. Hồ sơ nghiệp vụ Tenants và tài khoản Users là hai đối tượng riêng. Chưa thấy trùng `tenant_id`/`user_id`; một document không chứng minh uniqueness.
- Contract `SEED_CONTRACT_zgEWzY4Kj4S4R6zgQrfZ_TENANT001` trỏ phòng `zgEWzY4Kj4S4R6zgQrfZ`; `tenant_id` và `representative_tenant_id` khớp `Tenants.tenant_id`. `created_by` khớp tài khoản Manager; không có property trực tiếp. `contract_status` quan sát `ACTIVE`; có `start_date`, `end_date`, `move_in_date`, `signed_at` kiểu timestamp, `move_out_date` null. Không thể kết luận hợp đồng đang có hiệu lực chỉ từ nhãn này; cần quy tắc ngày, trạng thái và thời điểm.
- `ContractMembers` có một thành viên, role quan sát `DAI_DIEN`; ID tại phụ lục. Nó khớp document Contract và `Tenants.tenant_id`. Cấu trúc gợi ý nhiều thành viên, nhưng một mẫu không chứng minh nhiều Tenant/hợp đồng; cũng không chứng minh lịch sử nhiều hợp đồng/Tenant. Không có cặp contract/tenant trùng.
- Chỉ một Property nên không thấy địa chỉ trùng; không chứng minh quy tắc unique địa chỉ. Không khẳng định field bắt buộc hoặc sai kiểu nếu chưa có schema chuẩn. Có khác biệt mapping mock: [room_records.dart](../../lib/features/room/domain/entities/room_records.dart) dùng `vacant`, `tenantId`, trong khi Firestore quan sát `AVAILABLE` và không có `tenant_id` trong Rooms.

## 9. Quan hệ dữ liệu

Sơ đồ thể hiện **quan hệ khớp trong dữ liệu đã đọc**, không khẳng định ràng buộc database hoặc tính duy nhất. Dấu `?` là hướng đích chưa phân biệt được vì ID và UID trùng trong mẫu.

```mermaid
flowchart LR
  A[Firebase Auth UID] -->|3 UID khớp firebase_uid| U[Users]
  U -->|owner_id: doc ID / UID ?| P[Properties]
  U -->|manager_id và assigned_by: doc ID / UID ?| MA[ManagerAssignments]
  P -->|property_id khớp document ID| MA
  MA -->|assignment_id khớp document ID| AP[AssignmentPermissions]
  P -->|property_id khớp document ID| R[Rooms]
  U -->|user_id: doc ID / UID ?| T[Tenants]
  T -->|tenant_id khớp field tenant_id| C[Contracts]
  R -->|room_id khớp document ID| C
  C -->|contract_id khớp document ID| CM[ContractMembers]
  T -->|tenant_id khớp field tenant_id| CM
```

Đề xuất nhưng chưa có bằng chứng: lời mời an toàn và liên kết tự động Tenant; ràng buộc unique UID; hiệu lực theo ngày; kiểm tra phân quyền phía server.

## 10. Đặc tả đề xuất

Giữ nguyên tên collection/field trong §4. Các quy tắc sau là **đề xuất hoặc quyết định nghiệp vụ người dùng**, không phải schema đã triển khai:

| Phạm vi | Định danh / Required đề xuất | Reference và ý nghĩa | Source |
|---|---|---|---|
| Users | Document ID độc lập với UID; `firebase_uid`, `role`, `account_status` phải được backend kiểm tra; không ghi mật khẩu | UID → Auth; `user_id` giữ nguyên cho tới khi xác nhận quy tắc | Quyết định người dùng + đề xuất |
| ManagerAssignments | Một phân công cho một Manager/property; trạng thái hợp lệ và ID thống nhất cần chốt | `manager_id` → Users, `property_id` → Properties, `assigned_by` → Owner được xác minh | Đề xuất, đích ID chính xác chưa chốt |
| AssignmentPermissions | Một nhóm quyền cho một assignment; các cờ boolean | `assignment_id` → ManagerAssignments; mặc định từ chối khi thiếu | Đề xuất |
| Properties, Rooms | Xác minh owner của property và property của room | Các field hiện có ở §4.4–4.5 | Đề xuất, chưa chốt ID Owner |
| Tenants, Contracts, ContractMembers | Chỉ liên kết qua backend; giữ phân biệt document ID và `tenant_id` | Quan hệ quan sát ở §8–9; hiệu lực và cardinality cần chốt | Đề xuất |
| Lời mời và idempotency | Chưa có field/collection được xác nhận | Cần thiết kế lưu trạng thái, hết hạn, dùng một lần, chống trùng và khôi phục | Chưa xác minh; có thể cần schema mới, phải xin phép |

Không có thay đổi schema nào được thực hiện. Không thể bảo đảm uniqueness `firebase_uid` bằng chỉ kiểm tra query thông thường dưới các yêu cầu đồng thời. Cần một cơ chế khóa/ánh xạ duy nhất có khóa xác định theo UID hoặc giải pháp backend khác đã chứng minh atomicity; nếu cần collection mới hoặc thay đổi document ID phải được phê duyệt. Mọi đường ghi phải đi qua backend đáng tin cậy, kể cả sửa dữ liệu quản trị.

## 11. Quy trình Owner

### A. Đăng ký Owner

- **Actor/đầu vào:** người dùng mới tạo tài khoản email/mật khẩu qua Auth; có UID và token hợp lệ. Role do endpoint backend chuyên biệt xác định, không nhận role tùy ý.
- **Đọc:** Auth token; hồ sơ Users theo UID; trạng thái lời mời/khởi tạo nếu có. **Ghi dự kiến:** một Users mới theo schema đã xác nhận; không lưu mật khẩu.
- **Kiểm tra:** xác minh token, loại tài khoản, điều kiện đăng ký Owner, UID chưa gắn hồ sơ khác; xử lý tranh chấp đồng thời. Một endpoint công khai tạo Owner vẫn cho phép bất kỳ người dùng mới nào trở thành Owner: đây là nghiệp vụ tự đăng ký đã chọn, không phải cơ chế ngăn mọi người tự chọn Owner. Cần chốt cách tránh chiếm trước tài khoản đang được mời Manager/Tenant.
- **Thành công:** chỉ sau Auth và Users đều hoàn tất. **Lỗi/retry:** giữ tài khoản Auth, không chuyển Dashboard; xác thực lại, backend tìm hồ sơ và khôi phục idempotent, không ghi đè hay đổi role hiện có. Không tự xóa Auth khi thất bại. Nếu nhiều hồ sơ cùng UID: khóa và báo xử lý quản trị.

### B. Đăng nhập Owner

- **Actor/đầu vào:** người dùng email/mật khẩu. **Đọc:** Auth, Users theo `firebase_uid`, trạng thái và role đáng tin cậy.
- **Kiểm tra:** UID khớp duy nhất, tài khoản được phép hoạt động; từ chối thiếu/trùng hồ sơ, role không hợp lệ hoặc tài khoản vô hiệu hóa. Không tin role UI.
- **Thành công:** cập nhật trạng thái ứng dụng và điều hướng đúng role. **Lỗi/retry:** báo lỗi phù hợp, không hiển thị thành công; phục hồi hồ sơ còn thiếu chỉ khi backend xác minh hợp lệ. Phải thiết kế khôi phục session và xử lý lỗi đăng xuất.

## 12. Quy trình Manager

### C. Owner tạo Manager

- **Actor/đầu vào:** Owner đã xác thực, thông tin người được mời. **Đọc:** quyền Owner, Auth/Users và lời mời hiện hữu. **Ghi dự kiến:** Auth Manager, Users và trạng thái mời/kích hoạt theo thiết kế đã phê duyệt.
- **Kiểm tra:** Owner hợp lệ, chống email/tài khoản trùng, không đổi role người đang tồn tại nếu chưa được phép. Mật khẩu do Manager tự thiết lập qua quy trình an toàn; Owner không biết mật khẩu.
- **Thành công:** trạng thái chờ kích hoạt rõ ràng. **Lỗi/retry:** theo dõi từng bước Auth/Users/gửi thư, idempotent; không tạo lại tài khoản, không tự xóa. Chưa có schema lời mời hoặc kênh gửi/kiểm chứng được xác nhận.

### D. Owner phân công

- **Actor/đầu vào:** Owner, Manager, property và nhóm quyền. **Đọc:** Users, Properties, ManagerAssignments, AssignmentPermissions.
- **Kiểm tra:** Owner thực sự sở hữu property; Manager hợp lệ; từng quyền nằm trong chính sách được duyệt; không tin ID/quyền client. **Ghi dự kiến:** assignment và permission theo từng property, trong transaction khi khả thi.
- **Thành công:** Manager chỉ truy cập property/quyền đã cấp. **Lỗi/retry:** không cấp quyền một phần; xử lý cạnh tranh và cặp trùng bằng cơ chế đã xác nhận. Nhiều–nhiều cần hỗ trợ trên repository/gate, không chỉ model mock một property.

### E. Thu hồi

- **Actor/đầu vào:** Owner hợp lệ, assignment thuộc property của mình. **Đọc:** property, assignment, permission; **ghi dự kiến:** trạng thái thu hồi đã được xác nhận và nhật ký theo thiết kế.
- **Kiểm tra:** mọi lần truy cập mới phải kiểm tra assignment còn hiệu lực; quyền được lưu lại không tự động còn hiệu lực khi assignment bị thu hồi. Không xóa lịch sử nghiệp vụ.
- **Thành công:** quyền bị chặn theo phạm vi. **Lỗi/retry:** cập nhật trạng thái idempotent, báo lỗi nếu thất bại. Giá trị enum thu hồi và quy trình audit chưa chốt.

## 13. Quy trình Tenant

### F. Đăng ký

- **Actor/đầu vào:** Tenant tự đăng ký email/mật khẩu. **Đọc:** Auth/Users và trạng thái mời nếu có. **Ghi dự kiến:** Users role TENANT do backend xác định.
- **Kiểm tra:** UID duy nhất, không ghi đè role đã tồn tại; chưa có quan hệ thuê thì không cấp quyền dữ liệu thuê.
- **Thành công:** hồ sơ tài khoản được tạo, trạng thái chờ liên kết. **Lỗi/retry:** như Owner, giữ Auth và khôi phục idempotent, không tự nâng role. Cần xác định trạng thái chờ lưu ở đâu.

### G. Liên kết hợp đồng

- **Actor/đầu vào:** Tenant đã xác thực và mã mời; người có thẩm quyền tạo lời mời. **Đọc:** danh tính, lời mời, Tenant, Contract, ContractMembers, property và quyền người mời.
- **Kiểm tra:** mã đủ ngẫu nhiên, hết hạn, dùng một lần, gắn đúng đối tượng, chống đoán/replay và xác minh người được mời; không chấp nhận tenant/contract ID do client tự khẳng định. Chốt quy tắc danh tính và vai trò người đại diện.
- **Ghi dự kiến:** liên kết Users–Tenants và quan hệ hợp đồng theo schema được duyệt. **Thành công:** chỉ cấp đúng phạm vi thuê hợp lệ. **Lỗi/retry:** transaction hoặc cơ chế idempotent tránh dùng mã hai lần; không ghi đè liên kết khác, báo xung đột. Hiện không thấy schema mã mời để thực hiện.

## 14. Cloud Functions đề xuất

- Các callable/endpoint chuyên biệt cho khởi tạo Owner/Tenant, khôi phục hồ sơ, tạo/kích hoạt Manager, cấp/thu hồi assignment và liên kết Tenant; tên API là thiết kế, chưa tồn tại.
- Xác minh Firebase ID token và tài khoản ở mọi endpoint; Admin SDK bypass Rules nên **backend phải tự kiểm tra** actor, ownership, assignment, permission và trạng thái tại thời điểm thao tác. Không tin vai trò, UID hay property do client truyền.
- Phải có cơ chế chống chạy đồng thời, retry và khôi phục sau lỗi giữa Auth/Firestore; transaction Firestore không bao gồm thao tác Firebase Auth. Hạn chế log PII, tuyệt đối không log mật khẩu/token.
- Custom claims có thể dùng như tín hiệu bổ trợ nếu được duyệt, không thay thế kiểm tra trạng thái/assignment hiện hành; token cũ có độ trễ khi quyền bị thu hồi. Chưa xác minh gói dịch vụ, môi trường deploy, email provider, cấu hình App Check hay IAM triển khai.

## 15. Firestore Security Rules

Rules triển khai thực tế là `match /{document=**} { allow read, write: if false; }`: từ chối mọi đọc/ghi client, kể cả client đã đăng nhập; không có quy tắc mở rộng. Vì vậy app hiện không thể đọc Users hay ghi hồ sơ; `permission-denied` đã được quan sát trên iOS. IAM/Admin SDK đọc được nhưng không chứng minh client có quyền.

Đề xuất giai đoạn đầu: giữ client **deny-by-default**, đưa các thao tác cần thiết qua backend sau khi backend và quyền IAM được phê duyệt. Nếu sau này cho client đọc trực tiếp, chỉ cho dữ liệu đúng danh tính và phạm vi, cấm client sửa role/status/quyền, xác minh Owner/Manager/Tenant và assignment hiện hành. Firestore Rules không phải bộ lọc kết quả; query phải tương thích điều kiện Rules, và Rules không thể tùy ý query tìm Users theo UID. ID Users riêng và các tham chiếu chưa thống nhất là trở ngại cho `get()` theo đường dẫn xác định; không đưa ra Rules cụ thể trước khi chốt cơ chế định danh/tra cứu.

## 16. Những điểm chưa xác minh

1. Quy tắc cấp `Users.user_id`, phạm vi dùng document ID/UID trong từng field; ý nghĩa và cách xử lý hồ sơ Users không khớp Auth.
2. Enum đầy đủ của role, account/assignment status, room/contract status, function group; chính sách quyền mặc định và tên trạng thái thu hồi.
3. Ràng buộc uniqueness, lịch sử phân công và cách một Manager quản lý nhiều property; chỉ một mẫu không chứng minh quan hệ thực tế nhiều–nhiều.
4. Quy tắc hiệu lực hợp đồng, nhiều thành viên, nhiều hợp đồng theo thời gian và đối chiếu `Tenants.tenant_id` với các ID khác.
5. Thiết kế lời mời, xác minh danh tính, hết hạn/thu hồi, email activation; định danh người mời, trạng thái onboarding và chống tranh chấp.
6. Toàn bộ điều kiện Owner tự đăng ký và cách ngăn tài khoản đang được mời Manager/Tenant bị khởi tạo sai role; có được đồng thời nhiều vai trò không.
7. Mọi field bắt buộc/tùy chọn, range, enum và dữ liệu ngoài các document quan sát; trạng thái bảo mật hoặc tài khoản ở Identity Platform tenants khác nếu có.
8. Các feature khác đang dùng mock, do đó chưa chứng minh quyền truy cập dữ liệu Firestore thực tế; mock không phải ranh giới bảo mật.

## 17. Rủi ro và xử lý

| Rủi ro | Hướng xử lý đề xuất |
|---|---|
| UID không duy nhất khi hai yêu cầu cùng tạo | Cơ chế idempotency/uniqueness atomic được chứng minh; kiểm tra trùng trước khi rollout, fail closed. |
| Auth thành công, Users thất bại | Giữ Auth, xác thực lại, retry an toàn; không xóa tài khoản và không tự đổi role. |
| Nhầm Users document ID, UID và `user_id`; nhầm Tenants document ID và `tenant_id` | Chốt reference cho từng field, mapping rõ ràng, kiểm thử liên kết cũ; không giả định tên field là đích ID. |
| Rules đóng, hoặc mở rộng quá mức | Giữ deny-by-default; kiểm thử Rules/emulator và backend với role, property, quyền, thu hồi và query thực tế. |
| Quản lý nhiều property bị model mock bỏ sót | Thiết kế repository/gate theo nhiều assignment; từ chối khi không chứng minh được phạm vi. |
| Hợp đồng/role không được kiểm chứng | Fail closed; chốt enum và điều kiện hiệu lực trước khi cấp truy cập. |
| Backend Admin SDK vượt qua Rules | Xác minh token và authorization trong mọi endpoint; IAM tối thiểu, audit và test âm tính. |
| `TenantContractModel` đòi `contract_id` không có trong mẫu | Truyền document ID qua mapping phù hợp sau khi chốt schema; không tự ghi field mới. |

## 18. Kế hoạch migration dự kiến — chưa thực hiện

Chưa đủ thông tin để kết luận migration là bắt buộc. Có thể giữ nguyên ID hiện tại và adapter theo `firebase_uid` nếu cơ chế uniqueness, truy vấn, Rules và backend đáp ứng được.

Nếu cần thay đổi: (1) lập inventory và backup đã kiểm chứng; (2) định nghĩa rõ mapping cũ–mới và ảnh hưởng tham chiếu; (3) chạy thử trên bản sao/emulator, phát hiện trùng và hồ sơ mồ côi; (4) Owner duyệt phương án, thời điểm và cách khóa ghi; (5) chạy migration có checkpoint/idempotency; (6) đối soát số lượng, liên kết và quyền; (7) theo dõi.

**Rollback:** bảo lưu backup và mapping; chuẩn bị script đảo chiều đã thử trên bản sao, ngừng ghi trước rollback và đối soát lại các thay đổi sau migration. Không đổi ID/field hoặc sửa hồ sơ mồ côi chỉ vì mẫu không khớp; nguy cơ mất liên kết, trùng UID hoặc cấp nhầm quyền cần xử lý thủ công theo phê duyệt.

## 19. Checklist trước khi code

- [ ] Owner xác nhận quy tắc ID, enum, uniqueness, trạng thái và xử lý Users không khớp Auth.
- [ ] Owner duyệt chính sách self-registration Owner/Tenant, lời mời Manager/Tenant và xử lý role xung đột.
- [ ] Chốt schema và reference cho assignment, permission, tenant, contract và cơ chế lưu lời mời/idempotency.
- [ ] Duyệt thiết kế backend, IAM, gói/deploy và kênh kích hoạt; không triển khai khi chưa được phép.
- [ ] Duyệt Rules tối thiểu nếu cần client truy cập trực tiếp; test emulator và kiểm tra cross-owner, thu hồi, replay, cạnh tranh.
- [ ] Thiết kế mock/fake và kiểm thử recovery, email trùng, mật khẩu sai, thiếu hồ sơ, lỗi mạng; chuẩn bị thiết bị Android.
- [ ] Phê duyệt kế hoạch migration/rollback nếu phân tích chứng minh cần thay đổi dữ liệu.

## 20. Kết luận và thứ tự đề xuất

1. Chốt định danh và xử lý hồ sơ chưa khớp Auth; chốt trạng thái và nghiệp vụ mời.
2. Thiết kế backend + idempotency, kiểm thử trên emulator; duyệt Rules và dữ liệu cần bổ sung.
3. Triển khai Auth/Users và phục hồi, sau đó Manager assignment/permission và liên kết Tenant theo phạm vi được duyệt.
4. Kiểm thử phân quyền phía server; các feature mock còn lại không được coi là bảo mật production.

**Chưa đủ điều kiện chuyển sang code**: schema reference, cơ chế uniqueness, lời mời, quyền và backend chưa được xác nhận. Cấu trúc assignment có tiềm năng nhiều–nhiều nhưng một mẫu không chứng minh hệ thống đã đáp ứng mô hình.

## Phụ lục: ID kỹ thuật các document khác

| Collection | Document ID |
|---|---|
| ActivityLogs | `SEED_LOG_zgEWzY4Kj4S4R6zgQrfZ` |
| AppliedServices | `SEED_zgEWzY4Kj4S4R6zgQrfZ_SEED_CLEANING_FEE_001` |
| ContractMembers | `SEED_CONTRACT_zgEWzY4Kj4S4R6zgQrfZ_TENANT001__TENANT001` |
| InvoiceDetails | `SEED_DETAIL_SEED_INVOICE_zgEWzY4Kj4S4R6zgQrfZ_TENANT001_SERVICE` |
| Invoices | `SEED_INVOICE_zgEWzY4Kj4S4R6zgQrfZ_TENANT001` |
| MaintenanceRequests | `SEED_MAINTENANCE_zgEWzY4Kj4S4R6zgQrfZ` |
| NotificationRecipients | `SEED_NOTIFICATION_SEED_INVOICE_zgEWzY4Kj4S4R6zgQrfZ_TENANT001__qqBqOFL67lQDMM24hUNCjYxkqB42` |
| Notifications | `SEED_NOTIFICATION_SEED_INVOICE_zgEWzY4Kj4S4R6zgQrfZ_TENANT001` |
| PaymentTransactions | `SEED_TRANSACTION_SEED_INVOICE_zgEWzY4Kj4S4R6zgQrfZ_TENANT001` |
| Services | `SEED_CLEANING_FEE_001` |
| UtilityRates | `SEED_C9uh2qa3aASZk1hW2ndT_ELECTRICITY`; `SEED_C9uh2qa3aASZk1hW2ndT_WATER` |
| UtilityReadings | `SEED_zgEWzY4Kj4S4R6zgQrfZ_ELECTRICITY_2026-11` |

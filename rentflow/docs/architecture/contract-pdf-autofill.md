# Tự điền hợp đồng PDF

## Phạm vi hiện tại

Owner chọn một mẫu PDF có lớp văn bản từ thiết bị, chọn hợp đồng có sẵn rồi yêu cầu Backend tạo một bản PDF mới. Mẫu gốc được lưu riêng trong vùng ứng dụng trên thiết bị theo Firebase Auth UID của Owner; nó không được tải lên kho lưu trữ trực tuyến và không đồng bộ sang thiết bị khác. PDF đầu ra chỉ được lưu tạm trên thiết bị khi mở hoặc chia sẻ. RentFlow chưa lưu trữ tài liệu để Tenant tải từ xa.

Phiên bản này hỗ trợ PDF dạng văn bản, tối đa 2 MiB và 20 trang. Chưa hỗ trợ PDF scan/OCR, DOCX, chữ viết tay, ký điện tử hoặc mọi bố cục PDF tùy ý. Trường không nhận diện chắc chắn hoặc không đủ chỗ được để Owner kiểm tra. Nội dung dài không bị cắt để cố nhét vào mẫu.

## Luồng request

1. Flutter lưu mẫu cục bộ và gửi mẫu cùng `contract_id` tới `POST /api/contracts/:id/documents/generate` bằng Firebase ID Token.
2. Middleware Backend xác thực token, tải hồ sơ nghiệp vụ và chỉ cho vai trò Owner đi tiếp.
3. Repository đọc Contract theo ID trong URL và xác minh `contract.owner_id` bằng Owner đã xác thực. Từ chính Contract, repository đọc Property, Room và Tenant được liên kết, rồi kiểm tra các quan hệ owner/property/room. Client không gửi Tenant ID, Room ID hay Owner ID để chọn nguồn dữ liệu.
4. Service trích xuất text cùng tọa độ bằng `pdfjs-dist`, nhận diện nhãn tiếng Việt và placeholder trống. Nó điền bản sao PDF bằng `pdf-lib` và font Montserrat có glyph tiếng Việt qua `@pdf-lib/fontkit`.
5. Controller trả PDF nhị phân với `Cache-Control: no-store, private`; metadata tên trường đã điền/cần xem lại được gửi bằng header base64url. Không ghi file hay dữ liệu cá nhân vào log hoặc Firestore.
6. Flutter cho Owner xem trước bằng trình xem PDF hệ điều hành, hoặc chia sẻ/lưu qua sheet hệ thống.

## API

`POST /api/contracts/{contract_id}/documents/generate`

`multipart/form-data`:

- `template`: một PDF, tối đa 2 MiB.
- `overrides`: JSON tùy chọn gồm các giá trị Owner bổ sung cho trường còn thiếu. Tên trường phải nằm trong allowlist của service; giá trị tối đa 300 ký tự.

Thành công trả `application/pdf`. Các header `X-RentFlow-Pdf-Pages`, `X-RentFlow-Pdf-Filled-Fields` và `X-RentFlow-Pdf-Review-Fields` mô tả kết quả mà không ghi metadata vào tài liệu nghiệp vụ. Lỗi dùng JSON an toàn, ví dụ PDF không hợp lệ, mẫu scan, quá giới hạn, hợp đồng không thuộc Owner hoặc chức năng chưa sẵn sàng.

## Ba tầng Flutter

- **Presentation**: `ContractDocumentCubit` giữ trạng thái chọn nhà/phòng/hợp đồng, mẫu, loading, PDF kết quả và trường cần Owner kiểm tra. Trang Owner cung cấp thao tác hiện có; trang PDF dùng `open_filex`, `path_provider` và `share_plus`.
- **Domain**: `PickLocalContractDocument` và `GenerateContractPdf` giữ hợp đồng use case; `GeneratedContractPdf` là dữ liệu đầu ra. Domain không phụ thuộc HTTP hay widget.
- **Data**: picker lưu PDF theo UID trong app support directory; `ContractDocumentApiDataSource` lấy Firebase ID Token và gọi Backend; `HybridContractPdfGenerationRepository` chuyển response thành entity.

AppRouter lấy Firebase Auth UID từ người dùng đang đăng nhập, còn quyền và dữ liệu nghiệp vụ được Backend xác minh lại. Nếu request lỗi, Flutter hiện thông báo và không dùng dữ liệu giả.

## Nhận diện trường và dữ liệu

Service chuẩn hóa dấu tiếng Việt để so khớp alias, nhưng giữ nguyên nội dung PDF nguồn. Nó nhận AcroForm text field trống hoặc nhãn theo sau bởi dấu chấm/gạch dưới/ellipsis. Với nhãn riêng và vùng trống cùng hàng, dùng tọa độ trích từ chính trang PDF; không có tọa độ cố định cho một mẫu. Nhãn Bên A và Bên B được phân loại theo section; nhãn lặp mơ hồ được trả về `reviewFields` thay vì tự điền nhầm người.

Nguồn Tenant, Room và Property được suy ra từ `contract_id`. Giá thuê và tiền cọc lấy snapshot Contract; địa chỉ/diện tích/tầng và thông tin hồ sơ lấy từ các document liên quan. Đơn giá điện/nước, chỉ số ban đầu và phí dịch vụ chỉ có thể điền nếu Contract có snapshot bất biến tương ứng; service không lấy giá hiện tại để dựng lại hợp đồng lịch sử. Tiền cọc theo thỏa thuận không được hiểu là số tiền thực nhận. Giá trị Owner nhập chỉ sửa bản PDF, không ghi ngược vào Firestore.

Để thêm trường: thêm canonical key và alias vào allowlist `FIELD_ALIASES`, bổ sung quy tắc ánh xạ từ dữ liệu Contract/Profile an toàn trong `contractValues`, thêm nhãn tiếng Việt trong Flutter, rồi viết fixture riêng kiểm tra nhận diện, section Bên A/B, mẫu bố cục khác và trường mơ hồ.

### Bổ sung sau kiểm thử mẫu thực tế

Parser chuẩn hóa Unicode nhưng giữ chỉ số quay về text gốc để định vị phần giá trị sau nhãn. Nó gom nhãn bị PDF.js tách qua nhiều text item và phân biệt nhiều nhãn trên cùng dòng. Alias bổ sung bao gồm biến thể `Ông (bà)`, `Ông/bà`, `Họ tên`, CCCD/CMND, điện thoại, địa chỉ, phòng, tiền thuê và một số nhãn điều khoản. Không dùng nhãn chung `người thuê` để tránh nhận nhầm tiêu đề Bên B thành trường họ tên.

Kết quả trả về trạng thái theo trường: đã điền, giữ nội dung có sẵn, thiếu dữ liệu, không đủ chỗ hoặc không xác định được vị trí. UI trình bày trạng thái này để Owner bổ sung/kiểm tra mà không ghi ngược vào hồ sơ. Mask chỉ phủ vùng dấu chấm đã nhận diện; vị trí chữ dùng offset theo glyph của text gốc để tránh đè lên nhãn hoặc đơn vị. Fixture synthetic đa trang đã render và được xem trực quan; nó không thay thế kiểm tra mẫu 5 trang của Owner.

## Kiểm soát an toàn

- Firebase ID Token và Owner role được kiểm tra trước route; Manager và Tenant không được gọi endpoint này.
- Firestore transaction chỉ đọc dữ liệu có liên kết; ownership và liên kết Contract/Property/Room/Tenant được đối chiếu.
- Giới hạn upload, page count và output; kiểm tra magic bytes, PDF encrypted, scan-only, signature markers và một số hành động/file nhúng chủ động.
- PDF không được thực thi bởi RentFlow; parse lỗi trả thông báo chung. Không gửi tài liệu tới AI hay dịch vụ bên ngoài.
- Không lưu PDF trong Firestore, Storage hoặc filesystem Vercel lâu dài.

## Runtime PDF.js

Backend đăng ký `DOMMatrix`, `ImageData`, `Path2D` từ `@napi-rs/canvas` trước khi tải PDF.js. Trên Vercel, worker PDF.js được nạp bằng import module tĩnh và gắn vào `globalThis.pdfjsWorker`; cách này giúp file worker được đóng gói trong function và PDF.js dùng worker nội tiến trình. Font chuẩn của PDF.js được vendoring tại `backend/src/assets/pdfjs-standard-fonts`; font đi kèm giữ nguyên giấy phép upstream. Không dựa vào đường dẫn tương đối của worker hoặc filesystem lâu dài của Vercel.

## Kiểm thử và giới hạn cần nhớ

Backend fixtures chỉ dùng dữ liệu giả. Chúng bao phủ một mẫu dùng cho ba hợp đồng, hai hợp đồng cùng phòng, Owner isolation, nhãn nhiều trang, tiếng Việt, nhận diện mơ hồ, file scan/hỏng/quá lớn/có chữ ký và override. Flutter widget test xác minh Owner chọn đúng contract ID và nhìn thấy bước xem lại. PDF fixture hai trang đã được render và kiểm tra trực quan; AppRouter acceptance trên iPhone 17 Pro đã dùng Firebase Auth Staging, dữ liệu Firestore hiện có và Backend HTTPS Staging, tạo PDF rồi mở trang xem trước. Chỉ nhánh Staging được dùng để tạo PDF trong acceptance; không tạo hoặc sửa dữ liệu nghiệp vụ Production.

## Triển khai hiện tại

- Backend Staging: deployment `dpl_4yUSDFcc3wGatC7rpUBgFFRkVa2h`; AppRouter gọi endpoint tạo PDF và nhận HTTP 200.
- Backend Production: deployment `dpl_DGdnNZTR8uADZNLXf3BgT8heh5Hz`; readiness trả `environment=production`, Firestore `ready` và `writesEnabled=true`.
- Firestore Rules/schema: không thay đổi và không deploy Rules.
- Hạn chế: mẫu và PDF đầu ra ở cục bộ thiết bị; chưa có kho trực tuyến để Owner/Tenant khác tải tài liệu. Nhận diện chỉ điền được nhãn/vùng trống có độ tin cậy và đủ chỗ; Owner phải xem các mục còn lại.


# Nhắc nhở & Checklist Hoàn Thiện BTL2 — Hệ Cơ Sở Dữ Liệu (HK261)

> **Hạn nộp báo cáo trên LMS (theo `doc-2.md`):** **05/12/2026 (CC04)** / **06/12/2026 (A01)**.
> Tài liệu chuẩn đối chiếu: **`RDBS-CGV-Main-mapping.drawio.xml`** (thiết kế bảng từ BTL1) và **`doc-2.md`** (tiêu chí chấm điểm BTL2).
> *Lưu ý: Không đối chiếu theo các file TypeORM `entity`/`migration` cũ.*

---

## 1. Lưu ý chung bắt buộc cho CẢ NHÓM (tránh bị trừ điểm theo `doc-2.md`)

1. **Mọi thành viên đều phải đóng góp SQL Phần 2** (ít nhất 1 trigger, function hoặc procedure) — ai không đóng góp sẽ **0 điểm BTL2**.
2. **Mọi thành viên phải hiểu mục đích và nội dung của TẤT CẢ procedure, function, trigger** trong toàn bộ bài (kể cả phần của bạn khác) để trả lời vấn đáp khi báo cáo.
3. **Đồng bộ Schema theo `RDBS-CGV-Main-mapping.drawio.xml`:**
   - File `01_*_schema.sql` của từng module **phải có `CREATE TABLE IF NOT EXISTS`** (đầy đủ PK, FK, `CHECK`, enum) để chạy độc lập được trên DB trống.
   - Cần thống nhất schema chung giữa 5 module để không xung đột khóa ngoại khi gộp DB (đặc biệt: `room(cinema_id, room_no)`, `seat(cinema_id, room_no, row, col)`, `showtime` có `format_id` & `(cinema_id, room_no)`, `booking_detail` trỏ ghế theo `(cinema_id, room_no, row, col)`).
4. **Dữ liệu mẫu (`02_*_sample_data.sql`):** Mọi bảng đều phải có **`>= 5` dòng dữ liệu thực tế, có ý nghĩa** và chạy lại được nhiều lần.
5. **Ứng dụng (Phần 3 — 3 điểm):**
   - Thao tác **Thêm / Sửa / Xóa** (Mục 3.1) và **Hiển thị danh sách / Tìm kiếm / Sắp xếp** (Mục 3.2) **BẮT BUỘC phải gọi Stored Procedure** từ Mục 2.1 và 2.3 (không dùng TypeORM `.save()`, `.find()`, `.delete()`).
   - Phải trả về **thông báo lỗi cụ thể, rõ nghĩa** từ DB/DTO (không báo lỗi chung chung).
   - Nếu có frontend/UI, phải đảm bảo kết nối thật tới DB và gọi đúng các API/procedure này.

---

## 2. Checklist công việc cần sửa theo từng Module

### Module 1 — Users & Membership (`sql/user/` & `src/users/`)
- **Backend (`src/users/`, `src/auth/guards/`):**
  - [ ] **[Bắt buộc - Lỗi chặn 403]** Sửa `src/auth/guards/roles.guard.ts` để kiểm tra `IS_PUBLIC_KEY` (hiện toàn bộ 6 route `@Public()` trong `UsersController` đang bị trả `403 Forbidden` do `@UseGuards(JwtAuthGuard, RolesGuard)` và `@Roles(UserRole.SYSTEM_ADMIN)` đặt ở cấp class).
  - [ ] **[Cao]** Thêm `try/catch` cho 3 hàm đọc/function trong `src/users/users.service.ts` (`getUsersWithMembershipViaProcedure`, `getUserSpendingReportViaProcedure`, `calculateUserLoyaltyVoucherViaFunction`) để trả lỗi `400`/`404` rõ nghĩa thay vì `500`.
  - [ ] **[Cao]** Bổ sung **tìm kiếm từ khóa** và **sắp xếp (`ORDER BY` động)** cho `sp_get_users_with_membership` & API `GET /users/procedure/list-with-membership` (Mục 3.2).
  - [ ] **[Trung bình]** Bổ sung API cho `fn_audit_user_point_history` (nếu muốn demo đủ cả 2 function), thêm `ParseUUIDPipe` cho `:id`, bổ sung `@IsEmail()`, `@IsEnum`, `@IsBoolean()`, `@IsIn` trong `procedure-demo.dto.ts`, và lấy lại `INOUT p_new_user_id` trong `createUserViaProcedure`.
- **SQL (`sql/user/`):**
  - [ ] Kiểm tra lại mức độ khớp với `RDBS-CGV-Main-mapping.drawio.xml` (các bảng `INVOICE_RECEIVER`, `CORPORATE_CLIENT`, `STANDARD_TIER`, `VVIP_TIER` nếu nhóm quyết định triển khai đủ toàn bộ bảng từ Drawio).

---

### Module 2 — Movie & Format (`sql/movie/` & `src/movies/`) — *Chi tiết xem `sql/movie/FEEDBACK.md`*
- **SQL (`sql/movie/`):**
  - [ ] **[Bắt buộc]** Bổ sung `CREATE TABLE IF NOT EXISTS` (kèm PK, FK) vào đầu `01_movie_module_schema.sql` (và cân nhắc đồng bộ tên cột theo `RDBS-CGV-Main-mapping.drawio.xml`).
  - [ ] **[Bắt buộc]** Sửa UUID bị sai ở **dòng 85** file `06_movie_module_demo_tests.sql` thành UUID hợp lệ trong `02_movie_module_sample_data.sql` (vd: `'21111111-1111-4111-8111-111111111101'`), hiện tại chạy file test bị văng lỗi ngay ở dòng này.
  - [ ] **[Cao]** Thêm trigger `BEFORE UPDATE OF price, is_active ON "format"` trong `04_movie_module_triggers.sql` để chặn nâng giá `>= 50000` nếu đang gắn với phim `< 60` phút.
  - [ ] **[Trung bình]** Sửa `EXTRACT(YEAR FROM ... AT TIME ZONE 'Asia/Ho_Chi_Minh')` ở `03_` và `05_`; thêm `f."is_active" = TRUE` trong query của `sp_get_movies_with_formats` và `sp_report_movie_performance`; xử lý `format_id` trong `fn_evaluate_format_performance` nếu `showtime` có `format_id`.
- **Backend (`src/movies/`):**
  - [ ] **[Trung bình]** Thêm `ParseUUIDPipe` cho `:id` và `:formatId` trong `MoviesController`; ép kiểu `$15::UUID[]` cho `format_ids` trong `MoviesService.createMovieViaProcedure`.
  - [ ] **[Trung bình]** Bổ sung `@Min`/`@Max`/`@IsIn`/`@IsUUID` trong `movie-procedure.dto.ts` và phân loại HTTP status (`404` khi không tìm thấy, `400` khi lỗi nhập liệu, `500` khi lỗi hệ thống).
  - [ ] **[Lưu ý]** Các route cũ `POST /movies`, `GET /movies`, `GET /movies/:id` vẫn dùng TypeORM — khi demo/nộp bài nhớ dùng bộ `/movies/procedure/*` và `/movies/function/*` (hoặc chuyển hẳn route chính sang gọi procedure).

---

### Module 3 — Cinema, Room & Seat (`sql/cinema_room_seat/` & `src/cinema/`, `src/rooms/`) — *Chi tiết xem `sql/cinema_room_seat/FEEDBACK.md`*
- **SQL (`sql/cinema_room_seat/`):**
  - [ ] **[Bắt buộc - Vi phạm Rubric 1.2]** Bảng `public.type` trong `02_cinema_room_seat_sample_data.sql` mới có **4 dòng** — cần thêm ít nhất **1 dòng** để đủ tối thiểu `>= 5` dòng/bảng.
  - [ ] **[Cao]** Đổi `INNER JOIN` thành `LEFT JOIN` (đưa điều kiện lọc bảng con vào `ON` và dùng `COALESCE`) trong `sp_report_cinema_capacity` (`03_`) để không làm mất các rạp chưa có phòng/ghế.
  - [ ] **[Cao]** Bổ sung `INSERT` và `UPDATE OF cinema_id` cho `TRG_room_type_change_compat` (`04_`), kiểm tra `cinema.deleted_at IS NULL` trong `TRG_seat_room_compat`, và xử lý trường hợp khôi phục `room` khi `type` đã bị xóa mềm.
  - [ ] **[Trung bình]** Thêm `'full'` vào kiểm tra trạng thái `showtime` trong `sp_update_cinema`; sửa các test negative trong `06_cinema_room_seat_demo_tests.sql` đang thiếu/nuốt `RAISE EXCEPTION 'FAIL'`.
- **Backend (`src/cinema/`, `src/rooms/`):**
  - [ ] **[Bắt buộc - Chưa có API BTL2]** Hiện tại `CinemaController` đang rỗng (`0` endpoint), `RoomsController` chỉ có `POST /rooms`, và cả 2 service đều chỉ dùng TypeORM `.save()`/`.find()`. Cần triển khai đủ:
    - Mục 3.1: `POST /cinema/procedure/create`, `PATCH /cinema/procedure/:id`, `DELETE /cinema/procedure/:id` gọi `sp_insert_cinema`, `sp_update_cinema`, `sp_delete_cinema`.
    - Mục 3.2: `GET /cinema/procedure/search` (gọi `sp_search_cinema_rooms` qua `REFCURSOR` trong transaction, hỗ trợ tìm kiếm/lọc/sắp xếp).
    - Mục 3.3: `GET /cinema/procedure/report-capacity` (`sp_report_cinema_capacity`), `GET /cinema/function/:id/tier` (`fn_classify_cinema_tier`), `GET /rooms/function/max-revenue` (`fn_calc_room_max_revenue`).
  - [ ] **[Bắt buộc]** Tắt hoặc sửa `CinemaService.onModuleInit()` (`seedCinemas`) vì đang dùng cột cũ (`address`, `ward`), sẽ gây lỗi khi khởi động app trên DB tạo từ `01_cinema_room_seat_schema.sql`.
  - [ ] **[Cao]** Thêm decorator `class-validator` cho DTO, `ParseUUIDPipe` cho UUID param, và bắt lỗi `RAISE EXCEPTION` từ PostgreSQL trả về message cụ thể.

---

### Module 4 — Showtime & Scheduling (`sql/showtime/` & `src/showtimes/`) — *Chi tiết xem `sql/showtime/FEEDBACK.md`*
- **SQL (`sql/showtime/`):**
  - [ ] **[Bắt buộc]** Bổ sung `CREATE TYPE` và `CREATE TABLE IF NOT EXISTS public.showtime` vào `01_showtime_module_schema.sql` (đồng thời thống nhất với nhóm về `(cinema_id, room_no)` và `format_id` theo `RDBS-CGV-Main-mapping.drawio.xml`).
  - [ ] **[Cao]** Sửa `trg_showtime_validate` (`04_`) để: (1) kiểm tra lại trùng lịch khi mở lại suất `'cancelled'`, (2) lắng nghe cột `deleted_at` khi xóa mềm/khôi phục trực tiếp, (3) dùng `s.id IS DISTINCT FROM NEW.id`.
  - [ ] **[Cao]** Xử lý `AFTER DELETE ON booking` (hoặc lưu `showtime_id` ở `BEFORE DELETE`) trong `04_` để `DELETE FROM booking` cascade vẫn cập nhật đúng `available_seats`.
  - [ ] **[Cao]** Sửa điều kiện buffer 15 phút ở cả hai đầu ngày trong `fn_find_next_free_slot` (`05_`, dòng 80): `AND end_time + c_buffer > c_from AND start_time < c_to + c_buffer`.
  - [ ] **[Trung bình]** Sửa `sp_update_showtime` để không ghi đè mất trạng thái `'full'` khi sửa giá/ngôn ngữ; kiểm tra `> 6 hours` trước khi insert trong `sp_insert_showtime`.
- **Backend (`src/showtimes/`):**
  - [ ] **[Cao - Bug Logic]** Sửa `RevenueQueryDto.include_pending` trong `src/showtimes/dto/showtime-procedure.dto.ts` (dòng 186–192): thay `@Type(() => Boolean)` bằng `@Transform(({ value }) => value === true || value === 'true')` (hiện tại `?include_pending=false` bị JS ép thành `true`).
  - [ ] **[Trung bình]** Chuẩn hóa chuỗi rỗng `""` sang `null` trong `searchViaProcedure`; thêm `@IsIn` / `@Min` / `@Max` cho DTO; phân tách HTTP status `400`/`404`/`409` trong `ShowtimesService.fail`.

---

### Module 5 — Booking, Combo & Payment (`sql/booking/` & `src/bookings/`) — *Chi tiết xem `sql/booking/FEEDBACK.md`*
- **SQL (`sql/booking/`):**
  - [ ] **[Cao]** Bổ sung **ràng buộc ngữ nghĩa không chọn ghế cách nhau / không để trống 1 ghế lẻ** trong cùng hàng (`row`) của cùng suất chiếu (dùng `CONSTRAINT TRIGGER ... DEFERRABLE INITIALLY DEFERRED` hoặc kiểm tra theo danh sách ghế của cả đơn để tránh chặn nhầm khi thêm nhiều ghế trong 1 transaction).
  - [ ] **[Cao]** Khép kín luồng đặt vé thực tế: hỗ trợ chọn ghế (`booking_detail`) & combo (`booking_combo`) gắn với đơn (thay vì chỉ nhập tay `ticket_total`), kiểm tra `payment` thành công trước khi chuyển `confirmed`, cập nhật `promotion.used_count`, và ghi `point_transaction` (`redeem`/`earn`) để đồng bộ điểm với Module 1.
  - [ ] **[Cao]** Sửa bẫy `SELECT ... INTO` -> `NULL` trong `sp_update_booking` (`03_`, dòng 428–437) bằng `IF NOT FOUND THEN v_user_points := 0; END IF;` và kiểm tra `membership.is_active` (tránh cho user chưa có thẻ hội viên dùng điểm miễn phí vô hạn).
  - [ ] **[Cao]** Bổ sung kiểm tra `usage_limit` và `per_user_limit` trong `sp_update_booking` (tránh lách giới hạn khi gắn khuyến mãi ở bước update).
  - [ ] **[Cao]** Chặn chuyển trạng thái `pending -> refunded`, chặn xác nhận đơn `pending` đã quá hạn `expired_at` trong `sp_update_booking`, nhả ghế (`booking_detail.status = 'cancelled'`) khi `pending -> cancelled/expired`, và đổi `INNER JOIN` sang `LEFT JOIN` trong `sp_report_showtime_revenue` (`03_`, dòng 687–699).
  - [ ] **[Cao]** Gắn thêm trigger kiểm tra double-booking khi `UPDATE` trên `public.booking` (`04_`); thêm `FOR UPDATE` khi lock `booking` trong `fn_recalculate_booking_totals` để tránh lost update.
  - [ ] **[Cao]** Sửa `IF v_promo_code IS NULL` thành `IF NOT FOUND` trong `fn_audit_promotion_discount_impact` (`05_`, dòng 58–64) và đối soát đúng số tiền hoàn ở `fn_reconcile_daily_booking_payments`.
  - [ ] **[Trung bình]** Thống nhất với nhóm về việc đồng bộ các bảng con theo `RDBS-CGV-Main-mapping.drawio.xml` (`PERCENTAGE_PROMO`, `FIXED_AMOUNT_PROMO`, `FREE_COMBO_PROMO`, `PROMOTION_COMBO`, `ONLINE_PAYMENT`, `OFFLINE_PAYMENT`, `booking_detail` trỏ `(cinema_id, room_no, row, col)`).
- **Backend (`src/bookings/`):**
  - [ ] **[Cao]** Bổ sung API chọn ghế (`booking_detail`), chọn combo (`booking_combo`) và xác nhận thanh toán (`payment`) để kích hoạt trực tiếp trigger chống trùng ghế, không chọn ghế cách nhau và tính lại tổng tiền từ backend.
  - [ ] **[Trung bình]** Thêm `ParseUUIDPipe` cho `:id` và `:promotionId` trong `BookingsController`; sửa `@Transform` của `UpdateBookingProcedureDto.clear_promotion` để không ép chuỗi sai thành `false`; ánh xạ đúng `400 BadRequest` cho các lỗi nhập liệu/chiết khấu/trạng thái thay vì gom vào `409 Conflict`.

---

## 3. Checklist trước khi chạy Demo & Nộp báo cáo
- [ ] Tạo 1 database sạch hoàn toàn trên PostgreSQL và chạy thử tuần tự tất cả script `01_` -> `02_` -> `03_` -> `04_` -> `05_` -> `06_` của cả 5 module để chắc chắn **không lỗi cú pháp, không xung đột tên bảng/cột/hàm**.
- [ ] Kiểm tra kết nối từ NestJS Backend (`npm run start:dev`) tới đúng database vừa tạo ở trên, test từng API trên Swagger (`/api` hoặc `/docs`) gồm cả **case thành công** và **case lỗi validation / trigger** (xác nhận trả về thông báo lỗi tiếng Việt rõ ràng).
- [ ] Chuẩn bị sẵn kịch bản SQL (`06_*_demo_tests.sql`) và bộ dữ liệu demo cho buổi vấn đáp (đặc biệt phần **Trigger 2.2.1**, **Trigger dẫn xuất B -> A 2.2.2**, **Stored Procedure 2.3**, **Function có Cursor 2.4**).

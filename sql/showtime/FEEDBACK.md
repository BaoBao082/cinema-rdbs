# Feedback Review Module Showtime & Scheduling (`sql/showtime/`) — Theo `RDBS-CGV-Main-mapping.drawio.xml` & `doc-2.md`

## Tổng quan
Module `sql/showtime/` viết rất sạch, xử lý tốt đồng bộ `available_seats` xuyên suốt 4 bảng (kể cả cập nhật cả `OLD` và `NEW` khi đổi FK) và bộ test chạy thông suốt. Tuy nhiên:
1. `01_showtime_module_schema.sql` **thiếu `CREATE TABLE IF NOT EXISTS`** và đang dùng cấu trúc `showtime` cũ thay vì thiết kế trong `RDBS-CGV-Main-mapping.drawio.xml`.
2. Có **4 lỗi logic quan trọng** ở trigger và function (`'cancelled'` -> `'open'` bỏ qua check trùng lịch, `deleted_at` bỏ qua `trg_showtime_validate`, `DELETE FROM booking` cascade không refresh `available_seats`, và `fn_find_next_free_slot` thiếu buffer 15 phút ở cả 2 đầu ngày).

---

## 1. Đối chiếu Schema & Dữ liệu mẫu (`doc-2.md` Mục 1.1 & 1.2)

### Mục 1.1 (`01_showtime_module_schema.sql`)
- **Đạt:** Có 6 `CHECK` constraints hợp lý, partial unique index `UQ_showtime_room_start` (`WHERE deleted_at IS NULL`) và index tra cứu; không dùng trigger cho ràng buộc kiểm tra được ở mức bảng.
- **LỖI CẦN SỬA:**
  1. **Thiếu `CREATE TABLE IF NOT EXISTS "showtime"`:** File `01_showtime_module_schema.sql` chỉ có `ALTER TABLE "showtime"`, nên sẽ lỗi `relation "showtime" does not exist` khi chạy trên DB trống. Cần thêm `CREATE TYPE` và `CREATE TABLE IF NOT EXISTS` giống `01_booking_module_schema.sql`.
  2. **Lệch thiết kế so với `RDBS-CGV-Main-mapping.drawio.xml` (Phân hệ 1):**
     - Drawio định nghĩa: `SHOWTIME(id, movie_id, format_id, cinema_id, room_no, show_date, start_time, end_time, audio_type, status, base_price)`, tham chiếu `ROOM(cinema_id, room_no)` và `FORMAT(id)`.
     - Hiện `sql/showtime/` dùng `room_id`, `language`, `subtitle_type`, thiếu `format_id`, `cinema_id`, `room_no`, `show_date`, `audio_type` (và xung đột với module `cinema_room_seat` vốn dùng PK tổ hợp `(cinema_id, room_no)`).

### Mục 1.2 (`02_showtime_module_sample_data.sql`)
- **Đạt:** Tạo 10 dòng `showtime` (`>= 5`), tự tra cứu dữ liệu có sẵn trong DB, chạy lại an toàn với `ON CONFLICT (id) DO NOTHING`.

---

## 2. Kiểm tra sâu Logic Procedure, Trigger, Function (`doc-2.md` Mục 2.1 – 2.4)

### Mục 2.1 — CRUD Procedures (`03_showtime_module_procedures.sql`: `showtime`)
- **Đạt:** Đủ `sp_insert_showtime`, `sp_update_showtime`, `sp_delete_showtime` với thông báo lỗi chi tiết; `sp_delete_showtime` giải thích rõ chính sách chặn xóa suất đã kết thúc / đã chiếu / đã có vé bán.
- **Lỗi logic cần sửa:**
  1. **`sp_update_showtime` làm mất trạng thái `'full'` và cho đặt `'ended'` cho tương lai (dòng 162–164, 176):** Thủ tục cấm truyền `p_status = 'full'`, nên khi sửa giá vé/ngôn ngữ của một suất đang `'full'` (`available_seats = 0`) bằng cách truyền `'open'`, cột `status` bị ghi đè thành `'open'` dù hết ghế. Ngoài ra không chặn đặt `status = 'ended'` cho suất chưa chiếu (`start_time > now()`).
  2. **`sp_insert_showtime` bỏ qua thông báo lỗi thân thiện cho `> 6 hours` khi `p_end_time IS NULL` (dòng 115–121):** Gọi `fn_check_showtime_input` với `p_end_time = NULL` nên bỏ qua kiểm tra `> 6 hours` (dòng 65–67); nếu `movie.duration > 360` sẽ văng lỗi thô của `CHECK` constraint `chk_showtime_max_duration`. Dòng 119 cũng thiếu `AND deleted_at IS NULL` khi lấy `duration`.
  3. **Bẫy `NULL` trong `fn_check_showtime_input` (dòng 39):** `IF NOT v_active THEN` sẽ bỏ qua kiểm tra nếu `is_active` là `NULL` (nên dùng `IF v_active IS NOT TRUE THEN`).
  4. **Phụ thuộc chéo file:** `sp_delete_showtime` (dòng 214) gọi `fn_showtime_sold_seats` vốn được định nghĩa ở file `04_`, nên `03_` không chạy `sp_delete_showtime` độc lập được nếu chưa nạp `04_`.

### Mục 2.2.1 — Business Constraint Trigger (`04_showtime_module_triggers.sql`: `trg_showtime_validate`)
- **Đạt:** Công thức kiểm tra trùng lịch kèm buffer 15 phút (`s.start_time < NEW.end_time + c_buffer AND s.end_time + c_buffer > NEW.start_time`, dòng 96–97) chính xác về mặt toán học.
- **Lỗi logic cần sửa:**
  1. **[Nghiêm trọng] Mở lại suất `'cancelled'` -> `'open'`/`'upcoming'` bỏ qua kiểm tra trùng lịch (dòng 69–71):** Điều kiện `IF` chỉ chạy khi `movie_id`, `room_id`, `start_time`, hoặc `end_time` đổi. Nếu chỉ `UPDATE status` từ `'cancelled'` về `'open'`, trigger bỏ qua hoàn toàn bước check trùng lịch phòng và check phim.
  2. **[Nghiêm trọng] Thay đổi `deleted_at` bỏ qua `trg_showtime_validate` (dòng 115):** Trigger không lắng nghe cột `deleted_at`, nên `UPDATE showtime SET deleted_at = now()` vượt qua check vé đã bán (`v_sold > 0`), và khôi phục `deleted_at = NULL` vượt qua check trùng lịch.
  3. **Bẫy `NULL` ở dòng 93 (`AND s.id <> NEW.id`):** Nếu `NEW.id` là `NULL`, biểu thức cho ra `UNKNOWN` làm vô hiệu hóa check trùng lịch (nên dùng `s.id IS DISTINCT FROM NEW.id`).
  4. **Thiếu kiểm tra phòng/rạp trong trigger (dòng 73–86):** Trigger kiểm tra `movie` (`deleted_at`, `is_active`, `release_date`) nhưng chưa kiểm tra `room.deleted_at IS NULL` và `cinema.is_active` / `cinema.deleted_at IS NULL` khi DML trực tiếp.

### Mục 2.2.2 — Derived Attribute Trigger (`04_showtime_module_triggers.sql`)
- **Đạt:** Tính `B (available_seats)` trước rồi mới suy ra `A (status)`, và tính lại cả `OLD` + `NEW` khi đổi FK trên `booking`, `booking_detail`, `seat`.
- **Lỗi logic cần sửa:**
  1. **[Nghiêm trọng] `DELETE FROM booking` (kèm `ON DELETE CASCADE`) không refresh `available_seats` (dòng 197–202, 225–228):** `trg_booking_seats` thiếu sự kiện `DELETE`; còn khi cascade xóa `booking_detail`, trigger `AFTER DELETE` trên `booking_detail` chạy `SELECT showtime_id INTO v_old FROM booking WHERE id = OLD.booking_id` nhưng dòng `booking` đã bị xóa trước đó nên `v_old` bị `NULL` và bỏ qua cập nhật!
  2. **`trg_showtime_init_seats` (dòng 169–183):** Khi `UPDATE room_id` trên `showtime`, mới tính lại `NEW.available_seats` mà chưa cập nhật `NEW.status` (`'full'` <-> `'open'`).
  3. **`fn_refresh_showtime_seats` (dòng 155–159):** Một suất `'upcoming'` bị đầy chỗ (`-> 'full'`) rồi có người hủy vé sẽ bị chuyển thành `'open'` thay vì giữ `'upcoming'`.

### Mục 2.3 — Query-Only Procedures (`03_showtime_module_procedures.sql`)
- **Đạt:** `sp_search_showtimes` (JOIN 4 bảng, `WHERE`, `ORDER BY`) và `sp_stat_showtimes_by_movie` (JOIN 6 bảng dùng `LEFT JOIN` đúng chuẩn, `COUNT(DISTINCT ...)`, `SUM`, `GROUP BY`, `HAVING`, `ORDER BY`) tách biệt rõ ràng, không trùng lặp.
- **Lưu ý:** Dòng 249–252 và 283–288 mới lọc `s.deleted_at IS NULL`, chưa lọc `m.deleted_at IS NULL`, `r.deleted_at IS NULL`, `c.deleted_at IS NULL`.

### Mục 2.4 — Functions (`05_showtime_module_functions.sql`)
- **Đạt:** Cả `fn_showtime_revenue` và `fn_find_next_free_slot` đều validate tham số, dùng `CURSOR`, `LOOP`, `IF`.
- **Lỗi logic cần sửa:**
  1. **[Nghiêm trọng] `fn_find_next_free_slot` thiếu buffer 15 phút ở cả hai đầu ngày (dòng 80):**
     - Đầu ngày (`08:00`): `AND end_time > c_from` bỏ qua suất kết thúc lúc `07:50` -> trả về `08:00` (vi phạm `07:50 + 15p = 08:05`). Cần sửa thành `AND end_time + c_buffer > c_from`.
     - Cuối ngày (`23:59`): `AND start_time < c_to` bỏ qua suất bắt đầu lúc `00:00` ngày hôm sau -> có thể trả về slot kết thúc lúc `23:50` (vi phạm `23:50 + 15p > 00:00`). Cần sửa thành `AND start_time < c_to + c_buffer`.
  2. **`fn_showtime_revenue` (dòng 41–49):** Chỉ bỏ qua `ticket_status = 'cancelled'` thay vì yêu cầu `ticket_status IN ('active', 'used')`, và `v_total + v_row.price` thiếu `COALESCE(v_row.price, 0)`.

### File Demo/Test (`06_showtime_module_demo_tests.sql`)
- Thiếu test case cho: mở lại suất `'cancelled'`, `UPDATE booking.showtime_id`, `UPDATE booking_detail.booking_id`, `UPDATE seat.room_id`, và `DELETE FROM booking`.

---

## Danh sách việc cần sửa ưu tiên
1. **[Cao - Bắt buộc]** Bổ sung `CREATE TABLE IF NOT EXISTS public.showtime` vào `01_showtime_module_schema.sql` (đồng thời cân nhắc đồng bộ `(cinema_id, room_no)` và `format_id` theo `RDBS-CGV-Main-mapping.drawio.xml`).
2. **[Cao]** Sửa `trg_showtime_validate` (`04_`) để kiểm tra trùng lịch khi mở lại `'cancelled'`, lắng nghe cột `deleted_at`, và dùng `s.id IS DISTINCT FROM NEW.id`.
3. **[Cao]** Xử lý `AFTER DELETE ON booking` (hoặc lưu `showtime_id` ở `BEFORE DELETE`) để `DELETE FROM booking` cascade vẫn refresh đúng `available_seats`.
4. **[Cao]** Sửa điều kiện buffer `end_time + c_buffer > c_from AND start_time < c_to + c_buffer` trong `fn_find_next_free_slot` (`05_`, dòng 80).

# Feedback Review Module Movie & Format (`sql/movie/`) — Theo `RDBS-CGV-Main-mapping.drawio.xml` & `doc-2.md`

## Tổng quan
Module `sql/movie/` có phần CRUD (`sp_delete_movie` 3 nhánh), chuỗi trigger dẫn xuất `B -> A`, và 2 query procedure khá tốt. Tuy nhiên:
1. `01_movie_module_schema.sql` **thiếu `CREATE TABLE IF NOT EXISTS`** và chưa khớp với thiết kế Phân hệ 1 trong `RDBS-CGV-Main-mapping.drawio.xml`.
2. Có **lỗi thiếu trigger `UPDATE` trên `format`**, lỗi logic thống kê của `fn_evaluate_format_performance`, lỗi phụ thuộc `TimeZone` khi `EXTRACT(YEAR ...)`, và **lỗi chạy fail ngay ở dòng 85** của `06_movie_module_demo_tests.sql`.

---

## 1. Đối chiếu Schema & Dữ liệu mẫu (`doc-2.md` Mục 1.1 & 1.2)

### Mục 1.1 (`01_movie_module_schema.sql`)
- **Đạt:** Các `CHECK` constraints trên `movie` và `format` đầy đủ, hợp lý, không dùng trigger cho ràng buộc kiểm tra được ở mức bảng.
- **LỖI CẦN SỬA:**
  1. **Thiếu `CREATE TABLE IF NOT EXISTS` / PK / FK:** File `01_movie_module_schema.sql` (dòng 6–46) chỉ toàn lệnh `ALTER TABLE`. Nếu chạy độc lập trên DB trống sẽ lỗi `relation "movie" does not exist` và không thể hiện PK/FK trong file SQL nộp bài. Cần bổ sung `CREATE TABLE IF NOT EXISTS` giống style của `01_booking_module_schema.sql`.
  2. **Lệch thiết kế so với `RDBS-CGV-Main-mapping.drawio.xml` (Phân hệ 1):**
     - Drawio tách thuộc tính đa trị của `MOVIE` thành 3 bảng riêng: `MOVIE_GENRE(movie_id, genre)`, `MOVIE_ACTOR(movie_id, actor)`, `MOVIE_IMAGE(movie_id, image_order, image_url, image_type)`.
     - Các cột trong Drawio là `MOVIE(id, title, description, duration_minutes, age_rating, original_language, director, poster_url, trailer_url, status, release_date, end_date)` và `FORMAT(id, format_name, description, surcharge)`. Hiện `01_` đang dùng cấu trúc bảng khác (`name`, `duration`, `rated`, `languages`, `genres`, `directors`, `actors`, `format.price`) và thiếu 3 bảng đa trị.

### Mục 1.2 (`02_movie_module_sample_data.sql`)
- **Đạt:** Đủ `>= 5` dòng/bảng cho 3 bảng hiện có (`format`: 6, `movie`: 6, `movie_format`: 12 — *comment dòng 79 ghi nhầm `11 dong`*), dữ liệu thực tế, có `ON CONFLICT ... DO NOTHING`.

---

## 2. Kiểm tra sâu Logic Procedure, Trigger, Function (`doc-2.md` Mục 2.1 – 2.4)

### Mục 2.1 — CRUD Procedures (`03_movie_module_procedures.sql`: `movie`)
- **Đạt:** Đủ `sp_insert_movie`, `sp_update_movie`, `sp_delete_movie`; thông báo lỗi chi tiết; `sp_delete_movie` xử lý rõ 3 nhánh (chặn xóa khi còn suất `open`/`upcoming`, soft-delete khi có lịch sử `showtime`, hard-delete khi chưa có suất chiếu).
- **Lỗi logic cần sửa:**
  1. **Lệch năm phát hành theo `TimeZone` (`sp_insert_movie` dòng 58, 62; `sp_update_movie` dòng 198, 203):** `EXTRACT(YEAR FROM "release_date")` trên cột `TIMESTAMPTZ` phụ thuộc múi giờ của session (vd: `'2026-01-01 00:00:00+07'` thành năm `2025` nếu session chạy `UTC`). Cần dùng `EXTRACT(YEAR FROM ("release_date" AT TIME ZONE 'Asia/Ho_Chi_Minh'))`.
  2. **Không thể xóa trắng các trường tùy chọn về `NULL` (`sp_update_movie`, dòng 226–232):** `COALESCE(NULLIF(trim(p_trailer_url), ''), "trailer_url")` (và tương tự cho `languages`, `countries`, `genres`, `directors`, `actors`, `poster_url`) tự giữ lại giá trị cũ khi truyền `''` hoặc `NULL`.

### Mục 2.2.1 — Business Constraint Trigger (`04_movie_module_triggers.sql`)
- **Đạt:** `trg_validate_movie_format` và `trg_validate_movie_update_schedule` kiểm tra tốt quy tắc liên bảng (phim `< 60` phút không dùng định dạng `price >= 50000`, chặn ẩn phim/dời ngày phát hành khi còn suất chiếu...).
- **Lỗi logic cần sửa:**
  1. **[Nghiêm trọng] Thiếu trigger kiểm tra quy tắc nghiệp vụ khi `UPDATE` trên `"format"`:** Nếu nâng `format.price` từ `< 50000` lên `>= 50000` hoặc kích hoạt lại (`is_active = TRUE`) một định dạng `>= 50000` đang gắn trong `movie_format` với phim `< 60` phút, hệ thống không hề chặn vì `trg_sync_movie_stats_from_format` (dòng 213–236) chỉ tính lại thống kê chứ không kiểm tra ràng buộc 2.2.1.
  2. **So sánh `NULL` an toàn hơn:** Dòng 75 (`NEW.is_active = FALSE AND OLD.is_active = TRUE`) và dòng 198 (`OLD.movie_id <> NEW.movie_id`) nên dùng `IS FALSE` / `IS TRUE` / `IS DISTINCT FROM`.

### Mục 2.2.2 — Derived Attribute Trigger (`04_movie_module_triggers.sql`)
- **Đạt rất tốt:** `fn_helper_recalc_movie_format_stats` (dòng 145–183) tính đúng thứ tự `B1 (total_formats), B2 (max_format_surcharge)` trước rồi mới tính `A (movie_tier)`. Phủ đủ `INSERT/UPDATE/DELETE` trên `movie_format` (tính lại cả `OLD.movie_id` và `NEW.movie_id`) và `UPDATE` trên `format`.

### Mục 2.3 — Query-Only Procedures (`03_movie_module_procedures.sql`)
- **Đạt:** `sp_get_movies_with_formats` và `sp_report_movie_performance` khác biệt rõ ràng, dùng `REFCURSOR`, `WHERE`, `GROUP BY`, `HAVING`, `ORDER BY` đúng chuẩn.
- **Lỗi logic cần sửa:**
  1. **Thiếu lọc `f."is_active" = TRUE`:** Trong `sp_get_movies_with_formats` (dòng 339) và trong `EXISTS` lọc `p_format_name` của `sp_report_movie_performance` (dòng 420–425) đều quên lọc `is_active = TRUE` trên `format`, dẫn đến lệch với `m.total_formats` (vốn chỉ đếm format active).
  2. **Lệch phạm vi ngày ở `sp_report_movie_performance` (dòng 410–415):** `p_from_date` / `p_to_date` chỉ lọc `b."created_at"` mà không lọc `s."start_time"`, khiến `total_showtimes` luôn tính toàn thời gian trong khi doanh thu lại tính theo khoảng ngày.
  3. **Bẫy `LEFT JOIN` thành `INNER JOIN` (`sp_get_movies_with_formats`, dòng 347):** Khi truyền `p_format_name`, điều kiện `f."name" ILIKE ...` nằm ở `WHERE` sẽ loại bỏ các phim chưa có format và chỉ giữ đúng dòng format khớp tên.

### Mục 2.4 — Functions (`05_movie_module_functions.sql`)
- **Đạt về cấu trúc:** Cả `fn_estimate_movie_ticket_price_range` và `fn_evaluate_format_performance` đều validate tham số, dùng `CURSOR`, `LOOP`, `IF`, và tránh chia cho 0 (`IF v_count = 0`).
- **Lỗi logic cần sửa:**
  1. **[Nghiêm trọng] `fn_evaluate_format_performance` thống kê sai doanh thu theo định dạng (dòng 132–146):** Vì join `movie_format -> movie -> showtime -> booking` chỉ qua `s."movie_id" = m."id"` (không có `format_id` trên `showtime`), hàm đang cộng **100% suất chiếu và doanh thu của mọi định dạng** mà phim đó hỗ trợ. Nếu bổ sung `format_id` vào `showtime` theo `RDBS-CGV-Main-mapping.drawio.xml`, cần lọc thêm `s."format_id" = p_format_id`.
  2. **Lệch `TimeZone` ở dòng 141:** `EXTRACT(YEAR FROM s."start_time") = p_target_year` bị phụ thuộc múi giờ session (nên dùng `AT TIME ZONE 'Asia/Ho_Chi_Minh'`).
  3. **Dòng 64 (`fn_estimate_movie_ticket_price_range`):** `AND "status" <> 'cancelled'` nên dùng `IS DISTINCT FROM 'cancelled'`.

### File Demo/Test (`06_movie_module_demo_tests.sql`)
- **[Nghiêm trọng] Lỗi chạy fail ngay ở dòng 85:** Gọi `fn_evaluate_format_performance('d2687a66-1cd5-4172-a3c3-442f5f9986eb', 2024)` với UUID không tồn tại trong `02_movie_module_sample_data.sql` (`21111111-...`).
- Thiếu test cho `trg_validate_movie_update_schedule`, `UPDATE` đổi `movie_id` trên `movie_format`, `UPDATE` trên `format`, và các nhánh soft-delete / bị chặn của `sp_delete_movie`.

---

## Danh sách việc cần sửa ưu tiên
1. **[Cao - Bắt buộc]** Bổ sung `CREATE TABLE IF NOT EXISTS` (kèm PK, FK) vào đầu `01_movie_module_schema.sql` (và cân nhắc đồng bộ bảng `MOVIE`, `FORMAT`, `MOVIE_GENRE`, `MOVIE_ACTOR`, `MOVIE_IMAGE` theo `RDBS-CGV-Main-mapping.drawio.xml`).
2. **[Cao - Bắt buộc]** Sửa UUID dòng 85 của `06_movie_module_demo_tests.sql` thành UUID hợp lệ trong `02_movie_module_sample_data.sql` (`'21111111-1111-4111-8111-111111111101'`).
3. **[Cao]** Thêm trigger `BEFORE UPDATE OF price, is_active ON "format"` trong `04_movie_module_triggers.sql` để chặn nâng giá `>= 50000` khi đang gắn với phim `< 60` phút.
4. **[Trung bình]** Sửa `EXTRACT(YEAR FROM ... AT TIME ZONE 'Asia/Ho_Chi_Minh')` ở `03_` và `05_`, thêm `is_active = TRUE` ở các query `format` trong `03_`, và xử lý `format_id` trong `fn_evaluate_format_performance`.

# Feedback Review Module Cinema, Room & Seat (`sql/cinema_room_seat/`) — Theo `RDBS-CGV-Main-mapping.drawio.xml` & `doc-2.md`

## Tổng quan
Module `sql/cinema_room_seat/` **bám sát thiết kế trong `RDBS-CGV-Main-mapping.drawio.xml` (Phân hệ 2)** nhất trong các module, có cấu trúc sạch sẽ, chuỗi trigger dẫn xuất `B -> A` đúng chuẩn và bộ test rất chi tiết. Tuy nhiên vẫn còn **1 lỗi vi phạm trực tiếp rubric `doc-2.md` (bảng `type` mới có 4 dòng)** và **một số lỗ hổng logic ở procedure/trigger/test** cần vá.

---

## 1. Đối chiếu Schema & Dữ liệu mẫu (`doc-2.md` Mục 1.1 & 1.2)

### Mục 1.1 (`01_cinema_room_seat_schema.sql`)
- **Đạt (Khớp tốt với `RDBS-CGV-Main-mapping.drawio.xml`):**
  - Có `CREATE TABLE IF NOT EXISTS` cho đủ 5 bảng theo đúng Drawio: `public.cinema` (`house_number`, `street`, `district`, `city`), `public.cinema_image`, `public.type` (Option 8A), `public.room` (PK `(cinema_id, room_no)` + Option 8A), `public.seat` (PK `(cinema_id, room_no, "row", col)`).
  - Đầy đủ PK, FK, partial unique index (`WHERE deleted_at IS NULL`) và `CHECK` constraints (không dùng trigger cho các ràng buộc kiểm tra được ở mức bảng).

### Mục 1.2 (`02_cinema_room_seat_sample_data.sql`)
- **Đạt:** `cinema` (7), `cinema_image` (8), `room` (31), `seat` (3.276) đều `>= 5` dòng, dữ liệu thực tế tại TP.HCM, chạy lại an toàn.
- **LỖI RUBRIC (Bắt buộc sửa):**
  - **Bảng `public.type` mới có 4 dòng (dòng 11–34)**, thiếu so với mức tối thiểu **`>= 5` dòng/bảng** của `doc-2.md` Mục 1.2. Cần thêm ít nhất 1 dòng nữa (ví dụ một biến thể khác thuộc `standard` hoặc `vip`).

---

## 2. Kiểm tra sâu Logic Procedure, Trigger, Function (`doc-2.md` Mục 2.1 – 2.4)

### Mục 2.1 — CRUD Procedures (`03_cinema_room_seat_procedures.sql`: `cinema`)
- **Đạt:** Đủ `sp_insert_cinema`, `sp_update_cinema`, `sp_delete_cinema`; thông báo lỗi chi tiết theo từng trường; `sp_delete_cinema` nêu rõ chính sách chặn xóa khi rạp đang `is_active = TRUE` hoặc còn `showtime`, hỗ trợ soft-delete và hard-delete.
- **Lỗi logic cần sửa:**
  1. **Thiếu trạng thái `'full'` trong kiểm tra `showtime` (`sp_update_cinema`, dòng 226–232):** Danh sách kiểm tra `('upcoming', 'open', 'scheduled')` bỏ sót `'full'` (suất đã bán hết vé nhưng chưa chiếu), khiến rạp vẫn có thể bị ngừng hoạt động khi đang có suất `'full'`. Ngoài ra đoạn SQL động chỉ kiểm tra cột `cinema_id` và `deleted_at` trong `information_schema` mà không kiểm tra sự tồn tại của cột `status`.
  2. **Không thể xóa trắng `description`, `lat`, `long` về `NULL` (`sp_update_cinema`, dòng 169–170, 249):** Dùng `COALESCE(p_description, description)` và `COALESCE(p_lat, v_cinema.lat)` / `COALESCE(p_long, v_cinema.long)` nên một khi đã nhập thì không thể reset về `NULL` (trong khi `p_link_ggmap` có dùng `NULLIF(trim(...), '')` ở dòng 174).
  3. **`sp_delete_cinema` (dòng 328, 332–338):** Khi `p_hard_delete = TRUE`, chưa kiểm tra bảng `member.preferred_cinema` (có trong Drawio) trước khi `DELETE` nên có thể văng lỗi FK thô; khi `p_hard_delete = FALSE`, update `seat` từng dòng làm trigger `TRG_seat_update_room_total_seats` và `TRG_room_update_cinema_stats` chạy lặp `O(N)` lần.

### Mục 2.2.1 — Business Constraint Trigger (`04_cinema_room_seat_triggers.sql`)
- **Đạt:** Kiểm tra tương thích ghế-phòng (`standard` không chứa `deluxe`, `4dx` không chứa `sweetbox`), không gắn ghế vào phòng ngừng hoạt động/đã xóa hoặc loại ghế đã xóa mềm.
- **Lỗi logic cần sửa:**
  1. **[Nghiêm trọng] `TRG_room_type_change_compat` thiếu sự kiện `INSERT` và `UPDATE OF cinema_id` (dòng 155):** Trigger hiện chỉ là `BEFORE UPDATE OF room_type, deleted_at ON public.room`. Nó chặn khôi phục phòng đã xóa mềm nếu rạp cha bị xóa mềm (`cinema.deleted_at IS NOT NULL`, dòng 101–111), nhưng lại **cho phép `INSERT` phòng mới hoặc chuyển `cinema_id` vào một rạp đã bị xóa mềm**.
  2. **`TRG_seat_room_compat` thiếu kiểm tra `cinema.deleted_at IS NULL` (dòng 36–45):** Chỉ kiểm tra `public.room` (`deleted_at IS NULL`, `status <> 'inactive'`), không join `public.cinema` để chắc chắn rạp cha chưa bị xóa mềm.
  3. **Kẽ hở khi xóa mềm `type` rồi khôi phục `room` (dòng 124, 139, 174–180):** `fn_trg_check_type_category_change` cho phép xóa mềm `type` nếu các ghế đang dùng nó nằm ở phòng đã xóa mềm (`r.deleted_at IS NULL`); sau đó nếu khôi phục `room` (`deleted_at = NULL`), `fn_trg_check_room_type_change` lại lọc `AND t.deleted_at IS NULL` nên bỏ qua các ghế đang trỏ tới `type` đã xóa mềm, dẫn đến phòng hoạt động trở lại nhưng chứa ghế có `type` đã bị xóa.

### Mục 2.2.2 — Derived Attribute Trigger (`04_cinema_room_seat_triggers.sql`)
- **Đạt rất tốt:** Chuỗi phụ thuộc `B (room.total_seats)` -> `A (cinema.total_rooms, cinema.total_capacity)` được tính đúng thứ tự; xử lý đủ `INSERT`, `DELETE`, và `UPDATE` đổi FK (`OLD` và `NEW` đều được tính lại).

### Mục 2.3 — Query-Only Procedures (`03_cinema_room_seat_procedures.sql`)
- **Đạt:** `sp_search_cinema_rooms` và `sp_report_cinema_capacity` phục vụ 2 mục đích khác nhau, không trùng lặp, liên quan trực tiếp đến `cinema` ở mục 2.1.
- **Lỗi logic cần sửa:**
  1. **[Nghiêm trọng] `sp_report_cinema_capacity` dùng `INNER JOIN` làm mất rạp chưa có phòng/ghế (dòng 484–498):** Dùng `INNER JOIN public.room`, `INNER JOIN public.seat`, `INNER JOIN public.type` khiến mọi rạp đang hoạt động nhưng chưa có phòng, chưa có ghế, hoặc các phòng đang bảo trì đều biến mất khỏi báo cáo (kể cả khi `p_min_seats = 0`). Khi đổi sang `LEFT JOIN`, cần đưa các điều kiện lọc `r.deleted_at IS NULL`, `r.status = 'active'`, `s.deleted_at IS NULL`, `t.deleted_at IS NULL`, `p_room_type` vào trong mệnh đề `ON` (không để ở `WHERE`), đồng thời bọc `COALESCE(AVG(t.surcharge), 0)` / `COALESCE(MAX(t.surcharge), 0)` để tránh `NULL` đứng đầu khi `ORDER BY ... DESC`.
  2. **`sp_search_cinema_rooms` (dòng 392–393, 435–442):** Không báo lỗi khi `p_sort_by`/`p_sort_dir` sai mà tự fallback về `c.name ASC` (thiếu nhất quán với validate `p_room_type`, `p_status`); chưa escape ký tự wildcard `%`, `_` trong `ILIKE`.

### Mục 2.4 — Functions (`05_cinema_room_seat_functions.sql`)
- **Đạt:** `fn_calc_room_max_revenue` và `fn_classify_cinema_tier` đều validate đầu vào, dùng `CURSOR`, `LOOP`, `IF/ELSIF`, không bị lỗi chia cho 0 hay `NULL` khi phòng có 0 ghế / rạp có 0 phòng.

### File Demo/Test (`06_cinema_room_seat_demo_tests.sql`)
- **Lỗi trong script test:**
  1. **Test 1.1 (dòng 154–159) tự nuốt lỗi `FAIL`:** Câu lệnh `RAISE EXCEPTION 'FAIL: ...'` nằm *bên trong* khối `BEGIN ... EXCEPTION WHEN OTHERS THEN`, nên nếu hàm không báo lỗi như kỳ vọng thì chính lỗi `FAIL` cũng bị `WHEN OTHERS` bắt lại và in ra `>>> THÀNH CÔNG`.
  2. **Nhiều negative test không có `RAISE EXCEPTION 'FAIL'`:** Các test `1.2a–1.2d`, `1.3a–1.3d`, `1.4a–1.4b`, `2.1a–2.1f`, `3.1c`, `3.2c`, `4.1b`, `4.2b` không có lệnh báo fail sau câu lệnh test, nên nếu validation/trigger bị lọt lỗi thì test vẫn trôi qua êm đẹp.
  3. **Thiếu test case:** Đổi `type.seat_category`; đổi `room_type -> '4dx'` khi có ghế `'sweetbox'`; đổi `(cinema_id, room_no)` của ghế để kiểm tra trigger tính lại cả `OLD` và `NEW` phòng.

---

## Danh sách việc cần sửa ưu tiên
1. **[Cao - Bắt buộc]** Thêm tối thiểu 1 dòng dữ liệu mẫu vào bảng `public.type` trong `02_cinema_room_seat_sample_data.sql` để đủ `>= 5` dòng/bảng.
2. **[Cao]** Đổi `INNER JOIN` sang `LEFT JOIN` (đưa điều kiện lọc bảng con vào `ON` và dùng `COALESCE`) trong `sp_report_cinema_capacity`.
3. **[Cao]** Bổ sung `INSERT` và `UPDATE OF cinema_id` cho `TRG_room_type_change_compat`, kiểm tra `cinema.deleted_at IS NULL` trong `TRG_seat_room_compat`, và xử lý kẽ hở khôi phục `room` khi `type` đã xóa mềm.
4. **[Trung bình]** Bổ sung `'full'` vào kiểm tra `showtime` ở `sp_update_cinema`, và sửa các khối `BEGIN ... EXCEPTION` bị nuốt/thiếu `FAIL` trong `06_cinema_room_seat_demo_tests.sql`.

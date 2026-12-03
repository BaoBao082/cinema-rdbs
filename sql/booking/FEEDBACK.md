# Feedback Review Module Booking (`sql/booking/`) — Theo `RDBS-CGV-Main-mapping.drawio.xml` & `doc-2.md`

## Tổng quan
Module `sql/booking/` được tổ chức bài bản (`01_`–`06_` + `run_all.sql`), có `CREATE TABLE IF NOT EXISTS`, trigger dẫn xuất 2 cấp `B -> A` đúng thứ tự và nhiều test case tốt. Tuy nhiên:
1. Schema trong `01_booking_module_schema.sql` **lệch khá nhiều** so với thiết kế Assignment 1 trong `RDBS-CGV-Main-mapping.drawio.xml` (Phân hệ 4).
2. Trong các file `03_`, `04_`, `05_` có **nhiều lỗi logic PL/pgSQL nghiêm trọng** (bẫy `SELECT INTO` trả `NULL`, `INNER JOIN` làm mất suất chưa có đơn, thiếu DML trigger trên `booking`, lỗi `fn_audit_promotion_discount_impact`...).

---

## 1. Đối chiếu Schema & Dữ liệu mẫu (`doc-2.md` Mục 1.1 & 1.2)

### Mục 1.1 (`01_booking_module_schema.sql`)
- **Đạt:** Có `CREATE TABLE IF NOT EXISTS` cho 6 bảng (`combo`, `promotion`, `booking`, `booking_detail`, `booking_combo`, `payment`), tạo enum an toàn, đầy đủ PK/FK/`CHECK` (không dùng trigger cho các ràng buộc kiểm tra được trong `CREATE TABLE`), chuẩn hóa FK bảng con về `booking` sang `ON DELETE CASCADE` (dòng 311–334).
- **Lệch thiết kế so với `RDBS-CGV-Main-mapping.drawio.xml` (Phân hệ 4):**
  1. **Thiếu các bảng chuyên biệt hóa & liên kết trong Drawio:**
     - `PROMOTION` thiếu `PERCENTAGE_PROMO`, `FIXED_AMOUNT_PROMO`, `FREE_COMBO_PROMO` và bảng `PROMOTION_COMBO(promotion_id, combo_id)`.
     - `PAYMENT` thiếu `ONLINE_PAYMENT(payment_id, provider, transaction_id, gateway_response)` và `OFFLINE_PAYMENT(payment_id, receipt_no)`.
  2. **Sai khác cột & khóa so với Drawio:**
     - `BOOKING`: Drawio có `booking_time`, `expire_at`, `invoice_receiver_id` (FK tới `INVOICE_RECEIVER`); `01_` thiếu `invoice_receiver_id` và thêm `ticket_total`, `combo_total`, `final_amount`.
     - `BOOKING_DETAIL`: Drawio dùng PK tổ hợp `(booking_id, ticket_no)` và tham chiếu ghế bằng `(cinema_id, room_no, row, col)` (khớp với module `cinema_room_seat`); `01_` dùng `id UUID` và `seat_id UUID`.
     - `BOOKING_COMBO`: Drawio dùng PK tổ hợp `(booking_id, combo_id)`; `01_` dùng `id UUID` + `subtotal`.
     - `COMBO`: Drawio có `(id, name, description, unit_price, image_url, status)`; `01_` dùng `category`, `size`, `price`, `is_available`, `is_e_combo`, `display_order`.
  3. **Ràng buộc `UNIQUE` chưa hỗ trợ soft-delete:** `UQ_booking_detail_booking_seat` (dòng 278) và `UQ_booking_combo_booking_combo` (dòng 287) chưa dùng partial unique index `WHERE deleted_at IS NULL`, nên xóa mềm ghế/combo rồi không thể thêm lại vào cùng đơn.

### Mục 1.2 (`02_booking_module_sample_data.sql`)
- **Đạt:** Đủ `>= 5` dòng cho cả 6 bảng (`combo`: 5, `promotion`: 5, `booking`: 7, `booking_detail`: 12, `booking_combo`: 5, `payment`: 6), dữ liệu thực tế tại Việt Nam, chạy lại an toàn.
- **Lưu ý:** `ON CONFLICT (id) DO UPDATE` trên `promotion` (dòng 305–314) chưa cập nhật lại `discount_value`, `type`, `scope`, `usage_limit`, `used_count`.

---

## 2. Kiểm tra sâu Logic Procedure, Trigger, Function (`doc-2.md` Mục 2.1 – 2.4)

### Mục 2.1 — CRUD Procedures (`03_booking_module_procedures.sql`: `booking`)
- **Đạt:** Đủ `sp_insert_booking`, `sp_update_booking`, `sp_delete_booking` trên bảng `public.booking`; thông báo lỗi chi tiết; `sp_delete_booking` giải thích rõ chính sách xóa mềm vs chặn xóa đơn `confirmed`/`refunded`.
- **Lỗi logic cần sửa:**
  1. **[Nghiêm trọng] Bẫy `SELECT INTO` ra `NULL` cho phép dùng điểm miễn phí vô hạn (`sp_update_booking`, dòng 428–437):**
     - `SELECT COALESCE(cgv_points, 0) INTO v_user_points FROM public.membership WHERE user_id = v_booking.user_id AND deleted_at IS NULL;`
     - Trong PL/pgSQL, khi không có dòng nào trả về, `SELECT ... INTO` sẽ ghi đè `v_user_points` thành **`NULL`** (mất giá trị khởi tạo `:= 0`). Khi đó `IF p_points_used > v_user_points` thành `p_points_used > NULL` (`UNKNOWN`), khiến người chưa có thẻ hội viên có thể nhập `p_points_used` tùy ý! Ngoài ra `sp_update_booking` cũng thiếu kiểm tra `membership.is_active` (khác với `sp_insert_booking` dòng 163).
  2. **[Nghiêm trọng] Lách giới hạn `usage_limit` và `per_user_limit` qua `sp_update_booking` (dòng 377–400):**
     - `sp_insert_booking` có kiểm tra `usage_limit` và `per_user_limit` (dòng 196–212), nhưng `sp_update_booking` bỏ sót hoàn toàn 2 kiểm tra này khi gắn `p_promotion_id`.
  3. **[Nghiêm trọng] State machine `sp_update_booking` chưa chặt (dòng 334–350):**
     - Không chặn chuyển `pending -> refunded` (đơn chưa thanh toán vẫn chuyển sang đã hoàn tiền được) và `cancelled <-> expired`.
     - Không kiểm tra `expired_at < now()` khi chuyển `pending -> confirmed`.
     - Khi chuyển `pending -> cancelled/expired`, không cập nhật `booking_detail.status = 'cancelled'` để giải phóng ghế (khác với `sp_delete_booking`).
  4. **Bỏ qua kiểm tra tuổi khi `users.dob IS NULL` (`sp_insert_booking`, dòng 143–149):** `IF v_required_age > 0 AND v_user_dob IS NOT NULL` cho phép người dùng không khai báo ngày sinh đặt phim `C13/C16/C18`.
  5. **Chưa trừ điểm / tăng `used_count` và chưa hỗ trợ đầy đủ `type`/`scope` khuyến mãi:** `free_combo`, `buy_x_get_y`, `gift_card` rơi vào nhánh `ELSE` (cho giảm tối đa 100% đơn); `promotion.scope` chưa được kiểm tra; `promotion.used_count` và `membership.cgv_points` chưa được cập nhật khi đặt/dùng điểm.
  6. **Thiếu `AND m.deleted_at IS NULL`** khi join `movie` trong `sp_insert_booking` (dòng 121).
  7. **Xung đột tham số `sp_update_booking` (dòng 365–371):** Truyền đồng thời `p_clear_promotion => TRUE` và `p_promotion_id` khác `NULL` thì `p_promotion_id` bị bỏ qua âm thầm.

### Mục 2.2.1 — Business Constraint Trigger (`04_booking_module_triggers.sql`: `TRG_prevent_seat_double_booking`)
- **Đạt:** Chống đặt trùng ghế theo suất chiếu, khóa dòng ghế, kiểm tra `seat.room_id = showtime.room_id` và sức chứa phòng (không thể viết bằng `CHECK`).
- **Lỗi logic & Thiếu sót cần sửa:**
  1. **[Nghiêm trọng] Thiếu trigger trên `public.booking`:** `TRG_prevent_seat_double_booking` chỉ gắn trên `booking_detail` (dòng 132–136). Nếu cập nhật trực tiếp `public.booking` (`status` từ `expired`/`cancelled` về `confirmed`, gia hạn `expired_at`, đổi `showtime_id`, hoặc khôi phục `deleted_at = NULL`), trigger không chạy và có thể gây trùng ghế.
  2. **[Nghiêm trọng] Tranh chấp khóa giữa các suất chiếu khác nhau (`FOR UPDATE NOWAIT`, dòng 62–71):** Khóa trực tiếp dòng `public.seat` dùng chung cho mọi suất chiếu, nên 2 khách đặt cùng ghế ở **2 suất chiếu khác nhau** (vd: 14:00 và 20:00) cùng lúc vẫn bị lỗi khóa ghế.
  3. **Cho phép thêm ghế vào đơn `pending` đã hết hạn (`expired_at <= now()`):** Dòng 56 chỉ kiểm tra `status IN ('cancelled', 'expired', 'refunded')`.
  4. **Thiếu `AND st.deleted_at IS NULL`** ở dòng 49 khi join `showtime`.
  5. **[Ràng buộc ngữ nghĩa cần bổ sung] Không cho chọn ghế cách nhau / để trống 1 ghế lẻ (Single-Seat Gap):** Trong cùng một hàng ghế (`row`) của cùng suất chiếu, không cho phép đặt ghế để lại đúng 1 ghế trống kẹp giữa 2 ghế đã đặt (hoặc kẹp giữa ghế vừa đặt và mép/lối đi của hàng). *Lưu ý triển khai:* Nếu khách đặt nhiều ghế trong cùng 1 đơn (vd: chọn `A1`, `A2`, `A3`), nên kiểm tra ở mức cả đơn (`sp_insert_booking` nhận danh sách ghế) hoặc dùng `CONSTRAINT TRIGGER ... DEFERRABLE INITIALLY DEFERRED` khi commit giao dịch để không bị chặn nhầm nếu insert từng dòng `booking_detail`.

### Mục 2.2.2 — Derived Attribute Trigger (`04_booking_module_triggers.sql`: `fn_recalculate_booking_totals`)
- **Đạt:** Tính đúng thứ tự `B1 (ticket_total) + B2 (combo_total)` trước khi tính `A (final_amount, points_earned)`. Đã xử lý tính lại cả `OLD.booking_id` và `NEW.booking_id` khi `UPDATE` FK.
- **Lỗi logic cần sửa:**
  1. **Race condition (Lost Update):** `fn_recalculate_booking_totals` đọc `booking` ở dòng 170 không có `FOR UPDATE`, nên 2 thao tác đồng thời trên `booking_detail` và `booking_combo` của cùng 1 đơn có thể ghi đè tổng tiền của nhau.
  2. **Vẫn tính lại đơn `cancelled`/`expired`:** Dòng 175 mới bỏ qua `deleted_at IS NOT NULL` và `status = 'refunded'`, chưa bỏ qua `cancelled`/`expired`.
  3. **`TRG_sync_booking_direct_update` (dòng 279)** chỉ là `BEFORE UPDATE`, nên `INSERT` trực tiếp vào `booking` (không qua `sp_insert_booking`) sẽ không tự tính `final_amount`/`points_earned`.

### Mục 2.3 — Query-Only Procedures (`03_booking_module_procedures.sql`)
- **Đạt:** 2 procedure (`sp_get_user_booking_history`, `sp_report_showtime_revenue`) khác biệt rõ ràng, có `WHERE`, `ORDER BY`, `GROUP BY`, `HAVING`, tổng hợp nhiều bảng.
- **Lỗi logic cần sửa:**
  1. **[Nghiêm trọng] `INNER JOIN` loại bỏ toàn bộ suất chiếu có 0 đơn trong `sp_report_showtime_revenue` (dòng 687–699):** Dùng `INNER JOIN public.booking b` + `WHERE b.status = 'confirmed' AND b.deleted_at IS NULL` khiến `COALESCE(SUM(...), 0)` ở dòng 682–686 trở thành code thừa và các suất chiếu chưa có đơn bị mất dù `p_min_revenue = 0`. Cần đổi sang `LEFT JOIN public.booking b ON st.id = b.showtime_id AND b.status = 'confirmed' AND b.deleted_at IS NULL`.
  2. **Thiếu `deleted_at IS NULL`:** Ở `sp_get_user_booking_history` (dòng 619–624) và `sp_report_showtime_revenue` (dòng 687–696) chưa lọc `deleted_at IS NULL` trên `showtime`, `movie`, `room`, `cinema`...
  3. `sp_get_user_booking_history` (dòng 585–586) tự fallback khi `p_sort_by`/`p_sort_dir` không hợp lệ thay vì báo lỗi.

### Mục 2.4 — Functions (`05_booking_module_functions.sql`)
- **Đạt:** Cả `fn_audit_promotion_discount_impact` và `fn_reconcile_daily_booking_payments` đều có `CURSOR`, `LOOP`, `IF`, truy vấn dữ liệu và validate tham số.
- **Lỗi logic cần sửa:**
  1. **[Nghiêm trọng] `fn_audit_promotion_discount_impact` (dòng 58–64) báo lỗi nhầm khi `promotion.code IS NULL`:** Kiểm tra tồn tại bằng `IF v_promo_code IS NULL` trong khi cột `code` cho phép `NULL`. Phải sửa thành `IF NOT FOUND` (hoặc `SELECT id`).
  2. **`fn_reconcile_daily_booking_payments` (dòng 173–178):** Với đơn `refunded` mới kiểm tra `v_refunded_sum > 0` chứ chưa đối soát `ABS(v_rec.final_amount - v_refunded_sum) <= COALESCE(p_tolerance, 0.01)` (hoàn tiền một phần vẫn bị báo là khớp).

### File Demo/Test (`06_booking_module_demo_tests.sql`)
- Thiếu test thành công cho `sp_update_booking`, thiếu test `UPDATE` đổi `booking_id` trên bảng con (tính lại cả `OLD` và `NEW`), thiếu test `TRG_prevent_seat_double_booking` khi `UPDATE` / sai phòng / vượt sức chứa.
- Test 1.1 và 2.1 dùng `to_char(now(), 'HH24MISS')` dễ trùng `UQ_booking_booking_code` nếu chạy 2 lần trong cùng 1 giây.

---

## Danh sách việc cần sửa ưu tiên
1. **[Cao]** Sửa bẫy `SELECT INTO` -> `NULL` trong `sp_update_booking` (dùng `IF NOT FOUND THEN v_user_points := 0; END IF;` và kiểm tra `is_active`), đồng thời bổ sung kiểm tra `usage_limit`/`per_user_limit`, chặn `pending -> refunded`, kiểm tra `expired_at`.
2. **[Cao]** Bổ sung **ràng buộc ngữ nghĩa không chọn ghế cách nhau / để trống 1 ghế lẻ** trong cùng hàng (`row`) của cùng suất chiếu (ưu tiên `CONSTRAINT TRIGGER ... DEFERRABLE INITIALLY DEFERRED` hoặc kiểm tra theo danh sách ghế cả đơn).
3. **[Cao]** Khép kín luồng đặt vé: hỗ trợ gắn ghế (`booking_detail`), combo (`booking_combo`), kiểm tra `payment` thành công khi confirm, cập nhật `promotion.used_count` và ghi `point_transaction` (`redeem`/`earn`).
4. **[Cao]** Đổi `INNER JOIN public.booking` thành `LEFT JOIN` (kèm điều kiện lọc trong `ON`) ở `sp_report_showtime_revenue`.
5. **[Cao]** Sửa `IF v_promo_code IS NULL` thành `IF NOT FOUND` trong `fn_audit_promotion_discount_impact`, và đối soát chính xác số tiền hoàn ở `fn_reconcile_daily_booking_payments`.
6. **[Cao]** Gắn thêm trigger kiểm tra double-booking khi `UPDATE` trên `public.booking` (`status`, `expired_at`, `showtime_id`, `deleted_at`) và thêm `FOR UPDATE` khi lock `booking` trong `fn_recalculate_booking_totals`.
7. **[Trung bình]** Đồng bộ cấu trúc bảng/khóa ngoại với `RDBS-CGV-Main-mapping.drawio.xml` nếu tích hợp toàn hệ thống theo Drawio.

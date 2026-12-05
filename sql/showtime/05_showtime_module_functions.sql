-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 05_showtime_module_functions.sql
-- YÊU CẦU: Mục 2.4 (IF/LOOP, CURSOR, query lấy dữ liệu, kiểm tra tham số)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Function 1: fn_showtime_revenue
-- Doanh thu vé của một suất chiếu: CURSOR duyệt từng vé (booking_detail) của suất,
-- LOOP + IF cộng giá vé theo trạng thái đơn:
--   * vé không ở trạng thái active/used (đã hủy, hoàn...) -> bỏ qua
--   * đơn confirmed                  -> tính
--   * đơn pending                    -> chỉ tính nếu p_include_pending = TRUE
--   * đơn cancelled/expired/refunded -> bỏ qua
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_showtime_revenue(p_showtime_id UUID, p_include_pending BOOLEAN DEFAULT FALSE)
RETURNS NUMERIC
LANGUAGE plpgsql STABLE AS $$
DECLARE
    cur_tickets CURSOR (c_showtime UUID) FOR
        SELECT b.status AS booking_status, bd.status AS ticket_status, bd.price
        FROM booking_detail bd
        JOIN booking b ON b.id = bd.booking_id
        WHERE b.showtime_id = c_showtime AND b.deleted_at IS NULL AND bd.deleted_at IS NULL;
    v_row   RECORD;
    v_total NUMERIC := 0;
BEGIN
    IF p_showtime_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Mã suất chiếu không được để trống!';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM showtime WHERE id = p_showtime_id AND deleted_at IS NULL) THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Suất chiếu có id "%" không tồn tại!', p_showtime_id;
    END IF;

    OPEN cur_tickets(p_showtime_id);
    LOOP
        FETCH cur_tickets INTO v_row;
        EXIT WHEN NOT FOUND;

        -- chỉ vé còn hiệu lực (active/used) mới tạo doanh thu
        IF v_row.ticket_status IS NULL OR v_row.ticket_status::TEXT NOT IN ('active', 'used') THEN
            CONTINUE;
        END IF;

        IF v_row.booking_status = 'confirmed' THEN
            v_total := v_total + COALESCE(v_row.price, 0);
        ELSIF v_row.booking_status = 'pending' AND COALESCE(p_include_pending, FALSE) THEN
            v_total := v_total + COALESCE(v_row.price, 0);
        END IF;
    END LOOP;
    CLOSE cur_tickets;

    RETURN v_total;
END;
$$;

-- -----------------------------------------------------------------------------
-- Function 2: fn_find_next_free_slot
-- Gợi ý giờ chiếu trống sớm nhất trong một phòng vào một ngày (giờ Việt Nam),
-- trong khung 08:00 - 23:59, giữ khoảng đệm 15 phút giữa các suất (kể cả với suất
-- kết thúc ngay trước 08:00 hoặc bắt đầu ngay sau 23:59 - ví dụ 00:00 hôm sau).
-- CURSOR duyệt các suất đã có của phòng theo thứ tự thời gian, LOOP + IF tìm khe
-- đủ rộng đầu tiên. Trả NULL nếu không còn khe nào.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_find_next_free_slot(
    p_room_id UUID, p_date DATE, p_duration_minutes INT DEFAULT 120)
RETURNS TIMESTAMPTZ
LANGUAGE plpgsql STABLE AS $$
DECLARE
    c_tz     CONSTANT TEXT := 'Asia/Ho_Chi_Minh';
    c_buffer CONSTANT INTERVAL := INTERVAL '15 minutes';
    v_open   TIMESTAMPTZ;
    v_close  TIMESTAMPTZ;
    v_pos    TIMESTAMPTZ;
    v_dur    INTERVAL;
    v_row    RECORD;
    cur_showtimes CURSOR (c_room UUID, c_from TIMESTAMPTZ, c_to TIMESTAMPTZ) FOR
        SELECT start_time, end_time
        FROM showtime
        WHERE room_id = c_room AND deleted_at IS NULL AND status <> 'cancelled'
          AND end_time + c_buffer > c_from AND start_time < c_to + c_buffer
        ORDER BY start_time;
BEGIN
    IF p_room_id IS NULL OR NOT EXISTS (SELECT 1 FROM room WHERE id = p_room_id AND deleted_at IS NULL) THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Phòng chiếu có id "%" không tồn tại!', p_room_id;
    END IF;
    IF p_date IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Ngày cần tìm không được để trống!';
    END IF;
    IF p_duration_minutes IS NULL OR p_duration_minutes < 1 OR p_duration_minutes > 360 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Thời lượng phải từ 1 đến 360 phút (nhận được: %)!', p_duration_minutes;
    END IF;

    v_open  := (p_date + TIME '08:00') AT TIME ZONE c_tz;
    v_close := (p_date + TIME '23:59') AT TIME ZONE c_tz;
    v_dur   := p_duration_minutes * INTERVAL '1 minute';
    v_pos   := v_open;

    OPEN cur_showtimes(p_room_id, v_open, v_close);
    LOOP
        FETCH cur_showtimes INTO v_row;
        EXIT WHEN NOT FOUND;

        IF v_pos + v_dur + c_buffer <= v_row.start_time THEN
            CLOSE cur_showtimes;
            RETURN v_pos;                       -- khe trống trước suất này đủ rộng
        END IF;
        v_pos := GREATEST(v_pos, v_row.end_time + c_buffer);
    END LOOP;
    CLOSE cur_showtimes;

    IF v_pos + v_dur <= v_close THEN
        RETURN v_pos;
    END IF;
    RETURN NULL;
END;
$$;

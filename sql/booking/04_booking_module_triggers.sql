-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 5 (PHÂN HỆ 4): BOOKING, COMBO & PAYMENT (THÀNH VIÊN 5)
-- FILE: 04_booking_module_triggers.sql
-- YÊU CẦU:
--   - Mục 2.2.1: Trigger ràng buộc nghiệp vụ
--       + Chống đặt trùng ghế (trên cả booking_detail & booking khi UPDATE)
--       + Khóa đồng thời theo từng cặp (showtime_id, ghế) bằng advisory xact lock
--       + Chặn chọn ghế cách nhau / để trống đúng 1 ghế lẻ trong cùng hàng
--         (CONSTRAINT TRIGGER ... DEFERRABLE INITIALLY DEFERRED)
--   - Mục 2.2.2: Trigger tính thuộc tính dẫn xuất (final_amount tính sau khi đã
--       tính B1 = ticket_total và B2 = combo_total; có FOR UPDATE chống lost update)
-- =============================================================================

SET client_encoding = 'UTF8';

-- =============================================================================
-- MỤC 2.2.1a: TRIGGER CHỐNG ĐẶT TRÙNG GHẾ TRÊN PUBLIC.BOOKING_DETAIL
-- DML tác động: INSERT hoặc UPDATE OF (cinema_id, room_no, row, col, booking_id,
--               status, deleted_at)
-- =============================================================================
CREATE OR REPLACE FUNCTION public.fn_trg_prevent_seat_double_booking()
RETURNS TRIGGER AS $$
DECLARE
    v_showtime_id UUID;
    v_booking_status public.booking_status_enum;
    v_current_booking_code VARCHAR(50);
    v_expire_at TIMESTAMPTZ;
    v_showtime_cinema_id UUID;
    v_showtime_room_no INT;
    v_showtime_status VARCHAR(30);
    v_seat_exists BOOLEAN := FALSE;
    v_conflict_booking_code VARCHAR(50);
    v_room_capacity INT := 0;
    v_booked_in_showtime INT := 0;
    v_lock_acquired BOOLEAN;
BEGIN
    IF NEW.status = 'cancelled' OR NEW.deleted_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    -- Khóa đơn trước rồi mới đọc suất chiếu để dùng đúng showtime_id sau khi chờ khóa.
    SELECT b.showtime_id, b.status, b.booking_code, b.expire_at
    INTO v_showtime_id, v_booking_status, v_current_booking_code, v_expire_at
    FROM public.booking b
    WHERE b.id = NEW.booking_id AND b.deleted_at IS NULL
    FOR NO KEY UPDATE OF b;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Đơn đặt vé ID "%" không tồn tại hoặc đã bị xóa!', NEW.booking_id;
    END IF;

    SELECT st.cinema_id, st.room_no, st.status::TEXT
    INTO v_showtime_cinema_id, v_showtime_room_no, v_showtime_status
    FROM public.showtime st
    WHERE st.id = v_showtime_id AND st.deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Suất chiếu của đơn "%" không tồn tại hoặc đã bị xóa!', v_current_booking_code;
    END IF;

    IF v_showtime_status IN ('cancelled', 'ended') THEN
        RAISE EXCEPTION 'Suất chiếu không khả dụng: Suất chiếu của đơn "%" đã kết thúc hoặc bị hủy!', v_current_booking_code;
    END IF;

    IF v_booking_status IN ('cancelled', 'expired', 'refunded') THEN
        RAISE EXCEPTION 'Không thể thêm/kích hoạt ghế: Đơn đặt vé "%" đang ở trạng thái "%"!',
            v_current_booking_code, v_booking_status;
    END IF;

    -- Chặn thêm ghế vào đơn pending đã hết hạn giữ chỗ
    IF v_booking_status = 'pending' AND v_expire_at IS NOT NULL AND v_expire_at <= now() THEN
        RAISE EXCEPTION 'Quá hạn giữ chỗ: Đơn vé "%" đã hết hạn lúc %, không thể thêm hoặc kích hoạt ghế!',
            v_current_booking_code, v_expire_at;
    END IF;

    -- 2. Khóa đồng thời theo đúng từng (showtime_id, cinema_id, room_no, row, col)
    --    Tránh xung đột giữa các suất chiếu khác nhau dùng chung một phòng/ghế vật lý
    v_lock_acquired := pg_try_advisory_xact_lock(
        hashtextextended(
            v_showtime_id::TEXT || '|' || NEW.cinema_id::TEXT || '|' ||
            NEW.room_no::TEXT || '|' || upper(trim(NEW."row")) || '|' || NEW.col::TEXT,
            0
        )
    );

    IF NOT v_lock_acquired THEN
        RAISE EXCEPTION 'GHẾ ĐANG BỊ KHÓA (CONCURRENCY LOCK): Ghế %-% (rạp %, phòng %) đang được khách hàng khác xử lý trong giao dịch đồng thời, vui lòng chọn ghế khác!',
            NEW."row", NEW.col, NEW.cinema_id, NEW.room_no;
    END IF;

    -- 3. Kiểm tra ghế tồn tại trong đúng phòng chiếu & rạp của suất chiếu
    SELECT EXISTS (
        SELECT 1
        FROM public.seat s
        JOIN public.room r ON s.cinema_id = r.cinema_id AND s.room_no = r.room_no
        JOIN public.cinema c ON r.cinema_id = c.id
        WHERE s.cinema_id = NEW.cinema_id
          AND s.room_no = NEW.room_no
          AND s."row" = NEW."row"
          AND s.col = NEW.col
          AND s.deleted_at IS NULL
          AND r.deleted_at IS NULL
          AND r.status::TEXT = 'active'
          AND c.deleted_at IS NULL
          AND c.is_active = TRUE
    ) INTO v_seat_exists;

    IF NOT v_seat_exists THEN
        RAISE EXCEPTION 'Không tìm thấy: Ghế %-% tại (cinema_id=%, room_no=%) không tồn tại hoặc phòng/rạp đang ngưng hoạt động!',
            NEW."row", NEW.col, NEW.cinema_id, NEW.room_no;
    END IF;

    IF NEW.cinema_id <> v_showtime_cinema_id OR NEW.room_no <> v_showtime_room_no THEN
        RAISE EXCEPTION 'SAI PHÒNG CHIẾU: Ghế %-% (cinema=%, room=%) không thuộc phòng chiếu của suất chiếu đơn "%" (cinema=%, room=%)!',
            NEW."row", NEW.col, NEW.cinema_id, NEW.room_no, v_current_booking_code, v_showtime_cinema_id, v_showtime_room_no;
    END IF;

    -- 4. Chống đặt trùng ghế trong cùng suất chiếu với đơn khác đang có hiệu lực
    SELECT b.booking_code
    INTO v_conflict_booking_code
    FROM public.booking_detail bd
    JOIN public.booking b ON bd.booking_id = b.id
    WHERE b.showtime_id = v_showtime_id
      AND bd.cinema_id = NEW.cinema_id
      AND bd.room_no = NEW.room_no
      AND bd."row" = NEW."row"
      AND bd.col = NEW.col
      AND bd.status <> 'cancelled'
      AND bd.deleted_at IS NULL
      AND b.deleted_at IS NULL
      AND b.id <> NEW.booking_id
      AND (
          b.status = 'confirmed'
          OR (b.status = 'pending' AND (b.expire_at IS NULL OR b.expire_at > now()))
      )
    LIMIT 1;

    IF v_conflict_booking_code IS NOT NULL THEN
        RAISE EXCEPTION 'XUNG ĐỘT GHẾ: Ghế %-% trong suất chiếu này đã được đặt hoặc đang giữ chỗ bởi đơn vé "%"!',
            NEW."row", NEW.col, v_conflict_booking_code;
    END IF;

    -- 5. Kiểm tra sức chứa vật lý phòng chiếu
    SELECT COUNT(*) INTO v_room_capacity
    FROM public.seat
    WHERE cinema_id = v_showtime_cinema_id
      AND room_no = v_showtime_room_no
      AND deleted_at IS NULL;

    SELECT COUNT(*) INTO v_booked_in_showtime
    FROM public.booking_detail bd
    JOIN public.booking b ON bd.booking_id = b.id
    WHERE b.showtime_id = v_showtime_id
      AND bd.status <> 'cancelled'
      AND bd.deleted_at IS NULL
      AND b.deleted_at IS NULL
      AND NOT (bd.booking_id = NEW.booking_id AND bd.ticket_no = NEW.ticket_no)
      AND (
          b.status = 'confirmed'
          OR (b.status = 'pending' AND (b.expire_at IS NULL OR b.expire_at > now()))
      );

    IF v_booked_in_showtime >= v_room_capacity THEN
        RAISE EXCEPTION 'QUÁ SỨC CHỨA PHÒNG CHIẾU: Suất chiếu đã hết chỗ (%/% ghế đã được phát hành)!',
            v_booked_in_showtime, v_room_capacity;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS TRG_prevent_seat_double_booking ON public.booking_detail;
CREATE TRIGGER TRG_prevent_seat_double_booking
BEFORE INSERT OR UPDATE OF cinema_id, room_no, "row", col, booking_id, status, deleted_at
ON public.booking_detail
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_prevent_seat_double_booking();


-- =============================================================================
-- MỤC 2.2.1b: TRIGGER KIỂM TRA TRÙNG GHẾ KHI CẬP NHẬT TRỰC TIẾP TRÊN PUBLIC.BOOKING
-- Bịt lỗ hổng khôi phục đơn cancelled/expired/deleted_at, đổi showtime_id hoặc
-- gia hạn expire_at trực tiếp bằng UPDATE booking
-- =============================================================================
CREATE OR REPLACE FUNCTION public.fn_trg_prevent_booking_reactivation_conflict()
RETURNS TRIGGER AS $$
DECLARE
    v_is_now_active BOOLEAN;
    v_was_active BOOLEAN;
    v_showtime_cinema_id UUID;
    v_showtime_room_no INT;
    v_showtime_status VARCHAR(30);
    v_ticket RECORD;
    v_conflict_code VARCHAR(50);
    v_lock_ok BOOLEAN;
BEGIN
    v_is_now_active := (
        NEW.deleted_at IS NULL
        AND (
            NEW.status = 'confirmed'
            OR (NEW.status = 'pending' AND (NEW.expire_at IS NULL OR NEW.expire_at > now()))
        )
    );

    v_was_active := (
        OLD.deleted_at IS NULL
        AND (
            OLD.status = 'confirmed'
            OR (OLD.status = 'pending' AND (OLD.expire_at IS NULL OR OLD.expire_at > now()))
        )
    );

    IF NOT v_is_now_active THEN
        RETURN NEW;
    END IF;

    -- Chỉ cần kiểm tra khi chuyển từ không active -> active hoặc đổi suất chiếu
    IF v_was_active AND (NEW.showtime_id = OLD.showtime_id) THEN
        RETURN NEW;
    END IF;

    SELECT cinema_id, room_no, status::TEXT
    INTO v_showtime_cinema_id, v_showtime_room_no, v_showtime_status
    FROM public.showtime
    WHERE id = NEW.showtime_id AND deleted_at IS NULL;

    IF NOT FOUND OR v_showtime_status IN ('cancelled', 'ended') THEN
        RAISE EXCEPTION 'Suất chiếu không khả dụng: Suất chiếu ID "%" không tồn tại hoặc đã bị hủy/kết thúc!', NEW.showtime_id;
    END IF;

    FOR v_ticket IN
        SELECT ticket_no, cinema_id, room_no, "row", col
        FROM public.booking_detail
        WHERE booking_id = NEW.id
          AND status <> 'cancelled'
          AND deleted_at IS NULL
    LOOP
        IF v_ticket.cinema_id <> v_showtime_cinema_id OR v_ticket.room_no <> v_showtime_room_no THEN
            RAISE EXCEPTION 'SAI PHÒNG CHIẾU: Vé số % (ghế %-%) không khớp với phòng của suất chiếu mới!',
                v_ticket.ticket_no, v_ticket."row", v_ticket.col;
        END IF;

        v_lock_ok := pg_try_advisory_xact_lock(
            hashtextextended(
                NEW.showtime_id::TEXT || '|' || v_ticket.cinema_id::TEXT || '|' ||
                v_ticket.room_no::TEXT || '|' || upper(trim(v_ticket."row")) || '|' || v_ticket.col::TEXT,
                0
            )
        );
        IF NOT v_lock_ok THEN
            RAISE EXCEPTION 'GHẾ ĐANG BỊ KHÓA (CONCURRENCY LOCK): Ghế %-% đang được giao dịch khác giữ!',
                v_ticket."row", v_ticket.col;
        END IF;

        SELECT b.booking_code INTO v_conflict_code
        FROM public.booking_detail bd
        JOIN public.booking b ON bd.booking_id = b.id
        WHERE b.showtime_id = NEW.showtime_id
          AND bd.cinema_id = v_ticket.cinema_id
          AND bd.room_no = v_ticket.room_no
          AND bd."row" = v_ticket."row"
          AND bd.col = v_ticket.col
          AND bd.status <> 'cancelled'
          AND bd.deleted_at IS NULL
          AND b.deleted_at IS NULL
          AND b.id <> NEW.id
          AND (
              b.status = 'confirmed'
              OR (b.status = 'pending' AND (b.expire_at IS NULL OR b.expire_at > now()))
          )
        LIMIT 1;

        IF v_conflict_code IS NOT NULL THEN
            RAISE EXCEPTION 'XUNG ĐỘT GHẾ: Không thể khôi phục/đổi suất cho đơn "%" vì ghế %-% đã thuộc đơn "%"!',
                NEW.booking_code, v_ticket."row", v_ticket.col, v_conflict_code;
        END IF;
    END LOOP;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS TRG_prevent_booking_reactivation_conflict ON public.booking;
CREATE TRIGGER TRG_prevent_booking_reactivation_conflict
BEFORE UPDATE OF status, expire_at, showtime_id, deleted_at
ON public.booking
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_prevent_booking_reactivation_conflict();


-- =============================================================================
-- MỤC 2.2.1c: RÀNG BUỘC NGỮ NGHĨA KHÔNG CHỌN GHẾ CÁCH NHAU / ĐỂ TRỐNG 1 GHẾ LẺ
-- Cài bằng CONSTRAINT TRIGGER ... DEFERRABLE INITIALLY DEFERRED:
--   - Kiểm tra ở mức cả giao dịch (khi commit), nên khách thêm nhiều ghế liền
--     nhau (vd A1, A2, A3) trong cùng transaction không bị chặn nhầm.
--   - Chỉ kiểm tra khi đơn hàng ở trạng thái có hiệu lực và đang giữ/thêm ghế.
-- =============================================================================
CREATE OR REPLACE FUNCTION public.fn_trg_check_single_seat_gap()
RETURNS TRIGGER AS $$
DECLARE
    v_booking RECORD;
    v_showtime RECORD;
    v_row_rec RECORD;
    v_seat_rec RECORD;
    v_prev_col INT;
    v_empty_run INT;
    v_empty_col INT;
    v_prev_was_this_booking BOOLEAN;
BEGIN
    IF current_setting('app.seeding_mode', true) = 'on' THEN
        RETURN NULL;
    END IF;

    IF TG_TABLE_NAME = 'booking_detail' THEN
        IF NEW.status = 'cancelled' OR NEW.deleted_at IS NOT NULL THEN
            RETURN NULL;
        END IF;
        SELECT * INTO v_booking FROM public.booking WHERE id = NEW.booking_id AND deleted_at IS NULL;
    ELSE
        IF NEW.deleted_at IS NOT NULL OR NEW.status NOT IN ('pending', 'confirmed') THEN
            RETURN NULL;
        END IF;
        v_booking := NEW;
    END IF;

    IF v_booking.id IS NULL THEN
        RETURN NULL;
    END IF;

    IF v_booking.status NOT IN ('pending', 'confirmed')
       OR (v_booking.status = 'pending' AND v_booking.expire_at IS NOT NULL AND v_booking.expire_at <= now()) THEN
        RETURN NULL;
    END IF;

    SELECT id, cinema_id, room_no INTO v_showtime
    FROM public.showtime
    WHERE id = v_booking.showtime_id AND deleted_at IS NULL;

    IF NOT FOUND THEN
        RETURN NULL;
    END IF;

    FOR v_row_rec IN
        SELECT DISTINCT "row"
        FROM public.booking_detail
        WHERE booking_id = v_booking.id
          AND status <> 'cancelled'
          AND deleted_at IS NULL
    LOOP
        -- Hai giao dịch chọn ghế khác nhau vẫn có thể cùng tạo ra một ghế lẻ trên hàng này.
        IF NOT pg_try_advisory_xact_lock(
            hashtextextended('booking-gap|' || v_showtime.id::TEXT || '|' || v_row_rec."row", 0)
        ) THEN
            RAISE EXCEPTION 'GHẾ ĐANG BỊ KHÓA (CONCURRENCY LOCK): Hàng ghế "%" đang được cập nhật cho suất chiếu này, vui lòng thử lại!',
                v_row_rec."row";
        END IF;

        v_prev_col := NULL;
        v_empty_run := 0;
        v_empty_col := NULL;
        v_prev_was_this_booking := FALSE;

        FOR v_seat_rec IN
            SELECT
                s.col,
                EXISTS (
                    SELECT 1
                    FROM public.booking_detail bd
                    JOIN public.booking b ON bd.booking_id = b.id
                    WHERE b.showtime_id = v_showtime.id
                      AND bd.cinema_id = s.cinema_id
                      AND bd.room_no = s.room_no
                      AND bd."row" = s."row"
                      AND bd.col = s.col
                      AND bd.status <> 'cancelled'
                      AND bd.deleted_at IS NULL
                      AND b.deleted_at IS NULL
                      AND (
                          b.status = 'confirmed'
                          OR (b.status = 'pending' AND (b.expire_at IS NULL OR b.expire_at > now()))
                      )
                ) AS is_occupied,
                EXISTS (
                    SELECT 1
                    FROM public.booking_detail bd2
                    WHERE bd2.booking_id = v_booking.id
                      AND bd2.cinema_id = s.cinema_id
                      AND bd2.room_no = s.room_no
                      AND bd2."row" = s."row"
                      AND bd2.col = s.col
                      AND bd2.status <> 'cancelled'
                      AND bd2.deleted_at IS NULL
                ) AS is_this_booking
            FROM public.seat s
            WHERE s.cinema_id = v_showtime.cinema_id
              AND s.room_no = v_showtime.room_no
              AND s."row" = v_row_rec."row"
              AND s.deleted_at IS NULL
            ORDER BY s.col ASC
        LOOP
            -- Cột bị ngắt đánh dấu lối đi hoặc chỗ không còn ghế.
            IF v_seat_rec.col > v_prev_col + 1 THEN
                IF v_empty_run = 1 AND v_prev_was_this_booking THEN
                    RAISE EXCEPTION 'VI PHẠM QUY TẮC KHÔNG ĐỂ TRỐNG 1 GHẾ LẺ: Ghế %-% bị bỏ trống sát lối đi!',
                        v_row_rec."row", v_empty_col;
                END IF;
                v_empty_run := 0;
                v_prev_was_this_booking := FALSE;
            END IF;
            v_prev_col := v_seat_rec.col;

            IF NOT v_seat_rec.is_occupied THEN
                v_empty_run := v_empty_run + 1;
                v_empty_col := v_seat_rec.col;
            ELSE
                IF v_empty_run = 1 AND (v_seat_rec.is_this_booking OR v_prev_was_this_booking) THEN
                    RAISE EXCEPTION 'VI PHẠM QUY TẮC KHÔNG ĐỂ TRỐNG 1 GHẾ LẺ: Việc chọn ghế ở hàng "%" để lại đúng 1 ghế trống lẻ (ghế %-%). Vui lòng chọn ghế liền kề!',
                        v_row_rec."row", v_row_rec."row", v_empty_col;
                END IF;
                v_empty_run := 0;
                v_prev_was_this_booking := v_seat_rec.is_this_booking;
            END IF;
        END LOOP;

        IF v_empty_run = 1 AND v_prev_was_this_booking THEN
            RAISE EXCEPTION 'VI PHẠM QUY TẮC KHÔNG ĐỂ TRỐNG 1 GHẾ LẺ: Việc chọn ghế ở hàng "%" để lại đúng 1 ghế trống lẻ sát lối đi (ghế %-%). Vui lòng chọn ghế liền kề!',
                v_row_rec."row", v_row_rec."row", v_empty_col;
        END IF;
    END LOOP;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS TRG_check_single_seat_gap_detail ON public.booking_detail;
CREATE CONSTRAINT TRIGGER TRG_check_single_seat_gap_detail
AFTER INSERT OR UPDATE OF cinema_id, room_no, "row", col, booking_id, status, deleted_at
ON public.booking_detail
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_check_single_seat_gap();

DROP TRIGGER IF EXISTS TRG_check_single_seat_gap_booking ON public.booking;
CREATE CONSTRAINT TRIGGER TRG_check_single_seat_gap_booking
AFTER UPDATE OF status, showtime_id, expire_at, deleted_at
ON public.booking
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_check_single_seat_gap();


-- =============================================================================
-- MỤC 2.2.2: TRIGGER TÍNH TOÁN THUỘC TÍNH DẪN XUẤT (booking.final_amount)
-- Nguyên tắc phụ thuộc:
--   1. Khóa dòng public.booking bằng FOR UPDATE chống lost update
--   2. Bỏ qua nếu đã xóa mềm hoặc ở trạng thái kết thúc (cancelled/expired/refunded)
--   3. Tính thuộc tính cơ sở dẫn xuất B1 (ticket_total) & B2 (combo_total) trước
--   4. Sau đó mới tính A (final_amount) & points_earned
-- =============================================================================
CREATE OR REPLACE FUNCTION public.fn_recalculate_booking_totals(p_booking_id UUID)
RETURNS VOID AS $$
DECLARE
    v_is_deleted BOOLEAN;
    v_status public.booking_status_enum;
    v_ticket_total NUMERIC(12,2) := 0;
    v_combo_total NUMERIC(12,2) := 0;
    v_discount NUMERIC(12,2) := 0;
    v_points_used INT := 0;
    v_final_amount NUMERIC(12,2) := 0;
    v_points_earned INT := 0;
BEGIN
    IF current_setting('app.seeding_mode', true) = 'on' THEN
        RETURN;
    END IF;

    -- Khóa dòng booking bằng FOR UPDATE để tránh lost update khi booking_detail & booking_combo ghi đồng thời
    SELECT (deleted_at IS NOT NULL), status, COALESCE(discount_amount, 0), COALESCE(points_used, 0)
    INTO v_is_deleted, v_status, v_discount, v_points_used
    FROM public.booking
    WHERE id = p_booking_id
    FOR UPDATE;

    IF NOT FOUND
       OR v_is_deleted IS TRUE
       OR v_status IN ('refunded', 'cancelled', 'expired') THEN
        RETURN;
    END IF;

    -- Bước 1: Tính B1 (ticket_total) trước
    SELECT COALESCE(SUM(price), 0)
    INTO v_ticket_total
    FROM public.booking_detail
    WHERE booking_id = p_booking_id
      AND status <> 'cancelled'
      AND deleted_at IS NULL;

    -- Bước 2: Tính B2 (combo_total) trước
    SELECT COALESCE(SUM(subtotal), 0)
    INTO v_combo_total
    FROM public.booking_combo
    WHERE booking_id = p_booking_id
      AND deleted_at IS NULL;

    -- Bước 3: Tính thuộc tính dẫn xuất A (final_amount) từ B1 & B2 vừa tính
    v_final_amount := GREATEST(0, (v_ticket_total + v_combo_total) - v_discount - (v_points_used * 1000));
    v_points_earned := FLOOR(v_final_amount * 0.05 / 1000);

    UPDATE public.booking
    SET ticket_total  = v_ticket_total,
        combo_total   = v_combo_total,
        final_amount  = v_final_amount,
        points_earned = v_points_earned,
        updated_at    = now()
    WHERE id = p_booking_id;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION public.fn_trg_sync_detail_totals()
RETURNS TRIGGER AS $$
DECLARE
    v_target_booking_id UUID;
BEGIN
    v_target_booking_id := CASE WHEN TG_OP = 'DELETE' THEN OLD.booking_id ELSE NEW.booking_id END;
    PERFORM public.fn_recalculate_booking_totals(v_target_booking_id);

    IF TG_OP = 'UPDATE' AND OLD.booking_id <> NEW.booking_id THEN
        PERFORM public.fn_recalculate_booking_totals(OLD.booking_id);
    END IF;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS TRG_sync_booking_ticket_total ON public.booking_detail;
CREATE TRIGGER TRG_sync_booking_ticket_total
AFTER INSERT OR UPDATE OF price, status, deleted_at, booking_id OR DELETE
ON public.booking_detail
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_sync_detail_totals();

CREATE OR REPLACE FUNCTION public.fn_trg_sync_combo_totals()
RETURNS TRIGGER AS $$
DECLARE
    v_target_booking_id UUID;
BEGIN
    v_target_booking_id := CASE WHEN TG_OP = 'DELETE' THEN OLD.booking_id ELSE NEW.booking_id END;
    PERFORM public.fn_recalculate_booking_totals(v_target_booking_id);

    IF TG_OP = 'UPDATE' AND OLD.booking_id <> NEW.booking_id THEN
        PERFORM public.fn_recalculate_booking_totals(OLD.booking_id);
    END IF;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS TRG_sync_booking_combo_total ON public.booking_combo;
CREATE TRIGGER TRG_sync_booking_combo_total
AFTER INSERT OR UPDATE OF subtotal, quantity, unit_price, deleted_at, booking_id OR DELETE
ON public.booking_combo
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_sync_combo_totals();

-- Bao phủ cả INSERT trực tiếp & UPDATE trên public.booking (đồng bộ booking_time <-> created_at)
CREATE OR REPLACE FUNCTION public.fn_trg_sync_booking_derived_fields()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        NEW.booking_time := COALESCE(NEW.booking_time, NEW.created_at, now());
        NEW.created_at   := NEW.booking_time;
    END IF;

    IF current_setting('app.seeding_mode', true) = 'on'
       OR NEW.deleted_at IS NOT NULL
       OR NEW.status IN ('refunded', 'cancelled', 'expired') THEN
        RETURN NEW;
    END IF;

    IF pg_trigger_depth() <= 1 THEN
        NEW.final_amount := GREATEST(
            0,
            (COALESCE(NEW.ticket_total, 0) + COALESCE(NEW.combo_total, 0))
            - COALESCE(NEW.discount_amount, 0)
            - (COALESCE(NEW.points_used, 0) * 1000)
        );
        NEW.points_earned := FLOOR(NEW.final_amount * 0.05 / 1000);
        NEW.updated_at := now();
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS TRG_sync_booking_direct_update ON public.booking;
DROP TRIGGER IF EXISTS TRG_sync_booking_derived_fields ON public.booking;
CREATE TRIGGER TRG_sync_booking_derived_fields
BEFORE INSERT OR UPDATE OF ticket_total, combo_total, discount_amount, points_used
ON public.booking
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_sync_booking_derived_fields();

-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 5: BOOKING, COMBO & PAYMENT (THÀNH VIÊN 5)
-- FILE: 04_booking_module_triggers.sql
-- YÊU CẦU: Mục 2.2.1 (Trigger ràng buộc nghiệp vụ & Concurrency Record Lock)
--        & Mục 2.2.2 (Trigger thuộc tính dẫn xuất)
-- =============================================================================

SET client_encoding = 'UTF8';

-- =============================================================================
-- MỤC 2.2.1: TRIGGER KIỂM TRA RÀNG BUỘC NGHIỆP VỤ & LOCKING RECORD DATABASE
-- Ràng buộc được thực thi:
--   1. Khóa bản ghi ghế bằng SELECT ... FOR UPDATE NOWAIT để chặn 2 giao dịch
--      đồng thời đặt cùng 1 ghế tại cùng thời điểm (Atomic Concurrency Locking).
--   2. Chống đặt trùng ghế trong cùng một suất chiếu giữa các đơn hợp lệ.
--   3. Ghế phải thuộc đúng phòng chiếu của suất chiếu.
--   4. Giới hạn tối đa 8 vé active trong một đơn đặt vé (chống đầu cơ).
--   5. Kiểm tra sức chứa phòng chiếu (Capacity Constraint).
--   6. Không cho thêm/kích hoạt ghế vào đơn đã cancelled/expired/refunded.
-- =============================================================================
CREATE OR REPLACE FUNCTION public.fn_trg_prevent_seat_double_booking()
RETURNS TRIGGER AS $$
DECLARE
    v_showtime_id UUID;
    v_booking_status public.booking_status_enum;
    v_current_booking_code VARCHAR(50);
    v_showtime_room_id UUID;
    v_seat_room_id UUID;
    v_conflict_booking_code VARCHAR(50);
    v_seat_label VARCHAR(50);
    v_tickets_in_booking INT;
    v_room_capacity INT;
    v_booked_in_showtime INT;
BEGIN
    -- Bỏ qua kiểm tra khi vé đang bị hủy hoặc đang xóa mềm
    IF NEW.status = 'cancelled' OR NEW.deleted_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    -- 1. Lấy thông tin booking & suất chiếu
    SELECT b.showtime_id, b.status, b.booking_code, st.room_id
    INTO v_showtime_id, v_booking_status, v_current_booking_code, v_showtime_room_id
    FROM public.booking b
    JOIN public.showtime st ON b.showtime_id = st.id
    WHERE b.id = NEW.booking_id AND b.deleted_at IS NULL;

    IF v_showtime_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi toàn vẹn: Không tìm thấy đơn đặt vé ID "%" hợp lệ!', NEW.booking_id;
    END IF;

    IF v_booking_status IN ('cancelled', 'expired', 'refunded') THEN
        RAISE EXCEPTION 'Không thể thêm/kích hoạt ghế: Đơn đặt vé "%" đang ở trạng thái "%"!',
            v_current_booking_code, v_booking_status;
    END IF;

    -- 2. KHÓA BẢN GHI GHẾ Ở MỨC DATABASE (Record-Level Locking với FOR UPDATE NOWAIT)
    -- Đảm bảo 2 người không thể đặt cùng 1 ghế tại cùng 1 thời điểm
    BEGIN
        SELECT room_id INTO v_seat_room_id
        FROM public.seat
        WHERE id = NEW.seat_id AND deleted_at IS NULL
        FOR UPDATE NOWAIT;
    EXCEPTION
        WHEN lock_not_available THEN
            RAISE EXCEPTION 'GHẾ ĐANG BỊ KHÓA (CONCURRENCY LOCK): Ghế "%" (ID: %) đang được khách hàng khác giữ trong giao dịch đồng thời, vui lòng chọn ghế khác!',
                COALESCE(NEW.seat_label, ''), NEW.seat_id;
    END;

    IF v_seat_room_id IS NULL THEN
        RAISE EXCEPTION 'Không tìm thấy ghế với ID "%"!', NEW.seat_id;
    END IF;

    IF v_seat_room_id <> v_showtime_room_id THEN
        RAISE EXCEPTION 'SAI PHÒNG CHIẾU: Ghế "%" (ID: %) không thuộc phòng chiếu của suất chiếu đơn "%"!',
            COALESCE(NEW.seat_label, ''), NEW.seat_id, v_current_booking_code;
    END IF;

    -- 3. Ràng buộc giới hạn số lượng vé tối đa 8 vé trong 1 đơn đặt vé
    IF TG_OP = 'INSERT' OR (TG_OP = 'UPDATE' AND OLD.status = 'cancelled') THEN
        SELECT COUNT(*) INTO v_tickets_in_booking
        FROM public.booking_detail
        WHERE booking_id = NEW.booking_id
          AND status <> 'cancelled'
          AND deleted_at IS NULL
          AND id <> COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

        IF v_tickets_in_booking >= 8 THEN
            RAISE EXCEPTION 'VƯỢT GIỚI HẠN SỐ VÉ: Mỗi đơn đặt vé chỉ được phép đặt tối đa 8 ghế (Đơn "%" đã có % ghế)!',
                v_current_booking_code, v_tickets_in_booking;
        END IF;
    END IF;

    -- 4. Kiểm tra ghế này đã được đơn hợp lệ khác giữ/mua trong cùng suất chiếu chưa
    SELECT b.booking_code, bd.seat_label
    INTO v_conflict_booking_code, v_seat_label
    FROM public.booking_detail bd
    JOIN public.booking b ON bd.booking_id = b.id
    WHERE b.showtime_id = v_showtime_id
      AND bd.seat_id = NEW.seat_id
      AND bd.status <> 'cancelled'
      AND bd.deleted_at IS NULL
      AND b.deleted_at IS NULL
      AND b.id <> NEW.booking_id
      AND (
          b.status = 'confirmed'
          OR (b.status = 'pending' AND (b.expired_at IS NULL OR b.expired_at > now()))
      )
    LIMIT 1;

    IF v_conflict_booking_code IS NOT NULL THEN
        RAISE EXCEPTION 'XUNG ĐỘT GHẾ: Ghế "%" (ID: %) trong suất chiếu này đã được đặt hoặc đang giữ chỗ bởi đơn vé "%"!',
            COALESCE(NEW.seat_label, v_seat_label), NEW.seat_id, v_conflict_booking_code;
    END IF;

    -- 5. Ràng buộc sức chứa vật lý phòng chiếu (Capacity Constraint)
    SELECT COUNT(*) INTO v_room_capacity
    FROM public.seat
    WHERE room_id = v_showtime_room_id AND deleted_at IS NULL;

    SELECT COUNT(*) INTO v_booked_in_showtime
    FROM public.booking_detail bd
    JOIN public.booking b ON bd.booking_id = b.id
    WHERE b.showtime_id = v_showtime_id
      AND bd.status <> 'cancelled'
      AND bd.deleted_at IS NULL
      AND b.deleted_at IS NULL
      AND bd.id <> COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID)
      AND (
          b.status = 'confirmed'
          OR (b.status = 'pending' AND (b.expired_at IS NULL OR b.expired_at > now()))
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
BEFORE INSERT OR UPDATE OF seat_id, booking_id, status, deleted_at
ON public.booking_detail
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_prevent_seat_double_booking();


-- =============================================================================
-- MỤC 2.2.1 (BỔ SUNG): TRIGGER KIỂM TRA NGHIỆP VỤ THANH TOÁN TRÊN BẢNG PAYMENT
-- =============================================================================
CREATE OR REPLACE FUNCTION public.fn_trg_validate_payment_before_write()
RETURNS TRIGGER AS $$
DECLARE
    v_booking RECORD;
    v_already_paid NUMERIC(12,2) := 0;
BEGIN
    -- Cho phép xóa mềm khi đang seeding hoặc sp_delete_booking cập nhật deleted_at
    IF NEW.deleted_at IS NOT NULL OR current_setting('app.seeding_mode', true) = 'on' THEN
        RETURN NEW;
    END IF;

    SELECT id, booking_code, status, final_amount, deleted_at
    INTO v_booking
    FROM public.booking
    WHERE id = NEW.booking_id;

    IF v_booking.id IS NULL OR v_booking.deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'Lỗi thanh toán: Đơn đặt vé ID "%" không tồn tại hoặc đã bị xóa!', NEW.booking_id;
    END IF;

    IF TG_OP = 'INSERT' THEN
        IF v_booking.status IN ('cancelled', 'expired') THEN
            RAISE EXCEPTION 'Không thể thanh toán: Đơn đặt vé "%" đã ở trạng thái "%"!',
                v_booking.booking_code, v_booking.status;
        END IF;

        IF NEW.status = 'success' THEN
            SELECT COALESCE(SUM(amount), 0) INTO v_already_paid
            FROM public.payment
            WHERE booking_id = NEW.booking_id
              AND status = 'success'
              AND deleted_at IS NULL;

            IF v_booking.status = 'confirmed' AND v_already_paid >= v_booking.final_amount THEN
                RAISE EXCEPTION 'THANH TOÁN TRÙNG LẶP: Đơn vé "%" đã được thanh toán đủ (% VNĐ)!',
                    v_booking.booking_code, v_already_paid;
            END IF;
        END IF;

        IF NEW.status = 'success' AND NEW.paid_at IS NULL THEN
            NEW.paid_at := now();
        END IF;
    ELSIF TG_OP = 'UPDATE' THEN
        IF OLD.status = 'success' AND NEW.status IN ('pending', 'failed') THEN
            RAISE EXCEPTION 'Không thể hoàn tác trạng thái giao dịch đã thanh toán thành công sang "%", chỉ hỗ trợ chuyển sang "refunded"!', NEW.status;
        END IF;

        IF NEW.status = 'success' AND NEW.paid_at IS NULL THEN
            NEW.paid_at := now();
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS TRG_validate_payment_before_write ON public.payment;
CREATE TRIGGER TRG_validate_payment_before_write
BEFORE INSERT OR UPDATE
ON public.payment
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_validate_payment_before_write();


-- =============================================================================
-- MỤC 2.2.2: TRIGGER TÍNH TOÁN THUỘC TÍNH DẪN XUẤT (DERIVED ATTRIBUTE TRIGGER)
-- Thứ tự phụ thuộc:
--   - B1: ticket_total = SUM(booking_detail.price WHERE status <> 'cancelled' AND deleted_at IS NULL)
--   - B2: combo_total  = SUM(booking_combo.subtotal WHERE deleted_at IS NULL)
--   - A : final_amount = GREATEST(0, B1 + B2 - discount_amount - points_used * 1000)
--   - C : points_earned = FLOOR(A * 0.05 / 1000)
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

    -- Nếu đơn đã bị xóa mềm hoặc đã hoàn tiền -> giữ nguyên snapshot lịch sử tài chính
    SELECT (deleted_at IS NOT NULL), status, COALESCE(discount_amount, 0), COALESCE(points_used, 0)
    INTO v_is_deleted, v_status, v_discount, v_points_used
    FROM public.booking
    WHERE id = p_booking_id;

    IF v_is_deleted IS NULL OR v_is_deleted IS TRUE OR v_status = 'refunded' THEN
        RETURN;
    END IF;

    -- Bước 1: Tính B1 (ticket_total)
    SELECT COALESCE(SUM(price), 0)
    INTO v_ticket_total
    FROM public.booking_detail
    WHERE booking_id = p_booking_id
      AND status <> 'cancelled'
      AND deleted_at IS NULL;

    -- Bước 2: Tính B2 (combo_total)
    SELECT COALESCE(SUM(subtotal), 0)
    INTO v_combo_total
    FROM public.booking_combo
    WHERE booking_id = p_booking_id
      AND deleted_at IS NULL;

    -- Bước 3: Tính A (final_amount) từ B1 & B2 vừa tính
    v_final_amount := GREATEST(0, (v_ticket_total + v_combo_total) - v_discount - (v_points_used * 1000));

    -- Bước 4: Tính C (points_earned)
    v_points_earned := FLOOR(v_final_amount * 0.05 / 1000);

    UPDATE public.booking
    SET ticket_total = v_ticket_total,
        combo_total = v_combo_total,
        final_amount = v_final_amount,
        points_earned = v_points_earned,
        updated_at = now()
    WHERE id = p_booking_id;
END;
$$ LANGUAGE plpgsql;

-- Bảo vệ đơn đã confirmed/refunded không cho sửa vé/combo (trừ seeding / xóa mềm / soát vé)
CREATE OR REPLACE FUNCTION public.fn_trg_guard_immutable_confirmed_items()
RETURNS TRIGGER AS $$
DECLARE
    v_target_booking_id UUID;
    v_status public.booking_status_enum;
    v_booking_code VARCHAR(50);
    v_booking_deleted_at TIMESTAMPTZ;
BEGIN
    IF current_setting('app.seeding_mode', true) = 'on' THEN
        IF TG_TABLE_NAME = 'booking_combo' AND TG_OP IN ('INSERT', 'UPDATE') THEN
            NEW.subtotal := NEW.quantity * NEW.unit_price;
        END IF;
        RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
    END IF;

    v_target_booking_id := CASE WHEN TG_OP = 'DELETE' THEN OLD.booking_id ELSE NEW.booking_id END;

    SELECT status, booking_code, deleted_at
    INTO v_status, v_booking_code, v_booking_deleted_at
    FROM public.booking
    WHERE id = v_target_booking_id;

    -- Cho phép cập nhật xóa mềm bảng con nếu booking cha đã được đánh dấu xóa mềm
    IF TG_OP = 'UPDATE' AND v_booking_deleted_at IS NOT NULL AND NEW.deleted_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    IF v_status IN ('confirmed', 'refunded') THEN
        IF TG_TABLE_NAME = 'booking_detail' AND TG_OP = 'UPDATE'
           AND OLD.price = NEW.price AND OLD.seat_id = NEW.seat_id AND OLD.booking_id = NEW.booking_id
           AND OLD.status = 'active' AND NEW.status = 'used' THEN
            RETURN NEW;
        END IF;

        RAISE EXCEPTION 'KHÓA HÓA ĐƠN: Không thể thêm/sửa/xóa chi tiết khi đơn vé "%" đã ở trạng thái "%"!',
            v_booking_code, v_status;
    END IF;

    IF TG_TABLE_NAME = 'booking_combo' AND TG_OP IN ('INSERT', 'UPDATE') THEN
        NEW.subtotal := NEW.quantity * NEW.unit_price;
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS TRG_guard_booking_detail_immutable ON public.booking_detail;
CREATE TRIGGER TRG_guard_booking_detail_immutable
BEFORE INSERT OR UPDATE OR DELETE
ON public.booking_detail
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_guard_immutable_confirmed_items();

DROP TRIGGER IF EXISTS TRG_guard_and_calc_booking_combo ON public.booking_combo;
CREATE TRIGGER TRG_guard_and_calc_booking_combo
BEFORE INSERT OR UPDATE OR DELETE
ON public.booking_combo
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_guard_immutable_confirmed_items();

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

CREATE OR REPLACE FUNCTION public.fn_trg_sync_booking_direct_update()
RETURNS TRIGGER AS $$
BEGIN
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
CREATE TRIGGER TRG_sync_booking_direct_update
BEFORE UPDATE OF ticket_total, combo_total, discount_amount, points_used
ON public.booking
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_sync_booking_direct_update();

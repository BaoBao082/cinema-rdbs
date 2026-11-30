-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 5: BOOKING, COMBO & PAYMENT (THÀNH VIÊN 5)
-- FILE: 03_booking_module_procedures.sql
-- YÊU CẦU: Mục 2.1 (CRUD + Soft Delete trên booking), Mục 2.3 (Query REFCURSOR),
--          Thủ tục đặt ghế Atomic Record Lock & Thủ tục Seeding dữ liệu mẫu.
-- =============================================================================

SET client_encoding = 'UTF8';

-- =============================================================================
-- MỤC 2.1 (1.0 ĐIỂM): STORED PROCEDURES INSERT / UPDATE / DELETE CHO BẢNG BOOKING
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 2.1.1 THỦ TỤC THÊM MỚI ĐƠN ĐẶT VÉ (sp_insert_booking)
-- Kiểm tra đầy đủ:
--   - Mã đặt vé duy nhất (>= 3 ký tự)
--   - User tồn tại & đang active
--   - Số tiền vé/combo/giảm giá >= 0, điểm dùng <= số dư cgv_points
--   - Suất chiếu hợp lệ, đang mở & thời gian chiếu >= now()
--   - Kiểm duyệt độ tuổi khách hàng (users.dob) theo nhãn phân loại phim (movie.rated)
--   - Điều kiện khuyến mãi (hiệu lực, usage_limit, per_user_limit, min_order_amount, trần giảm giá)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_insert_booking(
    p_booking_code VARCHAR(50),
    p_user_id UUID,
    p_showtime_id UUID,
    p_ticket_total NUMERIC,
    p_combo_total NUMERIC DEFAULT 0,
    p_discount_amount NUMERIC DEFAULT 0,
    p_promotion_id UUID DEFAULT NULL,
    p_points_used INT DEFAULT 0,
    INOUT p_new_booking_id UUID DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_active BOOLEAN;
    v_user_name VARCHAR(100);
    v_user_dob DATE;
    v_user_age INT;
    v_user_points INT := 0;
    v_membership_active BOOLEAN;
    v_showtime_active BOOLEAN;
    v_showtime_status public.showtime_status_enum;
    v_showtime_start TIMESTAMPTZ;
    v_movie_name VARCHAR(255);
    v_movie_rated VARCHAR(20);
    v_required_age INT := 0;
    v_promo_active BOOLEAN;
    v_promo_start TIMESTAMPTZ;
    v_promo_end TIMESTAMPTZ;
    v_promo_min_order NUMERIC;
    v_promo_type public.promotion_type_enum;
    v_promo_val NUMERIC;
    v_promo_max_discount NUMERIC;
    v_promo_usage_limit INT;
    v_promo_used_count INT;
    v_promo_per_user_limit INT;
    v_user_promo_uses INT := 0;
    v_gross_total NUMERIC(12,2);
    v_effective_discount NUMERIC(12,2) := 0;
    v_max_allowed_discount NUMERIC(12,2);
    v_calculated_final NUMERIC(12,2);
BEGIN
    -- 1. Validate mã đặt vé
    IF p_booking_code IS NULL OR length(trim(p_booking_code)) < 3 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Mã đặt vé không được để trống và phải có ít nhất 3 ký tự!';
    END IF;

    IF EXISTS (SELECT 1 FROM public.booking WHERE booking_code = trim(p_booking_code)) THEN
        RAISE EXCEPTION 'Lỗi trùng lặp: Mã đặt vé "%" đã tồn tại trong lịch sử hệ thống, vui lòng chọn mã khác!', p_booking_code;
    END IF;

    -- 2. Validate Khách hàng (User)
    IF p_user_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: ID khách hàng (p_user_id) không được để trống!';
    END IF;

    SELECT is_active, name, dob INTO v_user_active, v_user_name, v_user_dob
    FROM public.users
    WHERE id = p_user_id AND deleted_at IS NULL;

    IF v_user_name IS NULL THEN
        RAISE EXCEPTION 'Không tìm thấy: Khách hàng với ID "%" không tồn tại hoặc đã bị xóa!', p_user_id;
    END IF;

    IF v_user_active IS FALSE THEN
        RAISE EXCEPTION 'Tài khoản bị khóa: Khách hàng "%" (ID: %) hiện đang bị vô hiệu hóa, không thể tạo đơn đặt vé!', v_user_name, p_user_id;
    END IF;

    -- 3. Validate các khoản tiền & điểm sử dụng
    IF p_ticket_total IS NULL OR p_ticket_total < 0 THEN
        RAISE EXCEPTION 'Lỗi số tiền: Tổng tiền vé không được nhỏ hơn 0 (Giá trị nhập: %)!', p_ticket_total;
    END IF;

    IF COALESCE(p_combo_total, 0) < 0 THEN
        RAISE EXCEPTION 'Lỗi số tiền: Tổng tiền combo bắp nước không được âm (Giá trị nhập: %)!', p_combo_total;
    END IF;

    IF COALESCE(p_discount_amount, 0) < 0 THEN
        RAISE EXCEPTION 'Lỗi số tiền: Số tiền giảm giá không được âm (Giá trị nhập: %)!', p_discount_amount;
    END IF;

    IF COALESCE(p_points_used, 0) < 0 THEN
        RAISE EXCEPTION 'Lỗi điểm thưởng: Số điểm sử dụng không được âm (Giá trị nhập: %)!', p_points_used;
    END IF;

    -- 4. Validate Suất chiếu (Showtime) & Độ tuổi phim (Age Restriction)
    IF p_showtime_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: ID suất chiếu (p_showtime_id) không được để trống!';
    END IF;

    SELECT st.is_active, st.status, st.start_time, m.name, upper(trim(m.rated))
    INTO v_showtime_active, v_showtime_status, v_showtime_start, v_movie_name, v_movie_rated
    FROM public.showtime st
    JOIN public.movie m ON st.movie_id = m.id
    WHERE st.id = p_showtime_id AND st.deleted_at IS NULL;

    IF v_showtime_start IS NULL THEN
        RAISE EXCEPTION 'Không tìm thấy: Suất chiếu với ID "%" không tồn tại!', p_showtime_id;
    END IF;

    IF v_showtime_active IS FALSE OR v_showtime_status IN ('cancelled', 'ended') THEN
        RAISE EXCEPTION 'Suất chiếu không khả dụng: Suất chiếu "%" đã kết thúc hoặc bị hủy (trạng thái: %)!', p_showtime_id, v_showtime_status;
    END IF;

    IF v_showtime_start < now() THEN
        RAISE EXCEPTION 'Lỗi thời gian: Không thể đặt vé cho suất chiếu đã diễn ra trong quá khứ (Thời gian chiếu: %)!', v_showtime_start;
    END IF;

    -- Kiểm duyệt độ tuổi theo nhãn phân loại phim (P/K/C13/T13/C16/T16/C18/T18)
    v_required_age := CASE
        WHEN v_movie_rated IN ('C18', 'T18') THEN 18
        WHEN v_movie_rated IN ('C16', 'T16') THEN 16
        WHEN v_movie_rated IN ('C13', 'T13') THEN 13
        ELSE 0
    END;

    IF v_required_age > 0 AND v_user_dob IS NOT NULL THEN
        v_user_age := EXTRACT(YEAR FROM age(CURRENT_DATE, v_user_dob))::INT;
        IF v_user_age < v_required_age THEN
            RAISE EXCEPTION 'VI PHẠM ĐỘ TUỔI: Phim "%" gắn nhãn % yêu cầu khán giả từ % tuổi trở lên (Khách hàng "%" hiện % tuổi)!',
                v_movie_name, v_movie_rated, v_required_age, v_user_name, v_user_age;
        END IF;
    END IF;

    v_gross_total := p_ticket_total + COALESCE(p_combo_total, 0);

    -- 5. Kiểm tra số dư điểm trong thẻ hội viên nếu khách dùng điểm đổi tiền
    IF COALESCE(p_points_used, 0) > 0 THEN
        SELECT cgv_points, is_active INTO v_user_points, v_membership_active
        FROM public.membership
        WHERE user_id = p_user_id AND deleted_at IS NULL;

        IF v_membership_active IS NULL THEN
            RAISE EXCEPTION 'Lỗi hội viên: Khách hàng "%" chưa có thẻ thành viên để sử dụng CGV Points!', v_user_name;
        END IF;

        IF v_membership_active IS FALSE THEN
            RAISE EXCEPTION 'Lỗi hội viên: Thẻ thành viên của khách hàng "%" hiện đang bị khóa!', v_user_name;
        END IF;

        IF p_points_used > v_user_points THEN
            RAISE EXCEPTION 'Không đủ điểm: Khách hàng "%" chỉ có % điểm, không thể sử dụng % điểm!',
                v_user_name, v_user_points, p_points_used;
        END IF;
    END IF;

    -- 6. Validate Mã khuyến mãi & Tính giảm giá
    IF p_promotion_id IS NOT NULL THEN
        SELECT is_active, start_date, end_date, min_order_amount,
               type, discount_value, max_discount_amount,
               usage_limit, used_count, per_user_limit
        INTO v_promo_active, v_promo_start, v_promo_end, v_promo_min_order,
             v_promo_type, v_promo_val, v_promo_max_discount,
             v_promo_usage_limit, v_promo_used_count, v_promo_per_user_limit
        FROM public.promotion
        WHERE id = p_promotion_id AND deleted_at IS NULL;

        IF v_promo_active IS NULL THEN
            RAISE EXCEPTION 'Không tìm thấy: Mã khuyến mãi với ID "%" không tồn tại!', p_promotion_id;
        END IF;

        IF v_promo_active IS FALSE THEN
            RAISE EXCEPTION 'Khuyến mãi không hợp lệ: Chương trình khuyến mãi này hiện đang tạm ngưng!';
        END IF;

        IF now() < v_promo_start OR now() > v_promo_end THEN
            RAISE EXCEPTION 'Hết hiệu lực: Mã khuyến mãi chỉ áp dụng từ % đến %!', v_promo_start, v_promo_end;
        END IF;

        IF v_promo_usage_limit IS NOT NULL AND v_promo_used_count >= v_promo_usage_limit THEN
            RAISE EXCEPTION 'Hết lượt sử dụng: Chương trình khuyến mãi đã đạt giới hạn %/% lượt!', v_promo_used_count, v_promo_usage_limit;
        END IF;

        IF v_promo_per_user_limit IS NOT NULL THEN
            SELECT COUNT(*) INTO v_user_promo_uses
            FROM public.booking
            WHERE user_id = p_user_id
              AND promotion_id = p_promotion_id
              AND status IN ('pending', 'confirmed')
              AND deleted_at IS NULL;

            IF v_user_promo_uses >= v_promo_per_user_limit THEN
                RAISE EXCEPTION 'Vượt giới hạn cá nhân: Khách hàng "%" đã sử dụng mã khuyến mãi này %/% lần cho phép!',
                    v_user_name, v_user_promo_uses, v_promo_per_user_limit;
            END IF;
        END IF;

        IF v_gross_total < COALESCE(v_promo_min_order, 0) THEN
            RAISE EXCEPTION 'Chưa đạt đơn tối thiểu: Tổng đơn (% VNĐ) chưa đạt mức tối thiểu % VNĐ để áp dụng khuyến mãi!',
                v_gross_total, v_promo_min_order;
        END IF;

        IF v_promo_type = 'percentage' THEN
            v_max_allowed_discount := ROUND(v_gross_total * (v_promo_val / 100.0), 2);
            IF v_promo_max_discount IS NOT NULL AND v_max_allowed_discount > v_promo_max_discount THEN
                v_max_allowed_discount := v_promo_max_discount;
            END IF;
        ELSIF v_promo_type = 'fixed_amount' THEN
            v_max_allowed_discount := LEAST(v_gross_total, v_promo_val);
        ELSE
            v_max_allowed_discount := v_gross_total;
        END IF;

        IF COALESCE(p_discount_amount, 0) = 0 THEN
            v_effective_discount := v_max_allowed_discount;
        ELSIF p_discount_amount > v_max_allowed_discount THEN
            RAISE EXCEPTION 'Giảm giá vượt trần: Số tiền giảm nhập (% VNĐ) vượt quá mức tối đa cho phép của mã khuyến mãi (% VNĐ)!',
                p_discount_amount, v_max_allowed_discount;
        ELSE
            v_effective_discount := p_discount_amount;
        END IF;
    ELSE
        IF COALESCE(p_discount_amount, 0) > 0 THEN
            RAISE EXCEPTION 'Lỗi chiết khấu: Không thể nhập số tiền giảm giá (% VNĐ) khi không áp dụng mã khuyến mãi!',
                p_discount_amount;
        END IF;
        v_effective_discount := 0;
    END IF;

    -- 7. Tính toán final_amount an toàn
    v_calculated_final := GREATEST(
        0,
        v_gross_total - v_effective_discount - (COALESCE(p_points_used, 0) * 1000)
    );

    -- 8. Thực hiện INSERT
    p_new_booking_id := COALESCE(p_new_booking_id, public.uuid_generate_v4());

    INSERT INTO public.booking (
        id, created_at, updated_at, booking_code, user_id, showtime_id,
        ticket_total, combo_total, discount_amount, final_amount,
        promotion_id, status, expired_at, points_earned, points_used
    ) VALUES (
        p_new_booking_id,
        now(),
        now(),
        trim(p_booking_code),
        p_user_id,
        p_showtime_id,
        p_ticket_total,
        COALESCE(p_combo_total, 0),
        v_effective_discount,
        v_calculated_final,
        p_promotion_id,
        'pending'::public.booking_status_enum,
        now() + INTERVAL '15 minutes',
        FLOOR(v_calculated_final * 0.05 / 1000),
        COALESCE(p_points_used, 0)
    );

    RAISE NOTICE '>>> Thêm mới đơn đặt vé "%" thành công (ID: %, Phải trả: % VNĐ)',
        trim(p_booking_code), p_new_booking_id, v_calculated_final;
END;
$$;


-- -----------------------------------------------------------------------------
-- 2.1.2 THỦ TỤC CẬP NHẬT ĐƠN ĐẶT VÉ (sp_update_booking)
-- Khi chuyển sang 'confirmed': kiểm tra thêm:
--   - Số lượng ghế Sweetbox phải là số chẵn (chia hết cho 2).
--   - Quy tắc chống lẻ 1 ghế (fn_check_single_empty_seat_for_booking).
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_update_booking(
    p_booking_id UUID,
    p_status VARCHAR(20) DEFAULT NULL,
    p_promotion_id UUID DEFAULT NULL,
    p_clear_promotion BOOLEAN DEFAULT FALSE,
    p_discount_amount NUMERIC DEFAULT NULL,
    p_points_used INT DEFAULT NULL,
    p_expired_at TIMESTAMPTZ DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_booking RECORD;
    v_target_status public.booking_status_enum;
    v_target_promo_id UUID;
    v_target_discount NUMERIC(12,2);
    v_target_points_used INT;
    v_target_expired_at TIMESTAMPTZ;
    v_gross_total NUMERIC(12,2);
    v_promo_active BOOLEAN;
    v_promo_start TIMESTAMPTZ;
    v_promo_end TIMESTAMPTZ;
    v_promo_min_order NUMERIC;
    v_promo_type public.promotion_type_enum;
    v_promo_val NUMERIC;
    v_promo_max_discount NUMERIC;
    v_max_allowed_discount NUMERIC(12,2);
    v_user_points INT := 0;
    v_new_final NUMERIC(12,2);
    v_new_points_earned INT;
    v_sweetbox_cnt INT := 0;
BEGIN
    SELECT * INTO v_booking
    FROM public.booking
    WHERE id = p_booking_id AND deleted_at IS NULL;

    IF v_booking.id IS NULL THEN
        RAISE EXCEPTION 'Không tìm thấy: Đơn đặt vé với ID "%" không tồn tại hoặc đã bị xóa!', p_booking_id;
    END IF;

    IF p_status IS NOT NULL AND length(trim(p_status)) > 0 THEN
        BEGIN
            v_target_status := lower(trim(p_status))::public.booking_status_enum;
        EXCEPTION WHEN OTHERS THEN
            RAISE EXCEPTION 'Trạng thái mới "%" không hợp lệ! Giá trị hợp lệ: pending, confirmed, cancelled, expired, refunded.', p_status;
        END;

        IF v_booking.status <> v_target_status THEN
            IF v_booking.status IN ('confirmed', 'cancelled', 'expired', 'refunded') AND v_target_status = 'pending' THEN
                RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Không thể đưa đơn vé đã kết thúc ("%") quay lại "pending"!', v_booking.status;
            END IF;

            IF v_booking.status IN ('cancelled', 'expired') AND v_target_status IN ('confirmed', 'refunded') THEN
                RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Không thể xác nhận/hoàn tiền cho đơn vé đang ở trạng thái "%"!', v_booking.status;
            END IF;

            IF v_booking.status = 'confirmed' AND v_target_status IN ('cancelled', 'expired') THEN
                RAISE EXCEPTION 'Chính sách không hoàn hủy: Đơn vé "%" đã xác nhận thanh toán ("confirmed"), chỉ có thể chuyển sang "refunded" nếu hoàn tiền!', v_booking.booking_code;
            END IF;

            IF v_booking.status = 'refunded' THEN
                RAISE EXCEPTION 'Đơn vé "%" đã hoàn tiền ("refunded"), không thể thay đổi trạng thái sang "%"!', v_booking.booking_code, v_target_status;
            END IF;
        END IF;
    ELSE
        v_target_status := v_booking.status;
    END IF;

    -- Khi xác nhận sang confirmed: kiểm tra quy tắc ghế Sweetbox chẵn & chống lẻ 1 ghế
    IF v_booking.status <> 'confirmed' AND v_target_status = 'confirmed' THEN
        SELECT COUNT(*) INTO v_sweetbox_cnt
        FROM public.booking_detail bd
        JOIN public.seat s ON bd.seat_id = s.id
        JOIN public.seat_type st ON s.seat_type_id = st.id
        WHERE bd.booking_id = p_booking_id
          AND bd.status <> 'cancelled'
          AND bd.deleted_at IS NULL
          AND st.code = 'sweetbox';

        IF v_sweetbox_cnt > 0 AND (v_sweetbox_cnt % 2 <> 0) THEN
            RAISE EXCEPTION 'VI PHẠM GHẾ ĐÔI SWEETBOX: Số lượng ghế Sweetbox trong đơn "%" phải là số chẵn (hiện có % ghế)!',
                v_booking.booking_code, v_sweetbox_cnt;
        END IF;

        PERFORM public.fn_check_single_empty_seat_for_booking(p_booking_id);
    END IF;

    IF (p_promotion_id IS NOT NULL OR p_clear_promotion IS TRUE OR p_discount_amount IS NOT NULL
        OR p_points_used IS NOT NULL OR p_expired_at IS NOT NULL)
       AND v_booking.status <> 'pending' THEN
        RAISE EXCEPTION 'Không thể chỉnh sửa chi tiết tài chính: Đơn vé "%" đang ở trạng thái "%", chỉ cho phép chỉnh sửa khi đơn đang "pending"!',
            v_booking.booking_code, v_booking.status;
    END IF;

    v_gross_total := v_booking.ticket_total + v_booking.combo_total;

    IF p_clear_promotion IS TRUE THEN
        v_target_promo_id := NULL;
        v_target_discount := 0;
    ELSE
        v_target_promo_id := COALESCE(p_promotion_id, v_booking.promotion_id);
        v_target_discount := COALESCE(p_discount_amount, v_booking.discount_amount);
    END IF;

    IF v_target_discount < 0 THEN
        RAISE EXCEPTION 'Lỗi số tiền: Số tiền giảm giá không được âm (Giá trị: %)!', v_target_discount;
    END IF;

    IF v_target_promo_id IS NOT NULL THEN
        SELECT is_active, start_date, end_date, min_order_amount,
               type, discount_value, max_discount_amount
        INTO v_promo_active, v_promo_start, v_promo_end, v_promo_min_order,
             v_promo_type, v_promo_val, v_promo_max_discount
        FROM public.promotion
        WHERE id = v_target_promo_id AND deleted_at IS NULL;

        IF v_promo_active IS NULL THEN
            RAISE EXCEPTION 'Không tìm thấy: Mã khuyến mãi ID "%" không tồn tại!', v_target_promo_id;
        END IF;

        IF p_promotion_id IS NOT NULL THEN
            IF v_promo_active IS FALSE THEN
                RAISE EXCEPTION 'Khuyến mãi không hợp lệ: Chương trình khuyến mãi đang tạm ngưng áp dụng!';
            END IF;
            IF now() < v_promo_start OR now() > v_promo_end THEN
                RAISE EXCEPTION 'Hết hiệu lực: Mã khuyến mãi chỉ áp dụng từ % đến %!', v_promo_start, v_promo_end;
            END IF;
            IF v_gross_total < COALESCE(v_promo_min_order, 0) THEN
                RAISE EXCEPTION 'Chưa đạt đơn tối thiểu: Tổng đơn (% VNĐ) chưa đạt % VNĐ để áp dụng mã này!',
                    v_gross_total, v_promo_min_order;
            END IF;
        END IF;

        IF v_promo_type = 'percentage' THEN
            v_max_allowed_discount := ROUND(v_gross_total * (v_promo_val / 100.0), 2);
            IF v_promo_max_discount IS NOT NULL AND v_max_allowed_discount > v_promo_max_discount THEN
                v_max_allowed_discount := v_promo_max_discount;
            END IF;
        ELSIF v_promo_type = 'fixed_amount' THEN
            v_max_allowed_discount := LEAST(v_gross_total, v_promo_val);
        ELSE
            v_max_allowed_discount := v_gross_total;
        END IF;

        IF p_promotion_id IS NOT NULL AND p_discount_amount IS NULL THEN
            v_target_discount := v_max_allowed_discount;
        ELSIF v_target_discount > v_max_allowed_discount THEN
            RAISE EXCEPTION 'Giảm giá vượt trần: Số tiền giảm (% VNĐ) vượt quá mức tối đa của khuyến mãi (% VNĐ)!',
                v_target_discount, v_max_allowed_discount;
        END IF;
    ELSIF v_target_discount > 0 THEN
        RAISE EXCEPTION 'Lỗi chiết khấu: Không thể áp dụng giảm giá (% VNĐ) khi đơn vé không có mã khuyến mãi!', v_target_discount;
    END IF;

    v_target_points_used := COALESCE(p_points_used, v_booking.points_used);
    IF v_target_points_used < 0 THEN
        RAISE EXCEPTION 'Lỗi điểm thưởng: Số điểm sử dụng không được âm (Giá trị: %)!', v_target_points_used;
    END IF;

    IF p_points_used IS NOT NULL AND p_points_used > 0 THEN
        SELECT COALESCE(cgv_points, 0) INTO v_user_points
        FROM public.membership
        WHERE user_id = v_booking.user_id AND deleted_at IS NULL;

        IF p_points_used > v_user_points THEN
            RAISE EXCEPTION 'Không đủ điểm: Khách hàng hiện chỉ có % điểm, không thể sử dụng % điểm!',
                v_user_points, p_points_used;
        END IF;
    END IF;

    v_target_expired_at := COALESCE(p_expired_at, v_booking.expired_at);

    v_new_final := GREATEST(0, v_gross_total - v_target_discount - (v_target_points_used * 1000));
    v_new_points_earned := FLOOR(v_new_final * 0.05 / 1000);

    UPDATE public.booking
    SET status = v_target_status,
        promotion_id = v_target_promo_id,
        discount_amount = v_target_discount,
        points_used = v_target_points_used,
        final_amount = v_new_final,
        points_earned = v_new_points_earned,
        expired_at = v_target_expired_at,
        confirmed_at = CASE
            WHEN v_target_status = 'confirmed' AND confirmed_at IS NULL THEN now()
            ELSE confirmed_at
        END,
        updated_at = now()
    WHERE id = p_booking_id;

    RAISE NOTICE '>>> Cập nhật đơn vé "%" thành công (Trạng thái: %, Tổng trả: % VNĐ).',
        v_booking.booking_code, v_target_status, v_new_final;
END;
$$;

CREATE OR REPLACE PROCEDURE public.sp_update_booking_status(
    p_booking_id UUID,
    p_new_status VARCHAR(20)
)
LANGUAGE plpgsql
AS $$
BEGIN
    CALL public.sp_update_booking(p_booking_id => p_booking_id, p_status => p_new_status);
END;
$$;


-- -----------------------------------------------------------------------------
-- 2.1.3 THỦ TỤC XÓA MỀM ĐƠN ĐẶT VÉ (sp_delete_booking - SOFT DELETE)
-- Quy định nghiệp vụ:
--   * ĐƯỢC PHÉP XÓA MỀM:
--     - Đơn ở trạng thái 'pending', 'cancelled', hoặc 'expired' VÀ chưa có payment
--       ở trạng thái 'success' hoặc 'refunded'.
--     - Thao tác: Gán deleted_at = now() trên booking, payment, booking_combo, và
--       gán deleted_at = now(), status = 'cancelled' trên booking_detail để trả ghế.
--     - Bảo toàn nguyên vẹn snapshot số tiền trên bản ghi đã xóa mềm phục vụ kiểm toán.
--   * BỊ CẤM XÓA:
--     - Đơn 'confirmed' hoặc 'refunded', hoặc đã phát sinh payment 'success'/'refunded'.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_delete_booking(
    p_booking_id UUID
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status public.booking_status_enum;
    v_booking_code VARCHAR(50);
    v_has_settled_payment BOOLEAN;
BEGIN
    -- 1. Kiểm tra đơn vé tồn tại và chưa bị xóa mềm
    SELECT status, booking_code INTO v_status, v_booking_code
    FROM public.booking
    WHERE id = p_booking_id AND deleted_at IS NULL;

    IF v_booking_code IS NULL THEN
        RAISE EXCEPTION 'Không tìm thấy: Đơn đặt vé với ID "%" không tồn tại hoặc đã bị xóa mềm trước đó!', p_booking_id;
    END IF;

    -- 2. Chặn xóa đơn đã thanh toán hoặc đã hoàn tiền
    IF v_status = 'confirmed' THEN
        RAISE EXCEPTION 'CHÍNH SÁCH BẢO MẬT TÀI CHÍNH TỪ CHỐI: Không được phép xóa đơn vé "%" đã xác nhận thanh toán (confirmed) nhằm đảm bảo số liệu kế toán và lịch sử soát vé!', v_booking_code;
    END IF;

    IF v_status = 'refunded' THEN
        RAISE EXCEPTION 'CHÍNH SÁCH KẾ TOÁN TỪ CHỐI: Không thể xóa đơn vé "%" đã hoàn tiền (refunded) vì cần lưu trữ hồ sơ đối soát!', v_booking_code;
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.payment
        WHERE booking_id = p_booking_id
          AND deleted_at IS NULL
          AND status IN ('success', 'refunded')
    ) INTO v_has_settled_payment;

    IF v_has_settled_payment THEN
        RAISE EXCEPTION 'Từ chối xóa: Đơn vé "%" có giao dịch thanh toán thành công/hoàn tiền liên kết trong bảng PAYMENT!', v_booking_code;
    END IF;

    -- 3. Thực hiện XÓA MỀM (Soft Delete) theo thứ tự cha -> con để giữ snapshot lịch sử
    UPDATE public.booking
    SET deleted_at = now(),
        status = CASE WHEN status = 'pending' THEN 'cancelled'::public.booking_status_enum ELSE status END,
        updated_at = now()
    WHERE id = p_booking_id;

    UPDATE public.payment
    SET deleted_at = now(),
        updated_at = now()
    WHERE booking_id = p_booking_id AND deleted_at IS NULL;

    UPDATE public.booking_combo
    SET deleted_at = now(),
        updated_at = now()
    WHERE booking_id = p_booking_id AND deleted_at IS NULL;

    UPDATE public.booking_detail
    SET deleted_at = now(),
        status = 'cancelled'::public.booking_detail_status_enum,
        updated_at = now()
    WHERE booking_id = p_booking_id AND deleted_at IS NULL;

    RAISE NOTICE '>>> Đã xóa mềm (Soft Delete) đơn vé "%" và giải phóng ghế (Trạng thái cũ: %).', v_booking_code, v_status;
END;
$$;


-- -----------------------------------------------------------------------------
-- THỦ TỤC BỔ SUNG: ĐẶT GHẾ NGUYÊN TỬ VỚI DATABASE RECORD LOCK (sp_add_booking_seat)
-- Khóa bản ghi ghế bằng FOR UPDATE NOWAIT trước khi INSERT vào booking_detail
-- để đảm bảo 2 người không thể đặt trùng 1 ghế tại cùng 1 thời điểm.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_add_booking_seat(
    p_booking_id UUID,
    p_seat_id UUID,
    INOUT p_new_detail_id UUID DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_booking RECORD;
    v_seat RECORD;
    v_price NUMERIC(12,2);
    v_qr_code VARCHAR(255);
BEGIN
    SELECT b.id, b.booking_code, b.showtime_id, b.status, st.base_price, st.room_id
    INTO v_booking
    FROM public.booking b
    JOIN public.showtime st ON b.showtime_id = st.id
    WHERE b.id = p_booking_id AND b.deleted_at IS NULL;

    IF v_booking.id IS NULL THEN
        RAISE EXCEPTION 'Không tìm thấy: Đơn đặt vé ID "%" không tồn tại hoặc đã bị xóa!', p_booking_id;
    END IF;

    -- Khóa bản ghi ghế bằng FOR UPDATE NOWAIT
    BEGIN
        SELECT s.id, (s.row || s.col) AS seat_label, st_type.name AS seat_type_name,
               st_type.surcharge, s.room_id
        INTO v_seat
        FROM public.seat s
        JOIN public.seat_type st_type ON s.seat_type_id = st_type.id
        WHERE s.id = p_seat_id AND s.deleted_at IS NULL
        FOR UPDATE OF s NOWAIT;
    EXCEPTION
        WHEN lock_not_available THEN
            RAISE EXCEPTION 'GHẾ ĐANG BỊ KHÓA: Ghế đang được khách hàng khác xử lý trong giao dịch đồng thời, vui lòng thử lại!';
    END;

    IF v_seat.id IS NULL THEN
        RAISE EXCEPTION 'Không tìm thấy: Ghế ID "%" không tồn tại!', p_seat_id;
    END IF;

    v_price := COALESCE(v_booking.base_price, 0) + COALESCE(v_seat.surcharge, 0);
    v_qr_code := 'QR-' || v_booking.booking_code || '-' || v_seat.seat_label;
    p_new_detail_id := COALESCE(p_new_detail_id, public.uuid_generate_v4());

    INSERT INTO public.booking_detail (
        id, booking_id, seat_id, seat_label, seat_type, price, status, qr_code
    ) VALUES (
        p_new_detail_id, p_booking_id, p_seat_id, v_seat.seat_label, v_seat.seat_type_name,
        v_price, 'active'::public.booking_detail_status_enum, v_qr_code
    );

    RAISE NOTICE '>>> Đã thêm ghế % (% VNĐ) vào đơn "%".', v_seat.seat_label, v_price, v_booking.booking_code;
END;
$$;


-- -----------------------------------------------------------------------------
-- THỦ TỤC SEEDING DỮ LIỆU MẪU THỰC TẾ (sp_seed_booking_sample_data)
-- Cho phép reset và nạp lại bộ dữ liệu mẫu sạch của Thành viên 5 bất cứ lúc nào.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_seed_booking_sample_data()
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM set_config('app.seeding_mode', 'on', true);

    DELETE FROM public.payment WHERE id IN (
        '0a29e492-2b63-4a0d-a149-13aa79b64454',
        '80b0db4e-139c-487c-bf75-77eaf5e1191c',
        'c9dceffc-2e02-4b1d-b9c8-7168c91fb707',
        'e1111111-1111-4111-a111-111111111111',
        'e2222222-2222-4222-a222-222222222222',
        'e3333333-3333-4333-a333-333333333333'
    ) OR booking_id IN (SELECT id FROM public.booking WHERE booking_code ~ '^(DEMO_|CONFLICT_|SWEET_ODD_|GAP_B02_|TEST_)');
    DELETE FROM public.booking_combo WHERE id IN (
        'b493511c-bbf5-4939-8f25-9f578c23fd3f',
        '22cebe31-6cca-4c42-a830-72ce120eab78',
        '89d719a3-f802-4089-a49c-15b6758da930',
        'c1111111-1111-4111-a111-111111111111',
        'c2222222-2222-4222-a222-222222222222'
    ) OR booking_id IN (SELECT id FROM public.booking WHERE booking_code ~ '^(DEMO_|CONFLICT_|SWEET_ODD_|GAP_B02_|TEST_)');
    DELETE FROM public.booking_detail WHERE id IN (
        'c2fba7e5-d996-4b97-ac74-bba36ea54647',
        '3719de09-5c19-4717-b476-12cf6e81fbc7',
        '7ecdccf1-dacd-464d-83fa-cd0af1db932a',
        'c3c5983d-a496-49c9-9aeb-98fb20e908c6',
        '618d4693-a8cb-486a-991c-8fac3612d00e',
        '4c646a8d-d908-437f-a210-9d6fd66d653d',
        'd1111111-1111-4111-a111-111111111111',
        'd2222222-2222-4222-a222-222222222222',
        'd3333333-3333-4333-a333-333333333333',
        'd4444444-4444-4444-a444-444444444444',
        'd5555555-5555-4555-a555-555555555555',
        'd6666666-6666-4666-a666-666666666666'
    ) OR booking_id IN (SELECT id FROM public.booking WHERE booking_code ~ '^(DEMO_|CONFLICT_|SWEET_ODD_|GAP_B02_|TEST_)');
    DELETE FROM public.booking WHERE id IN (
        '8993f8f5-9255-471f-b9c5-d0daaf04fdf5',
        'ecf3ddb2-70d3-4405-b138-e902f9a3353c',
        '485403d8-6b5f-4719-9455-5fb87cb92f5c',
        'b1111111-1111-4111-a111-111111111111',
        'b2222222-2222-4222-a222-222222222222',
        'b3333333-3333-4333-a333-333333333333',
        'b4444444-4444-4444-a444-444444444444'
    ) OR booking_code ~ '^(DEMO_|CONFLICT_|SWEET_ODD_|GAP_B02_|TEST_)';

    INSERT INTO public.booking (
        id, created_at, updated_at, booking_code, user_id, showtime_id,
        ticket_total, combo_total, discount_amount, final_amount,
        promotion_id, status, expired_at, confirmed_at, points_earned, points_used
    ) VALUES
    ('8993f8f5-9255-471f-b9c5-d0daaf04fdf5', '2026-11-02 17:02:53.984+07', '2026-11-02 17:02:53.984+07', 'CGV2026000001', 'bb656c14-68e8-4803-a80e-b2ac4e8804a9', '40dce532-a6b9-455f-83d3-987cefe55d9a', 180000.00, 89000.00, 53800.00, 215200.00, 'a3d45699-819d-43ce-945f-3b5c9a06d076', 'confirmed', NULL, '2026-11-02 17:02:53.984+07', 10, 0),
    ('ecf3ddb2-70d3-4405-b138-e902f9a3353c', '2026-11-02 17:05:10.000+07', '2026-11-02 17:05:10.000+07', 'CGV2026000002', '93852855-f0a3-4a81-a1b1-d3af94e8e74f', 'dfc5161c-d539-418d-a4e6-0229adce3c2d', 180000.00, 119000.00, 0.00, 299000.00, NULL, 'confirmed', NULL, '2026-11-02 17:05:10.000+07', 14, 0),
    ('485403d8-6b5f-4719-9455-5fb87cb92f5c', '2026-11-02 17:12:30.000+07', '2026-11-02 17:12:30.000+07', 'CGV2026000003', '6d6512bc-4edf-4e58-84de-1875da7e66fa', 'dbc92dbe-d49f-4d04-8e2e-41810f620082', 180000.00, 199000.00, 0.00, 379000.00, NULL, 'confirmed', NULL, '2026-11-02 17:12:30.000+07', 18, 0),
    ('b1111111-1111-4111-a111-111111111111', '2026-11-05 10:30:00+07', '2026-11-05 10:35:00+07', 'CGV2026000004', 'bb656c14-68e8-4803-a80e-b2ac4e8804a9', '03a83c91-fc4e-4211-b989-4f363ebc884a', 220000.00, 159000.00, 50000.00, 329000.00, 'b5e7c943-91b6-4f4a-9846-a92fef15a242', 'confirmed', NULL, '2026-11-05 10:35:00+07', 16, 0),
    ('b2222222-2222-4222-a222-222222222222', now(), now(), 'CGV2026000005', '93852855-f0a3-4a81-a1b1-d3af94e8e74f', '90359f2d-ff72-4a20-9118-c2601fa82aad', 90000.00, 65000.00, 0.00, 155000.00, NULL, 'pending', now() + INTERVAL '15 minutes', NULL, 7, 0),
    ('b3333333-3333-4333-a333-333333333333', '2026-11-01 08:00:00+07', '2026-11-01 08:20:00+07', 'CGV2026000006', '6d6512bc-4edf-4e58-84de-1875da7e66fa', '40dce532-a6b9-455f-83d3-987cefe55d9a', 0.00, 0.00, 0.00, 0.00, NULL, 'cancelled', '2026-11-01 08:15:00+07', NULL, 0, 0),
    ('b4444444-4444-4444-a444-444444444444', '2026-11-02 19:00:00+07', '2026-11-02 19:30:00+07', 'BETA2026000007', '11111111-1111-4111-a111-111111111104', '55555555-5555-4555-a555-555555555501', 230000.00, 0.00, 0.00, 230000.00, NULL, 'refunded', NULL, '2026-11-02 19:05:00+07', 0, 0);

    INSERT INTO public.booking_detail (id, created_at, updated_at, booking_id, seat_id, seat_label, seat_type, price, status, qr_code) VALUES
    ('c2fba7e5-d996-4b97-ac74-bba36ea54647', '2026-11-02 17:02:53.984+07', '2026-11-02 17:02:53.984+07', '8993f8f5-9255-471f-b9c5-d0daaf04fdf5', 'ef1a3285-bf57-406a-a188-4d86e81afe5a', 'A01', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000001-A01'),
    ('3719de09-5c19-4717-b476-12cf6e81fbc7', '2026-11-02 17:02:53.984+07', '2026-11-02 17:02:53.984+07', '8993f8f5-9255-471f-b9c5-d0daaf04fdf5', '9e5a1fa8-265b-4c06-99a8-cc6dbd221059', 'A02', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000001-A02'),
    ('7ecdccf1-dacd-464d-83fa-cd0af1db932a', '2026-11-02 17:05:10.000+07', '2026-11-02 17:05:10.000+07', 'ecf3ddb2-70d3-4405-b138-e902f9a3353c', '63b41e1e-4b68-477f-a398-c6aef954fc47', 'A03', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000002-A03'),
    ('c3c5983d-a496-49c9-9aeb-98fb20e908c6', '2026-11-02 17:05:10.000+07', '2026-11-02 17:05:10.000+07', 'ecf3ddb2-70d3-4405-b138-e902f9a3353c', 'ac306134-15da-46f2-85a2-bd4c83d6d9b7', 'A04', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000002-A04'),
    ('618d4693-a8cb-486a-991c-8fac3612d00e', '2026-11-02 17:12:30.000+07', '2026-11-02 17:12:30.000+07', '485403d8-6b5f-4719-9455-5fb87cb92f5c', 'd9111a3c-8b5b-466c-a63c-2c317cdd09cd', 'A05', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000003-A05'),
    ('4c646a8d-d908-437f-a210-9d6fd66d653d', '2026-11-02 17:12:30.000+07', '2026-11-02 17:12:30.000+07', '485403d8-6b5f-4719-9455-5fb87cb92f5c', 'f9b993eb-7b07-43a4-bf3f-f8c4358db93f', 'A06', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000003-A06'),
    ('d1111111-1111-4111-a111-111111111111', '2026-11-05 10:30:00+07', '2026-11-05 10:30:00+07', 'b1111111-1111-4111-a111-111111111111', 'b1c94372-26a1-4322-af12-a9dc102d3b63', 'D01', 'Ghế VIP', 110000.00, 'active', 'QR-CGV2026000004-D01'),
    ('d2222222-2222-4222-a222-222222222222', '2026-11-05 10:30:00+07', '2026-11-05 10:30:00+07', 'b1111111-1111-4111-a111-111111111111', 'cbdd32ca-2552-4658-8838-53190b76989f', 'D02', 'Ghế VIP', 110000.00, 'active', 'QR-CGV2026000004-D02'),
    ('d3333333-3333-4333-a333-333333333333', now(), now(), 'b2222222-2222-4222-a222-222222222222', 'b3879450-b3fa-490a-9e5b-2efdd45ef1ad', 'B01', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000005-B01'),
    ('d4444444-4444-4444-a444-444444444444', '2026-11-01 08:00:00+07', '2026-11-01 08:20:00+07', 'b3333333-3333-4333-a333-333333333333', 'ef1a3285-bf57-406a-a188-4d86e81afe5a', 'A01', 'Ghế thường', 90000.00, 'cancelled', 'QR-CGV2026000006-A01'),
    ('d5555555-5555-4555-a555-555555555555', '2026-11-02 19:00:00+07', '2026-11-02 19:30:00+07', 'b4444444-4444-4444-a444-444444444444', 'f09c2497-9629-4d0f-856e-0e70d4e2ad0d', 'D01', 'Ghế VIP', 115000.00, 'cancelled', 'QR-BETA2026000007-D01'),
    ('d6666666-6666-4666-a666-666666666666', '2026-11-02 19:00:00+07', '2026-11-02 19:30:00+07', 'b4444444-4444-4444-a444-444444444444', 'aaefdc33-2930-45ac-be6d-8db49dbef8a0', 'D02', 'Ghế VIP', 115000.00, 'cancelled', 'QR-BETA2026000007-D02');

    INSERT INTO public.booking_combo (id, created_at, updated_at, booking_id, combo_id, quantity, unit_price, subtotal) VALUES
    ('b493511c-bbf5-4939-8f25-9f578c23fd3f', '2026-11-02 17:02:53.984+07', '2026-11-02 17:02:53.984+07', '8993f8f5-9255-471f-b9c5-d0daaf04fdf5', 'cb4fb778-334e-4afe-bdf5-981b8a7f69da', 1, 89000.00, 89000.00),
    ('22cebe31-6cca-4c42-a830-72ce120eab78', '2026-11-02 17:05:10.000+07', '2026-11-02 17:05:10.000+07', 'ecf3ddb2-70d3-4405-b138-e902f9a3353c', 'cc5ef555-dd69-4657-977f-db9b1c244a47', 1, 119000.00, 119000.00),
    ('89d719a3-f802-4089-a49c-15b6758da930', '2026-11-02 17:12:30.000+07', '2026-11-02 17:12:30.000+07', '485403d8-6b5f-4719-9455-5fb87cb92f5c', '56698f25-90b9-43b2-b50b-c4fb132db349', 1, 199000.00, 199000.00),
    ('c1111111-1111-4111-a111-111111111111', '2026-11-05 10:30:00+07', '2026-11-05 10:30:00+07', 'b1111111-1111-4111-a111-111111111111', '012943a4-7c3f-456f-b0f5-446ec2dc71b3', 1, 159000.00, 159000.00),
    ('c2222222-2222-4222-a222-222222222222', now(), now(), 'b2222222-2222-4222-a222-222222222222', 'cb555555-5555-4555-a555-555555555555', 1, 65000.00, 65000.00);

    INSERT INTO public.payment (id, created_at, updated_at, booking_id, method, amount, status, transaction_id, gateway_response, paid_at) VALUES
    ('0a29e492-2b63-4a0d-a149-13aa79b64454', '2026-11-02 17:02:53.984+07', '2026-11-02 17:02:53.984+07', '8993f8f5-9255-471f-b9c5-d0daaf04fdf5', 'momo', 215200.00, 'success', 'MOMO_TXN_20261102_001', '{"partnerCode":"MOMO","resultCode":0,"message":"Successful"}', '2026-11-02 17:02:53.984+07'),
    ('80b0db4e-139c-487c-bf75-77eaf5e1191c', '2026-11-02 17:05:10.000+07', '2026-11-02 17:05:10.000+07', 'ecf3ddb2-70d3-4405-b138-e902f9a3353c', 'vnpay', 299000.00, 'success', 'VNPAY_TXN_20261102_002', '{"vnp_ResponseCode":"00","vnp_Message":"Confirm Success"}', '2026-11-02 17:05:10.000+07'),
    ('c9dceffc-2e02-4b1d-b9c8-7168c91fb707', '2026-11-02 17:12:30.000+07', '2026-11-02 17:12:30.000+07', '485403d8-6b5f-4719-9455-5fb87cb92f5c', 'zalopay', 379000.00, 'success', 'ZP_TXN_20261102_003', '{"returncode":1,"returnmessage":"Giao dich thanh cong"}', '2026-11-02 17:12:30.000+07'),
    ('e1111111-1111-4111-a111-111111111111', '2026-11-05 10:35:00+07', '2026-11-05 10:35:00+07', 'b1111111-1111-4111-a111-111111111111', 'credit_card', 329000.00, 'success', 'VCB_VISA_20261105_004', '{"authCode":"892311","status":"APPROVED"}', '2026-11-05 10:35:00+07'),
    ('e2222222-2222-4222-a222-222222222222', now(), now(), 'b2222222-2222-4222-a222-222222222222', 'banking', 155000.00, 'pending', 'VNPAY_PENDING_005', '{"status":"Awaiting_Customer_OTP"}', NULL),
    ('e3333333-3333-4333-a333-333333333333', '2026-11-02 19:05:00+07', '2026-11-02 19:30:00+07', 'b4444444-4444-4444-a444-444444444444', 'momo', 230000.00, 'refunded', 'MOMO_REFUND_20261102_007', '{"resultCode":0,"message":"Refunded by customer request"}', '2026-11-02 19:05:00+07');

    PERFORM set_config('app.seeding_mode', 'off', true);
    RAISE NOTICE '>>> Seeding lại dữ liệu mẫu Thành viên 5 (7 bookings, 12 details, 5 combos, 6 payments) thành công!';
END;
$$;


-- =============================================================================
-- MỤC 2.3 (1.0 ĐIỂM): STORED PROCEDURES TRUY VẤN DỮ LIỆU (TRẢ VỀ REFCURSOR)
-- =============================================================================

CREATE OR REPLACE PROCEDURE public.sp_get_user_booking_history(
    p_user_id UUID DEFAULT NULL,
    p_status_filter VARCHAR(20) DEFAULT NULL,
    p_search VARCHAR(100) DEFAULT NULL,
    p_sort_by VARCHAR(30) DEFAULT 'created_at',
    p_sort_dir VARCHAR(4) DEFAULT 'DESC',
    INOUT p_refcursor REFCURSOR = 'cur_booking_history'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_search_pattern VARCHAR(120);
    v_sort_col VARCHAR(30);
    v_sort_order VARCHAR(4);
BEGIN
    IF p_user_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.users WHERE id = p_user_id AND deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'Không tìm thấy: Khách hàng với ID "%" không tồn tại!', p_user_id;
    END IF;

    IF p_status_filter IS NOT NULL AND length(trim(p_status_filter)) > 0
       AND lower(trim(p_status_filter)) NOT IN ('pending', 'confirmed', 'cancelled', 'expired', 'refunded') THEN
        RAISE EXCEPTION 'Tham số lọc không hợp lệ: Trạng thái "%" phải thuộc (pending, confirmed, cancelled, expired, refunded)!', p_status_filter;
    END IF;

    v_search_pattern := CASE
        WHEN p_search IS NOT NULL AND length(trim(p_search)) > 0 THEN '%' || lower(trim(p_search)) || '%'
        ELSE NULL
    END;

    v_sort_col := COALESCE(lower(trim(p_sort_by)), 'created_at');
    v_sort_order := CASE WHEN upper(trim(COALESCE(p_sort_dir, 'DESC'))) = 'ASC' THEN 'ASC' ELSE 'DESC' END;

    OPEN p_refcursor FOR
        SELECT
            b.id,
            b.booking_code,
            b.user_id,
            u.name AS customer_name,
            u.email AS customer_email,
            u.phone AS customer_phone,
            b.showtime_id,
            c.name AS cinema_name,
            r.name AS room_name,
            m.name AS movie_title,
            st.start_time AS show_time,
            b.promotion_id,
            p.code AS promotion_code,
            b.ticket_total,
            b.combo_total,
            b.discount_amount,
            b.points_used,
            b.points_earned,
            b.final_amount,
            b.status,
            b.expired_at,
            b.confirmed_at,
            b.created_at,
            (
                SELECT COUNT(*)::INT
                FROM public.booking_detail bd
                WHERE bd.booking_id = b.id AND bd.status <> 'cancelled' AND bd.deleted_at IS NULL
            ) AS seat_count
        FROM public.booking b
        INNER JOIN public.users u ON b.user_id = u.id
        INNER JOIN public.showtime st ON b.showtime_id = st.id
        INNER JOIN public.movie m ON st.movie_id = m.id
        INNER JOIN public.room r ON st.room_id = r.id
        INNER JOIN public.cinema c ON r.cinema_id = c.id
        LEFT JOIN public.promotion p ON b.promotion_id = p.id
        WHERE b.deleted_at IS NULL
          AND (p_user_id IS NULL OR b.user_id = p_user_id)
          AND (p_status_filter IS NULL OR length(trim(p_status_filter)) = 0 OR b.status::TEXT = lower(trim(p_status_filter)))
          AND (
              v_search_pattern IS NULL
              OR lower(b.booking_code) LIKE v_search_pattern
              OR lower(u.name) LIKE v_search_pattern
              OR lower(u.phone) LIKE v_search_pattern
              OR lower(m.name) LIKE v_search_pattern
              OR lower(c.name) LIKE v_search_pattern
          )
        ORDER BY
            CASE WHEN v_sort_col = 'final_amount' AND v_sort_order = 'ASC' THEN b.final_amount END ASC,
            CASE WHEN v_sort_col = 'final_amount' AND v_sort_order = 'DESC' THEN b.final_amount END DESC,
            CASE WHEN v_sort_col = 'booking_code' AND v_sort_order = 'ASC' THEN b.booking_code END ASC,
            CASE WHEN v_sort_col = 'booking_code' AND v_sort_order = 'DESC' THEN b.booking_code END DESC,
            CASE WHEN v_sort_col = 'show_time' AND v_sort_order = 'ASC' THEN st.start_time END ASC,
            CASE WHEN v_sort_col = 'show_time' AND v_sort_order = 'DESC' THEN st.start_time END DESC,
            CASE WHEN v_sort_col = 'created_at' AND v_sort_order = 'ASC' THEN b.created_at END ASC,
            b.created_at DESC;
END;
$$;

CREATE OR REPLACE PROCEDURE public.sp_report_showtime_revenue(
    p_from_date TIMESTAMPTZ DEFAULT NULL,
    p_to_date TIMESTAMPTZ DEFAULT NULL,
    p_min_revenue NUMERIC DEFAULT 0,
    p_movie_name VARCHAR(100) DEFAULT NULL,
    INOUT p_refcursor REFCURSOR = 'cur_showtime_revenue'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_from TIMESTAMPTZ := COALESCE(p_from_date, '2020-01-01 00:00:00+07'::TIMESTAMPTZ);
    v_to TIMESTAMPTZ := COALESCE(p_to_date, '2099-12-31 23:59:59+07'::TIMESTAMPTZ);
BEGIN
    IF v_from > v_to THEN
        RAISE EXCEPTION 'Lỗi khoảng ngày: Thời điểm bắt đầu (%) không được lớn hơn thời điểm kết thúc (%)!', v_from, v_to;
    END IF;

    IF COALESCE(p_min_revenue, 0) < 0 THEN
        RAISE EXCEPTION 'Lỗi tham số: Ngưỡng doanh thu tối thiểu (p_min_revenue) không được âm!';
    END IF;

    OPEN p_refcursor FOR
        SELECT
            st.id AS showtime_id,
            m.name AS movie_title,
            c.name AS cinema_name,
            r.name AS room_name,
            st.start_time,
            COUNT(b.id)::INT AS total_bookings,
            COALESCE(SUM(b.ticket_total), 0)::NUMERIC(14,2) AS total_ticket_revenue,
            COALESCE(SUM(b.combo_total), 0)::NUMERIC(14,2) AS total_combo_revenue,
            COALESCE(SUM(b.discount_amount), 0)::NUMERIC(14,2) AS total_discount,
            COALESCE(SUM(b.final_amount), 0)::NUMERIC(14,2) AS total_revenue,
            ROUND(COALESCE(AVG(b.final_amount), 0), 2)::NUMERIC(14,2) AS avg_order_value
        FROM public.showtime st
        INNER JOIN public.movie m ON st.movie_id = m.id
        INNER JOIN public.room r ON st.room_id = r.id
        INNER JOIN public.cinema c ON r.cinema_id = c.id
        INNER JOIN public.booking b ON st.id = b.showtime_id
        WHERE b.status = 'confirmed'
          AND b.deleted_at IS NULL
          AND st.start_time >= v_from
          AND st.start_time <= v_to
          AND (p_movie_name IS NULL OR length(trim(p_movie_name)) = 0 OR m.name ILIKE '%' || trim(p_movie_name) || '%')
        GROUP BY st.id, m.name, c.name, r.name, st.start_time
        HAVING COALESCE(SUM(b.final_amount), 0) >= COALESCE(p_min_revenue, 0)
        ORDER BY total_revenue DESC, st.start_time ASC;
END;
$$;

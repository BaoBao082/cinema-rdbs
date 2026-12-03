-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 5 (PHÂN HỆ 4): BOOKING, COMBO & PAYMENT (THÀNH VIÊN 5)
-- FILE: 03_booking_module_procedures.sql
-- YÊU CẦU:
--   - Mục 2.1: Stored Procedures CRUD (INSERT, UPDATE, DELETE) cho bảng BOOKING
--   - Mục 2.3: 2 Stored Procedures truy vấn dữ liệu trả về REFCURSOR
-- =============================================================================

SET client_encoding = 'UTF8';

-- =============================================================================
-- HÀM NỘI BỘ HỖ TRỢ TÍNH TRẦN GIẢM GIÁ THEO BẢNG CHUYÊN BIỆT HÓA EERD
-- (PERCENTAGE_PROMO / FIXED_AMOUNT_PROMO / FREE_COMBO_PROMO + PROMOTION_COMBO)
-- =============================================================================
CREATE OR REPLACE FUNCTION public.fn_calc_promotion_max_discount(
    p_promotion_id UUID,
    p_gross_total NUMERIC,
    p_combo_total NUMERIC DEFAULT 0
)
RETURNS NUMERIC(12,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_discount_type public.promotion_discount_type_enum;
    v_pct NUMERIC(5,2);
    v_max_disc NUMERIC(12,2);
    v_fixed_disc NUMERIC(12,2);
    v_free_qty INT;
    v_eligible_combo_price NUMERIC(12,2);
    v_cap NUMERIC(12,2) := 0;
BEGIN
    SELECT discount_type INTO v_discount_type
    FROM public.promotion
    WHERE id = p_promotion_id AND deleted_at IS NULL;

    IF NOT FOUND THEN
        RETURN 0;
    END IF;

    IF v_discount_type = 'percentage' THEN
        SELECT percentage, max_discount
        INTO v_pct, v_max_disc
        FROM public.percentage_promo
        WHERE promotion_id = p_promotion_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Lỗi dữ liệu khuyến mãi: Thiếu cấu hình trong PERCENTAGE_PROMO cho promotion ID "%"! ', p_promotion_id;
        END IF;

        v_cap := ROUND(GREATEST(0, COALESCE(p_gross_total, 0)) * (v_pct / 100.0), 2);
        IF v_max_disc IS NOT NULL AND v_cap > v_max_disc THEN
            v_cap := v_max_disc;
        END IF;
    ELSIF v_discount_type = 'fixed_amount' THEN
        SELECT fixed_discount INTO v_fixed_disc
        FROM public.fixed_amount_promo
        WHERE promotion_id = p_promotion_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Lỗi dữ liệu khuyến mãi: Thiếu cấu hình trong FIXED_AMOUNT_PROMO cho promotion ID "%"! ', p_promotion_id;
        END IF;

        v_cap := LEAST(GREATEST(0, COALESCE(p_gross_total, 0)), v_fixed_disc);
    ELSIF v_discount_type = 'free_combo' THEN
        SELECT free_quantity INTO v_free_qty
        FROM public.free_combo_promo
        WHERE promotion_id = p_promotion_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Lỗi dữ liệu khuyến mãi: Thiếu cấu hình trong FREE_COMBO_PROMO cho promotion ID "%"! ', p_promotion_id;
        END IF;

        SELECT COALESCE(MAX(c.unit_price), 0) INTO v_eligible_combo_price
        FROM public.promotion_combo pc
        JOIN public.combo c ON c.id = pc.combo_id
        WHERE pc.promotion_id = p_promotion_id
          AND c.deleted_at IS NULL
          AND c.status = 'active';

        -- Chỉ giảm tối đa trên phần tiền combo thực tế của đơn (không giảm lấn sang tiền vé)
        v_cap := LEAST(GREATEST(0, COALESCE(p_combo_total, 0)), v_free_qty * v_eligible_combo_price);
    END IF;

    RETURN COALESCE(v_cap, 0);
END;
$$;


-- =============================================================================
-- MỤC 2.1 (1.0 ĐIỂM): STORED PROCEDURES INSERT / UPDATE / DELETE CHO BẢNG BOOKING
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 2.1.1 THỦ TỤC THÊM MỚI ĐƠN ĐẶT VÉ (sp_insert_booking)
-- Kiểm tra đầy đủ ràng buộc bảng & nghiệp vụ với thông báo lỗi cụ thể:
--   - Mã đặt vé (>= 3 ký tự) và duy nhất trên các đơn active
--   - User tồn tại & đang is_active
--   - Tiền vé/combo/giảm giá/điểm >= 0
--   - Suất chiếu (showtime.deleted_at IS NULL, chưa cancelled/ended, start_time >= now())
--   - Phim (movie.deleted_at IS NULL): kiểm duyệt độ tuổi (C13/C16/C18 -> từ chối
--     cả trường hợp dob bị NULL hoặc chưa đủ tuổi)
--   - Hội viên: kiểm tra thẻ active, số dư cgv_points & ghi point_transaction ('redeem')
--   - Khuyến mãi: kiểm tra status='active', hiệu lực, usage_limit, per_user_limit,
--     min_order_value, trần theo PERCENTAGE/FIXED_AMOUNT/FREE_COMBO & tăng used_count
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_insert_booking(
    p_booking_code VARCHAR(50),
    p_user_id UUID,
    p_showtime_id UUID,
    p_ticket_total NUMERIC DEFAULT 0,
    p_combo_total NUMERIC DEFAULT 0,
    p_discount_amount NUMERIC DEFAULT 0,
    p_promotion_id UUID DEFAULT NULL,
    p_points_used INT DEFAULT 0,
    p_invoice_receiver_id UUID DEFAULT NULL,
    INOUT p_new_booking_id UUID DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_active BOOLEAN;
    v_user_name VARCHAR(100);
    v_user_dob DATE;
    v_user_age INT;
    v_membership_id UUID;
    v_user_points INT := 0;
    v_membership_active BOOLEAN := FALSE;
    v_showtime_status VARCHAR(30);
    v_showtime_start TIMESTAMPTZ;
    v_movie_title VARCHAR(255);
    v_movie_rated VARCHAR(20);
    v_required_age INT := 0;
    v_promo_status public.promotion_status_enum;
    v_promo_start TIMESTAMPTZ;
    v_promo_end TIMESTAMPTZ;
    v_promo_min_order NUMERIC(12,2);
    v_promo_usage_limit INT;
    v_promo_used_count INT;
    v_promo_per_user_limit INT;
    v_user_promo_uses INT := 0;
    v_gross_total NUMERIC(12,2);
    v_effective_discount NUMERIC(12,2) := 0;
    v_max_allowed_discount NUMERIC(12,2);
    v_calculated_final NUMERIC(12,2);
    v_now TIMESTAMPTZ := now();
    v_receiver_exists BOOLEAN := FALSE;
BEGIN
    -- 1. Validate mã đặt vé
    IF p_booking_code IS NULL OR length(trim(p_booking_code)) < 3 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Mã đặt vé không được để trống và phải có ít nhất 3 ký tự!';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.booking
        WHERE booking_code = trim(p_booking_code) AND deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'Lỗi trùng lặp: Mã đặt vé "%" đã tồn tại trong hệ thống, vui lòng chọn mã khác!', trim(p_booking_code);
    END IF;

    -- 2. Validate Khách hàng (User)
    IF p_user_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: ID khách hàng (p_user_id) không được để trống!';
    END IF;

    SELECT is_active, name, dob INTO v_user_active, v_user_name, v_user_dob
    FROM public.users
    WHERE id = p_user_id AND deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Khách hàng với ID "%" không tồn tại hoặc đã bị xóa!', p_user_id;
    END IF;

    IF v_user_active IS NOT TRUE THEN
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

    -- 4. Validate Người nhận hóa đơn nếu có truyền p_invoice_receiver_id
    IF p_invoice_receiver_id IS NOT NULL AND to_regclass('public.invoice_receiver') IS NOT NULL THEN
        EXECUTE 'SELECT EXISTS (SELECT 1 FROM public.invoice_receiver WHERE receiver_id = $1)'
        INTO v_receiver_exists USING p_invoice_receiver_id;

        IF NOT v_receiver_exists THEN
            RAISE EXCEPTION 'Không tìm thấy: Thông tin người nhận hóa đơn ID "%" không tồn tại!', p_invoice_receiver_id;
        END IF;
    END IF;

    -- 5. Validate Suất chiếu & Phim (lọc deleted_at IS NULL ở cả showtime và movie)
    IF p_showtime_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: ID suất chiếu (p_showtime_id) không được để trống!';
    END IF;

    SELECT st.status::TEXT, st.start_time,
           COALESCE(to_jsonb(m)->>'title', to_jsonb(m)->>'name'),
           upper(trim(COALESCE(to_jsonb(m)->>'age_rating', to_jsonb(m)->>'rated', 'P')))
    INTO v_showtime_status, v_showtime_start, v_movie_title, v_movie_rated
    FROM public.showtime st
    JOIN public.movie m ON st.movie_id = m.id
    WHERE st.id = p_showtime_id
      AND st.deleted_at IS NULL
      AND m.deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Suất chiếu ID "%" hoặc phim tương ứng không tồn tại / đã bị xóa!', p_showtime_id;
    END IF;

    IF v_showtime_status IN ('cancelled', 'ended') THEN
        RAISE EXCEPTION 'Suất chiếu không khả dụng: Suất chiếu "%" đã kết thúc hoặc bị hủy (trạng thái: %)!', p_showtime_id, v_showtime_status;
    END IF;

    IF v_showtime_start < v_now THEN
        RAISE EXCEPTION 'Lỗi thời gian: Không thể đặt vé cho suất chiếu đã diễn ra trong quá khứ (Thời gian chiếu: %)!', v_showtime_start;
    END IF;

    -- Kiểm duyệt độ tuổi bắt buộc theo nhãn phim (không cho phép dob NULL lọt qua với phim C13/C16/C18)
    v_required_age := CASE
        WHEN v_movie_rated IN ('C18', 'T18') THEN 18
        WHEN v_movie_rated IN ('C16', 'T16') THEN 16
        WHEN v_movie_rated IN ('C13', 'T13') THEN 13
        ELSE 0
    END;

    IF v_required_age > 0 THEN
        IF v_user_dob IS NULL THEN
            RAISE EXCEPTION 'VI PHẠM ĐỘ TUỔI: Phim "%" gắn nhãn % yêu cầu từ % tuổi trở lên, khách hàng "%" chưa khai báo ngày sinh (dob)!',
                v_movie_title, v_movie_rated, v_required_age, v_user_name;
        END IF;

        v_user_age := EXTRACT(YEAR FROM age(CURRENT_DATE, v_user_dob))::INT;
        IF v_user_age < v_required_age THEN
            RAISE EXCEPTION 'VI PHẠM ĐỘ TUỔI: Phim "%" gắn nhãn % yêu cầu khán giả từ % tuổi trở lên (Khách hàng "%" hiện % tuổi)!',
                v_movie_title, v_movie_rated, v_required_age, v_user_name, v_user_age;
        END IF;
    END IF;

    v_gross_total := p_ticket_total + COALESCE(p_combo_total, 0);

    -- 6. Validate điểm thưởng & trừ điểm sang POINT_TRANSACTION (Module 1 sql/user)
    IF COALESCE(p_points_used, 0) > 0 THEN
        SELECT id, COALESCE(cgv_points, 0), is_active
        INTO v_membership_id, v_user_points, v_membership_active
        FROM public.membership
        WHERE user_id = p_user_id AND deleted_at IS NULL
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Lỗi hội viên: Khách hàng "%" chưa có thẻ thành viên để sử dụng CGV Points!', v_user_name;
        END IF;

        IF v_membership_active IS NOT TRUE THEN
            RAISE EXCEPTION 'Lỗi hội viên: Thẻ thành viên của khách hàng "%" hiện đang bị khóa!', v_user_name;
        END IF;

        IF p_points_used > v_user_points THEN
            RAISE EXCEPTION 'Không đủ điểm: Khách hàng "%" chỉ có % điểm, không thể sử dụng % điểm!',
                v_user_name, v_user_points, p_points_used;
        END IF;
    END IF;

    -- 7. Validate Mã khuyến mãi & Tính trần giảm giá theo phân lớp EERD
    IF p_promotion_id IS NOT NULL THEN
        SELECT status, start_time, end_time, min_order_value,
               usage_limit, used_count, per_user_limit
        INTO v_promo_status, v_promo_start, v_promo_end, v_promo_min_order,
             v_promo_usage_limit, v_promo_used_count, v_promo_per_user_limit
        FROM public.promotion
        WHERE id = p_promotion_id AND deleted_at IS NULL
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Không tìm thấy: Mã khuyến mãi với ID "%" không tồn tại!', p_promotion_id;
        END IF;

        IF v_promo_status <> 'active'::public.promotion_status_enum THEN
            RAISE EXCEPTION 'Khuyến mãi không hợp lệ: Chương trình khuyến mãi đang ở trạng thái "%"!', v_promo_status;
        END IF;

        IF v_now < v_promo_start OR v_now > v_promo_end THEN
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

        v_max_allowed_discount := public.fn_calc_promotion_max_discount(
            p_promotion_id, v_gross_total, COALESCE(p_combo_total, 0)
        );

        IF COALESCE(p_discount_amount, 0) = 0 THEN
            v_effective_discount := v_max_allowed_discount;
        ELSIF p_discount_amount > v_max_allowed_discount THEN
            RAISE EXCEPTION 'Giảm giá vượt trần: Số tiền giảm nhập (% VNĐ) vượt quá mức tối đa cho phép (% VNĐ)!',
                p_discount_amount, v_max_allowed_discount;
        ELSE
            v_effective_discount := p_discount_amount;
        END IF;

        UPDATE public.promotion
        SET used_count = used_count + 1,
            updated_at = v_now
        WHERE id = p_promotion_id;
    ELSE
        IF COALESCE(p_discount_amount, 0) > 0 THEN
            RAISE EXCEPTION 'Lỗi chiết khấu: Không thể nhập số tiền giảm giá (% VNĐ) khi không áp dụng mã khuyến mãi!',
                p_discount_amount;
        END IF;
        v_effective_discount := 0;
    END IF;

    -- 8. Tính toán final_amount an toàn & sinh UUID mới luôn tươi
    v_calculated_final := GREATEST(
        0,
        v_gross_total - v_effective_discount - (COALESCE(p_points_used, 0) * 1000)
    );

    p_new_booking_id := public.uuid_generate_v4();

    INSERT INTO public.booking (
        id, booking_code, booking_time, created_at, updated_at,
        user_id, showtime_id, invoice_receiver_id,
        ticket_total, combo_total, discount_amount, final_amount,
        promotion_id, status, expire_at, points_earned, points_used
    ) VALUES (
        p_new_booking_id,
        trim(p_booking_code),
        v_now,
        v_now,
        v_now,
        p_user_id,
        p_showtime_id,
        p_invoice_receiver_id,
        p_ticket_total,
        COALESCE(p_combo_total, 0),
        v_effective_discount,
        v_calculated_final,
        p_promotion_id,
        'pending'::public.booking_status_enum,
        v_now + INTERVAL '15 minutes',
        FLOOR(v_calculated_final * 0.05 / 1000),
        COALESCE(p_points_used, 0)
    );

    -- Ghi giao dịch đổi điểm vào point_transaction nếu có dùng điểm (kích hoạt trigger Module 1)
    IF COALESCE(p_points_used, 0) > 0 AND to_regclass('public.point_transaction') IS NOT NULL THEN
        INSERT INTO public.point_transaction (
            id, membership_id, type, points, balance_after, created_at
        ) VALUES (
            public.uuid_generate_v4(), v_membership_id, 'redeem', p_points_used, 0, v_now
        );
    END IF;

    RAISE NOTICE '>>> Thêm mới đơn đặt vé "%" thành công (ID: %, Phải trả: % VNĐ)',
        trim(p_booking_code), p_new_booking_id, v_calculated_final;
END;
$$;


-- -----------------------------------------------------------------------------
-- 2.1.2 THỦ TỤC CẬP NHẬT ĐƠN ĐẶT VÉ (sp_update_booking)
-- Sửa triệt để toàn bộ lỗ hổng từ FEEDBACK.md:
--   - Chống xung đột tham số p_clear_promotion = TRUE + p_promotion_id IS NOT NULL
--   - State Machine chặt chẽ (chặn pending -> refunded, cancelled <-> expired)
--   - Kiểm tra quá hạn expire_at và kiểm tra thanh toán đủ trước khi confirmed
--   - Giải phóng ghế (booking_detail.status = 'cancelled'), trả lượt promotion
--     và hoàn điểm khi chuyển pending -> cancelled/expired
--   - Fix bẫy SELECT INTO -> NULL khi đọc điểm từ public.membership
--   - Kiểm tra đầy đủ usage_limit & per_user_limit khi gắn/đổi khuyến mãi
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_update_booking(
    p_booking_id UUID,
    p_status VARCHAR(20) DEFAULT NULL,
    p_promotion_id UUID DEFAULT NULL,
    p_clear_promotion BOOLEAN DEFAULT FALSE,
    p_discount_amount NUMERIC DEFAULT NULL,
    p_points_used INT DEFAULT NULL,
    p_expire_at TIMESTAMPTZ DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_booking RECORD;
    v_target_status public.booking_status_enum;
    v_target_promo_id UUID;
    v_target_discount NUMERIC(12,2);
    v_target_points_used INT;
    v_target_expire_at TIMESTAMPTZ;
    v_gross_total NUMERIC(12,2);
    v_promo_status public.promotion_status_enum;
    v_promo_start TIMESTAMPTZ;
    v_promo_end TIMESTAMPTZ;
    v_promo_min_order NUMERIC(12,2);
    v_promo_usage_limit INT;
    v_promo_used_count INT;
    v_promo_per_user_limit INT;
    v_user_promo_uses INT := 0;
    v_max_allowed_discount NUMERIC(12,2);
    v_membership_id UUID;
    v_user_points INT := 0;
    v_membership_active BOOLEAN := FALSE;
    v_points_delta INT := 0;
    v_paid_sum NUMERIC(14,2) := 0;
    v_new_final NUMERIC(12,2);
    v_new_points_earned INT;
    v_now TIMESTAMPTZ := now();
BEGIN
    IF p_clear_promotion IS TRUE AND p_promotion_id IS NOT NULL THEN
        RAISE EXCEPTION 'Lỗi tham số: Không thể đồng thời truyền p_clear_promotion = TRUE và p_promotion_id!';
    END IF;

    SELECT * INTO v_booking
    FROM public.booking
    WHERE id = p_booking_id AND deleted_at IS NULL
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Đơn đặt vé với ID "%" không tồn tại hoặc đã bị xóa!', p_booking_id;
    END IF;

    -- 1. Kiểm soát State Machine chuyển đổi trạng thái
    IF p_status IS NOT NULL AND length(trim(p_status)) > 0 THEN
        BEGIN
            v_target_status := lower(trim(p_status))::public.booking_status_enum;
        EXCEPTION WHEN OTHERS THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Trạng thái mới "%" không hợp lệ (chấp nhận: pending, confirmed, cancelled, expired, refunded)!', p_status;
        END;

        IF v_booking.status <> v_target_status THEN
            IF v_booking.status IN ('confirmed', 'cancelled', 'expired', 'refunded') AND v_target_status = 'pending' THEN
                RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Không thể đưa đơn vé đã kết thúc ("%") quay lại "pending"!', v_booking.status;
            END IF;

            IF v_booking.status = 'pending' AND v_target_status = 'refunded' THEN
                RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Đơn vé "%" đang chờ thanh toán ("pending"), chưa thanh toán nên không thể chuyển sang "refunded"!', v_booking.booking_code;
            END IF;

            IF v_booking.status IN ('cancelled', 'expired') THEN
                RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Đơn vé "%" đang ở trạng thái cuối ("%") nên không thể chuyển sang "%"! ',
                    v_booking.booking_code, v_booking.status, v_target_status;
            END IF;

            IF v_booking.status = 'confirmed' AND v_target_status IN ('cancelled', 'expired') THEN
                RAISE EXCEPTION 'Chính sách không hoàn hủy: Đơn vé "%" đã xác nhận thanh toán ("confirmed"), chỉ có thể chuyển sang "refunded" nếu hoàn tiền!', v_booking.booking_code;
            END IF;

            IF v_booking.status = 'refunded' THEN
                RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Đơn vé "%" đã hoàn tiền ("refunded"), không thể thay đổi trạng thái sang "%"!', v_booking.booking_code, v_target_status;
            END IF;
        END IF;
    ELSE
        v_target_status := v_booking.status;
    END IF;

    -- 2. Chặn chỉnh sửa thông tin khuyến mãi / điểm / hạn giữ chỗ nếu đơn không ở trạng thái pending
    IF (p_promotion_id IS NOT NULL OR p_clear_promotion IS TRUE OR p_discount_amount IS NOT NULL
        OR p_points_used IS NOT NULL OR p_expire_at IS NOT NULL)
       AND v_booking.status <> 'pending' THEN
        RAISE EXCEPTION 'Chuyển trạng thái không hợp lệ: Đơn vé "%" đang ở trạng thái "%", chỉ cho phép chỉnh sửa chi tiết tài chính khi đơn đang "pending"!',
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

    -- 3. Validate khuyến mãi đầy đủ (kể cả usage_limit & per_user_limit khi gắn/đổi mã)
    IF v_target_promo_id IS NOT NULL THEN
        SELECT status, start_time, end_time, min_order_value,
               usage_limit, used_count, per_user_limit
        INTO v_promo_status, v_promo_start, v_promo_end, v_promo_min_order,
             v_promo_usage_limit, v_promo_used_count, v_promo_per_user_limit
        FROM public.promotion
        WHERE id = v_target_promo_id AND deleted_at IS NULL
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Không tìm thấy: Mã khuyến mãi ID "%" không tồn tại!', v_target_promo_id;
        END IF;

        IF p_promotion_id IS NOT NULL THEN
            IF v_promo_status <> 'active'::public.promotion_status_enum THEN
                RAISE EXCEPTION 'Lỗi chiết khấu: Chương trình khuyến mãi đang ở trạng thái "%"!', v_promo_status;
            END IF;
            IF v_now < v_promo_start OR v_now > v_promo_end THEN
                RAISE EXCEPTION 'Lỗi chiết khấu: Mã khuyến mãi chỉ áp dụng từ % đến %!', v_promo_start, v_promo_end;
            END IF;
            IF v_target_promo_id IS DISTINCT FROM v_booking.promotion_id THEN
                IF v_promo_usage_limit IS NOT NULL AND v_promo_used_count >= v_promo_usage_limit THEN
                    RAISE EXCEPTION 'Hết lượt sử dụng: Chương trình khuyến mãi đã đạt giới hạn %/% lượt!', v_promo_used_count, v_promo_usage_limit;
                END IF;
                IF v_promo_per_user_limit IS NOT NULL THEN
                    SELECT COUNT(*) INTO v_user_promo_uses
                    FROM public.booking
                    WHERE user_id = v_booking.user_id
                      AND promotion_id = v_target_promo_id
                      AND id <> p_booking_id
                      AND status IN ('pending', 'confirmed')
                      AND deleted_at IS NULL;

                    IF v_user_promo_uses >= v_promo_per_user_limit THEN
                        RAISE EXCEPTION 'Vượt giới hạn cá nhân: Khách hàng đã dùng mã khuyến mãi này %/% lần cho phép!',
                            v_user_promo_uses, v_promo_per_user_limit;
                    END IF;
                END IF;
            END IF;
            IF v_gross_total < COALESCE(v_promo_min_order, 0) THEN
                RAISE EXCEPTION 'Chưa đạt đơn tối thiểu: Tổng đơn (% VNĐ) chưa đạt % VNĐ để áp dụng mã này!',
                    v_gross_total, v_promo_min_order;
            END IF;
        END IF;

        v_max_allowed_discount := public.fn_calc_promotion_max_discount(
            v_target_promo_id, v_gross_total, v_booking.combo_total
        );

        IF p_promotion_id IS NOT NULL AND p_discount_amount IS NULL THEN
            v_target_discount := v_max_allowed_discount;
        ELSIF v_target_discount > v_max_allowed_discount THEN
            RAISE EXCEPTION 'Giảm giá vượt trần: Số tiền giảm (% VNĐ) vượt quá mức tối đa của khuyến mãi (% VNĐ)!',
                v_target_discount, v_max_allowed_discount;
        END IF;
    ELSIF v_target_discount > 0 THEN
        RAISE EXCEPTION 'Lỗi chiết khấu: Không thể áp dụng giảm giá (% VNĐ) khi đơn vé không có mã khuyến mãi!', v_target_discount;
    END IF;

    -- 4. Validate điểm thưởng (Fix bẫy SELECT INTO -> NULL bằng IF NOT FOUND + kiểm tra is_active)
    v_target_points_used := COALESCE(p_points_used, v_booking.points_used);
    IF v_target_points_used < 0 THEN
        RAISE EXCEPTION 'Lỗi điểm thưởng: Số điểm sử dụng không được âm (Giá trị: %)!', v_target_points_used;
    END IF;

    v_points_delta := v_target_points_used - v_booking.points_used;

    SELECT id, COALESCE(cgv_points, 0), is_active
    INTO v_membership_id, v_user_points, v_membership_active
    FROM public.membership
    WHERE user_id = v_booking.user_id AND deleted_at IS NULL
    FOR UPDATE;

    IF NOT FOUND THEN
        v_membership_id := NULL;
        v_user_points := 0;
        v_membership_active := FALSE;
    END IF;

    IF v_points_delta > 0 THEN
        IF v_membership_id IS NULL THEN
            RAISE EXCEPTION 'Lỗi hội viên: Khách hàng chưa có thẻ thành viên nên không thể sử dụng điểm thưởng!';
        END IF;
        IF v_membership_active IS NOT TRUE THEN
            RAISE EXCEPTION 'Lỗi hội viên: Thẻ thành viên hiện đang bị khóa, không thể đổi điểm!';
        END IF;
        IF v_points_delta > v_user_points THEN
            RAISE EXCEPTION 'Không đủ điểm: Khách hàng hiện chỉ còn % điểm khả dụng, không thể dùng thêm % điểm!',
                v_user_points, v_points_delta;
        END IF;
    END IF;

    v_target_expire_at := COALESCE(p_expire_at, v_booking.expire_at);

    -- Nếu hủy hoặc hết hạn: không tính điểm tích lũy & chuẩn bị hoàn tài nguyên
    v_new_final := GREATEST(0, v_gross_total - v_target_discount - (v_target_points_used * 1000));
    v_new_points_earned := CASE
        WHEN v_target_status IN ('cancelled', 'expired', 'refunded') THEN v_booking.points_earned
        ELSE FLOOR(v_new_final * 0.05 / 1000)
    END;

    -- 5. Khi xác nhận đơn (pending -> confirmed): kiểm tra hạn expire_at & thanh toán đủ
    IF v_booking.status = 'pending' AND v_target_status = 'confirmed' THEN
        IF LEAST(v_booking.expire_at, v_target_expire_at) <= v_now THEN
            RAISE EXCEPTION 'Quá hạn giữ chỗ: Đơn vé "%" đã hết hạn giữ chỗ lúc %, không thể xác nhận thanh toán!',
                v_booking.booking_code, LEAST(v_booking.expire_at, v_target_expire_at);
        END IF;

        IF v_new_final > 0 THEN
            SELECT COALESCE(SUM(amount), 0) INTO v_paid_sum
            FROM public.payment
            WHERE booking_id = p_booking_id
              AND status = 'success'
              AND deleted_at IS NULL;

            IF v_paid_sum < v_new_final THEN
                RAISE EXCEPTION 'Lỗi thanh toán: Đơn vé "%" cần thanh toán đủ % VNĐ trước khi chuyển sang "confirmed" (hiện mới thanh toán % VNĐ)!',
                    v_booking.booking_code, v_new_final, v_paid_sum;
            END IF;
        END IF;
    END IF;

    -- 6. Cập nhật số lượt used_count cho khuyến mãi nếu có thay đổi hoặc hủy đơn
    IF v_booking.status = 'pending' AND v_target_status IN ('cancelled', 'expired') THEN
        IF v_booking.promotion_id IS NOT NULL THEN
            UPDATE public.promotion
            SET used_count = GREATEST(0, used_count - 1), updated_at = v_now
            WHERE id = v_booking.promotion_id;
        END IF;
    ELSIF v_booking.status = 'pending' THEN
        IF v_booking.promotion_id IS NOT NULL AND (v_target_promo_id IS DISTINCT FROM v_booking.promotion_id) THEN
            UPDATE public.promotion
            SET used_count = GREATEST(0, used_count - 1), updated_at = v_now
            WHERE id = v_booking.promotion_id;
        END IF;
        IF v_target_promo_id IS NOT NULL AND (v_target_promo_id IS DISTINCT FROM v_booking.promotion_id) THEN
            UPDATE public.promotion
            SET used_count = used_count + 1, updated_at = v_now
            WHERE id = v_target_promo_id;
        END IF;
    END IF;

    -- 7. Cập nhật bản ghi BOOKING
    UPDATE public.booking
    SET status          = v_target_status,
        promotion_id    = v_target_promo_id,
        discount_amount = v_target_discount,
        points_used     = v_target_points_used,
        final_amount    = CASE
                              WHEN v_target_status = 'refunded' THEN v_booking.final_amount
                              ELSE v_new_final
                          END,
        points_earned   = v_new_points_earned,
        expire_at       = v_target_expire_at,
        confirmed_at    = CASE
                              WHEN v_target_status = 'confirmed' AND confirmed_at IS NULL THEN v_now
                              ELSE confirmed_at
                          END,
        updated_at      = v_now
    WHERE id = p_booking_id;

    -- 8. Giải phóng ghế nếu đơn chuyển sang cancelled / expired / refunded
    IF v_target_status IN ('cancelled', 'expired', 'refunded') AND v_booking.status <> v_target_status THEN
        UPDATE public.booking_detail
        SET status = 'cancelled'::public.booking_detail_status_enum,
            updated_at = v_now
        WHERE booking_id = p_booking_id
          AND status <> 'cancelled'::public.booking_detail_status_enum
          AND deleted_at IS NULL;
    END IF;

    -- 9. Đồng bộ điểm sang POINT_TRANSACTION (Module 1 sql/user)
    IF to_regclass('public.point_transaction') IS NOT NULL AND v_membership_id IS NOT NULL THEN
        IF v_booking.status = 'pending' AND v_target_status IN ('cancelled', 'expired') THEN
            IF v_booking.points_used > 0 THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'bonus', v_booking.points_used, 0, v_now);
            END IF;
        ELSE
            IF v_points_delta > 0 THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'redeem', v_points_delta, 0, v_now);
            ELSIF v_points_delta < 0 THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'bonus', ABS(v_points_delta), 0, v_now);
            END IF;

            IF v_booking.status = 'pending' AND v_target_status = 'confirmed'
               AND v_membership_active IS TRUE AND v_new_points_earned > 0 THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'earn', v_new_points_earned, 0, v_now);
            END IF;
        END IF;
    END IF;

    RAISE NOTICE '>>> Cập nhật đơn vé "%" thành công (Trạng thái: %, Tổng trả: % VNĐ).',
        v_booking.booking_code, v_target_status,
        CASE WHEN v_target_status = 'refunded' THEN v_booking.final_amount ELSE v_new_final END;
END;
$$;


-- -----------------------------------------------------------------------------
-- 2.1.3 THỦ TỤC XÓA MỀM ĐƠN ĐẶT VÉ (sp_delete_booking - SOFT DELETE)
-- Quy định nghiệp vụ:
--   * ĐƯỢC PHÉP XÓA MỀM:
--     - Đơn 'pending', 'cancelled', 'expired' VÀ chưa có payment 'success'/'refunded'.
--     - Mục đích: Giải phóng ghế giữ chỗ tạm, hoàn trả promotion.used_count &
--       điểm đã dùng (nếu đơn đang pending), đồng thời giữ nguyên snapshot tài chính.
--   * BỊ CẤM XÓA:
--     - Đơn 'confirmed', 'refunded' hoặc đã có payment 'success'/'refunded'.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE public.sp_delete_booking(
    p_booking_id UUID
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_booking RECORD;
    v_has_settled_payment BOOLEAN;
    v_membership_id UUID;
    v_now TIMESTAMPTZ := now();
BEGIN
    SELECT id, booking_code, status, user_id, promotion_id, points_used
    INTO v_booking
    FROM public.booking
    WHERE id = p_booking_id AND deleted_at IS NULL
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Đơn đặt vé với ID "%" không tồn tại hoặc đã bị xóa mềm trước đó!', p_booking_id;
    END IF;

    IF v_booking.status = 'confirmed' THEN
        RAISE EXCEPTION 'CHÍNH SÁCH BẢO MẬT TÀI CHÍNH TỪ CHỐI: Không được phép xóa đơn vé "%" đã xác nhận thanh toán (confirmed) nhằm đảm bảo số liệu kế toán và lịch sử soát vé!', v_booking.booking_code;
    END IF;

    IF v_booking.status = 'refunded' THEN
        RAISE EXCEPTION 'CHÍNH SÁCH BẢO MẬT KẾ TOÁN TỪ CHỐI: Không thể xóa đơn vé "%" đã hoàn tiền (refunded) vì cần lưu trữ hồ sơ đối soát!', v_booking.booking_code;
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.payment
        WHERE booking_id = p_booking_id
          AND deleted_at IS NULL
          AND status IN ('success', 'refunded')
    ) INTO v_has_settled_payment;

    IF v_has_settled_payment THEN
        RAISE EXCEPTION 'CHÍNH SÁCH BẢO MẬT TÀI CHÍNH TỪ CHỐI: Đơn vé "%" có giao dịch thanh toán thành công/hoàn tiền liên kết trong bảng PAYMENT!', v_booking.booking_code;
    END IF;

    -- Hoàn trả lượt dùng khuyến mãi & điểm nếu xóa đơn đang pending
    IF v_booking.status = 'pending' THEN
        IF v_booking.promotion_id IS NOT NULL THEN
            UPDATE public.promotion
            SET used_count = GREATEST(0, used_count - 1), updated_at = v_now
            WHERE id = v_booking.promotion_id;
        END IF;

        IF v_booking.points_used > 0 AND to_regclass('public.point_transaction') IS NOT NULL THEN
            SELECT id INTO v_membership_id
            FROM public.membership
            WHERE user_id = v_booking.user_id AND deleted_at IS NULL;

            IF v_membership_id IS NOT NULL THEN
                INSERT INTO public.point_transaction (id, membership_id, type, points, balance_after, created_at)
                VALUES (public.uuid_generate_v4(), v_membership_id, 'bonus', v_booking.points_used, 0, v_now);
            END IF;
        END IF;
    END IF;

    UPDATE public.booking
    SET deleted_at = v_now,
        status = CASE WHEN status = 'pending' THEN 'cancelled'::public.booking_status_enum ELSE status END,
        updated_at = v_now
    WHERE id = p_booking_id;

    UPDATE public.payment
    SET deleted_at = v_now,
        updated_at = v_now
    WHERE booking_id = p_booking_id AND deleted_at IS NULL;

    UPDATE public.booking_combo
    SET deleted_at = v_now,
        updated_at = v_now
    WHERE booking_id = p_booking_id AND deleted_at IS NULL;

    UPDATE public.booking_detail
    SET deleted_at = v_now,
        status = 'cancelled'::public.booking_detail_status_enum,
        updated_at = v_now
    WHERE booking_id = p_booking_id AND deleted_at IS NULL;

    RAISE NOTICE '>>> Đã xóa mềm (Soft Delete) đơn vé "%" và giải phóng ghế (Trạng thái cũ: %).', v_booking.booking_code, v_booking.status;
END;
$$;


-- =============================================================================
-- MỤC 2.3 (1.0 ĐIỂM): 2 STORED PROCEDURES TRUY VẤN DỮ LIỆU (TRẢ VỀ REFCURSOR)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- SP 2.3.1: Truy vấn danh sách đơn đặt vé (Join nhiều bảng + WHERE + ORDER BY)
-- Validate chặt p_sort_by và p_sort_dir; lọc deleted_at IS NULL ở tất cả các bảng
-- -----------------------------------------------------------------------------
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

    v_sort_col := COALESCE(NULLIF(lower(trim(p_sort_by)), ''), 'created_at');
    IF v_sort_col NOT IN ('created_at', 'booking_time', 'final_amount', 'booking_code', 'show_time') THEN
        RAISE EXCEPTION 'Tham số lọc không hợp lệ: Cột sắp xếp "%" phải thuộc (created_at, booking_time, final_amount, booking_code, show_time)!', p_sort_by;
    END IF;

    v_sort_order := COALESCE(NULLIF(upper(trim(p_sort_dir)), ''), 'DESC');
    IF v_sort_order NOT IN ('ASC', 'DESC') THEN
        RAISE EXCEPTION 'Tham số lọc không hợp lệ: Chiều sắp xếp "%" chỉ chấp nhận ASC hoặc DESC!', p_sort_dir;
    END IF;

    v_search_pattern := CASE
        WHEN p_search IS NOT NULL AND length(trim(p_search)) > 0 THEN '%' || lower(trim(p_search)) || '%'
        ELSE NULL
    END;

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
            COALESCE(to_jsonb(m)->>'title', to_jsonb(m)->>'name') AS movie_title,
            st.start_time AS show_time,
            b.promotion_id,
            p.code AS promotion_code,
            b.invoice_receiver_id,
            b.booking_time,
            b.ticket_total,
            b.combo_total,
            b.discount_amount,
            b.points_used,
            b.points_earned,
            b.final_amount,
            b.status,
            b.expire_at,
            b.confirmed_at,
            b.created_at,
            (
                SELECT COUNT(*)::INT
                FROM public.booking_detail bd
                WHERE bd.booking_id = b.id AND bd.status <> 'cancelled' AND bd.deleted_at IS NULL
            ) AS seat_count
        FROM public.booking b
        INNER JOIN public.users u ON b.user_id = u.id AND u.deleted_at IS NULL
        INNER JOIN public.showtime st ON b.showtime_id = st.id AND st.deleted_at IS NULL
        INNER JOIN public.movie m ON st.movie_id = m.id AND m.deleted_at IS NULL
        INNER JOIN public.room r ON st.cinema_id = r.cinema_id AND st.room_no = r.room_no AND r.deleted_at IS NULL
        INNER JOIN public.cinema c ON r.cinema_id = c.id AND c.deleted_at IS NULL
        LEFT JOIN public.promotion p ON b.promotion_id = p.id AND p.deleted_at IS NULL
        WHERE b.deleted_at IS NULL
          AND (p_user_id IS NULL OR b.user_id = p_user_id)
          AND (p_status_filter IS NULL OR length(trim(p_status_filter)) = 0 OR b.status::TEXT = lower(trim(p_status_filter)))
          AND (
              v_search_pattern IS NULL
              OR lower(b.booking_code) LIKE v_search_pattern
              OR lower(u.name) LIKE v_search_pattern
              OR lower(u.phone) LIKE v_search_pattern
              OR lower(COALESCE(to_jsonb(m)->>'title', to_jsonb(m)->>'name', '')) LIKE v_search_pattern
              OR lower(c.name) LIKE v_search_pattern
          )
        ORDER BY
            CASE WHEN v_sort_col = 'final_amount' AND v_sort_order = 'ASC'  THEN b.final_amount END ASC,
            CASE WHEN v_sort_col = 'final_amount' AND v_sort_order = 'DESC' THEN b.final_amount END DESC,
            CASE WHEN v_sort_col = 'booking_code' AND v_sort_order = 'ASC'  THEN b.booking_code END ASC,
            CASE WHEN v_sort_col = 'booking_code' AND v_sort_order = 'DESC' THEN b.booking_code END DESC,
            CASE WHEN v_sort_col = 'show_time'    AND v_sort_order = 'ASC'  THEN st.start_time END ASC,
            CASE WHEN v_sort_col = 'show_time'    AND v_sort_order = 'DESC' THEN st.start_time END DESC,
            CASE WHEN v_sort_col = 'booking_time' AND v_sort_order = 'ASC'  THEN b.booking_time END ASC,
            CASE WHEN v_sort_col = 'booking_time' AND v_sort_order = 'DESC' THEN b.booking_time END DESC,
            CASE WHEN v_sort_col = 'created_at'   AND v_sort_order = 'ASC'  THEN b.created_at END ASC,
            b.created_at DESC;
END;
$$;


-- -----------------------------------------------------------------------------
-- SP 2.3.2: Báo cáo doanh thu theo suất chiếu
-- Aggregate (COUNT, SUM, AVG) + LEFT JOIN giữ cả suất có 0 đơn khi min_revenue=0
-- + GROUP BY + HAVING + WHERE + ORDER BY (lọc deleted_at IS NULL đầy đủ)
-- -----------------------------------------------------------------------------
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
            COALESCE(to_jsonb(m)->>'title', to_jsonb(m)->>'name') AS movie_title,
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
        INNER JOIN public.movie m ON st.movie_id = m.id AND m.deleted_at IS NULL
        INNER JOIN public.room r ON st.cinema_id = r.cinema_id AND st.room_no = r.room_no AND r.deleted_at IS NULL
        INNER JOIN public.cinema c ON r.cinema_id = c.id AND c.deleted_at IS NULL
        LEFT JOIN public.booking b
            ON st.id = b.showtime_id
           AND b.status = 'confirmed'
           AND b.deleted_at IS NULL
        WHERE st.deleted_at IS NULL
          AND st.start_time >= v_from
          AND st.start_time <= v_to
          AND (
              p_movie_name IS NULL
              OR length(trim(p_movie_name)) = 0
              OR COALESCE(to_jsonb(m)->>'title', to_jsonb(m)->>'name', '') ILIKE '%' || trim(p_movie_name) || '%'
          )
        GROUP BY st.id, COALESCE(to_jsonb(m)->>'title', to_jsonb(m)->>'name'), c.name, r.name, st.start_time
        HAVING COALESCE(SUM(b.final_amount), 0) >= COALESCE(p_min_revenue, 0)
        ORDER BY total_revenue DESC, st.start_time ASC;
END;
$$;

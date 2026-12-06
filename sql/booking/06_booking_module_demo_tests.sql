-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 5 (PHÂN HỆ 4): BOOKING, COMBO & PAYMENT (THÀNH VIÊN 5)
-- FILE: 06_booking_module_demo_tests.sql
-- YÊU CẦU: Kịch bản SQL kiểm thử & trình diễn toàn diện Mục 1.1 -> 2.4
--   - Bao gồm mọi case trong FEEDBACK.md (bẫy NULL membership, State Machine,
--     dob NULL khi đặt C16, single-seat gap DEFERRABLE, UPDATE booking conflict,
--     LEFT JOIN suất 0 đơn, promo code NULL, đối soát hoàn tiền đúng số tiền).
--   - Dùng clock_timestamp() tránh trùng booking_code khi chạy liên tiếp < 1s.
--   - Mọi negative test đều đặt RAISE EXCEPTION 'FAIL: ...' sau lệnh lỗi.
-- =============================================================================

SET client_encoding = 'UTF8';

BEGIN;

-- =============================================================================
-- 0. THỐNG KÊ MỤC 1.2 (>= 5 DÒNG CHO CẢ 12 BẢNG)
-- =============================================================================
SELECT 'combo'              AS tbl, COUNT(*) AS rows FROM public.combo
UNION ALL SELECT 'promotion',          COUNT(*) FROM public.promotion
UNION ALL SELECT 'percentage_promo',   COUNT(*) FROM public.percentage_promo
UNION ALL SELECT 'fixed_amount_promo', COUNT(*) FROM public.fixed_amount_promo
UNION ALL SELECT 'free_combo_promo',   COUNT(*) FROM public.free_combo_promo
UNION ALL SELECT 'promotion_combo',    COUNT(*) FROM public.promotion_combo
UNION ALL SELECT 'booking',            COUNT(*) FROM public.booking
UNION ALL SELECT 'booking_detail',     COUNT(*) FROM public.booking_detail
UNION ALL SELECT 'booking_combo',      COUNT(*) FROM public.booking_combo
UNION ALL SELECT 'payment',            COUNT(*) FROM public.payment
UNION ALL SELECT 'online_payment',     COUNT(*) FROM public.online_payment
UNION ALL SELECT 'offline_payment',    COUNT(*) FROM public.offline_payment
ORDER BY tbl;


-- =============================================================================
-- 1. DEMO MỤC 2.1: CRUD STORED PROCEDURES (INSERT, UPDATE, SOFT DELETE)
-- =============================================================================

-- Test 1.1: Vòng đời đầy đủ INSERT -> UPDATE thành công (đổi khuyến mãi) -> SOFT DELETE
DO $$
DECLARE
    v_user_id UUID;
    v_st_id UUID;
    v_new_id UUID;
    v_code VARCHAR(50) := 'TEST_LIFE_' || to_char(clock_timestamp(), 'HH24MISSMS');
    v_final_after_upd NUMERIC(12,2);
    v_deleted_at TIMESTAMPTZ;
    v_status public.booking_status_enum;
BEGIN
    RAISE NOTICE '--- TEST 1.1: sp_insert_booking -> sp_update_booking (thành công) -> sp_delete_booking (Soft Delete) ---';

    SELECT id INTO v_user_id FROM public.users WHERE deleted_at IS NULL AND is_active = TRUE ORDER BY code LIMIT 1;
    SELECT id INTO v_st_id FROM public.showtime WHERE deleted_at IS NULL AND status::TEXT NOT IN ('cancelled','ended') AND start_time > now() ORDER BY start_time ASC LIMIT 1;

    IF v_st_id IS NULL THEN
        RAISE EXCEPTION 'Không tìm thấy suất chiếu tương lai (start_time > now()) trong public.showtime để test sp_insert_booking!';
    END IF;

    CALL public.sp_insert_booking(
        p_booking_code    => v_code,
        p_user_id         => v_user_id,
        p_showtime_id     => v_st_id,
        p_ticket_total    => 200000.00,
        p_combo_total     => 89000.00,
        p_promotion_id    => '52211111-1111-4111-8111-111111111101', -- NEWUSER50K
        p_new_booking_id  => v_new_id
    );

    -- Cập nhật thành công: đổi sang mã SUMMER2026 (20% của 289,000 = 57,800 -> final = 231,200)
    CALL public.sp_update_booking(
        p_booking_id   => v_new_id,
        p_promotion_id => '52111111-1111-4111-8111-111111111101'
    );

    SELECT final_amount INTO v_final_after_upd FROM public.booking WHERE id = v_new_id;
    IF v_final_after_upd <> 231200.00 THEN
        RAISE EXCEPTION 'FAIL: final_amount sau update mong đợi 231200.00 nhưng nhận %', v_final_after_upd;
    END IF;

    CALL public.sp_delete_booking(v_new_id);

    SELECT deleted_at, status INTO v_deleted_at, v_status FROM public.booking WHERE id = v_new_id;
    IF v_deleted_at IS NULL THEN
        RAISE EXCEPTION 'FAIL: Soft Delete thất bại (deleted_at vẫn NULL)!';
    END IF;
    RAISE NOTICE '>>> ĐẠT: Vòng đời CRUD + Soft Delete thành công (%, final=231200.00, deleted_at=%)', v_code, v_deleted_at;
END $$;

-- Test 1.2: Negative Tests cho sp_insert_booking (tiền âm & chặn dob NULL trên phim >= 13 tuổi)
DO $$
DECLARE
    v_user_id UUID;
    v_st_id UUID;
    v_dummy UUID;
    v_old_dob DATE;
    v_st_rated UUID;
BEGIN
    RAISE NOTICE '--- TEST 1.2a: Thử sp_insert_booking với tiền vé âm (-50,000đ) ---';
    SELECT id INTO v_user_id FROM public.users WHERE deleted_at IS NULL AND is_active = TRUE LIMIT 1;
    SELECT id INTO v_st_id FROM public.showtime WHERE deleted_at IS NULL AND status::TEXT NOT IN ('cancelled','ended') AND start_time > now() LIMIT 1;

    BEGIN
        CALL public.sp_insert_booking(
            p_booking_code => 'TEST_NEG_' || to_char(clock_timestamp(), 'HH24MISSMS'),
            p_user_id      => v_user_id,
            p_showtime_id  => v_st_id,
            p_ticket_total => -50000.00,
            p_new_booking_id => v_dummy
        );
        RAISE EXCEPTION 'FAIL: Không chặn được ticket_total âm!';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
        RAISE NOTICE '>>> ĐẠT (Chặn tiền âm): %', SQLERRM;
    END;

    -- Kiểm tra trường hợp users.dob IS NULL đặt phim C13/C16/C18
    SELECT st.id INTO v_st_rated
    FROM public.showtime st
    JOIN public.movie m ON st.movie_id = m.id
    WHERE st.deleted_at IS NULL AND m.deleted_at IS NULL
      AND st.status::TEXT NOT IN ('cancelled','ended') AND st.start_time > now()
      AND upper(trim(COALESCE(to_jsonb(m)->>'age_rating', to_jsonb(m)->>'rated', 'P'))) IN ('C13','T13','C16','T16','C18','T18')
    LIMIT 1;

    IF v_st_rated IS NOT NULL THEN
        RAISE NOTICE '--- TEST 1.2b: Thử sp_insert_booking khi users.dob IS NULL đặt phim phân loại tuổi ---';
        SELECT dob INTO v_old_dob FROM public.users WHERE id = v_user_id;
        UPDATE public.users SET dob = NULL WHERE id = v_user_id;
        BEGIN
            CALL public.sp_insert_booking(
                p_booking_code => 'TEST_NULLDOB_' || to_char(clock_timestamp(), 'HH24MISSMS'),
                p_user_id      => v_user_id,
                p_showtime_id  => v_st_rated,
                p_ticket_total => 90000.00,
                p_new_booking_id => v_dummy
            );
            UPDATE public.users SET dob = v_old_dob WHERE id = v_user_id;
            RAISE EXCEPTION 'FAIL: Không chặn được tài khoản có dob = NULL khi đặt phim giới hạn tuổi!';
        EXCEPTION WHEN OTHERS THEN
            UPDATE public.users SET dob = v_old_dob WHERE id = v_user_id;
            IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
            RAISE NOTICE '>>> ĐẠT (Chặn dob NULL): %', SQLERRM;
        END;
    END IF;
END $$;

-- Test 1.3: Negative Tests cho sp_update_booking (Bẫy SELECT INTO NULL điểm, pending->refunded, hết hạn, xung đột tham số)
DO $$
DECLARE
    v_user_no_mbr UUID;
    v_st_id UUID;
    v_bk_id UUID;
BEGIN
    RAISE NOTICE '--- TEST 1.3: Kiểm tra lỗi logic sp_update_booking ---';
    SELECT id INTO v_st_id FROM public.showtime WHERE deleted_at IS NULL AND status::TEXT NOT IN ('cancelled','ended') AND start_time > now() LIMIT 1;

    -- 1.3a: Chặn tài khoản chưa có membership (hoặc thẻ NULL) dùng điểm qua sp_update_booking
    SELECT u.id INTO v_user_no_mbr
    FROM public.users u
    WHERE u.deleted_at IS NULL AND u.is_active = TRUE
      AND NOT EXISTS (SELECT 1 FROM public.membership m WHERE m.user_id = u.id AND m.deleted_at IS NULL)
    LIMIT 1;

    IF v_user_no_mbr IS NOT NULL THEN
        CALL public.sp_insert_booking('TEST_NOMBR_' || to_char(clock_timestamp(), 'HH24MISSMS'), v_user_no_mbr, v_st_id, 100000, 0, 0, NULL, 0, NULL, v_bk_id);
        BEGIN
            CALL public.sp_update_booking(p_booking_id => v_bk_id, p_points_used => 50);
            CALL public.sp_delete_booking(v_bk_id);
            RAISE EXCEPTION 'FAIL: Đã để lọt user không có membership dùng điểm qua sp_update_booking!';
        EXCEPTION WHEN OTHERS THEN
            CALL public.sp_delete_booking(v_bk_id);
            IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
            RAISE NOTICE '>>> ĐẠT (Chặn bẫy SELECT INTO NULL điểm): %', SQLERRM;
        END;
    END IF;

    -- 1.3b: Chặn pending -> refunded trên đơn BK2026000008
    BEGIN
        CALL public.sp_update_booking(p_booking_id => '55000000-0000-4000-8000-000000000008', p_status => 'refunded');
        RAISE EXCEPTION 'FAIL: Không chặn được chuyển trạng thái pending -> refunded!';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
        RAISE NOTICE '>>> ĐẠT (Chặn pending -> refunded): %', SQLERRM;
    END;

    -- 1.3c: Chặn xung đột p_clear_promotion = TRUE + p_promotion_id
    BEGIN
        CALL public.sp_update_booking(
            p_booking_id      => '55000000-0000-4000-8000-000000000008',
            p_clear_promotion => TRUE,
            p_promotion_id    => '52111111-1111-4111-8111-111111111101'
        );
        RAISE EXCEPTION 'FAIL: Không chặn được xung đột p_clear_promotion + p_promotion_id!';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
        RAISE NOTICE '>>> ĐẠT (Chặn xung đột tham số khuyến mãi): %', SQLERRM;
    END;

    -- 1.3d: Chặn xóa đơn confirmed (BK2026000001)
    BEGIN
        CALL public.sp_delete_booking('55000000-0000-4000-8000-000000000001');
        RAISE EXCEPTION 'FAIL: Không chặn được sp_delete_booking xóa đơn confirmed!';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
        RAISE NOTICE '>>> ĐẠT (Chặn xóa đơn confirmed): %', SQLERRM;
    END;
END $$;


-- =============================================================================
-- 2. DEMO MỤC 2.2: TRIGGERS (RÀNG BUỘC 2.2.1 & THUỘC TÍNH DẪN XUẤT 2.2.2)
-- =============================================================================

-- Test 2.1a: TRG_prevent_seat_double_booking (INSERT trùng ghế & SAI phòng) + Soft-Delete cho phép đặt lại ghế cũ
DO $$
DECLARE
    v_user_id UUID;
    v_bk_st RECORD;
    v_occupied RECORD;
    v_tmp_bk UUID;
BEGIN
    RAISE NOTICE '--- TEST 2.1a: TRG_prevent_seat_double_booking (chặn trùng ghế & sai phòng) ---';

    SELECT id, showtime_id, user_id INTO v_bk_st FROM public.booking WHERE id = '55000000-0000-4000-8000-000000000001';
    SELECT cinema_id, room_no, "row", col INTO v_occupied
    FROM public.booking_detail WHERE booking_id = v_bk_st.id AND ticket_no = 1;

    -- Tạo đơn tạm trên đúng suất chiếu đó (bỏ qua check start_time bằng insert trực tiếp để test mọi suất)
    INSERT INTO public.booking (booking_code, user_id, showtime_id, status, expire_at)
    VALUES ('TEST_CONFL_' || to_char(clock_timestamp(), 'HH24MISSMS'), v_bk_st.user_id, v_bk_st.showtime_id, 'pending', now() + INTERVAL '15 minutes')
    RETURNING id INTO v_tmp_bk;

    BEGIN
        INSERT INTO public.booking_detail (booking_id, ticket_no, price, status, qrcode, cinema_id, room_no, "row", col)
        VALUES (v_tmp_bk, 1, 90000.00, 'active', 'QR-FAIL-CONFL', v_occupied.cinema_id, v_occupied.room_no, v_occupied."row", v_occupied.col);
        RAISE EXCEPTION 'FAIL: Trigger không chặn được INSERT trùng ghế!';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
        RAISE NOTICE '>>> ĐẠT (Chặn trùng ghế): %', SQLERRM;
    END;

    -- Kiểm tra sai phòng chiếu
    BEGIN
        INSERT INTO public.booking_detail (booking_id, ticket_no, price, status, qrcode, cinema_id, room_no, "row", col)
        SELECT v_tmp_bk, 1, 90000.00, 'active', 'QR-FAIL-ROOM', s.cinema_id, s.room_no, s."row", s.col
        FROM public.seat s
        WHERE (s.cinema_id <> v_occupied.cinema_id OR s.room_no <> v_occupied.room_no)
          AND s.deleted_at IS NULL
        LIMIT 1;
        IF FOUND THEN
            RAISE EXCEPTION 'FAIL: Trigger không chặn được ghế sai phòng chiếu!';
        END IF;
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
        RAISE NOTICE '>>> ĐẠT (Chặn sai phòng chiếu): %', SQLERRM;
    END;

    CALL public.sp_delete_booking(v_tmp_bk);
END $$;

-- Test 2.1b: Khôi phục đơn xóa mềm có ghế đã được đơn khác giữ.
DO $$
DECLARE
    v_source public.booking%ROWTYPE;
    v_seat public.booking_detail%ROWTYPE;
    v_other_id UUID;
BEGIN
    RAISE NOTICE '--- TEST 2.1b: TRG_prevent_booking_reactivation_conflict ---';

    SELECT * INTO STRICT v_source FROM public.booking
    WHERE id = '55000000-0000-4000-8000-000000000001';
    SELECT * INTO STRICT v_seat FROM public.booking_detail
    WHERE booking_id = v_source.id AND ticket_no = 1;

    UPDATE public.booking SET deleted_at = now() WHERE id = v_source.id;
    INSERT INTO public.booking (booking_code, user_id, showtime_id, expire_at)
    VALUES ('TEST_REACT_' || public.uuid_generate_v4(), v_source.user_id, v_source.showtime_id, now() + INTERVAL '15 minutes')
    RETURNING id INTO v_other_id;

    INSERT INTO public.booking_detail (booking_id, ticket_no, price, cinema_id, room_no, "row", col)
    VALUES (v_other_id, 1, v_seat.price, v_seat.cinema_id, v_seat.room_no, v_seat."row", v_seat.col);

    BEGIN
        UPDATE public.booking SET deleted_at = NULL WHERE id = v_source.id;
        RAISE EXCEPTION 'FAIL: Trigger không chặn khôi phục đơn có ghế bị trùng!';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'XUNG ĐỘT GHẾ:%' THEN RAISE; END IF;
        RAISE NOTICE '>>> ĐẠT (Chặn khôi phục đơn trùng ghế): %', SQLERRM;
    END;

    DELETE FROM public.booking WHERE id = v_other_id;
    UPDATE public.booking SET deleted_at = NULL WHERE id = v_source.id;
END $$;

-- Test 2.1c: Ràng buộc Single-Seat Gap (DEFERRABLE INITIALLY DEFERRED)
-- Tạo đơn ở hàng C (ghế C1 đã trống, chọn ngay C2 để hở đúng 1 ghế C1 -> phải báo lỗi khi COMMIT)
DO $$
DECLARE
    v_st RECORD;
    v_bk_gap UUID;
    v_c2 RECORD;
BEGIN
    RAISE NOTICE '--- TEST 2.1c: Ràng buộc không để trống đúng 1 ghế lẻ (Single-Seat Gap - DEFERRABLE) ---';
    SELECT showtime_id, user_id INTO v_st FROM public.booking WHERE id = '55000000-0000-4000-8000-000000000001';

    SELECT s.cinema_id, s.room_no, s."row", s.col INTO v_c2
    FROM public.showtime st
    JOIN public.seat s ON s.cinema_id = st.cinema_id AND s.room_no = st.room_no
    WHERE st.id = v_st.showtime_id AND s."row" = 'C' AND s.col = 2 AND s.deleted_at IS NULL;

    IF v_c2.col IS NOT NULL THEN
        BEGIN
            INSERT INTO public.booking (booking_code, user_id, showtime_id, status, expire_at)
            VALUES ('TEST_GAP_' || to_char(clock_timestamp(), 'HH24MISSMS'), v_st.user_id, v_st.showtime_id, 'pending', now() + INTERVAL '15 minutes')
            RETURNING id INTO v_bk_gap;

            INSERT INTO public.booking_detail (booking_id, ticket_no, price, status, qrcode, cinema_id, room_no, "row", col)
            VALUES (v_bk_gap, 1, 90000.00, 'active', 'QR-GAP', v_c2.cinema_id, v_c2.room_no, v_c2."row", v_c2.col);

            -- Ép trigger deferred chạy ngay trong sub-block để kiểm chứng bắt lỗi
            SET CONSTRAINTS TRG_check_single_seat_gap_detail IMMEDIATE;
            RAISE EXCEPTION 'FAIL: Không chặn được chọn ghế C2 để hở lẻ ghế C1!';
        EXCEPTION WHEN OTHERS THEN
            IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
            RAISE NOTICE '>>> ĐẠT (Chặn để trống 1 ghế lẻ C1): %', SQLERRM;
        END;
    END IF;
END $$;

-- Test 2.2: Trigger 2.2.2 tính dẫn xuất B1 + B2 -> A (bao gồm cả UPDATE đổi booking_id giữa 2 đơn!)
DO $$
DECLARE
    v_user_id UUID;
    v_st_id UUID;
    v_bk_a UUID;
    v_bk_b UUID;
    v_final_a NUMERIC(12,2);
    v_final_b NUMERIC(12,2);
BEGIN
    RAISE NOTICE '--- TEST 2.2: Trigger 2.2.2 tính dẫn xuất + UPDATE đổi FK booking_id ---';
    SELECT id INTO v_user_id FROM public.users WHERE deleted_at IS NULL AND is_active = TRUE LIMIT 1;
    SELECT id INTO v_st_id FROM public.showtime WHERE deleted_at IS NULL AND status::TEXT NOT IN ('cancelled','ended') LIMIT 1;

    -- INSERT trực tiếp kiểm tra TRG_sync_booking_derived_fields tính luôn final_amount = 0
    INSERT INTO public.booking (booking_code, user_id, showtime_id, status, expire_at)
    VALUES ('TEST_DERV_A_' || to_char(clock_timestamp(), 'HH24MISSMS'), v_user_id, v_st_id, 'pending', now() + INTERVAL '15 minutes')
    RETURNING id INTO v_bk_a;

    INSERT INTO public.booking (booking_code, user_id, showtime_id, status, expire_at)
    VALUES ('TEST_DERV_B_' || to_char(clock_timestamp(), 'HH24MISSMS'), v_user_id, v_st_id, 'pending', now() + INTERVAL '15 minutes')
    RETURNING id INTO v_bk_b;

    -- Thêm combo 89,000đ vào đơn A -> final_a = 89,000
    INSERT INTO public.booking_combo (booking_id, combo_id, quantity, unit_price, subtotal)
    VALUES (v_bk_a, '51111111-1111-4111-8111-111111111101', 1, 89000.00, 89000.00);

    SELECT final_amount INTO v_final_a FROM public.booking WHERE id = v_bk_a;
    IF v_final_a <> 89000.00 THEN
        RAISE EXCEPTION 'FAIL: Sau INSERT combo đơn A phải = 89000.00 (nhận %)', v_final_a;
    END IF;

    -- Chuyển combo từ đơn A sang đơn B -> cả A (=0) và B (=89000) đều phải được tính lại
    UPDATE public.booking_combo SET booking_id = v_bk_b
    WHERE booking_id = v_bk_a AND combo_id = '51111111-1111-4111-8111-111111111101';

    SELECT final_amount INTO v_final_a FROM public.booking WHERE id = v_bk_a;
    SELECT final_amount INTO v_final_b FROM public.booking WHERE id = v_bk_b;
    IF v_final_a <> 0.00 OR v_final_b <> 89000.00 THEN
        RAISE EXCEPTION 'FAIL: Sau UPDATE booking_id mong đợi (A=0, B=89000) nhưng nhận (A=%, B=%)', v_final_a, v_final_b;
    END IF;

    RAISE NOTICE '>>> ĐẠT (Trigger 2.2.2): Chuyển combo A -> B tự cập nhật A=%, B=%', v_final_a, v_final_b;

    CALL public.sp_delete_booking(v_bk_a);
    CALL public.sp_delete_booking(v_bk_b);
END $$;


-- =============================================================================
-- 3. DEMO MỤC 2.3: 2 QUERY STORED PROCEDURES (REFCURSOR + LEFT JOIN)
-- =============================================================================

DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
    v_cnt INT := 0;
BEGIN
    RAISE NOTICE '--- TEST 3.1: sp_get_user_booking_history (REFCURSOR) ---';
    CALL public.sp_get_user_booking_history(NULL, NULL, NULL, 'booking_time', 'DESC', cur);
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        v_cnt := v_cnt + 1;
        IF v_cnt <= 5 THEN
            RAISE NOTICE 'Code: % | Khách: % | Rạp: % | Phim: % | Tổng: % | Trạng thái: %',
                rec.booking_code, rec.customer_name, rec.cinema_name, rec.movie_title, rec.final_amount, rec.status;
        END IF;
    END LOOP;
    CLOSE cur;
    RAISE NOTICE '>>> ĐẠT: Tổng số bản ghi active trả về = %', v_cnt;
END $$;

DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
    v_zero_cnt INT := 0;
    v_total_cnt INT := 0;
BEGIN
    RAISE NOTICE '--- TEST 3.2: sp_report_showtime_revenue (LEFT JOIN bao gồm cả suất 0 đơn) ---';
    CALL public.sp_report_showtime_revenue('2024-01-01 00:00:00+07', '2028-12-31 23:59:59+07', 0, NULL, cur);
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        v_total_cnt := v_total_cnt + 1;
        IF rec.total_bookings = 0 THEN
            v_zero_cnt := v_zero_cnt + 1;
        END IF;
        IF v_total_cnt <= 6 THEN
            RAISE NOTICE 'Rạp: % | Phim: % | Số đơn: % | Doanh thu: % VNĐ',
                rec.cinema_name, rec.movie_title, rec.total_bookings, rec.total_revenue;
        END IF;
    END LOOP;
    CLOSE cur;
    RAISE NOTICE '>>> ĐẠT: Tổng số suất hiển thị = % (trong đó số suất 0 đơn vẫn hiện = %)', v_total_cnt, v_zero_cnt;
END $$;


-- =============================================================================
-- 4. DEMO MỤC 2.4: 2 FUNCTIONS (CURSOR + LOOP + IF + CODE NULL + REFUND CHECK)
-- =============================================================================

-- Kiểm toán cả khuyến mãi có code hợp lệ (SUMMER2026) lẫn khuyến mãi code IS NULL
SELECT * FROM public.fn_audit_promotion_discount_impact(
    p_promotion_id       => '52111111-1111-4111-8111-111111111101', -- SUMMER2026
    p_min_booking_amount => 0
);

SELECT * FROM public.fn_audit_promotion_discount_impact(
    p_promotion_id       => '52111111-1111-4111-8111-111111111104', -- promotion.code IS NULL!
    p_min_booking_amount => 0
);

-- Đối soát tài chính ngày 2026-11-02 (gồm 4 đơn confirmed + 1 đơn refunded)
SELECT * FROM public.fn_reconcile_daily_booking_payments(
    p_check_date => '2026-11-02'::DATE,
    p_tolerance  => 0.01
);

-- Kiểm tra các constraint trigger còn chờ, sau đó bỏ thay đổi do demo.
SET CONSTRAINTS ALL IMMEDIATE;
ROLLBACK;

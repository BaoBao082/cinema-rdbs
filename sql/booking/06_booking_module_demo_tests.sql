-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 5: BOOKING, COMBO & PAYMENT (THÀNH VIÊN 5)
-- FILE: 06_booking_module_demo_tests.sql
-- YÊU CẦU: Kiểm thử đầy đủ CRUD (kể cả Soft Delete), Trigger Concurrency Lock,
--          Ràng buộc ngữ nghĩa, Query REFCURSOR, Functions & Seeding.
-- =============================================================================

SET client_encoding = 'UTF8';

-- =============================================================================
-- 1. DEMO MỤC 2.1: STORED PROCEDURES (INSERT, UPDATE, SOFT DELETE)
-- =============================================================================

-- Test 1.1: INSERT đơn đặt vé mới vào suất chiếu tương lai (90359f2d-...) rồi XÓA MỀM
-- Lưu ý: KHÔNG tạo/xóa bảng public.showtime vì showtime thuộc Thành viên 4 và
-- Soft Delete giữ lại bản ghi booking.deleted_at IS NOT NULL tham chiếu tới showtime.
DO $$
DECLARE
    v_new_id UUID;
    v_code VARCHAR(50) := 'DEMO_' || to_char(now(), 'HH24MISS');
    v_deleted_at TIMESTAMPTZ;
    v_status public.booking_status_enum;
BEGIN
    RAISE NOTICE '--- TEST 1.1: sp_insert_booking + sp_delete_booking (Soft Delete) ---';
    CALL public.sp_insert_booking(
        p_booking_code    => v_code,
        p_user_id         => 'bb656c14-68e8-4803-a80e-b2ac4e8804a9', -- Nguyễn Văn Hải
        p_showtime_id     => '90359f2d-ff72-4a20-9118-c2601fa82aad', -- Suất mở bán tương lai
        p_ticket_total    => 180000.00,
        p_combo_total     => 89000.00,
        p_discount_amount => 0,
        p_promotion_id    => 'b5e7c943-91b6-4f4a-9846-a92fef15a242', -- NEWUSER50K
        p_points_used     => 0,
        p_new_booking_id  => v_new_id
    );

    CALL public.sp_delete_booking(v_new_id);

    SELECT deleted_at, status INTO v_deleted_at, v_status
    FROM public.booking WHERE id = v_new_id;

    IF v_deleted_at IS NULL THEN
        RAISE EXCEPTION 'Soft Delete thất bại: deleted_at vẫn là NULL!';
    END IF;
    RAISE NOTICE '>>> ĐẠT: Đơn % đã xóa mềm (deleted_at=%, status=%)', v_code, v_deleted_at, v_status;
END $$;

-- Test 1.2: INSERT thất bại do vi phạm độ tuổi xem phim (Đỗ Quang Huy sinh 2012 - 14 tuổi đặt phim C16)
DO $$
DECLARE
    v_dummy UUID;
BEGIN
    RAISE NOTICE '--- TEST 1.2: Thử sp_insert_booking kiểm tra độ tuổi phim C16 ---';
    CALL public.sp_insert_booking(
        p_booking_code    => 'TEST_AGE_C16',
        p_user_id         => '11111111-1111-4111-a111-111111111105', -- Đỗ Quang Huy (14 tuổi)
        p_showtime_id     => '55555555-5555-4555-a555-555555555501', -- Lật Mặt 7 (C16)
        p_ticket_total    => 95000.00,
        p_combo_total     => 0,
        p_discount_amount => 0,
        p_promotion_id    => NULL,
        p_points_used     => 0,
        p_new_booking_id  => v_dummy
    );
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '>>> ĐẠT (Chặn độ tuổi): %', SQLERRM;
END $$;

-- Test 1.3: INSERT thất bại do tiền vé âm
DO $$
DECLARE
    v_dummy UUID;
BEGIN
    RAISE NOTICE '--- TEST 1.3: Thử sp_insert_booking với tiền vé âm (-50,000đ) ---';
    CALL public.sp_insert_booking(
        p_booking_code    => 'TEST_NEGATIVE',
        p_user_id         => 'bb656c14-68e8-4803-a80e-b2ac4e8804a9',
        p_showtime_id     => '90359f2d-ff72-4a20-9118-c2601fa82aad',
        p_ticket_total    => -50000.00,
        p_combo_total     => 0,
        p_discount_amount => 0,
        p_promotion_id    => NULL,
        p_points_used     => 0,
        p_new_booking_id  => v_dummy
    );
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '>>> ĐẠT (Chặn tiền âm): %', SQLERRM;
END $$;

-- Test 1.4: UPDATE bị chặn khi chuyển đơn confirmed sang cancelled
DO $$
BEGIN
    RAISE NOTICE '--- TEST 1.4: Thử sp_update_booking chuyển đơn confirmed sang cancelled ---';
    CALL public.sp_update_booking(
        p_booking_id => '8993f8f5-9255-471f-b9c5-d0daaf04fdf5',
        p_status     => 'cancelled'
    );
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '>>> ĐẠT (Chặn chuyển trạng thái): %', SQLERRM;
END $$;

-- Test 1.5: DELETE bị cấm khi đơn vé đã thanh toán (confirmed)
DO $$
BEGIN
    RAISE NOTICE '--- TEST 1.5: Thử sp_delete_booking xóa đơn confirmed CGV2026000001 ---';
    CALL public.sp_delete_booking(
        p_booking_id => '8993f8f5-9255-471f-b9c5-d0daaf04fdf5'
    );
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '>>> ĐẠT (Chặn xóa đơn confirmed): %', SQLERRM;
END $$;


-- =============================================================================
-- 2. DEMO MỤC 2.2: TRIGGERS & CONCURRENCY RECORD LOCKING
-- =============================================================================

-- Test 2.1: Trigger 2.2.1 + sp_add_booking_seat chặn đặt trùng ghế (B01 đã thuộc CGV2026000005 ở suất tương lai)
DO $$
DECLARE
    v_tmp_booking_id UUID;
    v_detail_id UUID;
BEGIN
    RAISE NOTICE '--- TEST 2.1: Thử sp_add_booking_seat đặt trùng ghế B01 (đang giữ ở CGV2026000005) ---';
    CALL public.sp_insert_booking(
        p_booking_code   => 'CONFLICT_' || to_char(now(), 'HH24MISS'),
        p_user_id        => 'bb656c14-68e8-4803-a80e-b2ac4e8804a9',
        p_showtime_id    => '90359f2d-ff72-4a20-9118-c2601fa82aad',
        p_ticket_total   => 0,
        p_new_booking_id => v_tmp_booking_id
    );

    BEGIN
        CALL public.sp_add_booking_seat(
            p_booking_id    => v_tmp_booking_id,
            p_seat_id       => 'b3879450-b3fa-490a-9e5b-2efdd45ef1ad', -- B01 đang giữ bởi CGV2026000005
            p_new_detail_id => v_detail_id
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> ĐẠT (Trigger + Record Lock đã chặn trùng ghế): %', SQLERRM;
    END;

    CALL public.sp_delete_booking(v_tmp_booking_id);
END $$;

-- Test 2.2: Trigger 2.2.2 tự động tính thuộc tính dẫn xuất trên đơn pending (Đơn 5)
DO $$
DECLARE
    v_test_bid UUID := 'b2222222-2222-4222-a222-222222222222';
    v_combo_before NUMERIC;
    v_final_before NUMERIC;
    v_combo_after NUMERIC;
    v_final_after NUMERIC;
BEGIN
    RAISE NOTICE '--- TEST 2.2: Thêm My Combo vào đơn pending CGV2026000005 kiểm tra Trigger dẫn xuất ---';
    SELECT combo_total, final_amount INTO v_combo_before, v_final_before
    FROM public.booking WHERE id = v_test_bid;

    INSERT INTO public.booking_combo (
        booking_id, combo_id, quantity, unit_price, subtotal
    ) VALUES (
        v_test_bid, 'cb4fb778-334e-4afe-bdf5-981b8a7f69da', 1, 89000.00, 0
    );

    SELECT combo_total, final_amount INTO v_combo_after, v_final_after
    FROM public.booking WHERE id = v_test_bid;

    RAISE NOTICE '>>> ĐẠT: Trước (combo=%, final=%) -> Sau (combo=%, final=%)',
        v_combo_before, v_final_before, v_combo_after, v_final_after;

    DELETE FROM public.booking_combo
    WHERE booking_id = v_test_bid AND combo_id = 'cb4fb778-334e-4afe-bdf5-981b8a7f69da';
END $$;

-- Test 2.3: Kiểm tra ràng buộc Sweetbox chẵn & Chống lẻ 1 ghế khi confirm
DO $$
DECLARE
    v_sweet_bid UUID;
    v_detail_id UUID;
    v_gap_bid UUID;
BEGIN
    RAISE NOTICE '--- TEST 2.3: Kiểm tra chặn confirm nếu mua lẻ 1 ghế Sweetbox (E01) ---';
    CALL public.sp_insert_booking(
        p_booking_code   => 'SWEET_ODD_' || to_char(now(), 'HH24MISS'),
        p_user_id        => 'bb656c14-68e8-4803-a80e-b2ac4e8804a9',
        p_showtime_id    => '90359f2d-ff72-4a20-9118-c2601fa82aad',
        p_ticket_total   => 0,
        p_new_booking_id => v_sweet_bid
    );

    CALL public.sp_add_booking_seat(v_sweet_bid, '46bb4066-d8c0-43c9-a470-d144a2e973b5', v_detail_id); -- E01 Sweetbox

    BEGIN
        CALL public.sp_update_booking(p_booking_id => v_sweet_bid, p_status => 'confirmed');
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> ĐẠT (Chặn Sweetbox lẻ): %', SQLERRM;
    END;

    CALL public.sp_delete_booking(v_sweet_bid);

    RAISE NOTICE '--- TEST 2.4: Kiểm tra chặn confirm nếu tạo lỗ trống lẻ 1 ghế (B03 khi B01 đã đặt -> hở B02) ---';
    CALL public.sp_insert_booking(
        p_booking_code   => 'GAP_B02_' || to_char(now(), 'HH24MISS'),
        p_user_id        => 'bb656c14-68e8-4803-a80e-b2ac4e8804a9',
        p_showtime_id    => '90359f2d-ff72-4a20-9118-c2601fa82aad',
        p_ticket_total   => 0,
        p_new_booking_id => v_gap_bid
    );

    v_detail_id := NULL;
    CALL public.sp_add_booking_seat(v_gap_bid, 'bc27dd06-7a44-4e02-be15-abe0d45c2d96', v_detail_id); -- B03 (bên cạnh B01 đã giữ -> kẹp trống đúng 1 ghế B02)

    BEGIN
        CALL public.sp_update_booking(p_booking_id => v_gap_bid, p_status => 'confirmed');
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> ĐẠT (Chặn lẻ 1 ghế): %', SQLERRM;
    END;

    CALL public.sp_delete_booking(v_gap_bid);
END $$;


-- =============================================================================
-- 3. DEMO MỤC 2.3: QUERY STORED PROCEDURES (REFCURSOR)
-- =============================================================================

DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
BEGIN
    RAISE NOTICE '--- TEST 3.1: sp_get_user_booking_history (REFCURSOR) ---';
    CALL public.sp_get_user_booking_history(NULL, NULL, NULL, 'created_at', 'DESC', cur);
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        RAISE NOTICE 'Code: % | Khách: % | Rạp: % | Phim: % | Tổng: % | Trạng thái: %',
            rec.booking_code, rec.customer_name, rec.cinema_name, rec.movie_title, rec.final_amount, rec.status;
    END LOOP;
    CLOSE cur;
END $$;

DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
BEGIN
    RAISE NOTICE '--- TEST 3.2: sp_report_showtime_revenue (REFCURSOR) ---';
    CALL public.sp_report_showtime_revenue('2024-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 100000, NULL, cur);
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        RAISE NOTICE 'Rạp: % | Phim: % | Số đơn: % | Doanh thu: % VNĐ',
            rec.cinema_name, rec.movie_title, rec.total_bookings, rec.total_revenue;
    END LOOP;
    CLOSE cur;
END $$;


-- =============================================================================
-- 4. DEMO MỤC 2.4 & TRUY VẤN KIỂM TRA TRÊN DATABASE
-- =============================================================================

SELECT * FROM public.fn_audit_promotion_discount_impact(
    p_promotion_id       => 'a3d45699-819d-43ce-945f-3b5c9a06d076',
    p_min_booking_amount => 0
);

SELECT * FROM public.fn_reconcile_daily_booking_payments(
    p_check_date => '2026-11-02'::DATE,
    p_tolerance  => 0.01
);

-- Truy vấn kiểm tra trạng thái dữ liệu đang hoạt động vs đã xóa mềm sau kiểm thử
SELECT booking_code, status, final_amount, deleted_at
FROM public.booking
ORDER BY created_at DESC;

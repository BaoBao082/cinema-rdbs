SET client_encoding = 'UTF8';

-- 0. KIỂM TRA DỮ LIỆU MẪU (MỤC 1.2: >= 5 DÒNG/BẢNG) & RÀNG BUỘC MỨC BẢNG (MỤC 1.1)


SELECT 'seat_type' AS table_name, COUNT(*) AS active_rows FROM public.seat_type WHERE deleted_at IS NULL
UNION ALL
SELECT 'cinema',                  COUNT(*) FROM public.cinema    WHERE deleted_at IS NULL
UNION ALL
SELECT 'room',                    COUNT(*) FROM public.room      WHERE deleted_at IS NULL
UNION ALL
SELECT 'seat',                    COUNT(*) FROM public.seat      WHERE deleted_at IS NULL;

-- Test 0.0: Xác nhận cả 4 bảng đều đạt tối thiểu 5 dòng dữ liệu mẫu (Rubric 1.2)
DO $$
DECLARE
    v_cnt INT;
BEGIN
    SELECT COUNT(*) INTO v_cnt FROM public.seat_type WHERE deleted_at IS NULL;
    IF v_cnt < 5 THEN RAISE EXCEPTION 'FAIL [Rubric 1.2]: Bảng seat_type chỉ có % dòng (< 5)!', v_cnt; END IF;

    SELECT COUNT(*) INTO v_cnt FROM public.cinema WHERE deleted_at IS NULL;
    IF v_cnt < 5 THEN RAISE EXCEPTION 'FAIL [Rubric 1.2]: Bảng cinema chỉ có % dòng (< 5)!', v_cnt; END IF;

    SELECT COUNT(*) INTO v_cnt FROM public.room WHERE deleted_at IS NULL;
    IF v_cnt < 5 THEN RAISE EXCEPTION 'FAIL [Rubric 1.2]: Bảng room chỉ có % dòng (< 5)!', v_cnt; END IF;

    SELECT COUNT(*) INTO v_cnt FROM public.seat WHERE deleted_at IS NULL;
    IF v_cnt < 5 THEN RAISE EXCEPTION 'FAIL [Rubric 1.2]: Bảng seat chỉ có % dòng (< 5)!', v_cnt; END IF;

    RAISE NOTICE '>>> THÀNH CÔNG [Rubric 1.2]: Cả 4 bảng (seat_type, cinema, room, seat) đều có >= 5 dòng active.';
END $$;

-- Test 0.1: CHECK phụ thu & mã màu HEX trên bảng SEAT_TYPE
DO $$
DECLARE
    v_std_type_id UUID;
    v_blocked     BOOLEAN;
BEGIN
    SELECT id INTO v_std_type_id
    FROM public.seat_type
    WHERE code = 'standard'::public.seat_type_code_enum AND deleted_at IS NULL
    LIMIT 1;

    RAISE NOTICE '--- TEST 0.1a: Thử cập nhật seat_type.surcharge < 0 ---';
    v_blocked := FALSE;
    BEGIN
        UPDATE public.seat_type SET surcharge = -10000 WHERE id = v_std_type_id;
    EXCEPTION WHEN check_violation THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (CHECK surcharge đã chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [0.1a]: Không chặn được surcharge âm!';
    END IF;

    RAISE NOTICE '--- TEST 0.1b: Thử cập nhật seat_type.color sai định dạng HEX ("red") ---';
    v_blocked := FALSE;
    BEGIN
        UPDATE public.seat_type SET color = 'red' WHERE id = v_std_type_id;
    EXCEPTION WHEN check_violation THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (CHECK color đã chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [0.1b]: Không chặn được mã màu sai định dạng!';
    END IF;
END $$;

-- Test 0.2: CHECK định dạng hàng/cột ghế & UNIQUE (room_id, row, col) trên bảng SEAT
DO $$
DECLARE
    v_room_id     UUID;
    v_std_type_id UUID;
    v_blocked     BOOLEAN;
BEGIN
    SELECT r.id INTO v_room_id
    FROM public.room r
    INNER JOIN public.cinema c ON c.id = r.cinema_id
    WHERE lower(trim(c.name)) = lower('CGV Sư Vạn Hạnh')
      AND r.name = 'Cinema 04'
      AND r.deleted_at IS NULL
    LIMIT 1;

    SELECT id INTO v_std_type_id
    FROM public.seat_type
    WHERE code = 'standard'::public.seat_type_code_enum AND deleted_at IS NULL
    LIMIT 1;

    RAISE NOTICE '--- TEST 0.2a: Thử chèn ghế sai định dạng hàng ("1A") ---';
    v_blocked := FALSE;
    BEGIN
        INSERT INTO public.seat (room_id, seat_type_id, "row", col)
        VALUES (v_room_id, v_std_type_id, '1A', '99');
    EXCEPTION WHEN check_violation THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (CHECK seat.row đã chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [0.2a]: Không chặn được seat.row sai định dạng!';
    END IF;

    RAISE NOTICE '--- TEST 0.2b: Thử chèn ghế có số cột = "0" ---';
    v_blocked := FALSE;
    BEGIN
        INSERT INTO public.seat (room_id, seat_type_id, "row", col)
        VALUES (v_room_id, v_std_type_id, 'Z', '0');
    EXCEPTION WHEN check_violation THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (CHECK seat.col đã chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [0.2b]: Không chặn được seat.col = 0!';
    END IF;

    RAISE NOTICE '--- TEST 0.2c: Thử chèn trùng vị trí ghế (room_id, A, 1) ---';
    v_blocked := FALSE;
    BEGIN
        INSERT INTO public.seat (room_id, seat_type_id, "row", col)
        VALUES (v_room_id, v_std_type_id, 'A', '1');
    EXCEPTION WHEN unique_violation THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (UNIQUE uq_seat_room_position đã chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [0.2c]: Không chặn được trùng vị trí ghế!';
    END IF;
END $$;



-- 1. DEMO MỤC 2.1: STORED PROCEDURES CRUD (INSERT, UPDATE, DELETE)


-- Test 1.1: Vòng đời đầy đủ — INSERT (SĐT có khoảng trắng) -> Empty -> LEFT JOIN report
--           -> Partial UPDATE -> Inactive -> Soft Delete -> Chặn truy vấn & thêm phòng
--           -> Tái sử dụng tên (Partial Unique Index) -> Hard Delete
DO $$
DECLARE
    v_id_1        UUID;
    v_id_2        UUID;
    v_name        VARCHAR(200) := 'CGV Demo Lifecycle ' || to_char(now(), 'HH24MISS');
    v_tier        VARCHAR(30);
    v_blocked     BOOLEAN;
    v_found_empty BOOLEAN := FALSE;
    cur           REFCURSOR;
    rec           RECORD;
BEGIN
    RAISE NOTICE '--- TEST 1.1: Vòng đời đầy đủ sp_insert -> sp_update -> Soft/Hard Delete ---';

    CALL public.sp_insert_cinema(
        p_name          => v_name,
        p_phone         => '1900 1530',
        p_address       => '268 Lý Thường Kiệt, Phường Diên Hồng, TP.HCM',
        p_ward          => 'Phường Diên Hồng',
        p_city          => 'TP.HCM',
        p_hotline       => '19006017',
        p_image_urls    => ARRAY['https://cdn.cgv.vn/cinemas/demo-lifecycle.jpg']::VARCHAR[],
        p_description   => 'Cụm rạp tạm phục vụ kiểm thử BTL2',
        p_lat           => 10.7721,
        p_long          => 106.6579,
        p_link_ggmap    => 'https://maps.google.com/?q=10.7721,106.6579',
        p_is_active     => TRUE,
        p_new_cinema_id => v_id_1
    );

    SELECT cinema_tier INTO v_tier FROM public.fn_classify_cinema_tier(v_id_1);
    IF v_tier <> 'Empty' THEN
        RAISE EXCEPTION 'FAIL [1.1]: Kỳ vọng hạng Empty nhưng nhận được "%"', v_tier;
    END IF;
    RAISE NOTICE '>>> Xác nhận nhánh Empty: rạp mới chưa có phòng -> cinema_tier = "%"', v_tier;

    -- Xác nhận LEFT JOIN trong sp_report_cinema_capacity vẫn giữ rạp rỗng khi p_min_seats = 0
    CALL public.sp_report_cinema_capacity(
        p_city      => 'TP.HCM',
        p_min_seats => 0,
        p_refcursor => cur
    );
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        IF rec.cinema_id = v_id_1 AND rec.total_seat_count = 0 THEN
            v_found_empty := TRUE;
        END IF;
    END LOOP;
    CLOSE cur;
    IF NOT v_found_empty THEN
        RAISE EXCEPTION 'FAIL [1.1]: sp_report_cinema_capacity (p_min_seats=0) làm mất cụm rạp chưa có phòng!';
    END IF;
    RAISE NOTICE '>>> THÀNH CÔNG (LEFT JOIN): Rạp rỗng "%" vẫn xuất hiện trong báo cáo với 0 ghế.', v_name;

    CALL public.sp_update_cinema(
        p_cinema_id => v_id_1,
        p_phone     => '028 3864 7256',
        p_is_active => FALSE
    );

    SELECT cinema_tier INTO v_tier FROM public.fn_classify_cinema_tier(v_id_1);
    IF v_tier <> 'Inactive' THEN
        RAISE EXCEPTION 'FAIL [1.1]: Kỳ vọng hạng Inactive nhưng nhận được "%"', v_tier;
    END IF;
    RAISE NOTICE '>>> Xác nhận nhánh Inactive: rạp đã ngưng hoạt động -> cinema_tier = "%"', v_tier;

    CALL public.sp_delete_cinema(p_cinema_id => v_id_1, p_hard_delete => FALSE);

    -- Kiểm tra ẩn bản ghi đã xóa mềm (dùng cờ v_blocked bên ngoài khối EXCEPTION)
    v_blocked := FALSE;
    BEGIN
        PERFORM * FROM public.fn_classify_cinema_tier(v_id_1);
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Ẩn bản ghi đã xóa mềm): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [1.1]: Không chặn được truy vấn rạp đã xóa mềm!';
    END IF;

    -- Kiểm tra trg_room_type_change_compat chặn INSERT phòng vào rạp đã xóa mềm
    v_blocked := FALSE;
    BEGIN
        INSERT INTO public.room (cinema_id, name, room_type)
        VALUES (v_id_1, 'Room Ghost', 'standard'::public.room_room_type_enum);
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Chặn thêm phòng vào rạp đã xóa mềm): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [1.1]: Không chặn được INSERT phòng vào cụm rạp đã xóa mềm!';
    END IF;

    CALL public.sp_insert_cinema(
        p_name          => v_name,
        p_phone         => '19001530',
        p_address       => '268B Lý Thường Kiệt, Phường Diên Hồng, TP.HCM',
        p_ward          => 'Phường Diên Hồng',
        p_city          => 'TP.HCM',
        p_is_active     => FALSE,
        p_new_cinema_id => v_id_2
    );
    RAISE NOTICE '>>> THÀNH CÔNG (Partial Unique Index): Cho phép tái sử dụng tên "%" sau khi bản cũ đã xóa mềm.', v_name;

    CALL public.sp_delete_cinema(p_cinema_id => v_id_2, p_hard_delete => TRUE);
    DELETE FROM public.cinema WHERE id = v_id_1;
END $$;

-- Test 1.2: sp_insert_cinema — Validate lỗi đầu vào
DO $$
DECLARE
    v_dummy   UUID;
    v_blocked BOOLEAN;
BEGIN
    RAISE NOTICE '--- TEST 1.2a: Thử sp_insert_cinema với SĐT chứa chữ ("090abc1234") ---';
    v_blocked := FALSE;
    BEGIN
        CALL public.sp_insert_cinema(
            p_name => 'CGV Sai SĐT', p_phone => '090abc1234',
            p_address => '123 Lê Lợi, TP.HCM', p_new_cinema_id => v_dummy
        );
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [1.2a]: Không chặn được SĐT chứa chữ!';
    END IF;

    RAISE NOTICE '--- TEST 1.2b: Thử sp_insert_cinema với lat ngoài [-90, 90] (120.5) ---';
    v_blocked := FALSE;
    BEGIN
        CALL public.sp_insert_cinema(
            p_name => 'CGV Sai Lat', p_phone => '19001530',
            p_address => '123 Lê Lợi, TP.HCM', p_lat => 120.5, p_long => 106.7,
            p_new_cinema_id => v_dummy
        );
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [1.2b]: Không chặn được vĩ độ lat > 90!';
    END IF;

    RAISE NOTICE '--- TEST 1.2c: Thử sp_insert_cinema với link Google Maps thiếu http(s):// ---';
    v_blocked := FALSE;
    BEGIN
        CALL public.sp_insert_cinema(
            p_name => 'CGV Sai Link', p_phone => '19001530',
            p_address => '123 Lê Lợi, TP.HCM', p_link_ggmap => 'maps.google.com/invalid',
            p_new_cinema_id => v_dummy
        );
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [1.2c]: Không chặn được link Google Maps sai định dạng!';
    END IF;

    RAISE NOTICE '--- TEST 1.2d: Thử sp_insert_cinema trùng tên ("  cgv landmark 81  ") ---';
    v_blocked := FALSE;
    BEGIN
        CALL public.sp_insert_cinema(
            p_name => '  cgv landmark 81  ', p_phone => '19001530',
            p_address => '720A Điện Biên Phủ, TP.HCM', p_new_cinema_id => v_dummy
        );
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [1.2d]: Không chặn được tên cụm rạp trùng lặp!';
    END IF;
END $$;

-- Test 1.3: sp_update_cinema & sp_delete_cinema — Validate lỗi nghiệp vụ
DO $$
DECLARE
    v_giga_id     UUID;
    v_landmark_id UUID;
    v_blocked     BOOLEAN;
BEGIN
    SELECT id INTO v_giga_id FROM public.cinema WHERE lower(trim(name)) = lower('CGV Giga Mall') AND deleted_at IS NULL LIMIT 1;
    SELECT id INTO v_landmark_id FROM public.cinema WHERE lower(trim(name)) = lower('CGV Landmark 81') AND deleted_at IS NULL LIMIT 1;

    RAISE NOTICE '--- TEST 1.3a: Thử sp_update_cinema đổi tên trùng CGV Landmark 81 ---';
    v_blocked := FALSE;
    BEGIN
        CALL public.sp_update_cinema(p_cinema_id => v_giga_id, p_name => 'CGV Landmark 81');
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [1.3a]: Không chặn được đổi tên trùng rạp khác!';
    END IF;

    RAISE NOTICE '--- TEST 1.3b: Thử sp_update_cinema với SĐT quá ngắn ("1234") ---';
    v_blocked := FALSE;
    BEGIN
        CALL public.sp_update_cinema(p_cinema_id => v_giga_id, p_phone => '1234');
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [1.3b]: Không chặn được SĐT quá ngắn!';
    END IF;

    RAISE NOTICE '--- TEST 1.3c: Thử sp_delete_cinema xóa rạp đang hoạt động (CGV Landmark 81) ---';
    v_blocked := FALSE;
    BEGIN
        CALL public.sp_delete_cinema(p_cinema_id => v_landmark_id);
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [1.3c]: Không chặn được xóa cụm rạp đang hoạt động!';
    END IF;

    RAISE NOTICE '--- TEST 1.3d: Thử sp_delete_cinema với UUID không tồn tại ---';
    v_blocked := FALSE;
    BEGIN
        CALL public.sp_delete_cinema(p_cinema_id => '00000000-0000-0000-0000-000000000000');
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [1.3d]: Không chặn được xóa UUID không tồn tại!';
    END IF;
END $$;



-- 2. DEMO MỤC 2.2: TRIGGERS (NGHIỆP VỤ 3 CHIỀU & DẪN XUẤT B -> A)


-- Test 2.1: Toàn bộ 5 kịch bản Trigger ràng buộc nghiệp vụ (Mục 2.2.1)
DO $$
DECLARE
    v_svh_id       UUID;
    v_imax_room_id UUID;
    v_4dx_room_id  UUID;
    v_std_room_id  UUID;
    v_std_type_id  UUID;
    v_swb_type_id  UUID;
    v_dlx_type_id  UUID;
    v_blocked      BOOLEAN;
BEGIN
    SELECT id INTO v_svh_id FROM public.cinema WHERE lower(trim(name)) = lower('CGV Sư Vạn Hạnh') AND deleted_at IS NULL LIMIT 1;
    SELECT id INTO v_imax_room_id FROM public.room WHERE cinema_id = v_svh_id AND name = 'IMAX Theater' AND deleted_at IS NULL LIMIT 1;
    SELECT id INTO v_4dx_room_id  FROM public.room WHERE cinema_id = v_svh_id AND name = '4DX Theater'  AND deleted_at IS NULL LIMIT 1;
    SELECT id INTO v_std_room_id  FROM public.room WHERE cinema_id = v_svh_id AND name = 'Cinema 04'    AND deleted_at IS NULL LIMIT 1;

    SELECT id INTO v_std_type_id FROM public.seat_type WHERE code = 'standard'::public.seat_type_code_enum AND deleted_at IS NULL LIMIT 1;
    SELECT id INTO v_swb_type_id FROM public.seat_type WHERE code = 'sweetbox'::public.seat_type_code_enum AND deleted_at IS NULL LIMIT 1;
    SELECT id INTO v_dlx_type_id FROM public.seat_type WHERE code = 'deluxe'::public.seat_type_code_enum   AND deleted_at IS NULL LIMIT 1;

    RAISE NOTICE '--- TEST 2.1a: [SEAT INSERT] Chặn lắp ghế Deluxe vào phòng Standard ---';
    v_blocked := FALSE;
    BEGIN
        INSERT INTO public.seat (room_id, seat_type_id, "row", col)
        VALUES (v_std_room_id, v_dlx_type_id, 'Z', '99');
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (trg_seat_room_compat đã chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [2.1a]: Không chặn được lắp ghế Deluxe vào phòng Standard!';
    END IF;

    RAISE NOTICE '--- TEST 2.1b: [SEAT INSERT] Chặn lắp ghế đôi Sweetbox vào phòng 4DX ---';
    v_blocked := FALSE;
    BEGIN
        INSERT INTO public.seat (room_id, seat_type_id, "row", col)
        VALUES (v_4dx_room_id, v_swb_type_id, 'Z', '99');
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (trg_seat_room_compat đã chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [2.1b]: Không chặn được lắp ghế đôi Sweetbox vào phòng 4DX!';
    END IF;

    RAISE NOTICE '--- TEST 2.1c: [SEAT UPDATE] Chặn đổi ghế A1 trong phòng Standard sang Deluxe ---';
    v_blocked := FALSE;
    BEGIN
        UPDATE public.seat
        SET seat_type_id = v_dlx_type_id
        WHERE room_id = v_std_room_id AND "row" = 'A' AND col = '1';
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (trg_seat_room_compat đã chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [2.1c]: Không chặn được đổi ghế A1 phòng Standard sang Deluxe!';
    END IF;

    RAISE NOTICE '--- TEST 2.1d: [ROOM UPDATE] Chặn đổi phòng IMAX (đang có ghế Deluxe) sang Standard ---';
    v_blocked := FALSE;
    BEGIN
        UPDATE public.room
        SET room_type = 'standard'::public.room_room_type_enum
        WHERE id = v_imax_room_id;
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (trg_room_type_change_compat đã chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [2.1d]: Không chặn được đổi phòng IMAX có ghế Deluxe sang Standard!';
    END IF;

    RAISE NOTICE '--- TEST 2.1e: [SEAT_TYPE UPDATE] Chặn tắt/xóa mềm loại ghế Standard đang sử dụng ---';
    v_blocked := FALSE;
    BEGIN
        UPDATE public.seat_type
        SET is_active = FALSE
        WHERE id = v_std_type_id;
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (trg_seat_type_code_change_compat đã chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [2.1e]: Không chặn được vô hiệu hóa loại ghế đang sử dụng!';
    END IF;
END $$;

-- Test 2.2: Chuỗi Trigger dẫn xuất B -> A (INSERT / Soft Delete / Restore / Hard Delete / Protect)
DO $$
DECLARE
    v_cinema_id   UUID;
    v_room_id     UUID;
    v_std_type_id UUID;
    v_seat_id     UUID;
    v_seats_0     INT; v_cap_0    INT;
    v_seats_ins   INT; v_cap_ins  INT;
    v_seats_sdel  INT; v_cap_sdel INT;
    v_seats_rest  INT; v_cap_rest INT;
    v_seats_hdel  INT; v_cap_hdel INT;
    v_seats_tamp  INT;
BEGIN
    RAISE NOTICE '--- TEST 2.2: Chuỗi Trigger dẫn xuất B -> A & bảo vệ room.total_seats ---';

    SELECT id INTO v_cinema_id FROM public.cinema WHERE lower(trim(name)) = lower('CGV Sư Vạn Hạnh') AND deleted_at IS NULL LIMIT 1;
    SELECT id INTO v_room_id   FROM public.room WHERE cinema_id = v_cinema_id AND name = 'Cinema 04' AND deleted_at IS NULL LIMIT 1;
    SELECT id INTO v_std_type_id FROM public.seat_type WHERE code = 'standard'::public.seat_type_code_enum AND deleted_at IS NULL LIMIT 1;

    SELECT total_seats INTO v_seats_0 FROM public.room WHERE id = v_room_id;
    SELECT total_capacity INTO v_cap_0 FROM public.cinema WHERE id = v_cinema_id;

    -- 1. INSERT ghế mới (Z98) -> tăng +1
    INSERT INTO public.seat (room_id, seat_type_id, "row", col)
    VALUES (v_room_id, v_std_type_id, 'Z', '98')
    RETURNING id INTO v_seat_id;

    SELECT total_seats INTO v_seats_ins FROM public.room WHERE id = v_room_id;
    SELECT total_capacity INTO v_cap_ins FROM public.cinema WHERE id = v_cinema_id;
    IF v_seats_ins <> v_seats_0 + 1 OR v_cap_ins <> v_cap_0 + 1 THEN
        RAISE EXCEPTION 'FAIL [INSERT]: Expected (%, %), got (%, %)', v_seats_0 + 1, v_cap_0 + 1, v_seats_ins, v_cap_ins;
    END IF;
    RAISE NOTICE '>>> [1. INSERT]      room.total_seats: % -> % | cinema.total_capacity: % -> %', v_seats_0, v_seats_ins, v_cap_0, v_cap_ins;

    -- 2. Soft Delete ghế -> giảm -1
    UPDATE public.seat SET deleted_at = now() WHERE id = v_seat_id;

    SELECT total_seats INTO v_seats_sdel FROM public.room WHERE id = v_room_id;
    SELECT total_capacity INTO v_cap_sdel FROM public.cinema WHERE id = v_cinema_id;
    IF v_seats_sdel <> v_seats_0 OR v_cap_sdel <> v_cap_0 THEN
        RAISE EXCEPTION 'FAIL [SOFT DELETE]: Expected (%, %), got (%, %)', v_seats_0, v_cap_0, v_seats_sdel, v_cap_sdel;
    END IF;
    RAISE NOTICE '>>> [2. SOFT DELETE] room.total_seats: % -> % | cinema.total_capacity: % -> %', v_seats_ins, v_seats_sdel, v_cap_ins, v_cap_sdel;

    -- 3. Khôi phục ghế -> tăng lại +1
    UPDATE public.seat SET deleted_at = NULL WHERE id = v_seat_id;

    SELECT total_seats INTO v_seats_rest FROM public.room WHERE id = v_room_id;
    SELECT total_capacity INTO v_cap_rest FROM public.cinema WHERE id = v_cinema_id;
    IF v_seats_rest <> v_seats_0 + 1 OR v_cap_rest <> v_cap_0 + 1 THEN
        RAISE EXCEPTION 'FAIL [RESTORE]: Expected (%, %), got (%, %)', v_seats_0 + 1, v_cap_0 + 1, v_seats_rest, v_cap_rest;
    END IF;
    RAISE NOTICE '>>> [3. RESTORE]     room.total_seats: % -> % | cinema.total_capacity: % -> %', v_seats_sdel, v_seats_rest, v_cap_sdel, v_cap_rest;

    -- 4. Hard Delete ghế (dọn sạch) -> quay về giá trị ban đầu
    DELETE FROM public.seat WHERE id = v_seat_id;

    SELECT total_seats INTO v_seats_hdel FROM public.room WHERE id = v_room_id;
    SELECT total_capacity INTO v_cap_hdel FROM public.cinema WHERE id = v_cinema_id;
    IF v_seats_hdel <> v_seats_0 OR v_cap_hdel <> v_cap_0 THEN
        RAISE EXCEPTION 'FAIL [HARD DELETE]: Expected (%, %), got (%, %)', v_seats_0, v_cap_0, v_seats_hdel, v_cap_hdel;
    END IF;
    RAISE NOTICE '>>> [4. HARD DELETE] room.total_seats: % -> % | cinema.total_capacity: % -> %', v_seats_rest, v_seats_hdel, v_cap_rest, v_cap_hdel;

    -- 5. Thử sửa tay trực tiếp room.total_seats = 999 -> Trigger tự tính lại đúng số ghế thực tế
    UPDATE public.room SET total_seats = 999 WHERE id = v_room_id;
    SELECT total_seats INTO v_seats_tamp FROM public.room WHERE id = v_room_id;
    IF v_seats_tamp <> v_seats_0 THEN
        RAISE EXCEPTION 'FAIL [PROTECT]: Không bảo vệ được room.total_seats (Expected %, got %)!', v_seats_0, v_seats_tamp;
    END IF;
    RAISE NOTICE '>>> [5. PROTECT]     UPDATE trực tiếp total_seats = 999 đã tự quy về đúng % ghế.', v_seats_tamp;
END $$;



-- 3. DEMO MỤC 2.3: QUERY STORED PROCEDURES (REFCURSOR)


-- Test 3.1a: Tra cứu phòng IMAX tại TP.HCM
DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
BEGIN
    RAISE NOTICE '--- TEST 3.1a: sp_search_cinema_rooms — Lọc phòng IMAX tại TP.HCM ---';
    CALL public.sp_search_cinema_rooms(
        p_city      => 'TP.HCM',
        p_room_type => 'imax',
        p_is_active => TRUE,
        p_sort_by   => 'total_seats',
        p_sort_dir  => 'DESC',
        p_refcursor => cur
    );
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        RAISE NOTICE 'Rạp: % (%) | Phòng: % (%) | Số ghế: % | Ảnh: %',
            rec.cinema_name, rec.ward, rec.room_name, rec.room_type, rec.total_seats, rec.image_count;
    END LOOP;
    CLOSE cur;
END $$;

-- Test 3.1b: Validate lỗi tham số p_room_type ngoài 3 loại EERD
DO $$
DECLARE
    cur       REFCURSOR;
    v_blocked BOOLEAN := FALSE;
BEGIN
    RAISE NOTICE '--- TEST 3.1b: Thử sp_search_cinema_rooms với p_room_type ngoài EERD ("gold_class") ---';
    BEGIN
        CALL public.sp_search_cinema_rooms(p_room_type => 'gold_class', p_refcursor => cur);
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [3.1b]: Không chặn được p_room_type ngoài 3 loại EERD!';
    END IF;
END $$;

-- Test 3.2a: Báo cáo quy mô & phụ thu ghế cụm rạp TP.HCM có >= 400 ghế (HAVING)
DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
BEGIN
    RAISE NOTICE '--- TEST 3.2a: sp_report_cinema_capacity — TP.HCM, min_seats = 400 ---';
    CALL public.sp_report_cinema_capacity(
        p_city      => 'TP.HCM',
        p_room_type => NULL,
        p_min_seats => 400,
        p_refcursor => cur
    );
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        RAISE NOTICE 'Rạp: % (%) | Phòng: % | Tổng ghế: % (Thường: %, Phụ thu: %) | Phụ thu TB: % VNĐ',
            rec.cinema_name, rec.ward, rec.active_room_count,
            rec.total_seat_count, rec.standard_seat_count, rec.premium_seat_count, rec.avg_surcharge;
    END LOOP;
    CLOSE cur;
END $$;

-- Test 3.2b: Validate lỗi p_min_seats < 0
DO $$
DECLARE
    cur       REFCURSOR;
    v_blocked BOOLEAN := FALSE;
BEGIN
    RAISE NOTICE '--- TEST 3.2b: Thử sp_report_cinema_capacity với p_min_seats = -50 ---';
    BEGIN
        CALL public.sp_report_cinema_capacity(p_city => 'TP.HCM', p_min_seats => -50, p_refcursor => cur);
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [3.2b]: Không chặn được p_min_seats âm!';
    END IF;
END $$;



-- 4. DEMO MỤC 2.4: FUNCTIONS (CURSOR + LOOP + IF + VALIDATE)


-- Test 4.1a: So sánh doanh thu tối đa các phòng tại CGV Landmark 81 (giá gốc 90.000đ)
SELECT f.*
FROM public.room r
INNER JOIN public.cinema c ON c.id = r.cinema_id
CROSS JOIN LATERAL public.fn_calc_room_max_revenue(r.id, 90000) AS f
WHERE lower(trim(c.name)) = lower('CGV Landmark 81')
  AND r.deleted_at IS NULL
  AND c.deleted_at IS NULL
ORDER BY f.max_revenue DESC, f.room_name ASC;

-- Test 4.1b: Validate lỗi tham số cho fn_calc_room_max_revenue
DO $$
DECLARE
    v_room_id UUID;
    v_blocked BOOLEAN;
BEGIN
    SELECT id INTO v_room_id FROM public.room WHERE deleted_at IS NULL LIMIT 1;

    RAISE NOTICE '--- TEST 4.1b(1): Thử fn_calc_room_max_revenue với p_base_price <= 0 (-50000) ---';
    v_blocked := FALSE;
    BEGIN
        PERFORM * FROM public.fn_calc_room_max_revenue(v_room_id, -50000);
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [4.1b(1)]: Không chặn được p_base_price <= 0!';
    END IF;

    RAISE NOTICE '--- TEST 4.1b(2): Thử fn_calc_room_max_revenue với room_id không tồn tại ---';
    v_blocked := FALSE;
    BEGIN
        PERFORM * FROM public.fn_calc_room_max_revenue('00000000-0000-0000-0000-000000000000', 90000);
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [4.1b(2)]: Không chặn được room_id không tồn tại!';
    END IF;
END $$;

-- Test 4.2a: Phân hạng toàn bộ cụm rạp đang hoạt động trong hệ thống
SELECT t.*
FROM public.cinema c
CROSS JOIN LATERAL public.fn_classify_cinema_tier(c.id) AS t
WHERE c.deleted_at IS NULL
ORDER BY t.total_capacity DESC, t.cinema_name ASC;

-- Test 4.2b: Validate lỗi tham số cho fn_classify_cinema_tier
DO $$
DECLARE
    v_blocked BOOLEAN;
BEGIN
    RAISE NOTICE '--- TEST 4.2b(1): Thử fn_classify_cinema_tier với p_cinema_id = NULL ---';
    v_blocked := FALSE;
    BEGIN
        PERFORM * FROM public.fn_classify_cinema_tier(NULL);
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [4.2b(1)]: Không chặn được p_cinema_id = NULL!';
    END IF;

    RAISE NOTICE '--- TEST 4.2b(2): Thử fn_classify_cinema_tier với UUID không tồn tại ---';
    v_blocked := FALSE;
    BEGIN
        PERFORM * FROM public.fn_classify_cinema_tier('00000000-0000-0000-0000-000000000000');
    EXCEPTION WHEN OTHERS THEN
        v_blocked := TRUE;
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
    IF NOT v_blocked THEN
        RAISE EXCEPTION 'FAIL [4.2b(2)]: Không chặn được UUID không tồn tại!';
    END IF;
END $$;
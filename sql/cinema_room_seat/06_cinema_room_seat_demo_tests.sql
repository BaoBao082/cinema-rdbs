SET client_encoding = 'UTF8';

-- 0. KIỂM TRA DỮ LIỆU MẪU (MỤC 1.2) & RÀNG BUỘC MỨC BẢNG / EERD OPTION 8A (MỤC 1.1)

-- Thống kê số lượng bản ghi đang hoạt động của cả 5 bảng trong Phân hệ 2
SELECT 'type'         AS table_name, COUNT(*) AS active_rows FROM public.type         WHERE deleted_at IS NULL
UNION ALL
SELECT 'cinema',                     COUNT(*) FROM public.cinema       WHERE deleted_at IS NULL
UNION ALL
SELECT 'cinema_image',               COUNT(*) FROM public.cinema_image
UNION ALL
SELECT 'room',                       COUNT(*) FROM public.room         WHERE deleted_at IS NULL
UNION ALL
SELECT 'seat',                       COUNT(*) FROM public.seat         WHERE deleted_at IS NULL;

-- Test 0.1: CHECK phụ thu loại ghế không được âm (CK_type_surcharge_non_negative)
DO $$
BEGIN
    RAISE NOTICE '--- TEST 0.1: Thử cập nhật type.surcharge < 0 ---';
    UPDATE public.type
    SET surcharge = -10000
    WHERE id = '22222222-2222-4222-a222-222222222201';
    RAISE EXCEPTION 'FAIL: Không chặn được surcharge âm!';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE '>>> THÀNH CÔNG (CHECK đã chặn): %', SQLERRM;
END $$;

-- Test 0.2: CHECK phân lớp rời nhau bảng TYPE (Option 8A — CK_type_specialization_disjoint)
DO $$
BEGIN
    RAISE NOTICE '--- TEST 0.2: Thử chèn loại ghế VIP nhưng lại điền cột armrest_type của Standard ---';
    INSERT INTO public.type (name, surcharge, seat_category, armrest_type, recline_angle, has_usb_port)
    VALUES ('Ghế VIP Sai Phân Lớp', 25000, 'vip', 'Fixed Plastic', 120, TRUE);
    RAISE EXCEPTION 'FAIL: Không chặn được vi phạm phân lớp TYPE!';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE '>>> THÀNH CÔNG (CHECK Option 8A đã chặn): %', SQLERRM;
END $$;

-- Test 0.3: CHECK phân lớp rời nhau bảng ROOM (Option 8A — CK_room_specialization_disjoint)
DO $$
BEGIN
    RAISE NOTICE '--- TEST 0.3: Thử chèn phòng IMAX nhưng lại điền is_3d_supported của Standard ---';
    INSERT INTO public.room (
        cinema_id, room_no, name, status, room_type,
        is_3d_supported, screen_size, projector_type
    ) VALUES (
        '11111111-1111-4111-a111-111111111101', 90, 'IMAX Sai Phân Lớp',
        'active', 'imax', TRUE, '22m x 12m', 'Dual 4K Laser'
    );
    RAISE EXCEPTION 'FAIL: Không chặn được vi phạm phân lớp ROOM!';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE '>>> THÀNH CÔNG (CHECK Option 8A đã chặn): %', SQLERRM;
END $$;

-- Test 0.4: CHECK định dạng hàng/cột ghế & khóa chính tổ hợp PK_seat
DO $$
BEGIN
    RAISE NOTICE '--- TEST 0.4a: Thử chèn ghế sai định dạng hàng ("1A") ---';
    BEGIN
        INSERT INTO public.seat (cinema_id, room_no, "row", col, type_id)
        VALUES ('11111111-1111-4111-a111-111111111101', 4, '1A', 99, '22222222-2222-4222-a222-222222222201');
        RAISE EXCEPTION 'FAIL: Không chặn được seat.row sai định dạng!';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE '>>> THÀNH CÔNG (CHECK seat.row đã chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 0.4b: Thử chèn ghế có số cột <= 0 (col = 0) ---';
    BEGIN
        INSERT INTO public.seat (cinema_id, room_no, "row", col, type_id)
        VALUES ('11111111-1111-4111-a111-111111111101', 4, 'Z', 0, '22222222-2222-4222-a222-222222222201');
        RAISE EXCEPTION 'FAIL: Không chặn được seat.col <= 0!';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE '>>> THÀNH CÔNG (CHECK seat.col đã chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 0.4c: Thử chèn trùng khóa chính tổ hợp (cinema_id, room_no, row, col) = (Phòng 4, A, 1) ---';
    BEGIN
        INSERT INTO public.seat (cinema_id, room_no, "row", col, type_id)
        VALUES ('11111111-1111-4111-a111-111111111101', 4, 'A', 1, '22222222-2222-4222-a222-222222222201');
        RAISE EXCEPTION 'FAIL: Không chặn được trùng PK_seat!';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE '>>> THÀNH CÔNG (PK_seat đã chặn): %', SQLERRM;
    END;
END $$;

-- Test 0.5: CHECK định dạng URL ảnh rạp (CK_cinema_image_url_format)
DO $$
BEGIN
    RAISE NOTICE '--- TEST 0.5: Thử chèn cinema_image không có giao thức http(s):// ---';
    INSERT INTO public.cinema_image (cinema_id, image_url)
    VALUES ('11111111-1111-4111-a111-111111111101', 'cdn.cgv.vn/no-protocol.jpg');
    RAISE EXCEPTION 'FAIL: Không chặn được image_url sai định dạng!';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE '>>> THÀNH CÔNG (CHECK cinema_image đã chặn): %', SQLERRM;
END $$;



-- 1. DEMO MỤC 2.1: STORED PROCEDURES CRUD (INSERT, UPDATE, DELETE)


-- Test 1.1: Vòng đời đầy đủ — INSERT -> Hạng Empty -> Partial UPDATE -> Hạng Inactive
--           -> Soft Delete -> Tạo lại trùng tên (Partial Unique Index) -> Hard Delete dọn sạch
DO $$
DECLARE
    v_id_1 UUID;
    v_id_2 UUID;
    v_name VARCHAR(200) := 'CGV Demo Lifecycle ' || to_char(now(), 'HH24MISS');
    v_tier VARCHAR(30);
BEGIN
    RAISE NOTICE '--- TEST 1.1: Vòng đời đầy đủ sp_insert -> sp_update -> Soft/Hard Delete -> Partial Unique ---';

    -- Bước 1: Thêm cụm rạp mới
    CALL public.sp_insert_cinema(
        p_name          => v_name,
        p_house_number  => '268',
        p_street        => 'Lý Thường Kiệt',
        p_district      => 'Phường Diên Hồng',
        p_city          => 'TP.HCM',
        p_phone         => '19001530',
        p_description   => 'Cụm rạp tạm phục vụ kiểm thử BTL2',
        p_lat           => 10.7721,
        p_long          => 106.6579,
        p_is_active     => TRUE,
        p_link_ggmap    => 'https://maps.google.com/?q=10.7721,106.6579',
        p_new_cinema_id => v_id_1
    );

    -- Bước 2: Kiểm tra nhánh 'Empty' của fn_classify_cinema_tier (rạp mới chưa có phòng)
    SELECT cinema_tier INTO v_tier FROM public.fn_classify_cinema_tier(v_id_1);
    IF v_tier <> 'Empty' THEN
        RAISE EXCEPTION 'FAIL: Kỳ vọng hạng Empty nhưng nhận được "%"', v_tier;
    END IF;
    RAISE NOTICE '>>> Xác nhận nhánh Empty: rạp mới chưa có phòng -> cinema_tier = "%"', v_tier;

    -- Bước 3: Partial UPDATE chuyển sang is_active = FALSE và đổi SĐT
    CALL public.sp_update_cinema(
        p_cinema_id => v_id_1,
        p_phone     => '02838647256',
        p_is_active => FALSE
    );

    -- Bước 4: Kiểm tra nhánh 'Inactive' của fn_classify_cinema_tier
    SELECT cinema_tier INTO v_tier FROM public.fn_classify_cinema_tier(v_id_1);
    IF v_tier <> 'Inactive' THEN
        RAISE EXCEPTION 'FAIL: Kỳ vọng hạng Inactive nhưng nhận được "%"', v_tier;
    END IF;
    RAISE NOTICE '>>> Xác nhận nhánh Inactive: rạp đã ngưng hoạt động -> cinema_tier = "%"', v_tier;

    -- Bước 5: Soft Delete (p_hard_delete => FALSE)
    CALL public.sp_delete_cinema(p_cinema_id => v_id_1, p_hard_delete => FALSE);

    -- Bước 6: Kiểm tra hàm phân hạng từ chối bản ghi đã xóa mềm
    BEGIN
        PERFORM * FROM public.fn_classify_cinema_tier(v_id_1);
        RAISE EXCEPTION 'FAIL: Không chặn được truy vấn rạp đã xóa mềm!';
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Ẩn bản ghi đã xóa mềm): %', SQLERRM;
    END;

    -- Bước 7: Tạo lại cụm rạp TRÙNG TÊN sau khi bản ghi cũ đã xóa mềm (kiểm chứng UQ_cinema_name_active)
    CALL public.sp_insert_cinema(
        p_name          => v_name,
        p_house_number  => '268B',
        p_street        => 'Lý Thường Kiệt',
        p_district      => 'Phường Diên Hồng',
        p_city          => 'TP.HCM',
        p_phone         => '19001530',
        p_is_active     => FALSE,
        p_new_cinema_id => v_id_2
    );
    RAISE NOTICE '>>> THÀNH CÔNG (Partial Unique Index): Cho phép tái sử dụng tên "%" sau khi bản cũ đã xóa mềm.', v_name;

    -- Bước 8: Hard Delete dọn sạch cả 2 bản ghi tạm
    CALL public.sp_delete_cinema(p_cinema_id => v_id_2, p_hard_delete => TRUE);
    DELETE FROM public.cinema WHERE id = v_id_1;
END $$;

-- Test 1.2: sp_insert_cinema — Validate hàng loạt lỗi đầu vào (SĐT, tọa độ, link, trùng tên)
DO $$
DECLARE
    v_dummy UUID;
BEGIN
    RAISE NOTICE '--- TEST 1.2a: Thử sp_insert_cinema với SĐT chứa chữ (090abc1234) ---';
    BEGIN
        CALL public.sp_insert_cinema(
            p_name => 'CGV Sai SĐT', p_house_number => '123', p_street => 'Lê Lợi',
            p_district => 'Phường Bến Thành', p_city => 'TP.HCM', p_phone => '090abc1234',
            p_new_cinema_id => v_dummy
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 1.2b: Thử sp_insert_cinema với vĩ độ ngoài [-90, 90] (lat = 120.5) ---';
    BEGIN
        CALL public.sp_insert_cinema(
            p_name => 'CGV Sai Lat', p_house_number => '123', p_street => 'Lê Lợi',
            p_district => 'Phường Bến Thành', p_city => 'TP.HCM', p_phone => '19001530',
            p_lat => 120.5, p_long => 106.7, p_new_cinema_id => v_dummy
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 1.2c: Thử sp_insert_cinema với link Google Maps thiếu http(s):// ---';
    BEGIN
        CALL public.sp_insert_cinema(
            p_name => 'CGV Sai Link', p_house_number => '123', p_street => 'Lê Lợi',
            p_district => 'Phường Bến Thành', p_city => 'TP.HCM', p_phone => '19001530',
            p_link_ggmap => 'maps.google.com/khong-hop-le', p_new_cinema_id => v_dummy
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 1.2d: Thử sp_insert_cinema trùng tên (không phân biệt hoa/thường) ---';
    BEGIN
        CALL public.sp_insert_cinema(
            p_name => '  cgv landmark 81  ', p_house_number => '720A', p_street => 'Điện Biên Phủ',
            p_district => 'Phường Thạnh Mỹ Tây', p_city => 'TP.HCM', p_phone => '19001530',
            p_new_cinema_id => v_dummy
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
END $$;

-- Test 1.3: sp_update_cinema — Validate lỗi trùng tên, sai SĐT, sai kinh độ, UUID không tồn tại
DO $$
BEGIN
    RAISE NOTICE '--- TEST 1.3a: Thử sp_update_cinema đổi tên CGV Giga Mall trùng CGV Landmark 81 ---';
    BEGIN
        CALL public.sp_update_cinema(
            p_cinema_id => '11111111-1111-4111-a111-111111111105',
            p_name      => 'CGV Landmark 81'
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 1.3b: Thử sp_update_cinema cập nhật SĐT quá ngắn ("1234") ---';
    BEGIN
        CALL public.sp_update_cinema(
            p_cinema_id => '11111111-1111-4111-a111-111111111105',
            p_phone     => '1234'
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 1.3c: Thử sp_update_cinema với kinh độ ngoài [-180, 180] (long = 200) ---';
    BEGIN
        CALL public.sp_update_cinema(
            p_cinema_id => '11111111-1111-4111-a111-111111111105',
            p_long      => 200.0
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 1.3d: Thử sp_update_cinema với UUID không tồn tại ---';
    BEGIN
        CALL public.sp_update_cinema(
            p_cinema_id => '00000000-0000-0000-0000-000000000000',
            p_phone     => '19001530'
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
END $$;

-- Test 1.4: sp_delete_cinema — Chặn xóa rạp đang hoạt động & UUID không tồn tại
DO $$
BEGIN
    RAISE NOTICE '--- TEST 1.4a: Thử sp_delete_cinema xóa rạp CGV Landmark 81 đang hoạt động ---';
    BEGIN
        CALL public.sp_delete_cinema(p_cinema_id => '11111111-1111-4111-a111-111111111102');
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 1.4b: Thử sp_delete_cinema với UUID không tồn tại ---';
    BEGIN
        CALL public.sp_delete_cinema(p_cinema_id => '00000000-0000-0000-0000-000000000000');
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
END $$;



-- 2. DEMO MỤC 2.2: TRIGGERS (NGHIỆP VỤ 3 CHIỀU, DẪN XUẤT B -> A, AUDIT)


-- Test 2.1: Toàn bộ 6 kịch bản Trigger ràng buộc nghiệp vụ (Mục 2.2.1)
DO $$
BEGIN
    RAISE NOTICE '--- TEST 2.1a: [SEAT INSERT] Chặn lắp ghế Deluxe vào phòng Standard (Phòng 4) ---';
    BEGIN
        INSERT INTO public.seat (cinema_id, room_no, "row", col, type_id)
        VALUES ('11111111-1111-4111-a111-111111111101', 4, 'Z', 99, '22222222-2222-4222-a222-222222222204');
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (TRG_seat_room_compat đã chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 2.1b: [SEAT INSERT] Chặn lắp ghế đôi Sweetbox vào phòng 4DX (Phòng 2) ---';
    BEGIN
        INSERT INTO public.seat (cinema_id, room_no, "row", col, type_id)
        VALUES ('11111111-1111-4111-a111-111111111101', 2, 'Z', 99, '22222222-2222-4222-a222-222222222203');
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (TRG_seat_room_compat đã chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 2.1c: [SEAT UPDATE] Chặn đổi ghế A1 trong phòng Standard sang loại Deluxe ---';
    BEGIN
        UPDATE public.seat
        SET type_id = '22222222-2222-4222-a222-222222222204'
        WHERE cinema_id = '11111111-1111-4111-a111-111111111101'
          AND room_no = 4 AND "row" = 'A' AND col = 1;
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (TRG_seat_room_compat đã chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 2.1d: [ROOM UPDATE] Chặn đổi phòng IMAX (đang có 24 ghế Deluxe) sang Standard ---';
    BEGIN
        UPDATE public.room
        SET room_type       = 'standard',
            is_3d_supported = FALSE,
            screen_size     = NULL,
            projector_type  = NULL
        WHERE cinema_id = '11111111-1111-4111-a111-111111111101'
          AND room_no = 1;
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (TRG_room_type_change_compat đã chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 2.1e: [TYPE UPDATE] Chặn xóa mềm loại ghế "Ghế thường" đang có ghế sử dụng ---';
    BEGIN
        UPDATE public.type
        SET deleted_at = now()
        WHERE id = '22222222-2222-4222-a222-222222222201';
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (TRG_type_category_change_compat đã chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 2.1f: [SEAT INSERT] Chặn lắp ghế mới vào phòng đang ở trạng thái inactive ---';
    INSERT INTO public.room (cinema_id, room_no, name, status, room_type, is_3d_supported)
    VALUES ('11111111-1111-4111-a111-111111111101', 99, 'Temp Inactive Room', 'inactive', 'standard', FALSE);

    BEGIN
        INSERT INTO public.seat (cinema_id, room_no, "row", col, type_id)
        VALUES ('11111111-1111-4111-a111-111111111101', 99, 'A', 1, '22222222-2222-4222-a222-222222222201');
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (TRG_seat_room_compat đã chặn): %', SQLERRM;
    END;

    DELETE FROM public.room
    WHERE cinema_id = '11111111-1111-4111-a111-111111111101' AND room_no = 99;
END $$;

-- Test 2.2: Chuỗi Trigger dẫn xuất B -> A qua đủ 4 thao tác:
--           INSERT ghế -> Soft Delete ghế -> Khôi phục ghế -> Hard Delete ghế
DO $$
DECLARE
    v_cinema_id    UUID := '11111111-1111-4111-a111-111111111101';
    v_room_no      INT  := 4;
    v_seats_0      INT;  v_cap_0 INT;
    v_seats_ins    INT;  v_cap_ins INT;
    v_seats_sdel   INT;  v_cap_sdel INT;
    v_seats_rest   INT;  v_cap_rest INT;
    v_seats_hdel   INT;  v_cap_hdel INT;
BEGIN
    RAISE NOTICE '--- TEST 2.2: Kiểm tra chuỗi Trigger dẫn xuất B -> A (INSERT / Soft Delete / Restore / Hard Delete) ---';

    SELECT total_seats INTO v_seats_0 FROM public.room WHERE cinema_id = v_cinema_id AND room_no = v_room_no;
    SELECT total_capacity INTO v_cap_0 FROM public.cinema WHERE id = v_cinema_id;

    -- 1. INSERT ghế mới (Z98) -> tăng +1
    INSERT INTO public.seat (cinema_id, room_no, "row", col, type_id)
    VALUES (v_cinema_id, v_room_no, 'Z', 98, '22222222-2222-4222-a222-222222222201');

    SELECT total_seats INTO v_seats_ins FROM public.room WHERE cinema_id = v_cinema_id AND room_no = v_room_no;
    SELECT total_capacity INTO v_cap_ins FROM public.cinema WHERE id = v_cinema_id;
    IF v_seats_ins <> v_seats_0 + 1 OR v_cap_ins <> v_cap_0 + 1 THEN
        RAISE EXCEPTION 'FAIL [INSERT]: Expected (%, %), got (%, %)', v_seats_0 + 1, v_cap_0 + 1, v_seats_ins, v_cap_ins;
    END IF;
    RAISE NOTICE '>>> [1. INSERT]      room.total_seats: % -> % | cinema.total_capacity: % -> %', v_seats_0, v_seats_ins, v_cap_0, v_cap_ins;

    -- 2. Soft Delete ghế (deleted_at = now()) -> giảm -1
    UPDATE public.seat
    SET deleted_at = now()
    WHERE cinema_id = v_cinema_id AND room_no = v_room_no AND "row" = 'Z' AND col = 98;

    SELECT total_seats INTO v_seats_sdel FROM public.room WHERE cinema_id = v_cinema_id AND room_no = v_room_no;
    SELECT total_capacity INTO v_cap_sdel FROM public.cinema WHERE id = v_cinema_id;
    IF v_seats_sdel <> v_seats_0 OR v_cap_sdel <> v_cap_0 THEN
        RAISE EXCEPTION 'FAIL [SOFT DELETE]: Expected (%, %), got (%, %)', v_seats_0, v_cap_0, v_seats_sdel, v_cap_sdel;
    END IF;
    RAISE NOTICE '>>> [2. SOFT DELETE] room.total_seats: % -> % | cinema.total_capacity: % -> %', v_seats_ins, v_seats_sdel, v_cap_ins, v_cap_sdel;

    -- 3. Khôi phục ghế (deleted_at = NULL) -> tăng lại +1
    UPDATE public.seat
    SET deleted_at = NULL
    WHERE cinema_id = v_cinema_id AND room_no = v_room_no AND "row" = 'Z' AND col = 98;

    SELECT total_seats INTO v_seats_rest FROM public.room WHERE cinema_id = v_cinema_id AND room_no = v_room_no;
    SELECT total_capacity INTO v_cap_rest FROM public.cinema WHERE id = v_cinema_id;
    IF v_seats_rest <> v_seats_0 + 1 OR v_cap_rest <> v_cap_0 + 1 THEN
        RAISE EXCEPTION 'FAIL [RESTORE]: Expected (%, %), got (%, %)', v_seats_0 + 1, v_cap_0 + 1, v_seats_rest, v_cap_rest;
    END IF;
    RAISE NOTICE '>>> [3. RESTORE]     room.total_seats: % -> % | cinema.total_capacity: % -> %', v_seats_sdel, v_seats_rest, v_cap_sdel, v_cap_rest;

    -- 4. Hard Delete ghế (dọn sạch) -> quay về giá trị ban đầu
    DELETE FROM public.seat
    WHERE cinema_id = v_cinema_id AND room_no = v_room_no AND "row" = 'Z' AND col = 98;

    SELECT total_seats INTO v_seats_hdel FROM public.room WHERE cinema_id = v_cinema_id AND room_no = v_room_no;
    SELECT total_capacity INTO v_cap_hdel FROM public.cinema WHERE id = v_cinema_id;
    IF v_seats_hdel <> v_seats_0 OR v_cap_hdel <> v_cap_0 THEN
        RAISE EXCEPTION 'FAIL [HARD DELETE]: Expected (%, %), got (%, %)', v_seats_0, v_cap_0, v_seats_hdel, v_cap_hdel;
    END IF;
    RAISE NOTICE '>>> [4. HARD DELETE] room.total_seats: % -> % | cinema.total_capacity: % -> %', v_seats_rest, v_seats_hdel, v_cap_rest, v_cap_hdel;
END $$;



-- 3. DEMO MỤC 2.3: QUERY STORED PROCEDURES (REFCURSOR)


-- Test 3.1a: Tra cứu toàn bộ phòng IMAX đang hoạt động tại TP.HCM
DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
BEGIN
    RAISE NOTICE '--- TEST 3.1a: sp_search_cinema_rooms — Lọc phòng IMAX đang active tại TP.HCM ---';
    CALL public.sp_search_cinema_rooms(
        p_city      => 'TP.HCM',
        p_room_type => 'imax',
        p_status    => 'active',
        p_is_active => TRUE,
        p_sort_by   => 'total_seats',
        p_sort_dir  => 'DESC',
        p_refcursor => cur
    );
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        RAISE NOTICE 'Rạp: % (%) | Phòng % - % | Màn hình: % | Số ghế: % | Ảnh: %',
            rec.cinema_name, rec.district, rec.room_no, rec.room_name, rec.screen_size, rec.total_seats, rec.image_count;
    END LOOP;
    CLOSE cur;
END $$;

-- Test 3.1b: Tìm kiếm theo từ khóa địa chỉ 2 cấp ("Thạnh Mỹ Tây") — gom cả Landmark 81 & Pearl Plaza
DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
BEGIN
    RAISE NOTICE '--- TEST 3.1b: sp_search_cinema_rooms — Tìm kiếm từ khóa "Thạnh Mỹ Tây" ---';
    CALL public.sp_search_cinema_rooms(
        p_search    => 'Thạnh Mỹ Tây',
        p_sort_by   => 'cinema_name',
        p_sort_dir  => 'ASC',
        p_refcursor => cur
    );
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        RAISE NOTICE 'Rạp: % | Phòng % - % | Loại: % | Trạng thái: % | Số ghế: %',
            rec.cinema_name, rec.room_no, rec.room_name, rec.room_type, rec.room_status, rec.total_seats;
    END LOOP;
    CLOSE cur;
END $$;

-- Test 3.1c: Validate lỗi tham số p_room_type không hợp lệ trong sp_search_cinema_rooms
DO $$
DECLARE
    cur REFCURSOR;
BEGIN
    RAISE NOTICE '--- TEST 3.1c: Thử sp_search_cinema_rooms với p_room_type sai ("gold_class") ---';
    CALL public.sp_search_cinema_rooms(p_room_type => 'gold_class', p_refcursor => cur);
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
END $$;

-- Test 3.2a: Báo cáo quy mô & phụ thu ghế cụm rạp TP.HCM có >= 400 ghế hoạt động (HAVING lọc bỏ Pearl Plaza 300 ghế active)
DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
BEGIN
    RAISE NOTICE '--- TEST 3.2a: sp_report_cinema_capacity — TP.HCM, min_seats = 400 (HAVING) ---';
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
            rec.cinema_name, rec.district, rec.active_room_count,
            rec.total_seat_count, rec.standard_seat_count, rec.premium_seat_count, rec.avg_surcharge;
    END LOOP;
    CLOSE cur;
END $$;

-- Test 3.2b: Báo cáo riêng phân khúc phòng 4DX tại TP.HCM
DO $$
DECLARE
    cur REFCURSOR;
    rec RECORD;
BEGIN
    RAISE NOTICE '--- TEST 3.2b: sp_report_cinema_capacity — Lọc riêng định dạng 4DX ---';
    CALL public.sp_report_cinema_capacity(
        p_city      => 'TP.HCM',
        p_room_type => '4dx',
        p_min_seats => 0,
        p_refcursor => cur
    );
    LOOP
        FETCH cur INTO rec;
        EXIT WHEN NOT FOUND;
        RAISE NOTICE 'Rạp: % (%) | Phòng 4DX: % | Ghế 4DX: % | Phụ thu TB: % VNĐ | Max: % VNĐ',
            rec.cinema_name, rec.district, rec.active_room_count, rec.total_seat_count, rec.avg_surcharge, rec.max_surcharge;
    END LOOP;
    CLOSE cur;
END $$;

-- Test 3.2c: Validate lỗi tham số p_min_seats < 0 trong sp_report_cinema_capacity
DO $$
DECLARE
    cur REFCURSOR;
BEGIN
    RAISE NOTICE '--- TEST 3.2c: Thử sp_report_cinema_capacity với p_min_seats = -50 ---';
    CALL public.sp_report_cinema_capacity(p_city => 'TP.HCM', p_min_seats => -50, p_refcursor => cur);
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
END $$;



-- 4. DEMO MỤC 2.4: FUNCTIONS (CURSOR + LOOP + IF + VALIDATE)


-- Test 4.1a: So sánh doanh thu tối đa cả 4 cấu hình phòng tại CGV Landmark 81 (giá gốc 90.000đ):
--            Phòng 1 (IMAX +50k), Phòng 2 (4DX +40k), Phòng 3 (Standard 3D +20k), Phòng 4 (Standard 2D +0k)
SELECT f.*
FROM public.room r
CROSS JOIN LATERAL public.fn_calc_room_max_revenue(r.cinema_id, r.room_no, 90000) AS f
WHERE r.cinema_id  = '11111111-1111-4111-a111-111111111102'
  AND r.room_no    IN (1, 2, 3, 4)
  AND r.deleted_at IS NULL
ORDER BY f.max_revenue DESC;

-- Test 4.1b: Validate lỗi tham số đầu vào cho fn_calc_room_max_revenue
DO $$
BEGIN
    RAISE NOTICE '--- TEST 4.1b(1): Thử fn_calc_room_max_revenue với p_base_price <= 0 (-50000) ---';
    BEGIN
        PERFORM * FROM public.fn_calc_room_max_revenue('11111111-1111-4111-a111-111111111102', 1, -50000);
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 4.1b(2): Thử fn_calc_room_max_revenue với phòng không tồn tại (room_no = 99) ---';
    BEGIN
        PERFORM * FROM public.fn_calc_room_max_revenue('11111111-1111-4111-a111-111111111102', 99, 90000);
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
END $$;

-- Test 4.2a: Phân hạng toàn bộ 7 cụm rạp trong hệ thống (Flagship / Premium / Standard + thống kê bảo trì)
SELECT t.*
FROM public.cinema c
CROSS JOIN LATERAL public.fn_classify_cinema_tier(c.id) AS t
WHERE c.deleted_at IS NULL
ORDER BY t.active_capacity DESC, t.cinema_name ASC;

-- Test 4.2b: Validate lỗi tham số đầu vào cho fn_classify_cinema_tier
DO $$
BEGIN
    RAISE NOTICE '--- TEST 4.2b(1): Thử fn_classify_cinema_tier với p_cinema_id = NULL ---';
    BEGIN
        PERFORM * FROM public.fn_classify_cinema_tier(NULL);
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;

    RAISE NOTICE '--- TEST 4.2b(2): Thử fn_classify_cinema_tier với UUID không tồn tại ---';
    BEGIN
        PERFORM * FROM public.fn_classify_cinema_tier('00000000-0000-0000-0000-000000000000');
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '>>> THÀNH CÔNG (Bị chặn): %', SQLERRM;
    END;
END $$;
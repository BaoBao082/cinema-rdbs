-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 06_showtime_module_demo_tests.sql
-- YÊU CẦU: Chuẩn bị câu lệnh TEST & DEMO khi báo cáo
--
-- Chạy sau khi đã chạy 01 -> 05. Chạy TỪNG KHỐI. Mỗi khối lỗi dùng
-- DO ... EXCEPTION để in thông báo (RAISE NOTICE) mà không làm dừng script.
-- Dữ liệu mẫu: 10 suất a0000000-...-000000000001..10 (file 02); suất 1,2,3 có vé:
--   suất 1: 2 vé (booking confirmed), suất 2: 3 vé (confirmed), suất 3: 1 vé (pending).
-- Mục 6 kiểm thử các lỗi đã sửa theo FEEDBACK.md; mỗi khối tự tạo dữ liệu (suất 2027,
-- id a2000000-.../b2000000-.../d2000000-...) và tự dọn lại, in "ĐẠT"/"LỖI" cho từng kiểm tra.
-- =============================================================================

-- =============================================================================
-- 1. MỤC 2.1: STORED PROCEDURES (INSERT, UPDATE, DELETE)
-- =============================================================================

-- Ghi chú: trong PL/pgSQL, tham số của CALL không được chứa subquery,
-- nên các khối dưới đây lấy id vào biến trước rồi mới CALL.

-- 1.1 INSERT thành công (tự tính giờ kết thúc = giờ bắt đầu + thời lượng phim)
DO $$
DECLARE
    v_id    UUID;
    v_movie UUID;
    v_room  UUID;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    CALL sp_insert_showtime(v_movie, v_room,
        TIMESTAMP '2027-01-20 10:00' AT TIME ZONE 'Asia/Ho_Chi_Minh',
        NULL, 'vi', NULL, 95000, 'upcoming', v_id);
    RAISE NOTICE '1.1 Đã thêm suất chiếu id=%', v_id;
END;
$$;
SELECT * FROM sp_search_showtimes(NULL, NULL, NULL, TIMESTAMPTZ '2027-01-01', TIMESTAMPTZ '2027-02-01', NULL, NULL);

-- 1.2 INSERT thất bại (mỗi khối kỳ vọng một thông báo lỗi cụ thể)
-- 1.2a Giờ chiếu trong quá khứ
DO $$
DECLARE v UUID; v_movie UUID; v_room UUID;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    CALL sp_insert_showtime(v_movie, v_room, TIMESTAMPTZ '2020-01-01 10:00+07', NULL, 'vi', NULL, 90000, 'upcoming', v);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.2a (đúng như mong đợi): %', SQLERRM; END $$;
-- 1.2b Giá vé = 0
DO $$
DECLARE v UUID; v_movie UUID; v_room UUID;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    CALL sp_insert_showtime(v_movie, v_room, TIMESTAMPTZ '2027-03-01 10:00+07', NULL, 'vi', NULL, 0, 'upcoming', v);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.2b (đúng như mong đợi): %', SQLERRM; END $$;
-- 1.2c Phim tiếng Anh nhưng không khai báo phụ đề / lồng tiếng
DO $$
DECLARE v UUID; v_movie UUID; v_room UUID;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    CALL sp_insert_showtime(v_movie, v_room, TIMESTAMPTZ '2027-03-01 10:00+07', NULL, 'en', NULL, 90000, 'upcoming', v);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.2c (đúng như mong đợi): %', SQLERRM; END $$;
-- 1.2d Giờ kết thúc ngắn hơn thời lượng phim
DO $$
DECLARE v UUID; v_movie UUID; v_room UUID;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    CALL sp_insert_showtime(v_movie, v_room, TIMESTAMPTZ '2027-03-01 10:00+07', TIMESTAMPTZ '2027-03-01 10:10+07', 'vi', NULL, 90000, 'upcoming', v);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.2d (đúng như mong đợi): %', SQLERRM; END $$;

-- 1.3 UPDATE thành công: đổi giá vé suất chiếu vừa thêm (ngày 20/01/2027)
DO $$
DECLARE
    s RECORD;
BEGIN
    SELECT * INTO s FROM showtime WHERE start_time = TIMESTAMP '2027-01-20 10:00' AT TIME ZONE 'Asia/Ho_Chi_Minh'
                                   AND deleted_at IS NULL LIMIT 1;
    CALL sp_update_showtime(s.id, s.movie_id, s.room_id, s.start_time, s.end_time, s.language,
                            s.subtitle_type::TEXT, 110000, 'open', TRUE);
    RAISE NOTICE '1.3 Đã cập nhật giá vé suất % thành 110000, trạng thái open', s.id;
END;
$$;

-- 1.4 UPDATE thất bại
-- 1.4a Trạng thái 'full' do hệ thống tự tính
DO $$
DECLARE s RECORD;
BEGIN
    SELECT * INTO s FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000004';
    CALL sp_update_showtime(s.id, s.movie_id, s.room_id, s.start_time, s.end_time,
                            'vi', NULL, 90000, 'full', TRUE);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.4a (đúng như mong đợi): %', SQLERRM; END $$;
-- 1.4b Suất 1 đã có vé -> không được dời giờ (do trigger)
DO $$
DECLARE s RECORD;
BEGIN
    SELECT * INTO s FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000001';
    CALL sp_update_showtime(s.id, s.movie_id, s.room_id,
                            s.start_time + INTERVAL '1 day', s.end_time + INTERVAL '1 day',
                            s.language, s.subtitle_type::TEXT, 90000, 'open', TRUE);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.4b (đúng như mong đợi): %', SQLERRM; END $$;

-- 1.5 DELETE
-- 1.5a Bị từ chối: suất 1 còn vé còn hiệu lực
DO $$ BEGIN CALL sp_delete_showtime('a0000000-0000-0000-0000-000000000001');
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.5a (đúng như mong đợi): %', SQLERRM; END $$;
-- 1.5b Bị từ chối: suất không tồn tại
DO $$ BEGIN CALL sp_delete_showtime('00000000-0000-0000-0000-00000000dead');
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.5b (đúng như mong đợi): %', SQLERRM; END $$;
-- 1.5c Thành công: xóa mềm suất vừa thêm (chưa chiếu, chưa có vé)
DO $$
DECLARE v_id UUID;
BEGIN
    SELECT id INTO v_id FROM showtime
    WHERE start_time = TIMESTAMP '2027-01-20 10:00' AT TIME ZONE 'Asia/Ho_Chi_Minh' AND deleted_at IS NULL LIMIT 1;
    CALL sp_delete_showtime(v_id);
    RAISE NOTICE '1.5c Đã xóa mềm suất %', v_id;
END;
$$;

-- =============================================================================
-- 2. MỤC 2.2.1: TRIGGER RÀNG BUỘC NGHIỆP VỤ (trg_showtime_validate)
-- =============================================================================

-- 2.1 Trùng lịch phòng: thêm suất vào cùng phòng, cách giờ bắt đầu của suất 1 đúng 30 phút
DO $$
DECLARE s RECORD;
BEGIN
    SELECT * INTO s FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000001';
    INSERT INTO showtime (movie_id, room_id, start_time, end_time, language, status, base_price)
    VALUES (s.movie_id, s.room_id, s.start_time + INTERVAL '30 minutes', s.end_time + INTERVAL '30 minutes', 'vi', 'upcoming', 90000);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '2.1 (đúng như mong đợi): %', SQLERRM; END $$;

-- 2.2 Trùng lịch vì không đủ khoảng đệm 15 phút: bắt đầu ngay khi suất 1 kết thúc
DO $$
DECLARE s RECORD;
BEGIN
    SELECT * INTO s FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000001';
    INSERT INTO showtime (movie_id, room_id, start_time, end_time, language, status, base_price)
    VALUES (s.movie_id, s.room_id, s.end_time, s.end_time + INTERVAL '2 hours', 'vi', 'upcoming', 90000);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '2.2 (đúng như mong đợi): %', SQLERRM; END $$;

-- 2.3 Suất đã có vé không được hủy
DO $$ BEGIN
    UPDATE showtime SET status = 'cancelled' WHERE id = 'a0000000-0000-0000-0000-000000000002';
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '2.3 (đúng như mong đợi): %', SQLERRM; END $$;

-- 2.4 Hợp lệ: hủy suất 7 (chưa có vé) rồi trả về trạng thái cũ
UPDATE showtime SET status = 'cancelled' WHERE id = 'a0000000-0000-0000-0000-000000000007';
SELECT id, status FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000007';
UPDATE showtime SET status = 'upcoming' WHERE id = 'a0000000-0000-0000-0000-000000000007';

-- =============================================================================
-- 3. MỤC 2.2.2: TRIGGER THUỘC TÍNH DẪN XUẤT (available_seats -> status)
-- =============================================================================
-- Kịch bản trên suất 4 (chưa có vé): đặt vé -> giảm ghế; hủy đơn -> ghế được trả lại;
-- giảm số ghế của phòng bằng số vé đã bán -> trạng thái chuyển 'full', trả lại -> 'open'.
DO $$
DECLARE
    c_st   CONSTANT UUID := 'a0000000-0000-0000-0000-000000000004';
    v_bk   UUID := 'b0000000-0000-0000-0000-0000000000f1';
    v_user UUID;
    v_seat RECORD;
    v_room UUID;
    v_other UUID[];
    v_av   INT;
    v_stat TEXT;
BEGIN
    SELECT room_id INTO v_room FROM showtime WHERE id = c_st;
    SELECT id INTO v_user FROM users WHERE deleted_at IS NULL ORDER BY code LIMIT 1;
    SELECT s.id, s."row" || s."col" AS label INTO v_seat
    FROM seat s WHERE s.room_id = v_room AND s.deleted_at IS NULL ORDER BY s."row", s."col" LIMIT 1;

    IF v_seat.id IS NULL THEN
        RAISE NOTICE '3.x Phòng của suất 4 chưa có ghế (bảng seat) -> bỏ qua kịch bản này.';
        RETURN;
    END IF;

    SELECT available_seats, status::TEXT INTO v_av, v_stat FROM showtime WHERE id = c_st;
    RAISE NOTICE '3.0 Trước khi đặt vé: available_seats=%, status=%', v_av, v_stat;

    -- 3.1 Đặt 1 vé (booking pending) -> available_seats giảm 1
    INSERT INTO booking (id, booking_code, user_id, showtime_id, ticket_total, final_amount, status)
    VALUES (v_bk, 'BK-DEMO-F1', v_user, c_st, 90000, 90000, 'pending');
    INSERT INTO booking_detail (id, booking_id, seat_id, seat_label, seat_type, price, status)
    VALUES ('d0000000-0000-0000-0000-0000000000f1', v_bk, v_seat.id, v_seat.label, 'standard', 90000, 'active');
    SELECT available_seats, status::TEXT INTO v_av, v_stat FROM showtime WHERE id = c_st;
    RAISE NOTICE '3.1 Sau khi đặt 1 vé: available_seats=%, status=%', v_av, v_stat;

    -- 3.2 Hết ghế: tạm xóa mềm mọi ghế khác của phòng -> chỉ còn 1 ghế (đã bán) -> available=0 -> status 'full'
    SELECT array_agg(id) INTO v_other FROM seat
    WHERE room_id = v_room AND deleted_at IS NULL AND id <> v_seat.id;
    UPDATE seat SET deleted_at = now() WHERE id = ANY(v_other);
    SELECT available_seats, status::TEXT INTO v_av, v_stat FROM showtime WHERE id = c_st;
    RAISE NOTICE '3.2 Phòng chỉ còn 1 ghế (đã bán): available_seats=%, status=%', v_av, v_stat;

    -- 3.3 Khôi phục các ghế -> có ghế trở lại -> status về 'open'
    UPDATE seat SET deleted_at = NULL WHERE id = ANY(v_other);
    SELECT available_seats, status::TEXT INTO v_av, v_stat FROM showtime WHERE id = c_st;
    RAISE NOTICE '3.3 Khôi phục ghế của phòng: available_seats=%, status=%', v_av, v_stat;

    -- 3.4 Hủy đơn -> ghế được trả lại
    UPDATE booking SET status = 'cancelled' WHERE id = v_bk;
    SELECT available_seats, status::TEXT INTO v_av, v_stat FROM showtime WHERE id = c_st;
    RAISE NOTICE '3.4 Sau khi hủy đơn: available_seats=%, status=%', v_av, v_stat;

    -- Dọn dữ liệu demo
    DELETE FROM booking_detail WHERE id = 'd0000000-0000-0000-0000-0000000000f1';
    DELETE FROM booking WHERE id = v_bk;
END;
$$;

-- =============================================================================
-- 4. MỤC 2.3: STORED PROCEDURES HIỂN THỊ DỮ LIỆU
-- =============================================================================
-- 4.1 SP 1: tìm suất chiếu theo từ khóa / khoảng ngày / trạng thái / giá tối đa
SELECT * FROM sp_search_showtimes(NULL, NULL, NULL, TIMESTAMPTZ '2026-12-01 00:00+07', TIMESTAMPTZ '2026-12-03 00:00+07', NULL, NULL);
SELECT * FROM sp_search_showtimes(NULL, NULL, NULL, NULL, NULL, 'open', 100000);
SELECT * FROM sp_search_showtimes((SELECT name FROM movie WHERE deleted_at IS NULL ORDER BY name LIMIT 1), NULL, NULL, NULL, NULL, NULL, NULL);

-- 4.2 SP 2: thống kê theo phim (HAVING: ít nhất 1 suất, doanh thu >= 0 / >= 200000)
SELECT * FROM sp_stat_showtimes_by_movie(TIMESTAMPTZ '2026-12-01', TIMESTAMPTZ '2027-01-01', NULL, 1, 0);
SELECT * FROM sp_stat_showtimes_by_movie(NULL, NULL, NULL, 1, 200000);

-- =============================================================================
-- 5. MỤC 2.4: FUNCTIONS
-- =============================================================================
-- 5.1 Doanh thu suất chiếu (chỉ đơn confirmed) và có tính cả đơn đang giữ chỗ
SELECT fn_showtime_revenue('a0000000-0000-0000-0000-000000000002')        AS doanh_thu_confirmed;       -- 3 vé x giá suất 2
SELECT fn_showtime_revenue('a0000000-0000-0000-0000-000000000003')        AS suat_3_chi_pending;       -- 0
SELECT fn_showtime_revenue('a0000000-0000-0000-0000-000000000003', TRUE)  AS suat_3_tinh_ca_pending;   -- 1 vé x giá suất 3
-- 5.2 Lỗi tham số
DO $$ BEGIN PERFORM fn_showtime_revenue('00000000-0000-0000-0000-00000000dead');
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '5.2 (đúng như mong đợi): %', SQLERRM; END $$;

-- 5.3 Giờ trống sớm nhất: phòng của suất 1 ngày 01/12/2026 (đã có suất 10:00) và ngày còn trống
SELECT fn_find_next_free_slot((SELECT room_id FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000001'),
                              DATE '2026-12-01', 120) AS gio_trong_01_12;
SELECT fn_find_next_free_slot((SELECT room_id FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000001'),
                              DATE '2026-12-25', 120) AS gio_trong_ngay_trong;   -- 08:00
-- 5.4 Lỗi tham số
DO $$ BEGIN
    PERFORM fn_find_next_free_slot((SELECT room_id FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000001'), DATE '2026-12-01', 0);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '5.4 (đúng như mong đợi): %', SQLERRM; END $$;

-- =============================================================================
-- 6. KIỂM THỬ CÁC LỖI ĐÃ SỬA (theo FEEDBACK.md)
-- =============================================================================

-- 6.1 Trigger 2.2.1: MỞ LẠI suất 'cancelled' phải kiểm tra lại trùng lịch phòng
DO $$
DECLARE
    c_a CONSTANT UUID := 'a2000000-0000-0000-0000-000000000001';
    c_b CONSTANT UUID := 'a2000000-0000-0000-0000-000000000002';
    v_movie UUID; v_room UUID;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    -- A đã hủy (14:00-16:00); B (14:30-16:30) xếp được vì A đã hủy
    INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, status, base_price) VALUES
        (c_a, v_movie, v_room, TIMESTAMPTZ '2027-02-10 14:00+07', TIMESTAMPTZ '2027-02-10 16:00+07', 'vi', 'cancelled', 90000),
        (c_b, v_movie, v_room, TIMESTAMPTZ '2027-02-10 14:30+07', TIMESTAMPTZ '2027-02-10 16:30+07', 'vi', 'open', 90000);
    BEGIN
        UPDATE showtime SET status = 'open' WHERE id = c_a;
        RAISE NOTICE '6.1 LỖI: mở lại được suất A dù đã trùng lịch với suất B';
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '6.1 ĐẠT (đúng như mong đợi): %', SQLERRM;
    END;
    DELETE FROM showtime WHERE id IN (c_a, c_b);
END $$;

-- 6.2 Trigger 2.2.1: XÓA MỀM trực tiếp (UPDATE deleted_at) cũng phải bị kiểm soát
-- 6.2a Suất 2 đang có 3 vé -> không được xóa mềm
DO $$ BEGIN
    UPDATE showtime SET deleted_at = now() WHERE id = 'a0000000-0000-0000-0000-000000000002';
    RAISE NOTICE '6.2a LỖI: xóa mềm được suất đang có vé';
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '6.2a ĐẠT (đúng như mong đợi): %', SQLERRM; END $$;
-- 6.2b KHÔI PHỤC suất đã xóa mềm phải kiểm tra lại trùng lịch
DO $$
DECLARE
    c_a CONSTANT UUID := 'a2000000-0000-0000-0000-000000000021';
    c_b CONSTANT UUID := 'a2000000-0000-0000-0000-000000000022';
    v_movie UUID; v_room UUID;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, status, base_price, deleted_at) VALUES
        (c_a, v_movie, v_room, TIMESTAMPTZ '2027-02-12 14:00+07', TIMESTAMPTZ '2027-02-12 16:00+07', 'vi', 'open', 90000, now());
    INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, status, base_price) VALUES
        (c_b, v_movie, v_room, TIMESTAMPTZ '2027-02-12 14:30+07', TIMESTAMPTZ '2027-02-12 16:30+07', 'vi', 'open', 90000);
    BEGIN
        UPDATE showtime SET deleted_at = NULL WHERE id = c_a;
        RAISE NOTICE '6.2b LỖI: khôi phục được suất đã trùng lịch với suất khác';
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '6.2b ĐẠT (đúng như mong đợi): %', SQLERRM;
    END;
    DELETE FROM showtime WHERE id IN (c_a, c_b);
END $$;

-- 6.3 Trigger 2.2.2: DELETE FROM booking (cascade xóa vé) phải trả ghế lại cho suất
DO $$
DECLARE
    c_st CONSTANT UUID := 'a2000000-0000-0000-0000-000000000003';
    c_bk CONSTANT UUID := 'b2000000-0000-0000-0000-000000000003';
    v_movie UUID; v_room UUID; v_user UUID; v_cap INT; v_av INT; v_seat RECORD; n INT := 0;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    SELECT id INTO v_user  FROM users WHERE deleted_at IS NULL ORDER BY code LIMIT 1;
    v_cap := fn_room_capacity(v_room);
    INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, status, base_price)
    VALUES (c_st, v_movie, v_room, TIMESTAMPTZ '2027-02-11 10:00+07', TIMESTAMPTZ '2027-02-11 12:00+07', 'vi', 'upcoming', 90000);
    INSERT INTO booking (id, booking_code, user_id, showtime_id, ticket_total, final_amount, status)
    VALUES (c_bk, 'BK-DEMO-63', v_user, c_st, 180000, 180000, 'pending');
    FOR v_seat IN SELECT s.id, s."row" || s."col" AS label FROM seat s
                  WHERE s.room_id = v_room AND s.deleted_at IS NULL ORDER BY s."row", s."col" LIMIT 2 LOOP
        n := n + 1;
        INSERT INTO booking_detail (id, booking_id, seat_id, seat_label, seat_type, price, status)
        VALUES (('d2000000-0000-0000-0000-' || lpad((30 + n)::TEXT, 12, '0'))::UUID, c_bk, v_seat.id, v_seat.label, 'standard', 90000, 'active');
    END LOOP;
    SELECT available_seats INTO v_av FROM showtime WHERE id = c_st;
    RAISE NOTICE '6.3a Sau khi đặt % vé: available_seats=% (kỳ vọng %) -> %', n, v_av, v_cap - n,
                 CASE WHEN v_av = v_cap - n THEN 'ĐẠT' ELSE 'LỖI' END;
    DELETE FROM booking WHERE id = c_bk;            -- CASCADE xóa luôn booking_detail
    SELECT available_seats INTO v_av FROM showtime WHERE id = c_st;
    RAISE NOTICE '6.3b Sau DELETE FROM booking: available_seats=% (kỳ vọng %) -> %', v_av, v_cap,
                 CASE WHEN v_av = v_cap THEN 'ĐẠT' ELSE 'LỖI' END;
    DELETE FROM showtime WHERE id = c_st;
END $$;

-- 6.4 / 6.5 Trigger 2.2.2: đổi booking.showtime_id và đổi booking_detail.booking_id
DO $$
DECLARE
    c_s1 CONSTANT UUID := 'a2000000-0000-0000-0000-000000000041';
    c_s2 CONSTANT UUID := 'a2000000-0000-0000-0000-000000000042';
    c_b1 CONSTANT UUID := 'b2000000-0000-0000-0000-000000000041';
    c_b2 CONSTANT UUID := 'b2000000-0000-0000-0000-000000000042';
    v_movie UUID; v_room UUID; v_user UUID; v_cap INT; v_seat RECORD; a1 INT; a2 INT;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    SELECT id INTO v_user  FROM users WHERE deleted_at IS NULL ORDER BY code LIMIT 1;
    v_cap := fn_room_capacity(v_room);
    SELECT s.id, s."row" || s."col" AS label INTO v_seat FROM seat s
    WHERE s.room_id = v_room AND s.deleted_at IS NULL ORDER BY s."row", s."col" LIMIT 1;
    INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, status, base_price) VALUES
        (c_s1, v_movie, v_room, TIMESTAMPTZ '2027-02-13 10:00+07', TIMESTAMPTZ '2027-02-13 12:00+07', 'vi', 'upcoming', 90000),
        (c_s2, v_movie, v_room, TIMESTAMPTZ '2027-02-14 10:00+07', TIMESTAMPTZ '2027-02-14 12:00+07', 'vi', 'upcoming', 90000);
    INSERT INTO booking (id, booking_code, user_id, showtime_id, ticket_total, final_amount, status) VALUES
        (c_b1, 'BK-DEMO-41', v_user, c_s1, 90000, 90000, 'pending'),
        (c_b2, 'BK-DEMO-42', v_user, c_s1, 0, 0, 'pending');
    INSERT INTO booking_detail (id, booking_id, seat_id, seat_label, seat_type, price, status)
    VALUES ('d2000000-0000-0000-0000-000000000041', c_b1, v_seat.id, v_seat.label, 'standard', 90000, 'active');

    SELECT (SELECT available_seats FROM showtime WHERE id = c_s1), (SELECT available_seats FROM showtime WHERE id = c_s2) INTO a1, a2;
    RAISE NOTICE '6.4a Vé ở suất 1: suất1=% / suất2=% (kỳ vọng % / %) -> %', a1, a2, v_cap - 1, v_cap,
                 CASE WHEN a1 = v_cap - 1 AND a2 = v_cap THEN 'ĐẠT' ELSE 'LỖI' END;

    UPDATE booking SET showtime_id = c_s2 WHERE id = c_b1;       -- chuyển đơn sang suất 2
    SELECT (SELECT available_seats FROM showtime WHERE id = c_s1), (SELECT available_seats FROM showtime WHERE id = c_s2) INTO a1, a2;
    RAISE NOTICE '6.4b UPDATE booking.showtime_id: suất1=% / suất2=% (kỳ vọng % / %) -> %', a1, a2, v_cap, v_cap - 1,
                 CASE WHEN a1 = v_cap AND a2 = v_cap - 1 THEN 'ĐẠT' ELSE 'LỖI' END;

    UPDATE booking_detail SET booking_id = c_b2 WHERE id = 'd2000000-0000-0000-0000-000000000041';  -- chuyển vé sang đơn của suất 1
    SELECT (SELECT available_seats FROM showtime WHERE id = c_s1), (SELECT available_seats FROM showtime WHERE id = c_s2) INTO a1, a2;
    RAISE NOTICE '6.5 UPDATE booking_detail.booking_id: suất1=% / suất2=% (kỳ vọng % / %) -> %', a1, a2, v_cap - 1, v_cap,
                 CASE WHEN a1 = v_cap - 1 AND a2 = v_cap THEN 'ĐẠT' ELSE 'LỖI' END;

    DELETE FROM booking WHERE id IN (c_b1, c_b2);
    DELETE FROM showtime WHERE id IN (c_s1, c_s2);
END $$;

-- 6.6 Trigger 2.2.2: chuyển ghế sang phòng khác (UPDATE seat.room_id) đổi sức chứa 2 phòng
DO $$
DECLARE
    c_s1 CONSTANT UUID := 'a2000000-0000-0000-0000-000000000061';
    c_s2 CONSTANT UUID := 'a2000000-0000-0000-0000-000000000062';
    v_movie UUID; v_rooms UUID[]; v_seat UUID; v_c1 INT; v_c2 INT; a1 INT; a2 INT;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT array_agg(id ORDER BY cinema_id, name) INTO v_rooms
    FROM (SELECT id, cinema_id, name FROM room WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 2) t;
    IF array_length(v_rooms, 1) < 2 THEN
        RAISE NOTICE '6.6 Bỏ qua: cần ít nhất 2 phòng chiếu.'; RETURN;
    END IF;
    -- chọn ghế của phòng 1 mà phòng 2 chưa có cùng hàng/cột (tránh vi phạm ràng buộc duy nhất của seat)
    SELECT s.id INTO v_seat FROM seat s
    WHERE s.room_id = v_rooms[1] AND s.deleted_at IS NULL
      AND NOT EXISTS (SELECT 1 FROM seat t WHERE t.room_id = v_rooms[2] AND t."row" = s."row" AND t."col" = s."col")
    LIMIT 1;
    IF v_seat IS NULL THEN
        RAISE NOTICE '6.6 Bỏ qua: hai phòng có sơ đồ ghế giống hệt nhau nên không chuyển được ghế mà không trùng hàng/cột.'; RETURN;
    END IF;
    INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, status, base_price) VALUES
        (c_s1, v_movie, v_rooms[1], TIMESTAMPTZ '2027-02-16 10:00+07', TIMESTAMPTZ '2027-02-16 12:00+07', 'vi', 'upcoming', 90000),
        (c_s2, v_movie, v_rooms[2], TIMESTAMPTZ '2027-02-16 10:00+07', TIMESTAMPTZ '2027-02-16 12:00+07', 'vi', 'upcoming', 90000);
    v_c1 := fn_room_capacity(v_rooms[1]);
    v_c2 := fn_room_capacity(v_rooms[2]);
    UPDATE seat SET room_id = v_rooms[2] WHERE id = v_seat;
    SELECT (SELECT available_seats FROM showtime WHERE id = c_s1), (SELECT available_seats FROM showtime WHERE id = c_s2) INTO a1, a2;
    RAISE NOTICE '6.6 Chuyển 1 ghế phòng 1 -> phòng 2: suất1=% / suất2=% (kỳ vọng % / %) -> %', a1, a2, v_c1 - 1, v_c2 + 1,
                 CASE WHEN a1 = v_c1 - 1 AND a2 = v_c2 + 1 THEN 'ĐẠT' ELSE 'LỖI' END;
    UPDATE seat SET room_id = v_rooms[1] WHERE id = v_seat;      -- trả ghế về phòng cũ
    DELETE FROM showtime WHERE id IN (c_s1, c_s2);
END $$;

-- 6.7 Procedure 2.1 + trigger 2.2.2: sửa giá khi suất đang 'full' KHÔNG làm mất 'full';
--     khi có ghế trở lại suất về đúng trạng thái trước đó ('upcoming'), không biến thành 'open';
--     không được đặt 'ended' cho suất chưa chiếu.
DO $$
DECLARE
    c_st CONSTANT UUID := 'a2000000-0000-0000-0000-000000000007';
    c_bk CONSTANT UUID := 'b2000000-0000-0000-0000-000000000007';
    v_movie UUID; v_room UUID; v_user UUID; v_seat RECORD; v_other UUID[]; s RECORD;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active AND duration <= 180 ORDER BY duration LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    SELECT id INTO v_user  FROM users WHERE deleted_at IS NULL ORDER BY code LIMIT 1;
    SELECT s2.id, s2."row" || s2."col" AS label INTO v_seat FROM seat s2
    WHERE s2.room_id = v_room AND s2.deleted_at IS NULL ORDER BY s2."row", s2."col" LIMIT 1;
    INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, status, base_price)
    VALUES (c_st, v_movie, v_room, TIMESTAMPTZ '2027-02-15 10:00+07', TIMESTAMPTZ '2027-02-15 13:00+07', 'vi', 'upcoming', 90000);
    INSERT INTO booking (id, booking_code, user_id, showtime_id, ticket_total, final_amount, status)
    VALUES (c_bk, 'BK-DEMO-67', v_user, c_st, 90000, 90000, 'pending');
    INSERT INTO booking_detail (id, booking_id, seat_id, seat_label, seat_type, price, status)
    VALUES ('d2000000-0000-0000-0000-000000000067', c_bk, v_seat.id, v_seat.label, 'standard', 90000, 'active');

    -- hết ghế: tạm xóa mềm mọi ghế khác của phòng
    SELECT array_agg(id) INTO v_other FROM seat WHERE room_id = v_room AND deleted_at IS NULL AND id <> v_seat.id;
    UPDATE seat SET deleted_at = now() WHERE id = ANY(v_other);
    SELECT status::TEXT AS st, status_before_full::TEXT AS bf, available_seats AS av, base_price AS price INTO s FROM showtime WHERE id = c_st;
    RAISE NOTICE '6.7a Hết ghế: status=%, nhớ trạng thái cũ=%, available_seats=% -> %', s.st, s.bf, s.av,
                 CASE WHEN s.st = 'full' AND s.bf = 'upcoming' AND s.av = 0 THEN 'ĐẠT' ELSE 'LỖI' END;

    -- chỉ sửa giá vé, truyền trạng thái 'upcoming' như form sửa thường làm
    SELECT * INTO s FROM showtime WHERE id = c_st;
    CALL sp_update_showtime(s.id, s.movie_id, s.room_id, s.start_time, s.end_time, s.language,
                            s.subtitle_type::TEXT, 120000, 'upcoming', TRUE);
    SELECT status::TEXT AS st, base_price AS price INTO s FROM showtime WHERE id = c_st;
    RAISE NOTICE '6.7b Sửa giá khi đang full: status=% (kỳ vọng full), base_price=% (kỳ vọng 120000) -> %', s.st, s.price,
                 CASE WHEN s.st = 'full' AND s.price = 120000 THEN 'ĐẠT' ELSE 'LỖI' END;

    -- ghế trống trở lại -> về đúng 'upcoming'
    UPDATE seat SET deleted_at = NULL WHERE id = ANY(v_other);
    SELECT status::TEXT AS st, status_before_full::TEXT AS bf INTO s FROM showtime WHERE id = c_st;
    RAISE NOTICE '6.7c Có ghế trở lại: status=% (kỳ vọng upcoming) -> %', s.st,
                 CASE WHEN s.st = 'upcoming' AND s.bf IS NULL THEN 'ĐẠT' ELSE 'LỖI' END;

    -- không đặt 'ended' cho suất tương lai
    SELECT * INTO s FROM showtime WHERE id = c_st;
    BEGIN
        CALL sp_update_showtime(s.id, s.movie_id, s.room_id, s.start_time, s.end_time, s.language,
                                s.subtitle_type::TEXT, 120000, 'ended', TRUE);
        RAISE NOTICE '6.7d LỖI: đặt được "ended" cho suất chưa chiếu';
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE '6.7d ĐẠT (đúng như mong đợi): %', SQLERRM;
    END;

    DELETE FROM booking WHERE id = c_bk;
    DELETE FROM showtime WHERE id = c_st;
END $$;

-- 6.8 Procedure 2.1: thêm suất khi KHÔNG truyền giờ kết thúc và phim dài hơn 6 tiếng
--     -> phải báo lỗi thân thiện, không văng lỗi thô của CHECK constraint
DO $$
DECLARE v_movie UUID; v_room UUID; v_id UUID;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active AND duration > 360 ORDER BY duration LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    IF v_movie IS NULL THEN
        RAISE NOTICE '6.8 Bỏ qua: chưa có phim nào dài hơn 360 phút trong dữ liệu.'; RETURN;
    END IF;
    CALL sp_insert_showtime(v_movie, v_room, TIMESTAMPTZ '2027-03-20 10:00+07', NULL, 'vi', NULL, 90000, 'upcoming', v_id);
    RAISE NOTICE '6.8 LỖI: thêm được suất dài hơn 6 tiếng';
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '6.8 (đúng như mong đợi): %', SQLERRM; END $$;

-- 6.9 Function 2.4: fn_find_next_free_slot giữ đệm 15 phút ở cả hai đầu ngày
DO $$
DECLARE
    v_movie UUID; v_room UUID; v_slot TIMESTAMPTZ;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    -- Đầu ngày 01/03/2027: có suất 05:50-07:50 -> giờ trống sớm nhất phải là 08:05 (không phải 08:00)
    INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, status, base_price)
    VALUES ('a2000000-0000-0000-0000-000000000091', v_movie, v_room, TIMESTAMPTZ '2027-03-01 05:50+07', TIMESTAMPTZ '2027-03-01 07:50+07', 'vi', 'open', 90000);
    v_slot := fn_find_next_free_slot(v_room, DATE '2027-03-01', 60);
    RAISE NOTICE '6.9a Đầu ngày: %  (kỳ vọng 08:05) -> %', to_char(v_slot AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI'),
                 CASE WHEN v_slot = TIMESTAMPTZ '2027-03-01 08:05+07' THEN 'ĐẠT' ELSE 'LỖI' END;

    -- Cuối ngày 02/03/2027: ba suất kín đến 22:35 và có suất 00:00 ngày 03/03.
    -- Khe 22:50-23:50 vi phạm đệm 15 phút với suất 00:00 -> phải trả NULL
    INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, status, base_price) VALUES
        ('a2000000-0000-0000-0000-000000000092', v_movie, v_room, TIMESTAMPTZ '2027-03-02 08:00+07', TIMESTAMPTZ '2027-03-02 13:00+07', 'vi', 'open', 90000),
        ('a2000000-0000-0000-0000-000000000093', v_movie, v_room, TIMESTAMPTZ '2027-03-02 13:15+07', TIMESTAMPTZ '2027-03-02 18:15+07', 'vi', 'open', 90000),
        ('a2000000-0000-0000-0000-000000000094', v_movie, v_room, TIMESTAMPTZ '2027-03-02 18:30+07', TIMESTAMPTZ '2027-03-02 22:35+07', 'vi', 'open', 90000),
        ('a2000000-0000-0000-0000-000000000095', v_movie, v_room, TIMESTAMPTZ '2027-03-03 00:00+07', TIMESTAMPTZ '2027-03-03 02:00+07', 'vi', 'open', 90000);
    v_slot := fn_find_next_free_slot(v_room, DATE '2027-03-02', 60);
    RAISE NOTICE '6.9b Cuối ngày: %  (kỳ vọng NULL) -> %', COALESCE(to_char(v_slot AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI'), 'NULL'),
                 CASE WHEN v_slot IS NULL THEN 'ĐẠT' ELSE 'LỖI' END;

    DELETE FROM showtime WHERE id IN ('a2000000-0000-0000-0000-000000000091', 'a2000000-0000-0000-0000-000000000092',
                                      'a2000000-0000-0000-0000-000000000093', 'a2000000-0000-0000-0000-000000000094',
                                      'a2000000-0000-0000-0000-000000000095');
END $$;

-- 6.10 Function 2.4: fn_showtime_revenue chỉ cộng vé còn hiệu lực (active/used)
DO $$
DECLARE
    c_st CONSTANT UUID := 'a2000000-0000-0000-0000-000000000101';
    c_bk CONSTANT UUID := 'b2000000-0000-0000-0000-000000000101';
    v_movie UUID; v_room UUID; v_user UUID; v_seat RECORD; n INT := 0; v_rev NUMERIC;
BEGIN
    SELECT id INTO v_movie FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1;
    SELECT id INTO v_room  FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1;
    SELECT id INTO v_user  FROM users WHERE deleted_at IS NULL ORDER BY code LIMIT 1;
    INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, status, base_price)
    VALUES (c_st, v_movie, v_room, TIMESTAMPTZ '2027-03-10 10:00+07', TIMESTAMPTZ '2027-03-10 12:00+07', 'vi', 'open', 100000);
    INSERT INTO booking (id, booking_code, user_id, showtime_id, ticket_total, final_amount, status, confirmed_at)
    VALUES (c_bk, 'BK-DEMO-101', v_user, c_st, 100000, 100000, 'confirmed', now());
    FOR v_seat IN SELECT s.id, s."row" || s."col" AS label FROM seat s
                  WHERE s.room_id = v_room AND s.deleted_at IS NULL ORDER BY s."row", s."col" LIMIT 2 LOOP
        n := n + 1;
        -- vé 1 còn hiệu lực (active), vé 2 đã hủy (cancelled): chỉ vé 1 được tính doanh thu
        INSERT INTO booking_detail (id, booking_id, seat_id, seat_label, seat_type, price, status)
        VALUES (('d2000000-0000-0000-0000-' || lpad((100 + n)::TEXT, 12, '0'))::UUID, c_bk, v_seat.id, v_seat.label, 'standard', 100000,
                CASE WHEN n = 1 THEN 'active' ELSE 'cancelled' END);
    END LOOP;
    v_rev := fn_showtime_revenue(c_st);
    RAISE NOTICE '6.10 Doanh thu suất (1 vé active + 1 vé cancelled): % (kỳ vọng 100000) -> %', v_rev,
                 CASE WHEN v_rev = 100000 THEN 'ĐẠT' ELSE 'LỖI' END;
    DELETE FROM booking WHERE id = c_bk;
    DELETE FROM showtime WHERE id = c_st;
END $$;

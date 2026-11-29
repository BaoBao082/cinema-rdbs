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

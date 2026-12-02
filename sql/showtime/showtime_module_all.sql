-- ##### 01_showtime_module_schema.sql #####
-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 01_showtime_module_schema.sql
-- YÊU CẦU: Mục 1.1 (Constraints, CHECK, Semantic Constraints)
--
-- Bảng showtime đã được TypeORM migration tạo sẵn (PK, FK movie_id/room_id,
-- enum status/subtitle_type). File này chỉ bổ sung cột dẫn xuất + ràng buộc.
-- Chạy sau khi đã chạy migration (và seed nếu cần).
-- =============================================================================

-- 0. Cột dẫn xuất available_seats (được trigger ở file 04 tính, mục 2.2.2).
--    !!! Cần thêm cột này vào ShowtimeEntity (xem ghi chú cuối file) !!!
ALTER TABLE "showtime" ADD COLUMN IF NOT EXISTS "available_seats" integer;

-- 1. CHECK constraints (những gì kiểm tra được ngay trong bảng thì KHÔNG dùng trigger)
-- Giờ kết thúc phải sau giờ bắt đầu
ALTER TABLE "showtime" DROP CONSTRAINT IF EXISTS "chk_showtime_time_order";
ALTER TABLE "showtime" ADD CONSTRAINT "chk_showtime_time_order"
    CHECK ("end_time" > "start_time");

-- Một suất chiếu không dài quá 6 tiếng
ALTER TABLE "showtime" DROP CONSTRAINT IF EXISTS "chk_showtime_max_duration";
ALTER TABLE "showtime" ADD CONSTRAINT "chk_showtime_max_duration"
    CHECK ("end_time" - "start_time" <= INTERVAL '6 hours');

-- Giá vé cơ bản hợp lệ (0 < giá <= 1.000.000 VNĐ)
ALTER TABLE "showtime" DROP CONSTRAINT IF EXISTS "chk_showtime_base_price";
ALTER TABLE "showtime" ADD CONSTRAINT "chk_showtime_base_price"
    CHECK ("base_price" > 0 AND "base_price" <= 1000000);

-- Mã ngôn ngữ: 2-3 chữ cái thường (vi, en, ko, ...)
ALTER TABLE "showtime" DROP CONSTRAINT IF EXISTS "chk_showtime_language_format";
ALTER TABLE "showtime" ADD CONSTRAINT "chk_showtime_language_format"
    CHECK ("language" ~ '^[a-z]{2,3}$');

-- Ràng buộc ngữ nghĩa: phim ngoại ngữ (language <> 'vi') phải khai báo phụ đề / lồng tiếng / tiếng gốc
ALTER TABLE "showtime" DROP CONSTRAINT IF EXISTS "chk_showtime_subtitle_required";
ALTER TABLE "showtime" ADD CONSTRAINT "chk_showtime_subtitle_required"
    CHECK ("language" = 'vi' OR "subtitle_type" IS NOT NULL);

-- Số ghế trống không âm
ALTER TABLE "showtime" DROP CONSTRAINT IF EXISTS "chk_showtime_available_seats";
ALTER TABLE "showtime" ADD CONSTRAINT "chk_showtime_available_seats"
    CHECK ("available_seats" IS NULL OR "available_seats" >= 0);

-- 2. Một phòng không thể có 2 suất bắt đầu cùng một thời điểm (bỏ qua suất đã xóa mềm)
DROP INDEX IF EXISTS "UQ_showtime_room_start";
CREATE UNIQUE INDEX "UQ_showtime_room_start"
    ON "showtime" ("room_id", "start_time") WHERE "deleted_at" IS NULL;

-- 3. Index phục vụ tìm kiếm / kiểm tra trùng lịch
CREATE INDEX IF NOT EXISTS "IDX_showtime_room_time"
    ON "showtime" ("room_id", "start_time", "end_time") WHERE "deleted_at" IS NULL;
CREATE INDEX IF NOT EXISTS "IDX_showtime_movie_id" ON "showtime" ("movie_id");
CREATE INDEX IF NOT EXISTS "IDX_booking_showtime_id" ON "booking" ("showtime_id");

-- -----------------------------------------------------------------------------
-- GHI CHÚ: thêm vào src/entities/showtime.entity.ts (và tạo migration nếu cần):
--
--     // Số ghế còn trống - thuộc tính dẫn xuất do trigger tính (không set tay)
--     @Column({ type: 'int', nullable: true })
--     available_seats?: number;
-- -----------------------------------------------------------------------------

-- ##### 02_showtime_module_sample_data.sql #####
-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 02_showtime_module_sample_data.sql
-- YÊU CẦU: Mục 1.2 (>= 5 dòng dữ liệu mẫu có ý nghĩa)
--
-- Điều kiện: đã có dữ liệu movie, room, seat, users (chạy `npm run seed` và/hoặc
-- sample data của các module khác trước). Script lấy movie/room có sẵn, nên
-- không phụ thuộc UUID cố định của module khác.
-- Chạy được nhiều lần (ON CONFLICT DO NOTHING).
-- =============================================================================

DO $$
DECLARE
    v_movies   UUID[];
    v_rooms    UUID[];
    v_nm       INT;
    v_nr       INT;
    v_user     UUID;
    k          INT;
    v_movie    UUID;
    v_room     UUID;
    v_dur      INT;
    v_start    TIMESTAMPTZ;
    v_lang     TEXT;
    v_sub      showtime_subtitle_type_enum;
    v_status   showtime_status_enum;
    v_price    NUMERIC;
    v_st_id    UUID;
    v_bk_id    UUID;
    v_seat     RECORD;
    n          INT;
    v_bk_cfg   INT[][] := ARRAY[[1,2,1],[2,3,1],[3,1,0]];  -- {showtime thứ, số ghế, 1=confirmed/0=pending}
    i          INT;
BEGIN
    SELECT array_agg(id ORDER BY name) INTO v_movies
    FROM (SELECT id, name FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 5) t;
    SELECT array_agg(id ORDER BY cinema_id, name) INTO v_rooms
    FROM (SELECT id, cinema_id, name FROM room WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 4) t;

    IF v_movies IS NULL OR v_rooms IS NULL THEN
        RAISE EXCEPTION 'Chưa có dữ liệu movie/room. Hãy chạy migration + seed (npm run seed) trước file này.';
    END IF;
    v_nm := array_length(v_movies, 1);
    v_nr := array_length(v_rooms, 1);

    -- 10 suất chiếu từ 01/12/2026: mỗi ngày 2 suất (10:00 và 15:00), xoay vòng phim & phòng
    FOR k IN 1..10 LOOP
        v_movie := v_movies[1 + (k - 1) % v_nm];
        v_room  := v_rooms[1 + (k - 1) % v_nr];
        SELECT LEAST(duration, 285) INTO v_dur FROM movie WHERE id = v_movie;
        v_start := (DATE '2026-12-01' + ((k - 1) / 2) + TIME '10:00' + ((k - 1) % 2) * INTERVAL '5 hours')
                   AT TIME ZONE 'Asia/Ho_Chi_Minh';
        IF k % 3 = 0 THEN v_lang := 'en'; v_sub := 'subtitled';
        ELSIF k % 3 = 1 THEN v_lang := 'vi'; v_sub := NULL;
        ELSE v_lang := 'ko'; v_sub := 'subtitled';
        END IF;
        v_status := CASE WHEN k = 10 THEN 'cancelled' WHEN k <= 6 THEN 'open' ELSE 'upcoming' END;
        v_price  := 75000 + (k % 4) * 15000;

        INSERT INTO showtime (id, movie_id, room_id, start_time, end_time, language, subtitle_type,
                              status, base_price, is_active)
        VALUES (('a0000000-0000-0000-0000-' || lpad(k::TEXT, 12, '0'))::UUID,
                v_movie, v_room, v_start, v_start + v_dur * INTERVAL '1 minute',
                v_lang, v_sub, v_status, v_price, TRUE)
        ON CONFLICT (id) DO NOTHING;
    END LOOP;

    -- Đơn đặt vé mẫu cho 3 suất đầu (để demo ghế trống / doanh thu)
    SELECT id INTO v_user FROM users WHERE deleted_at IS NULL ORDER BY code LIMIT 1;
    IF v_user IS NULL THEN
        RAISE NOTICE 'Chưa có users: bỏ qua booking mẫu.';
    ELSE
        FOR i IN 1..3 LOOP
            v_st_id := ('a0000000-0000-0000-0000-' || lpad(v_bk_cfg[i][1]::TEXT, 12, '0'))::UUID;
            v_bk_id := ('b0000000-0000-0000-0000-' || lpad(i::TEXT, 12, '0'))::UUID;
            SELECT base_price, room_id INTO v_price, v_room FROM showtime WHERE id = v_st_id;

            INSERT INTO booking (id, booking_code, user_id, showtime_id, ticket_total, combo_total,
                                 discount_amount, final_amount, status, confirmed_at)
            VALUES (v_bk_id, 'BK-ST-' || lpad(i::TEXT, 4, '0'), v_user, v_st_id,
                    v_bk_cfg[i][2] * v_price, 0, 0, v_bk_cfg[i][2] * v_price,
                    CASE WHEN v_bk_cfg[i][3] = 1 THEN 'confirmed' ELSE 'pending' END::booking_status_enum,
                    CASE WHEN v_bk_cfg[i][3] = 1 THEN now() END)
            ON CONFLICT (id) DO NOTHING;

            n := 0;
            FOR v_seat IN
                SELECT s.id, s."row" || s."col" AS label, st.code::TEXT AS seat_type
                FROM seat s JOIN seat_type st ON st.id = s.seat_type_id
                WHERE s.room_id = v_room AND s.deleted_at IS NULL
                ORDER BY s."row", s."col" LIMIT v_bk_cfg[i][2]
            LOOP
                n := n + 1;
                INSERT INTO booking_detail (id, booking_id, seat_id, seat_label, seat_type, price, status)
                VALUES (('d0000000-0000-0000-0000-' || lpad((i * 10 + n)::TEXT, 12, '0'))::UUID,
                        v_bk_id, v_seat.id, v_seat.label, v_seat.seat_type, v_price, 'active')
                ON CONFLICT (id) DO NOTHING;
            END LOOP;
        END LOOP;
    END IF;
END;
$$;

-- Khởi tạo available_seats cho mọi suất (về sau trigger ở file 04 tự duy trì)
-- available_seats = số ghế của phòng - số vé còn hiệu lực
UPDATE "showtime" s
SET "available_seats" = GREATEST(
        (SELECT COUNT(*)::INT FROM "seat" st WHERE st."room_id" = s."room_id" AND st."deleted_at" IS NULL)
        - (SELECT COUNT(*)::INT FROM "booking_detail" bd JOIN "booking" b ON b."id" = bd."booking_id"
           WHERE b."showtime_id" = s."id" AND bd."status" IN ('active', 'used')
             AND b."status" IN ('pending', 'confirmed') AND bd."deleted_at" IS NULL AND b."deleted_at" IS NULL),
        0);

-- Kiểm tra nhanh
SELECT s.id, m.name AS movie, r.name AS room, s.start_time, s.status, s.base_price, s.available_seats
FROM showtime s JOIN movie m ON m.id = s.movie_id JOIN room r ON r.id = s.room_id
WHERE s.id::TEXT LIKE 'a0000000%' ORDER BY s.start_time;

-- ##### 03_showtime_module_procedures.sql #####
-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 03_showtime_module_procedures.sql
-- YÊU CẦU: Mục 2.1 (CRUD Procedures cho bảng SHOWTIME) & Mục 2.3 (Query Procedures)
--
-- Ghi chú PostgreSQL: PROCEDURE không trả về tập kết quả, nên các "procedure chỉ
-- hiển thị dữ liệu" (2.3) viết bằng FUNCTION ... RETURNS TABLE (tiền tố sp_),
-- gọi bằng SELECT * FROM sp_xxx(...). Insert/Update/Delete (2.1) là PROCEDURE thật (CALL).
-- =============================================================================

-- =============================================================================
-- MỤC 2.1: STORED PROCEDURES INSERT / UPDATE / DELETE CHO BẢNG SHOWTIME
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 0. Hàm kiểm tra dữ liệu đầu vào dùng chung cho insert & update.
-- Các quy tắc liên bảng phức tạp (trùng lịch phòng, ngày khởi chiếu...) do trigger
-- trg_showtime_validate (file 04) đảm nhiệm, không lặp lại ở đây.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_check_showtime_input(
    p_movie_id UUID, p_room_id UUID, p_start TIMESTAMPTZ, p_end TIMESTAMPTZ,
    p_language TEXT, p_subtitle_type TEXT, p_base_price NUMERIC)
RETURNS VOID
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_movie_name TEXT;
    v_duration   INT;
    v_active     BOOLEAN;
BEGIN
    IF p_movie_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Phải chọn phim cho suất chiếu!';
    END IF;
    SELECT name, duration, is_active INTO v_movie_name, v_duration, v_active
    FROM movie WHERE id = p_movie_id AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Phim có id "%" không tồn tại hoặc đã bị xóa!', p_movie_id;
    END IF;
    IF NOT v_active THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Phim "%" đang ngừng hoạt động, không thể xếp suất chiếu!', v_movie_name;
    END IF;

    IF p_room_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Phải chọn phòng chiếu cho suất chiếu!';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM room r JOIN cinema c ON c.id = r.cinema_id
                   WHERE r.id = p_room_id AND r.deleted_at IS NULL AND c.deleted_at IS NULL) THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Phòng chiếu có id "%" không tồn tại hoặc rạp đã bị xóa!', p_room_id;
    END IF;
    IF EXISTS (SELECT 1 FROM room r JOIN cinema c ON c.id = r.cinema_id
               WHERE r.id = p_room_id AND c.is_active = FALSE) THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Rạp của phòng chiếu này đang ngừng hoạt động!';
    END IF;

    IF p_start IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Giờ bắt đầu không được để trống!';
    END IF;
    IF p_end IS NOT NULL THEN
        IF p_end <= p_start THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Giờ kết thúc (%) phải sau giờ bắt đầu (%)!', p_end, p_start;
        END IF;
        IF p_end - p_start < v_duration * INTERVAL '1 minute' THEN
            RAISE EXCEPTION 'Lỗi nghiệp vụ: Suất chiếu ngắn hơn thời lượng phim "%" (% phút)!', v_movie_name, v_duration;
        END IF;
        IF p_end - p_start > INTERVAL '6 hours' THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Một suất chiếu không được dài quá 6 tiếng!';
        END IF;
    END IF;

    IF p_language IS NULL OR p_language !~ '^[a-z]{2,3}$' THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Mã ngôn ngữ "%" không hợp lệ (ví dụ: vi, en, ko)!', p_language;
    END IF;
    IF p_subtitle_type IS NOT NULL AND p_subtitle_type NOT IN ('subtitled', 'dubbed', 'original') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Kiểu phụ đề "%" không hợp lệ (subtitled / dubbed / original)!', p_subtitle_type;
    END IF;
    IF p_language <> 'vi' AND p_subtitle_type IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Phim ngôn ngữ "%" phải chọn kiểu phụ đề / lồng tiếng / tiếng gốc!', p_language;
    END IF;

    IF p_base_price IS NULL OR p_base_price <= 0 OR p_base_price > 1000000 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Giá vé cơ bản phải lớn hơn 0 và không vượt quá 1.000.000 VNĐ (nhận được: %)!', p_base_price;
    END IF;
END;
$$;

-- -----------------------------------------------------------------------------
-- 1. PROCEDURE THÊM SUẤT CHIẾU (sp_insert_showtime)
-- Nếu không truyền giờ kết thúc, tự tính = giờ bắt đầu + thời lượng phim.
-- Suất mới luôn có trạng thái upcoming/open và phải bắt đầu trong tương lai.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_insert_showtime(
    p_movie_id UUID,
    p_room_id UUID,
    p_start_time TIMESTAMPTZ,
    p_end_time TIMESTAMPTZ DEFAULT NULL,
    p_language TEXT DEFAULT 'vi',
    p_subtitle_type TEXT DEFAULT NULL,
    p_base_price NUMERIC DEFAULT 90000,
    p_status TEXT DEFAULT 'upcoming',
    INOUT p_new_id UUID DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_end      TIMESTAMPTZ := p_end_time;
    v_duration INT;
BEGIN
    IF p_start_time IS NOT NULL AND p_start_time <= now() THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Suất chiếu mới phải bắt đầu trong tương lai (nhận được: %)!', p_start_time;
    END IF;
    IF p_status IS NULL OR p_status NOT IN ('upcoming', 'open') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Suất chiếu mới chỉ được tạo với trạng thái upcoming hoặc open (nhận được: %)!', p_status;
    END IF;

    PERFORM fn_check_showtime_input(p_movie_id, p_room_id, p_start_time, p_end_time,
                                    p_language, p_subtitle_type, p_base_price);

    IF v_end IS NULL THEN
        SELECT duration INTO v_duration FROM movie WHERE id = p_movie_id;
        v_end := p_start_time + v_duration * INTERVAL '1 minute';
    END IF;

    INSERT INTO showtime (movie_id, room_id, start_time, end_time, language, subtitle_type,
                          status, base_price, is_active)
    VALUES (p_movie_id, p_room_id, p_start_time, v_end, p_language,
            p_subtitle_type::showtime_subtitle_type_enum,
            p_status::showtime_status_enum, p_base_price, TRUE)
    RETURNING id INTO p_new_id;
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. PROCEDURE CẬP NHẬT SUẤT CHIẾU (sp_update_showtime)
-- - Không sửa suất đã kết thúc / đã hủy.
-- - Trạng thái "full" do hệ thống tự tính từ số ghế trống nên không được set tay.
-- - Suất đã có vé: trigger trg_showtime_validate chặn đổi phim/phòng/giờ.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_update_showtime(
    p_id UUID,
    p_movie_id UUID,
    p_room_id UUID,
    p_start_time TIMESTAMPTZ,
    p_end_time TIMESTAMPTZ,
    p_language TEXT,
    p_subtitle_type TEXT,
    p_base_price NUMERIC,
    p_status TEXT,
    p_is_active BOOLEAN DEFAULT TRUE
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status showtime_status_enum;
BEGIN
    SELECT status INTO v_status FROM showtime WHERE id = p_id AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Suất chiếu có id "%" không tồn tại hoặc đã bị xóa!', p_id;
    END IF;
    IF v_status IN ('ended', 'cancelled') THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Suất chiếu đã ở trạng thái "%" nên không thể chỉnh sửa!', v_status;
    END IF;
    IF p_status IS NULL OR p_status NOT IN ('upcoming', 'open', 'ended', 'cancelled') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Trạng thái "%" không hợp lệ hoặc do hệ thống tự tính (full)! Chỉ chấp nhận upcoming / open / ended / cancelled.', p_status;
    END IF;

    PERFORM fn_check_showtime_input(p_movie_id, p_room_id, p_start_time, p_end_time,
                                    p_language, p_subtitle_type, p_base_price);
    IF p_end_time IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Giờ kết thúc không được để trống khi cập nhật!';
    END IF;

    UPDATE showtime
    SET movie_id = p_movie_id, room_id = p_room_id,
        start_time = p_start_time, end_time = p_end_time,
        language = p_language, subtitle_type = p_subtitle_type::showtime_subtitle_type_enum,
        base_price = p_base_price, status = p_status::showtime_status_enum,
        is_active = COALESCE(p_is_active, TRUE), updated_at = now()
    WHERE id = p_id;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. PROCEDURE XÓA SUẤT CHIẾU (sp_delete_showtime)
-- MỤC ĐÍCH: Cho phép xóa suất chiếu xếp nhầm / không còn dùng, nhưng không làm mất
-- dữ liệu đặt vé và lịch sử chiếu.
-- KHÔNG cho xóa khi:
--   * Suất đã ở trạng thái ended (cần giữ lịch sử chiếu để thống kê doanh thu).
--   * Suất đã bắt đầu hoặc đã qua giờ chiếu.
--   * Suất còn vé hợp lệ (booking pending/confirmed có ghế active/used): khách đã
--     trả tiền hoặc đang giữ chỗ -> phải hủy/hoàn vé trước.
-- CHO xóa khi: suất chưa chiếu và không có vé hợp lệ. Thực hiện xóa mềm
-- (deleted_at = now()) để các booking cũ vẫn giữ được khóa ngoại.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_delete_showtime(p_id UUID)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status showtime_status_enum;
    v_start  TIMESTAMPTZ;
    v_sold   INT;
BEGIN
    SELECT status, start_time INTO v_status, v_start
    FROM showtime WHERE id = p_id AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Suất chiếu có id "%" không tồn tại hoặc đã bị xóa!', p_id;
    END IF;
    IF v_status = 'ended' THEN
        RAISE EXCEPTION 'Không thể xóa: Suất chiếu đã kết thúc, cần giữ lại để thống kê lịch sử!';
    END IF;
    IF v_start <= now() THEN
        RAISE EXCEPTION 'Không thể xóa: Suất chiếu đã bắt đầu hoặc đã qua giờ chiếu (%)!', v_start;
    END IF;

    v_sold := fn_showtime_sold_seats(p_id);
    IF v_sold > 0 THEN
        RAISE EXCEPTION 'Không thể xóa: Suất chiếu đã có % vé còn hiệu lực, hãy hủy/hoàn vé trước!', v_sold;
    END IF;

    UPDATE showtime SET deleted_at = now(), is_active = FALSE, updated_at = now() WHERE id = p_id;
END;
$$;

-- =============================================================================
-- MỤC 2.3: STORED PROCEDURES CHỈ HIỂN THỊ DỮ LIỆU
-- =============================================================================

-- -----------------------------------------------------------------------------
-- SP 1: Danh sách suất chiếu (JOIN showtime + movie + room + cinema, WHERE + ORDER BY).
-- Liên quan bảng SHOWTIME của mục 2.1. Tham số NULL = bỏ qua điều kiện.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION sp_search_showtimes(
    p_keyword   TEXT        DEFAULT NULL,   -- tên phim hoặc tên rạp
    p_cinema_id UUID        DEFAULT NULL,
    p_room_id   UUID        DEFAULT NULL,
    p_from      TIMESTAMPTZ DEFAULT NULL,
    p_to        TIMESTAMPTZ DEFAULT NULL,
    p_status    TEXT        DEFAULT NULL,
    p_max_price NUMERIC     DEFAULT NULL)
RETURNS TABLE (
    showtime_id UUID, movie_id UUID, movie_name TEXT, cinema_id UUID, cinema_name TEXT,
    room_id UUID, room_name TEXT, start_time TIMESTAMPTZ, end_time TIMESTAMPTZ,
    language TEXT, subtitle_type TEXT, status TEXT, base_price NUMERIC,
    available_seats INT, is_active BOOLEAN)
LANGUAGE sql STABLE AS $$
    SELECT s.id, m.id, m.name::TEXT, c.id, c.name::TEXT, r.id, r.name::TEXT,
           s.start_time, s.end_time, s.language::TEXT, s.subtitle_type::TEXT,
           s.status::TEXT, s.base_price, s.available_seats, s.is_active
    FROM showtime s
    JOIN movie  m ON m.id = s.movie_id
    JOIN room   r ON r.id = s.room_id
    JOIN cinema c ON c.id = r.cinema_id
    WHERE s.deleted_at IS NULL
      AND (p_keyword   IS NULL OR m.name ILIKE '%' || p_keyword || '%' OR c.name ILIKE '%' || p_keyword || '%')
      AND (p_cinema_id IS NULL OR c.id = p_cinema_id)
      AND (p_room_id   IS NULL OR r.id = p_room_id)
      AND (p_from      IS NULL OR s.start_time >= p_from)
      AND (p_to        IS NULL OR s.start_time <  p_to)
      AND (p_status    IS NULL OR s.status::TEXT = p_status)
      AND (p_max_price IS NULL OR s.base_price <= p_max_price)
    ORDER BY s.start_time, c.name, r.name;
$$;

-- -----------------------------------------------------------------------------
-- SP 2: Thống kê theo phim (JOIN nhiều bảng + COUNT/SUM + GROUP BY + HAVING + WHERE + ORDER BY).
-- Số suất, số vé bán ra, doanh thu vé (booking đã confirmed) của từng phim.
-- HAVING lọc theo số suất tối thiểu và doanh thu tối thiểu do người dùng nhập.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION sp_stat_showtimes_by_movie(
    p_from          TIMESTAMPTZ DEFAULT NULL,
    p_to            TIMESTAMPTZ DEFAULT NULL,
    p_cinema_id     UUID        DEFAULT NULL,
    p_min_showtimes INT         DEFAULT 1,
    p_min_revenue   NUMERIC     DEFAULT 0)
RETURNS TABLE (movie_id UUID, movie_name TEXT, total_showtimes BIGINT, tickets_sold BIGINT,
               revenue NUMERIC, first_show TIMESTAMPTZ)
LANGUAGE sql STABLE AS $$
    SELECT m.id, m.name::TEXT,
           COUNT(DISTINCT s.id),
           COUNT(bd.id),
           COALESCE(SUM(bd.price), 0),
           MIN(s.start_time)
    FROM showtime s
    JOIN movie  m ON m.id = s.movie_id
    JOIN room   r ON r.id = s.room_id
    JOIN cinema c ON c.id = r.cinema_id
    LEFT JOIN booking b ON b.showtime_id = s.id AND b.status = 'confirmed' AND b.deleted_at IS NULL
    LEFT JOIN booking_detail bd ON bd.booking_id = b.id AND bd.status IN ('active', 'used') AND bd.deleted_at IS NULL
    WHERE s.deleted_at IS NULL AND s.status <> 'cancelled'
      AND (p_from      IS NULL OR s.start_time >= p_from)
      AND (p_to        IS NULL OR s.start_time <  p_to)
      AND (p_cinema_id IS NULL OR c.id = p_cinema_id)
    GROUP BY m.id, m.name
    HAVING COUNT(DISTINCT s.id) >= COALESCE(p_min_showtimes, 1)
       AND COALESCE(SUM(bd.price), 0) >= COALESCE(p_min_revenue, 0)
    ORDER BY 5 DESC, 2;
$$;

-- ##### 04_showtime_module_triggers.sql #####
-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 04_showtime_module_triggers.sql
-- YÊU CẦU: Mục 2.2 (Trigger ràng buộc nghiệp vụ + Trigger tính thuộc tính dẫn xuất)
-- =============================================================================

-- =============================================================================
-- 0. HÀM DÙNG CHUNG
-- =============================================================================

-- Sức chứa phòng = số ghế còn hoạt động của phòng (bảng seat).
CREATE OR REPLACE FUNCTION fn_room_capacity(p_room_id UUID)
RETURNS INT
LANGUAGE sql STABLE AS $$
    SELECT COUNT(*)::INT FROM seat s WHERE s.room_id = p_room_id AND s.deleted_at IS NULL;
$$;

-- Số ghế đã bán/giữ của một suất = số booking_detail còn hiệu lực (active/used)
-- thuộc booking pending/confirmed.
CREATE OR REPLACE FUNCTION fn_showtime_sold_seats(p_showtime_id UUID)
RETURNS INT
LANGUAGE sql STABLE AS $$
    SELECT COUNT(*)::INT
    FROM booking_detail bd
    JOIN booking b ON b.id = bd.booking_id
    WHERE b.showtime_id = p_showtime_id
      AND b.deleted_at IS NULL AND bd.deleted_at IS NULL
      AND bd.status IN ('active', 'used')
      AND b.status IN ('pending', 'confirmed');
$$;

-- =============================================================================
-- MỤC 2.2.1: TRIGGER RÀNG BUỘC NGHIỆP VỤ CHO SHOWTIME
-- -----------------------------------------------------------------------------
-- Các ràng buộc không thể dùng CHECK (phải tra bảng/dòng khác):
--  (a) Hai suất chiếu trong cùng một phòng không được chồng lịch
--      (giữa 2 suất phải cách nhau ít nhất 15 phút để dọn phòng).
--  (b) Phim phải đang hoạt động và suất chiếu không được sớm hơn ngày khởi chiếu của phim.
--  (c) Suất đã có vé còn hiệu lực thì không được đổi phim / phòng / giờ chiếu và không được hủy.
-- Thao tác DML có thể vi phạm: INSERT showtime; UPDATE các cột movie_id, room_id,
-- start_time, end_time, status của showtime.
-- =============================================================================
CREATE OR REPLACE FUNCTION fn_trg_showtime_validate()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_movie    RECORD;
    v_conflict RECORD;
    v_sold     INT;
    c_buffer   CONSTANT INTERVAL := INTERVAL '15 minutes';
    c_tz       CONSTANT TEXT := 'Asia/Ho_Chi_Minh';
BEGIN
    -- (c) Suất đã có vé
    IF TG_OP = 'UPDATE' THEN
        v_sold := fn_showtime_sold_seats(OLD.id);
        IF v_sold > 0 THEN
            IF NEW.movie_id <> OLD.movie_id OR NEW.room_id <> OLD.room_id
               OR NEW.start_time <> OLD.start_time OR NEW.end_time <> OLD.end_time THEN
                RAISE EXCEPTION 'Suất chiếu % đã có % vé còn hiệu lực, không được đổi phim/phòng/giờ chiếu!', OLD.id, v_sold;
            END IF;
            IF NEW.status = 'cancelled' AND OLD.status <> 'cancelled' THEN
                RAISE EXCEPTION 'Suất chiếu % đã có % vé còn hiệu lực, hãy hủy/hoàn vé trước khi hủy suất chiếu!', OLD.id, v_sold;
            END IF;
        END IF;
    END IF;

    -- (a), (b) chỉ cần kiểm tra khi thêm mới hoặc khi đổi các cột liên quan
    IF TG_OP = 'INSERT'
       OR NEW.movie_id <> OLD.movie_id OR NEW.room_id <> OLD.room_id
       OR NEW.start_time <> OLD.start_time OR NEW.end_time <> OLD.end_time THEN

        -- (b) phim
        SELECT name, release_date, is_active INTO v_movie
        FROM movie WHERE id = NEW.movie_id AND deleted_at IS NULL;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Phim có id=% không tồn tại', NEW.movie_id;
        END IF;
        IF NOT v_movie.is_active THEN
            RAISE EXCEPTION 'Phim "%" đang ngừng hoạt động, không thể xếp suất chiếu', v_movie.name;
        END IF;
        IF NEW.start_time < v_movie.release_date THEN
            RAISE EXCEPTION 'Giờ chiếu % sớm hơn ngày khởi chiếu % của phim "%"',
                to_char(NEW.start_time AT TIME ZONE c_tz, 'DD/MM/YYYY HH24:MI'),
                to_char(v_movie.release_date AT TIME ZONE c_tz, 'DD/MM/YYYY'), v_movie.name;
        END IF;

        -- (a) trùng lịch phòng (bỏ qua suất đã hủy / đã xóa mềm)
        IF NEW.status <> 'cancelled' THEN
            SELECT s.start_time, s.end_time, m.name AS movie_name INTO v_conflict
            FROM showtime s JOIN movie m ON m.id = s.movie_id
            WHERE s.room_id = NEW.room_id
              AND s.id <> NEW.id
              AND s.deleted_at IS NULL
              AND s.status <> 'cancelled'
              AND s.start_time < NEW.end_time + c_buffer
              AND s.end_time + c_buffer > NEW.start_time
            ORDER BY s.start_time
            LIMIT 1;
            IF FOUND THEN
                RAISE EXCEPTION 'Phòng chiếu đã có suất "%" từ % đến % (cần cách nhau tối thiểu 15 phút) - bị trùng lịch!',
                    v_conflict.movie_name,
                    to_char(v_conflict.start_time AT TIME ZONE c_tz, 'DD/MM/YYYY HH24:MI'),
                    to_char(v_conflict.end_time   AT TIME ZONE c_tz, 'HH24:MI');
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_showtime_validate ON showtime;
CREATE TRIGGER trg_showtime_validate
BEFORE INSERT OR UPDATE OF movie_id, room_id, start_time, end_time, status ON showtime
FOR EACH ROW EXECUTE FUNCTION fn_trg_showtime_validate();

-- =============================================================================
-- MỤC 2.2.2: TRIGGER TÍNH THUỘC TÍNH DẪN XUẤT
--   showtime.available_seats (B)  ->  showtime.status 'open' <-> 'full' (A)
-- -----------------------------------------------------------------------------
-- available_seats = số ghế của phòng - số ghế đã bán/giữ.
-- Trạng thái suất chiếu được suy ra từ available_seats: hết ghế -> 'full',
-- có ghế lại -> 'open'. Vì A phụ thuộc B nên B được tính TRƯỚC, rồi mới tính A
-- (không giả định available_seats đã có sẵn).
-- DML làm thay đổi giá trị:
--   * showtime  : INSERT, UPDATE room_id            (đổi phòng -> đổi sức chứa)
--   * booking_detail : INSERT, UPDATE status/seat/booking, DELETE (thêm/hủy/đổi ghế)
--   * booking   : UPDATE status/showtime_id/deleted_at (đơn bị hủy, hết hạn, hoàn tiền)
--   * seat      : INSERT, DELETE, UPDATE room_id/deleted_at (đổi sức chứa của phòng)
-- =============================================================================

-- Tính lại cho 1 suất chiếu: bước 1 tính B (available_seats), bước 2 tính A (status)
CREATE OR REPLACE FUNCTION fn_refresh_showtime_seats(p_showtime_id UUID)
RETURNS VOID
LANGUAGE plpgsql AS $$
DECLARE
    v_room       UUID;
    v_status     showtime_status_enum;
    v_capacity   INT;
    v_sold       INT;
    v_available  INT;
    v_new_status showtime_status_enum;
BEGIN
    SELECT room_id, status INTO v_room, v_status FROM showtime WHERE id = p_showtime_id;
    IF NOT FOUND THEN RETURN; END IF;

    -- Bước 1: thuộc tính cơ sở B = available_seats
    v_capacity  := COALESCE(fn_room_capacity(v_room), 0);
    v_sold      := fn_showtime_sold_seats(p_showtime_id);
    v_available := GREATEST(v_capacity - v_sold, 0);

    -- Bước 2: thuộc tính dẫn xuất A = status (chỉ đổi giữa upcoming/open <-> full)
    v_new_status := v_status;
    IF v_status IN ('upcoming', 'open') AND v_available = 0 AND v_capacity > 0 THEN
        v_new_status := 'full';
    ELSIF v_status = 'full' AND v_available > 0 THEN
        v_new_status := 'open';
    END IF;

    UPDATE showtime
    SET available_seats = v_available, status = v_new_status
    WHERE id = p_showtime_id
      AND (available_seats IS DISTINCT FROM v_available OR status <> v_new_status);
END;
$$;

-- Khi thêm suất / đổi phòng: gán available_seats ban đầu
CREATE OR REPLACE FUNCTION fn_trg_showtime_init_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    NEW.available_seats := GREATEST(
        COALESCE(fn_room_capacity(NEW.room_id), 0)
        - CASE WHEN TG_OP = 'INSERT' THEN 0 ELSE fn_showtime_sold_seats(NEW.id) END, 0);
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_showtime_init_seats ON showtime;
CREATE TRIGGER trg_showtime_init_seats
BEFORE INSERT OR UPDATE OF room_id ON showtime
FOR EACH ROW EXECUTE FUNCTION fn_trg_showtime_init_seats();

-- Khi vé (booking_detail) thay đổi
CREATE OR REPLACE FUNCTION fn_trg_booking_detail_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_new UUID;
    v_old UUID;
BEGIN
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        SELECT showtime_id INTO v_new FROM booking WHERE id = NEW.booking_id;
        IF v_new IS NOT NULL THEN PERFORM fn_refresh_showtime_seats(v_new); END IF;
    END IF;
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        SELECT showtime_id INTO v_old FROM booking WHERE id = OLD.booking_id;
        IF v_old IS NOT NULL AND v_old IS DISTINCT FROM v_new THEN
            PERFORM fn_refresh_showtime_seats(v_old);
        END IF;
    END IF;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_booking_detail_seats ON booking_detail;
CREATE TRIGGER trg_booking_detail_seats
AFTER INSERT OR DELETE OR UPDATE OF status, booking_id, seat_id, deleted_at ON booking_detail
FOR EACH ROW EXECUTE FUNCTION fn_trg_booking_detail_seats();

-- Khi đơn đặt vé (booking) đổi trạng thái / suất chiếu
CREATE OR REPLACE FUNCTION fn_trg_booking_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM fn_refresh_showtime_seats(NEW.showtime_id);
    IF OLD.showtime_id <> NEW.showtime_id THEN
        PERFORM fn_refresh_showtime_seats(OLD.showtime_id);
    END IF;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_booking_seats ON booking;
CREATE TRIGGER trg_booking_seats
AFTER UPDATE OF status, showtime_id, deleted_at ON booking
FOR EACH ROW EXECUTE FUNCTION fn_trg_booking_seats();

-- Khi ma trận ghế của phòng đổi (thêm / xóa / xóa mềm / chuyển phòng):
-- tính lại cho các suất chưa chiếu của phòng đó
CREATE OR REPLACE FUNCTION fn_trg_seat_capacity()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_room UUID;
    v_id   UUID;
BEGIN
    FOR v_room IN
        SELECT DISTINCT r FROM (VALUES
            (CASE WHEN TG_OP <> 'INSERT' THEN OLD.room_id END),
            (CASE WHEN TG_OP <> 'DELETE' THEN NEW.room_id END)) AS t(r)
        WHERE r IS NOT NULL
    LOOP
        FOR v_id IN
            SELECT id FROM showtime
            WHERE room_id = v_room AND deleted_at IS NULL AND status IN ('upcoming', 'open', 'full')
        LOOP
            PERFORM fn_refresh_showtime_seats(v_id);
        END LOOP;
    END LOOP;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_room_capacity ON room;            -- bản cũ (nếu có)
DROP FUNCTION IF EXISTS fn_trg_room_capacity();
DROP TRIGGER IF EXISTS trg_seat_capacity ON seat;
CREATE TRIGGER trg_seat_capacity
AFTER INSERT OR DELETE OR UPDATE OF room_id, deleted_at ON seat
FOR EACH ROW EXECUTE FUNCTION fn_trg_seat_capacity();

-- ##### 05_showtime_module_functions.sql #####
-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 05_showtime_module_functions.sql
-- YÊU CẦU: Mục 2.4 (IF/LOOP, CURSOR, query lấy dữ liệu, kiểm tra tham số)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Function 1: fn_showtime_revenue
-- Doanh thu vé của một suất chiếu: CURSOR duyệt từng vé (booking_detail) của suất,
-- LOOP + IF cộng giá vé theo trạng thái đơn:
--   * vé đã hủy                      -> bỏ qua
--   * đơn confirmed                  -> tính
--   * đơn pending                    -> chỉ tính nếu p_include_pending = TRUE
--   * đơn cancelled/expired/refunded -> bỏ qua
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_showtime_revenue(p_showtime_id UUID, p_include_pending BOOLEAN DEFAULT FALSE)
RETURNS NUMERIC
LANGUAGE plpgsql STABLE AS $$
DECLARE
    cur_tickets CURSOR (c_showtime UUID) FOR
        SELECT b.status AS booking_status, bd.status AS ticket_status, bd.price
        FROM booking_detail bd
        JOIN booking b ON b.id = bd.booking_id
        WHERE b.showtime_id = c_showtime AND b.deleted_at IS NULL AND bd.deleted_at IS NULL;
    v_row   RECORD;
    v_total NUMERIC := 0;
BEGIN
    IF p_showtime_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Mã suất chiếu không được để trống!';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM showtime WHERE id = p_showtime_id AND deleted_at IS NULL) THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Suất chiếu có id "%" không tồn tại!', p_showtime_id;
    END IF;

    OPEN cur_tickets(p_showtime_id);
    LOOP
        FETCH cur_tickets INTO v_row;
        EXIT WHEN NOT FOUND;

        IF v_row.ticket_status = 'cancelled' THEN
            CONTINUE;
        END IF;

        IF v_row.booking_status = 'confirmed' THEN
            v_total := v_total + v_row.price;
        ELSIF v_row.booking_status = 'pending' AND COALESCE(p_include_pending, FALSE) THEN
            v_total := v_total + v_row.price;
        END IF;
    END LOOP;
    CLOSE cur_tickets;

    RETURN v_total;
END;
$$;

-- -----------------------------------------------------------------------------
-- Function 2: fn_find_next_free_slot
-- Gợi ý giờ chiếu trống sớm nhất trong một phòng vào một ngày (giờ Việt Nam),
-- trong khung 08:00 - 23:59, giữ khoảng đệm 15 phút giữa các suất.
-- CURSOR duyệt các suất đã có của phòng theo thứ tự thời gian, LOOP + IF tìm khe
-- đủ rộng đầu tiên. Trả NULL nếu không còn khe nào.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_find_next_free_slot(
    p_room_id UUID, p_date DATE, p_duration_minutes INT DEFAULT 120)
RETURNS TIMESTAMPTZ
LANGUAGE plpgsql STABLE AS $$
DECLARE
    c_tz     CONSTANT TEXT := 'Asia/Ho_Chi_Minh';
    c_buffer CONSTANT INTERVAL := INTERVAL '15 minutes';
    v_open   TIMESTAMPTZ;
    v_close  TIMESTAMPTZ;
    v_pos    TIMESTAMPTZ;
    v_dur    INTERVAL;
    v_row    RECORD;
    cur_showtimes CURSOR (c_room UUID, c_from TIMESTAMPTZ, c_to TIMESTAMPTZ) FOR
        SELECT start_time, end_time
        FROM showtime
        WHERE room_id = c_room AND deleted_at IS NULL AND status <> 'cancelled'
          AND end_time > c_from AND start_time < c_to
        ORDER BY start_time;
BEGIN
    IF p_room_id IS NULL OR NOT EXISTS (SELECT 1 FROM room WHERE id = p_room_id AND deleted_at IS NULL) THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Phòng chiếu có id "%" không tồn tại!', p_room_id;
    END IF;
    IF p_date IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Ngày cần tìm không được để trống!';
    END IF;
    IF p_duration_minutes IS NULL OR p_duration_minutes < 1 OR p_duration_minutes > 360 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Thời lượng phải từ 1 đến 360 phút (nhận được: %)!', p_duration_minutes;
    END IF;

    v_open  := (p_date + TIME '08:00') AT TIME ZONE c_tz;
    v_close := (p_date + TIME '23:59') AT TIME ZONE c_tz;
    v_dur   := p_duration_minutes * INTERVAL '1 minute';
    v_pos   := v_open;

    OPEN cur_showtimes(p_room_id, v_open, v_close);
    LOOP
        FETCH cur_showtimes INTO v_row;
        EXIT WHEN NOT FOUND;

        IF v_pos + v_dur + c_buffer <= v_row.start_time THEN
            CLOSE cur_showtimes;
            RETURN v_pos;                       -- khe trống trước suất này đủ rộng
        END IF;
        v_pos := GREATEST(v_pos, v_row.end_time + c_buffer);
    END LOOP;
    CLOSE cur_showtimes;

    IF v_pos + v_dur <= v_close THEN
        RETURN v_pos;
    END IF;
    RETURN NULL;
END;
$$;

-- ##### 06_showtime_module_demo_tests.sql #####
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

-- 1.1 INSERT thành công (tự tính giờ kết thúc = giờ bắt đầu + thời lượng phim)
DO $$
DECLARE
    v_id UUID;
BEGIN
    CALL sp_insert_showtime(
        (SELECT id FROM movie WHERE deleted_at IS NULL AND is_active ORDER BY name LIMIT 1),
        (SELECT id FROM room  WHERE deleted_at IS NULL ORDER BY cinema_id, name LIMIT 1),
        TIMESTAMP '2027-01-20 10:00' AT TIME ZONE 'Asia/Ho_Chi_Minh',
        NULL, 'vi', NULL, 95000, 'upcoming', v_id);
    RAISE NOTICE '1.1 Đã thêm suất chiếu id=%', v_id;
END;
$$;
SELECT * FROM sp_search_showtimes(NULL, NULL, NULL, TIMESTAMPTZ '2027-01-01', TIMESTAMPTZ '2027-02-01', NULL, NULL);

-- 1.2 INSERT thất bại (mỗi khối kỳ vọng một thông báo lỗi cụ thể)
-- 1.2a Giờ chiếu trong quá khứ
DO $$ DECLARE v UUID; BEGIN
    CALL sp_insert_showtime((SELECT id FROM movie WHERE deleted_at IS NULL LIMIT 1),
         (SELECT id FROM room WHERE deleted_at IS NULL LIMIT 1),
         TIMESTAMPTZ '2020-01-01 10:00+07', NULL, 'vi', NULL, 90000, 'upcoming', v);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.2a (đúng như mong đợi): %', SQLERRM; END $$;
-- 1.2b Giá vé = 0
DO $$ DECLARE v UUID; BEGIN
    CALL sp_insert_showtime((SELECT id FROM movie WHERE deleted_at IS NULL LIMIT 1),
         (SELECT id FROM room WHERE deleted_at IS NULL LIMIT 1),
         TIMESTAMPTZ '2027-03-01 10:00+07', NULL, 'vi', NULL, 0, 'upcoming', v);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.2b (đúng như mong đợi): %', SQLERRM; END $$;
-- 1.2c Phim tiếng Anh nhưng không khai báo phụ đề / lồng tiếng
DO $$ DECLARE v UUID; BEGIN
    CALL sp_insert_showtime((SELECT id FROM movie WHERE deleted_at IS NULL LIMIT 1),
         (SELECT id FROM room WHERE deleted_at IS NULL LIMIT 1),
         TIMESTAMPTZ '2027-03-01 10:00+07', NULL, 'en', NULL, 90000, 'upcoming', v);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.2c (đúng như mong đợi): %', SQLERRM; END $$;
-- 1.2d Giờ kết thúc ngắn hơn thời lượng phim
DO $$ DECLARE v UUID; BEGIN
    CALL sp_insert_showtime((SELECT id FROM movie WHERE deleted_at IS NULL LIMIT 1),
         (SELECT id FROM room WHERE deleted_at IS NULL LIMIT 1),
         TIMESTAMPTZ '2027-03-01 10:00+07', TIMESTAMPTZ '2027-03-01 10:10+07', 'vi', NULL, 90000, 'upcoming', v);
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
DO $$ BEGIN
    CALL sp_update_showtime('a0000000-0000-0000-0000-000000000004',
        (SELECT movie_id FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000004'),
        (SELECT room_id  FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000004'),
        (SELECT start_time FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000004'),
        (SELECT end_time   FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000004'),
        'vi', NULL, 90000, 'full', TRUE);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE '1.4a (đúng như mong đợi): %', SQLERRM; END $$;
-- 1.4b Suất 1 đã có vé -> không được dời giờ (do trigger)
DO $$ BEGIN
    CALL sp_update_showtime('a0000000-0000-0000-0000-000000000001',
        (SELECT movie_id FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000001'),
        (SELECT room_id  FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000001'),
        (SELECT start_time + INTERVAL '1 day' FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000001'),
        (SELECT end_time   + INTERVAL '1 day' FROM showtime WHERE id = 'a0000000-0000-0000-0000-000000000001'),
        'vi', NULL, 90000, 'open', TRUE);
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


-- ##### 01_showtime_module_schema.sql #####
-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 01_showtime_module_schema.sql
-- YÊU CẦU: Mục 1.1 (PK, FK, Constraints, CHECK, Semantic Constraints)
--
-- File này tự chạy được trên DB trống: tạo ENUM + bảng "showtime" (CREATE ... IF NOT
-- EXISTS) rồi bổ sung ràng buộc. Nếu bảng đã được TypeORM migration tạo sẵn thì phần
-- CREATE bị bỏ qua, các lệnh ALTER bên dưới vẫn bổ sung cột dẫn xuất + ràng buộc.
--
-- Điều kiện chạy: đã có bảng "movie" và "room" (module Movie, module Cinema/Room/Seat).
-- Index trên "booking" chỉ được tạo nếu bảng booking đã tồn tại (module Booking).
--
-- LƯU Ý ĐỒNG BỘ THIẾT KẾ: bản hiện tại giữ khóa ngoại room_id -> room(id) để khớp với
-- các module đang có. Nếu cả nhóm quyết định chuyển sang thiết kế trong
-- RDBS-CGV-Main-mapping.drawio.xml (SHOWTIME có format_id, (cinema_id, room_no),
-- show_date, audio_type) thì phải đổi đồng thời ở cả 5 module.
-- =============================================================================

-- 0a. Kiểu ENUM (chỉ tạo khi chưa có)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'showtime_status_enum') THEN
        CREATE TYPE showtime_status_enum AS ENUM ('upcoming', 'open', 'full', 'ended', 'cancelled');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'showtime_subtitle_type_enum') THEN
        CREATE TYPE showtime_subtitle_type_enum AS ENUM ('subtitled', 'dubbed', 'original');
    END IF;
END;
$$;

-- 0b. Bảng SHOWTIME (PK, FK movie / room, NOT NULL, DEFAULT)
CREATE TABLE IF NOT EXISTS "showtime" (
    "id"                 uuid                         NOT NULL DEFAULT gen_random_uuid(),
    "movie_id"           uuid                         NOT NULL,
    "room_id"            uuid                         NOT NULL,
    "start_time"         timestamptz                  NOT NULL,
    "end_time"           timestamptz                  NOT NULL,
    "language"           character varying(10)        NOT NULL DEFAULT 'vi',
    "subtitle_type"      showtime_subtitle_type_enum,
    "status"             showtime_status_enum         NOT NULL DEFAULT 'upcoming',
    "base_price"         numeric(12,2)                NOT NULL,
    "is_active"          boolean                      NOT NULL DEFAULT true,
    "created_at"         timestamptz                  NOT NULL DEFAULT now(),
    "updated_at"         timestamptz                  NOT NULL DEFAULT now(),
    "deleted_at"         timestamptz,
    CONSTRAINT "PK_showtime" PRIMARY KEY ("id"),
    CONSTRAINT "FK_showtime_movie" FOREIGN KEY ("movie_id") REFERENCES "movie" ("id"),
    CONSTRAINT "FK_showtime_room"  FOREIGN KEY ("room_id")  REFERENCES "room" ("id")
);

-- 0c. Cột dẫn xuất available_seats (do trigger ở file 04 tính, mục 2.2.2) và cột phụ
--     status_before_full: nhớ trạng thái (upcoming/open) trước khi suất bị 'full' để
--     khi có ghế trống lại thì trả về đúng trạng thái cũ, không biến upcoming -> open.
ALTER TABLE "showtime" ADD COLUMN IF NOT EXISTS "available_seats" integer;
ALTER TABLE "showtime" ADD COLUMN IF NOT EXISTS "status_before_full" showtime_status_enum;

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

-- Cột phụ status_before_full chỉ nhận upcoming / open
ALTER TABLE "showtime" DROP CONSTRAINT IF EXISTS "chk_showtime_status_before_full";
ALTER TABLE "showtime" ADD CONSTRAINT "chk_showtime_status_before_full"
    CHECK ("status_before_full" IS NULL OR "status_before_full" IN ('upcoming', 'open'));

-- 2. Một phòng không thể có 2 suất bắt đầu cùng một thời điểm (bỏ qua suất đã xóa mềm)
DROP INDEX IF EXISTS "UQ_showtime_room_start";
CREATE UNIQUE INDEX "UQ_showtime_room_start"
    ON "showtime" ("room_id", "start_time") WHERE "deleted_at" IS NULL;

-- 3. Index phục vụ tìm kiếm / kiểm tra trùng lịch
CREATE INDEX IF NOT EXISTS "IDX_showtime_room_time"
    ON "showtime" ("room_id", "start_time", "end_time") WHERE "deleted_at" IS NULL;
CREATE INDEX IF NOT EXISTS "IDX_showtime_movie_id" ON "showtime" ("movie_id");
-- Index trên booking (bảng của module Booking): chỉ tạo khi bảng đã tồn tại
DO $$
BEGIN
    IF to_regclass('public.booking') IS NOT NULL THEN
        CREATE INDEX IF NOT EXISTS "IDX_booking_showtime_id" ON "booking" ("showtime_id");
    END IF;
END;
$$;

-- GHI CHÚ cho ShowtimeEntity (TypeORM): thêm 2 cột nullable do trigger quản lý, không set tay
--     @Column({ type: 'int', nullable: true }) available_seats?: number;
--     @Column({ type: 'enum', enum: ['upcoming','open','full','ended','cancelled'], nullable: true }) status_before_full?: string;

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
-- 0a. Số ghế đã bán/giữ của một suất = số booking_detail còn hiệu lực (active/used)
-- thuộc booking pending/confirmed. Đặt ở file 03 (không phải 04) để sp_delete_showtime
-- chạy độc lập được; file 04 (trigger) và 05 (function) dùng lại hàm này.
-- -----------------------------------------------------------------------------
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

-- -----------------------------------------------------------------------------
-- 0b. Hàm kiểm tra dữ liệu đầu vào dùng chung cho insert & update.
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
    IF v_active IS NOT TRUE THEN      -- is_active NULL cũng bị coi là ngừng hoạt động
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
    IF p_end IS NULL AND v_duration > 360 THEN
        -- giờ kết thúc sẽ được tự tính = giờ bắt đầu + thời lượng phim -> kiểm tra trước ở đây
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Phim "%" dài % phút, vượt quá giới hạn 6 tiếng cho một suất chiếu!', v_movie_name, v_duration;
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
        SELECT duration INTO v_duration FROM movie WHERE id = p_movie_id AND deleted_at IS NULL;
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
--   Nếu suất đang "full" mà người dùng truyền upcoming/open (vd: chỉ sửa giá vé) thì
--   GIỮ NGUYÊN "full" và chỉ ghi nhớ trạng thái muốn quay về khi có ghế trống lại.
-- - Chỉ được đặt "ended" khi suất đã bắt đầu (start_time <= now()).
-- - available_seats/status được trigger trg_showtime_init_seats (file 04) tính lại ngay khi UPDATE
--   (đổi phòng, hoặc set tay upcoming/open khi suất đã hết ghế).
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
    v_status     showtime_status_enum;
    v_new_status showtime_status_enum;
    v_before     showtime_status_enum;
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
    IF p_status = 'ended' AND p_start_time > now() THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Không thể đặt trạng thái "ended" cho suất chưa bắt đầu (giờ bắt đầu: %)!', p_start_time;
    END IF;

    v_new_status := p_status::showtime_status_enum;
    v_before     := NULL;
    IF v_status = 'full' AND p_status IN ('upcoming', 'open') THEN
        -- suất đang hết ghế: giữ "full", chỉ nhớ trạng thái sẽ quay về khi có ghế trống
        v_new_status := 'full';
        v_before     := p_status::showtime_status_enum;
    END IF;

    UPDATE showtime
    SET movie_id = p_movie_id, room_id = p_room_id,
        start_time = p_start_time, end_time = p_end_time,
        language = p_language, subtitle_type = p_subtitle_type::showtime_subtitle_type_enum,
        base_price = p_base_price, status = v_new_status,
        status_before_full = v_before,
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
    WHERE s.deleted_at IS NULL AND m.deleted_at IS NULL
      AND r.deleted_at IS NULL AND c.deleted_at IS NULL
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
      AND m.deleted_at IS NULL AND r.deleted_at IS NULL AND c.deleted_at IS NULL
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
--
-- Chạy sau file 03 (dùng hàm fn_showtime_sold_seats định nghĩa ở file 03).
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

-- (fn_showtime_sold_seats - số ghế đã bán/giữ của một suất - nằm ở file 03.)

-- =============================================================================
-- MỤC 2.2.1: TRIGGER RÀNG BUỘC NGHIỆP VỤ CHO SHOWTIME
-- -----------------------------------------------------------------------------
-- Các ràng buộc không thể dùng CHECK (phải tra bảng/dòng khác):
--  (a) Hai suất chiếu trong cùng một phòng không được chồng lịch
--      (giữa 2 suất phải cách nhau ít nhất 15 phút để dọn phòng).
--  (b) Phim phải đang hoạt động, suất chiếu không được sớm hơn ngày khởi chiếu của phim;
--      phòng chiếu / rạp phải còn tồn tại và đang hoạt động.
--  (c) Suất đã có vé còn hiệu lực thì không được đổi phim / phòng / giờ chiếu,
--      không được hủy và không được xóa mềm.
-- Thao tác DML có thể vi phạm:
--   * INSERT showtime;
--   * UPDATE các cột movie_id, room_id, start_time, end_time (đổi lịch);
--   * UPDATE status:      'cancelled' -> upcoming/open/... (mở lại suất đã hủy => lịch có thể
--                         đã bị suất khác chiếm), hoặc -> 'cancelled' khi đã có vé;
--   * UPDATE deleted_at:  xóa mềm suất đã có vé, hoặc khôi phục suất đã xóa mềm
--                         (khôi phục cũng phải kiểm tra lại trùng lịch).
-- =============================================================================
CREATE OR REPLACE FUNCTION fn_trg_showtime_validate()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_movie    RECORD;
    v_room     RECORD;
    v_conflict RECORD;
    v_sold     INT;
    v_recheck  BOOLEAN;
    c_buffer   CONSTANT INTERVAL := INTERVAL '15 minutes';
    c_tz       CONSTANT TEXT := 'Asia/Ho_Chi_Minh';
BEGIN
    -- (c) Suất đã có vé
    IF TG_OP = 'UPDATE' THEN
        v_sold := fn_showtime_sold_seats(OLD.id);
        IF v_sold > 0 THEN
            IF NEW.movie_id   IS DISTINCT FROM OLD.movie_id
               OR NEW.room_id    IS DISTINCT FROM OLD.room_id
               OR NEW.start_time IS DISTINCT FROM OLD.start_time
               OR NEW.end_time   IS DISTINCT FROM OLD.end_time THEN
                RAISE EXCEPTION 'Suất chiếu % đã có % vé còn hiệu lực, không được đổi phim/phòng/giờ chiếu!', OLD.id, v_sold;
            END IF;
            IF NEW.status = 'cancelled' AND OLD.status <> 'cancelled' THEN
                RAISE EXCEPTION 'Suất chiếu % đã có % vé còn hiệu lực, hãy hủy/hoàn vé trước khi hủy suất chiếu!', OLD.id, v_sold;
            END IF;
            IF NEW.deleted_at IS NOT NULL AND OLD.deleted_at IS NULL THEN
                RAISE EXCEPTION 'Suất chiếu % đã có % vé còn hiệu lực, không được xóa! Hãy hủy/hoàn vé trước.', OLD.id, v_sold;
            END IF;
        END IF;
    END IF;

    -- Suất đang bị xóa mềm thì không cần kiểm tra lịch / phim / phòng nữa
    IF NEW.deleted_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    -- (a), (b) chỉ cần kiểm tra khi thêm mới, khi đổi các cột liên quan,
    -- khi MỞ LẠI suất 'cancelled' hoặc KHÔI PHỤC suất đã xóa mềm.
    v_recheck := TG_OP = 'INSERT';
    IF TG_OP = 'UPDATE' THEN
        v_recheck := NEW.movie_id   IS DISTINCT FROM OLD.movie_id
                  OR NEW.room_id    IS DISTINCT FROM OLD.room_id
                  OR NEW.start_time IS DISTINCT FROM OLD.start_time
                  OR NEW.end_time   IS DISTINCT FROM OLD.end_time
                  OR (OLD.status = 'cancelled' AND NEW.status <> 'cancelled')
                  OR OLD.deleted_at IS NOT NULL;
    END IF;

    IF v_recheck THEN
        -- (b) phim
        SELECT name, release_date, is_active INTO v_movie
        FROM movie WHERE id = NEW.movie_id AND deleted_at IS NULL;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Phim có id=% không tồn tại', NEW.movie_id;
        END IF;
        IF v_movie.is_active IS NOT TRUE THEN
            RAISE EXCEPTION 'Phim "%" đang ngừng hoạt động, không thể xếp suất chiếu', v_movie.name;
        END IF;
        IF NEW.start_time < v_movie.release_date THEN
            RAISE EXCEPTION 'Giờ chiếu % sớm hơn ngày khởi chiếu % của phim "%"',
                to_char(NEW.start_time AT TIME ZONE c_tz, 'DD/MM/YYYY HH24:MI'),
                to_char(v_movie.release_date AT TIME ZONE c_tz, 'DD/MM/YYYY'), v_movie.name;
        END IF;

        -- (b) phòng chiếu & rạp (kiểm tra cả khi DML trực tiếp, không qua procedure)
        SELECT r.name AS room_name, r.deleted_at AS room_deleted, c.deleted_at AS cinema_deleted,
               c.is_active AS cinema_active INTO v_room
        FROM room r JOIN cinema c ON c.id = r.cinema_id
        WHERE r.id = NEW.room_id;
        IF NOT FOUND OR v_room.room_deleted IS NOT NULL OR v_room.cinema_deleted IS NOT NULL THEN
            RAISE EXCEPTION 'Phòng chiếu có id=% không tồn tại hoặc phòng/rạp đã bị xóa', NEW.room_id;
        END IF;
        IF v_room.cinema_active IS NOT TRUE THEN
            RAISE EXCEPTION 'Rạp của phòng chiếu "%" đang ngừng hoạt động, không thể xếp suất chiếu', v_room.room_name;
        END IF;

        -- (a) trùng lịch phòng (bỏ qua suất đã hủy / đã xóa mềm)
        IF NEW.status <> 'cancelled' THEN
            SELECT s.start_time, s.end_time, m.name AS movie_name INTO v_conflict
            FROM showtime s JOIN movie m ON m.id = s.movie_id
            WHERE s.room_id = NEW.room_id
              AND s.id IS DISTINCT FROM NEW.id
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
BEFORE INSERT OR UPDATE OF movie_id, room_id, start_time, end_time, status, deleted_at ON showtime
FOR EACH ROW EXECUTE FUNCTION fn_trg_showtime_validate();

-- =============================================================================
-- MỤC 2.2.2: TRIGGER TÍNH THUỘC TÍNH DẪN XUẤT
--   showtime.available_seats (B)  ->  showtime.status 'open'/'upcoming' <-> 'full' (A)
-- -----------------------------------------------------------------------------
-- available_seats = số ghế của phòng - số ghế đã bán/giữ.
-- Trạng thái suất chiếu được suy ra từ available_seats: hết ghế -> 'full',
-- có ghế lại -> trả về đúng trạng thái trước đó (upcoming hoặc open, lưu trong cột
-- status_before_full). Vì A phụ thuộc B nên B được tính TRƯỚC, rồi mới tính A
-- (không giả định available_seats đã có sẵn).
-- DML làm thay đổi giá trị:
--   * showtime  : INSERT, UPDATE room_id            (đổi phòng -> đổi sức chứa)
--   * booking_detail : INSERT, UPDATE status/seat/booking, DELETE (thêm/hủy/đổi ghế)
--   * booking   : UPDATE status/showtime_id/deleted_at (đơn bị hủy, hết hạn, hoàn tiền)
--                 DELETE (xóa đơn -> ON DELETE CASCADE xóa luôn vé của đơn)
--   * seat      : INSERT, DELETE, UPDATE room_id/deleted_at (đổi sức chứa của phòng)
-- =============================================================================

-- Tính A (status) từ B (available_seats): dùng chung cho trigger BEFORE (showtime)
-- và cho hàm tính lại AFTER (booking/seat) để hai nơi không bao giờ lệch quy tắc.
--   upcoming/open + hết ghế  -> full  (ghi nhớ trạng thái cũ)
--   full + có ghế            -> trạng thái ghi nhớ (mặc định open)
--   trạng thái khác full     -> không còn gì phải nhớ
CREATE OR REPLACE FUNCTION fn_derive_showtime_status(
    p_status    showtime_status_enum,
    p_before    showtime_status_enum,
    p_available INT,
    p_capacity  INT,
    OUT o_status showtime_status_enum,
    OUT o_before showtime_status_enum)
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    o_status := p_status;
    o_before := p_before;
    IF p_status IN ('upcoming', 'open') AND p_available = 0 AND p_capacity > 0 THEN
        o_status := 'full';
        o_before := p_status;
    ELSIF p_status = 'full' AND p_available > 0 THEN
        o_status := COALESCE(p_before, 'open');
    END IF;
    IF o_status <> 'full' THEN
        o_before := NULL;
    END IF;
END;
$$;

-- Tính lại cho 1 suất chiếu: bước 1 tính B (available_seats), bước 2 tính A (status)
CREATE OR REPLACE FUNCTION fn_refresh_showtime_seats(p_showtime_id UUID)
RETURNS VOID
LANGUAGE plpgsql AS $$
DECLARE
    v_room       UUID;
    v_status     showtime_status_enum;
    v_before     showtime_status_enum;
    v_capacity   INT;
    v_sold       INT;
    v_available  INT;
    v_derived    RECORD;
BEGIN
    SELECT room_id, status, status_before_full INTO v_room, v_status, v_before
    FROM showtime WHERE id = p_showtime_id;
    IF NOT FOUND THEN RETURN; END IF;

    -- Bước 1: thuộc tính cơ sở B = available_seats
    v_capacity  := COALESCE(fn_room_capacity(v_room), 0);
    v_sold      := fn_showtime_sold_seats(p_showtime_id);
    v_available := GREATEST(v_capacity - v_sold, 0);

    -- Bước 2: thuộc tính dẫn xuất A = status (chỉ đổi giữa upcoming/open <-> full)
    SELECT * INTO v_derived FROM fn_derive_showtime_status(v_status, v_before, v_available, v_capacity);

    UPDATE showtime
    SET available_seats = v_available, status = v_derived.o_status, status_before_full = v_derived.o_before
    WHERE id = p_showtime_id
      AND (available_seats IS DISTINCT FROM v_available
           OR status <> v_derived.o_status
           OR status_before_full IS DISTINCT FROM v_derived.o_before);
END;
$$;

-- Khi thêm suất / đổi phòng: gán available_seats ban đầu (B) rồi suy ra status (A)
CREATE OR REPLACE FUNCTION fn_trg_showtime_init_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_capacity INT;
    v_derived  RECORD;
BEGIN
    v_capacity := COALESCE(fn_room_capacity(NEW.room_id), 0);
    NEW.available_seats := GREATEST(
        v_capacity - CASE WHEN TG_OP = 'INSERT' THEN 0 ELSE fn_showtime_sold_seats(NEW.id) END, 0);

    SELECT * INTO v_derived
    FROM fn_derive_showtime_status(NEW.status, NEW.status_before_full, NEW.available_seats, v_capacity);
    NEW.status             := v_derived.o_status;
    NEW.status_before_full := v_derived.o_before;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_showtime_init_seats ON showtime;
CREATE TRIGGER trg_showtime_init_seats
BEFORE INSERT OR UPDATE OF room_id ON showtime
FOR EACH ROW EXECUTE FUNCTION fn_trg_showtime_init_seats();

-- Khi vé (booking_detail) thay đổi.
-- Lưu ý: khi DELETE FROM booking (ON DELETE CASCADE) các booking_detail bị xóa SAU khi
-- dòng booking đã mất, nên SELECT showtime_id bên dưới trả NULL và bước này bỏ qua.
-- Trường hợp đó do trigger trg_booking_delete_seats (ở dưới) đảm nhiệm.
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
    IF OLD.showtime_id IS DISTINCT FROM NEW.showtime_id THEN
        PERFORM fn_refresh_showtime_seats(OLD.showtime_id);
    END IF;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_booking_seats ON booking;
CREATE TRIGGER trg_booking_seats
AFTER UPDATE OF status, showtime_id, deleted_at ON booking
FOR EACH ROW EXECUTE FUNCTION fn_trg_booking_seats();

-- Khi XÓA đơn đặt vé (DELETE FROM booking): các booking_detail bị xóa theo (CASCADE) nên
-- phải tính lại ghế trống của suất. Dùng trigger mức STATEMENT với bảng chuyển tiếp
-- (OLD TABLE): nó chạy sau khi toàn bộ dòng booking và vé cascade đã bị xóa, nên
-- fn_refresh_showtime_seats luôn đếm đúng, không phụ thuộc thứ tự chạy trigger/cascade.
CREATE OR REPLACE FUNCTION fn_trg_booking_delete_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_id UUID;
BEGIN
    FOR v_id IN SELECT DISTINCT showtime_id FROM old_bookings WHERE showtime_id IS NOT NULL LOOP
        PERFORM fn_refresh_showtime_seats(v_id);
    END LOOP;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_booking_delete_seats ON booking;
CREATE TRIGGER trg_booking_delete_seats
AFTER DELETE ON booking
REFERENCING OLD TABLE AS old_bookings
FOR EACH STATEMENT EXECUTE FUNCTION fn_trg_booking_delete_seats();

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
--   * vé không ở trạng thái active/used (đã hủy, hoàn...) -> bỏ qua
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

        -- chỉ vé còn hiệu lực (active/used) mới tạo doanh thu
        IF v_row.ticket_status IS NULL OR v_row.ticket_status::TEXT NOT IN ('active', 'used') THEN
            CONTINUE;
        END IF;

        IF v_row.booking_status = 'confirmed' THEN
            v_total := v_total + COALESCE(v_row.price, 0);
        ELSIF v_row.booking_status = 'pending' AND COALESCE(p_include_pending, FALSE) THEN
            v_total := v_total + COALESCE(v_row.price, 0);
        END IF;
    END LOOP;
    CLOSE cur_tickets;

    RETURN v_total;
END;
$$;

-- -----------------------------------------------------------------------------
-- Function 2: fn_find_next_free_slot
-- Gợi ý giờ chiếu trống sớm nhất trong một phòng vào một ngày (giờ Việt Nam),
-- trong khung 08:00 - 23:59, giữ khoảng đệm 15 phút giữa các suất (kể cả với suất
-- kết thúc ngay trước 08:00 hoặc bắt đầu ngay sau 23:59 - ví dụ 00:00 hôm sau).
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
          AND end_time + c_buffer > c_from AND start_time < c_to + c_buffer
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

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

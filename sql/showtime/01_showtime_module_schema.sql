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

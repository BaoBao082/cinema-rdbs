-- BTL2 - Module 2: Movie & Format
-- Nguyen Gia Bao - 2452127
-- Muc 2.2.1 (Triggers rang buoc nghiep vu) & Muc 2.2.2 (Triggers tinh thuoc tinh dan xuat)

-- =============================================================================
-- MUC 2.2.1: TRIGGERS KIEM TRA RANG BUOC NGHIEP VU LIEN BANG
-- =============================================================================

-- Trigger 1: Kiem tra nghiep vu khi gan dinh dang chieu cho phim (movie_format)
-- DML tac dong: INSERT, UPDATE tren bang movie_format
CREATE OR REPLACE FUNCTION fn_trg_validate_movie_format()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_movie_name    VARCHAR;
    v_movie_dur     INT;
    v_movie_deleted TIMESTAMPTZ;
    v_fmt_name      VARCHAR;
    v_fmt_price     INT;
    v_fmt_active    BOOLEAN;
    v_fmt_deleted   TIMESTAMPTZ;
BEGIN
    SELECT "name", "duration", "deleted_at"
    INTO v_movie_name, v_movie_dur, v_movie_deleted
    FROM "movie"
    WHERE "id" = NEW.movie_id;

    IF NOT FOUND OR v_movie_deleted IS NOT NULL THEN
        RAISE EXCEPTION 'Phim (movie_id = %) không tồn tại hoặc đã bị xóa.', NEW.movie_id;
    END IF;

    SELECT "name", "price", "is_active", "deleted_at"
    INTO v_fmt_name, v_fmt_price, v_fmt_active, v_fmt_deleted
    FROM "format"
    WHERE "id" = NEW.format_id;

    IF NOT FOUND OR v_fmt_deleted IS NOT NULL THEN
        RAISE EXCEPTION 'Định dạng chiếu (format_id = %) không tồn tại hoặc đã bị xóa.', NEW.format_id;
    END IF;

    IF v_fmt_active IS NOT TRUE THEN
        RAISE EXCEPTION 'Định dạng "%" hiện đang ngừng áp dụng (is_active = FALSE), không thể gán cho phim "%".',
            v_fmt_name, v_movie_name;
    END IF;

    -- Phim ngan duoi 60 phut khong duoc xep vao dinh dang cao cap co phu thu >= 50.000 (IMAX, 4DX)
    IF v_fmt_price >= 50000 AND v_movie_dur < 60 THEN
        RAISE EXCEPTION 'Phim "%" có thời lượng % phút (< 60 phút), không đủ điều kiện áp dụng định dạng cao cấp "%" (phụ thu % VNĐ).',
            v_movie_name, v_movie_dur, v_fmt_name, v_fmt_price;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_movie_format ON "movie_format";
CREATE TRIGGER trg_validate_movie_format
BEFORE INSERT OR UPDATE ON "movie_format"
FOR EACH ROW
EXECUTE FUNCTION fn_trg_validate_movie_format();


-- Trigger 2: Kiem tra rang buoc giua movie va lich chieu showtime khi cap nhat phim
-- DML tac dong: UPDATE (is_active, release_date, duration) tren bang movie
CREATE OR REPLACE FUNCTION fn_trg_validate_movie_update_schedule()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_active_showtimes INT;
    v_earliest_show    TIMESTAMPTZ;
    v_has_premium_fmt  BOOLEAN;
BEGIN
    IF NEW.is_active = FALSE AND OLD.is_active = TRUE THEN
        SELECT COUNT(*)
        INTO v_active_showtimes
        FROM "showtime"
        WHERE "movie_id" = NEW.id
          AND "deleted_at" IS NULL
          AND "status" IN ('open', 'upcoming')
          AND "start_time" > now();

        IF v_active_showtimes > 0 THEN
            RAISE EXCEPTION 'Không thể ẩn phim "%" vì còn % suất chiếu sắp tới đang mở bán.',
                NEW.name, v_active_showtimes;
        END IF;
    END IF;

    IF NEW.release_date IS DISTINCT FROM OLD.release_date THEN
        SELECT MIN("start_time")
        INTO v_earliest_show
        FROM "showtime"
        WHERE "movie_id" = NEW.id
          AND "deleted_at" IS NULL
          AND "status" IN ('open', 'upcoming');

        IF v_earliest_show IS NOT NULL AND NEW.release_date > v_earliest_show THEN
            RAISE EXCEPTION 'Ngày khởi chiếu mới (%) không thể muộn hơn suất chiếu đã lên lịch sớm nhất (%).',
                NEW.release_date, v_earliest_show;
        END IF;
    END IF;

    IF NEW.duration < 60 AND OLD.duration >= 60 THEN
        SELECT EXISTS (
            SELECT 1
            FROM "movie_format" mf
            JOIN "format" f ON f."id" = mf."format_id"
            WHERE mf."movie_id" = NEW.id
              AND f."deleted_at" IS NULL
              AND f."is_active" = TRUE
              AND f."price" >= 50000
        ) INTO v_has_premium_fmt;

        IF v_has_premium_fmt THEN
            RAISE EXCEPTION 'Không thể giảm thời lượng phim "%" xuống dưới 60 phút vì phim đang hỗ trợ định dạng cao cấp (phụ thu >= 50.000 VNĐ).',
                NEW.name;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_movie_update_schedule ON "movie";
CREATE TRIGGER trg_validate_movie_update_schedule
BEFORE UPDATE OF "is_active", "release_date", "duration" ON "movie"
FOR EACH ROW
EXECUTE FUNCTION fn_trg_validate_movie_update_schedule();


-- =============================================================================
-- MUC 2.2.2: TRIGGERS TINH THUOC TINH DAN XUAT (TINH B TRUOC ROI MOI TINH A)
-- + Thuoc tinh B1: movie.total_formats        = COUNT(format active trong movie_format)
-- + Thuoc tinh B2: movie.max_format_surcharge = MAX(format.price cua cac format active)
-- + Thuoc tinh A : movie.movie_tier (tinh tu B1 va B2):
--     'blockbuster' neu total_formats >= 3 hoac max_format_surcharge >= 50000
--     'featured'    neu total_formats >= 2 hoac max_format_surcharge >= 30000
--     'standard'    truong hop con lai
-- DML tac dong:
--   - INSERT, UPDATE, DELETE tren bang movie_format
--   - UPDATE (price, is_active, deleted_at) tren bang format
-- =============================================================================

CREATE OR REPLACE FUNCTION fn_helper_recalc_movie_format_stats(
    p_movie_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_total_formats INT;
    v_max_surcharge INT;
    v_movie_tier    VARCHAR(20);
BEGIN
    -- Buoc 1: Tinh 2 thuoc tinh dan xuat co so B1 va B2 truoc
    SELECT
        COUNT(f."id")::INT,
        COALESCE(MAX(f."price"), 0)::INT
    INTO v_total_formats, v_max_surcharge
    FROM "movie_format" mf
    JOIN "format" f ON f."id" = mf."format_id"
    WHERE mf."movie_id" = p_movie_id
      AND f."is_active" = TRUE
      AND f."deleted_at" IS NULL;

    -- Buoc 2: Tinh thuoc tinh dan xuat cap 2 (A = movie_tier) tu B1 va B2
    IF v_total_formats >= 3 OR v_max_surcharge >= 50000 THEN
        v_movie_tier := 'blockbuster';
    ELSIF v_total_formats >= 2 OR v_max_surcharge >= 30000 THEN
        v_movie_tier := 'featured';
    ELSE
        v_movie_tier := 'standard';
    END IF;

    UPDATE "movie"
    SET "total_formats"        = v_total_formats,
        "max_format_surcharge" = v_max_surcharge,
        "movie_tier"           = v_movie_tier,
        "updated_at"           = now()
    WHERE "id" = p_movie_id;
END;
$$;


CREATE OR REPLACE FUNCTION fn_trg_sync_movie_stats_from_movie_format()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        PERFORM fn_helper_recalc_movie_format_stats(OLD.movie_id);
        RETURN OLD;
    END IF;

    PERFORM fn_helper_recalc_movie_format_stats(NEW.movie_id);

    IF TG_OP = 'UPDATE' AND OLD.movie_id <> NEW.movie_id THEN
        PERFORM fn_helper_recalc_movie_format_stats(OLD.movie_id);
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_movie_stats_from_movie_format ON "movie_format";
CREATE TRIGGER trg_sync_movie_stats_from_movie_format
AFTER INSERT OR UPDATE OR DELETE ON "movie_format"
FOR EACH ROW
EXECUTE FUNCTION fn_trg_sync_movie_stats_from_movie_format();


CREATE OR REPLACE FUNCTION fn_trg_sync_movie_stats_from_format()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_movie_rec RECORD;
BEGIN
    FOR v_movie_rec IN
        SELECT DISTINCT "movie_id"
        FROM "movie_format"
        WHERE "format_id" = NEW.id
    LOOP
        PERFORM fn_helper_recalc_movie_format_stats(v_movie_rec.movie_id);
    END LOOP;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_movie_stats_from_format ON "format";
CREATE TRIGGER trg_sync_movie_stats_from_format
AFTER UPDATE OF "price", "is_active", "deleted_at" ON "format"
FOR EACH ROW
EXECUTE FUNCTION fn_trg_sync_movie_stats_from_format();

-- Dong bo gia tri dan xuat cho cac ban ghi phim da co san trong DB
DO $$
DECLARE
    v_m RECORD;
BEGIN
    FOR v_m IN SELECT "id" FROM "movie" WHERE "deleted_at" IS NULL LOOP
        PERFORM fn_helper_recalc_movie_format_stats(v_m.id);
    END LOOP;
END;
$$;

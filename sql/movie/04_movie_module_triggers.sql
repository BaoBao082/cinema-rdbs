-- =============================================================================
-- BTL2 - MODULE 2: MOVIE & FORMAT (Nguyen Gia Bao - 2452127)
-- FILE: 04_movie_module_triggers.sql
-- MUC 2.2.1 (Triggers rang buoc nghiep vu lien bang)
-- MUC 2.2.2 (Triggers tinh thuoc tinh dan xuat: B1, B2 -> A & is_now_showing)
-- =============================================================================

SET client_encoding = 'UTF8';

-- =============================================================================
-- MUC 2.2.1: TRIGGERS KIEM TRA RANG BUOC NGHIEP VU LIEN BANG
-- =============================================================================

-- Trigger 1: Kiem tra nghiep vu khi gan dinh dang chieu cho phim (movie_format)
-- DML tac dong: INSERT, UPDATE tren bang public.movie_format
CREATE OR REPLACE FUNCTION public.fn_trg_validate_movie_format()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_movie_title   VARCHAR;
    v_movie_dur     INT;
    v_movie_deleted TIMESTAMPTZ;
    v_fmt_name      VARCHAR;
    v_fmt_surcharge NUMERIC(12, 2);
    v_fmt_active    BOOLEAN;
    v_fmt_deleted   TIMESTAMPTZ;
BEGIN
    SELECT title, duration_minutes, deleted_at
    INTO v_movie_title, v_movie_dur, v_movie_deleted
    FROM public.movie
    WHERE id = NEW.movie_id;

    IF NOT FOUND OR v_movie_deleted IS NOT NULL THEN
        RAISE EXCEPTION 'Phim (movie_id = %) không tồn tại hoặc đã bị xóa.', NEW.movie_id;
    END IF;

    SELECT format_name, surcharge, is_active, deleted_at
    INTO v_fmt_name, v_fmt_surcharge, v_fmt_active, v_fmt_deleted
    FROM public.format
    WHERE id = NEW.format_id;

    IF NOT FOUND OR v_fmt_deleted IS NOT NULL THEN
        RAISE EXCEPTION 'Định dạng chiếu (format_id = %) không tồn tại hoặc đã bị xóa.', NEW.format_id;
    END IF;

    IF v_fmt_active IS NOT TRUE THEN
        RAISE EXCEPTION 'Định dạng "%" hiện đang ngừng áp dụng (is_active = FALSE), không thể gán cho phim "%".',
            v_fmt_name, v_movie_title;
    END IF;

    -- Phim ngan duoi 60 phut khong duoc ap dung dinh dang cao cap co phu thu >= 50.000
    IF v_fmt_surcharge >= 50000 AND v_movie_dur < 60 THEN
        RAISE EXCEPTION 'Phim "%" có thời lượng % phút (< 60 phút), không đủ điều kiện áp dụng định dạng cao cấp "%" (phụ thu % VNĐ).',
            v_movie_title, v_movie_dur, v_fmt_name, v_fmt_surcharge;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_movie_format ON public.movie_format;
CREATE TRIGGER trg_validate_movie_format
BEFORE INSERT OR UPDATE ON public.movie_format
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_validate_movie_format();


-- Trigger 2 (BO SUNG THEO FEEDBACK): Chan nang phu thu >= 50.000 hoac bat lai
-- dinh dang cao cap neu dinh dang do dang gan voi phim ngan < 60 phut.
-- DML tac dong: UPDATE (surcharge, is_active) tren bang public.format
CREATE OR REPLACE FUNCTION public.fn_trg_validate_format_update()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_short_movie RECORD;
BEGIN
    IF NEW.deleted_at IS NULL
       AND NEW.is_active IS TRUE
       AND NEW.surcharge >= 50000
       AND (OLD.surcharge < 50000 OR OLD.is_active IS NOT TRUE)
    THEN
        SELECT m.title, m.duration_minutes
        INTO v_short_movie
        FROM public.movie_format mf
        JOIN public.movie m ON m.id = mf.movie_id
        WHERE mf.format_id = NEW.id
          AND m.deleted_at IS NULL
          AND m.duration_minutes < 60
        LIMIT 1;

        IF FOUND THEN
            RAISE EXCEPTION 'Không thể cập nhật định dạng "%" lên phụ thu % VNĐ (hoặc kích hoạt lại) vì đang gắn với phim ngắn "%" (% phút < 60 phút).',
                NEW.format_name, NEW.surcharge, v_short_movie.title, v_short_movie.duration_minutes;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_format_update ON public.format;
CREATE TRIGGER trg_validate_format_update
BEFORE UPDATE OF surcharge, is_active ON public.format
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_validate_format_update();


-- Trigger 3: Kiem tra rang buoc giua movie voi movie_format va showtime khi cap nhat phim
-- DML tac dong: UPDATE (status, release_date, end_date, duration_minutes) tren bang public.movie
CREATE OR REPLACE FUNCTION public.fn_trg_validate_movie_update_schedule()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_active_showtimes INT := 0;
    v_earliest_date    DATE;
    v_latest_date      DATE;
    v_has_premium_fmt  BOOLEAN;
BEGIN
    -- 1. Chan giam thoi luong xuong < 60 phut neu phim dang ho tro dinh dang >= 50.000
    IF NEW.duration_minutes < 60 AND OLD.duration_minutes >= 60 THEN
        SELECT EXISTS (
            SELECT 1
            FROM public.movie_format mf
            JOIN public.format f ON f.id = mf.format_id
            WHERE mf.movie_id = NEW.id
              AND f.deleted_at IS NULL
              AND f.is_active IS TRUE
              AND f.surcharge >= 50000
        ) INTO v_has_premium_fmt;

        IF v_has_premium_fmt IS TRUE THEN
            RAISE EXCEPTION 'Không thể giảm thời lượng phim "%" xuống dưới 60 phút vì phim đang hỗ trợ định dạng cao cấp (phụ thu >= 50.000 VNĐ).',
                NEW.title;
        END IF;
    END IF;

    -- 2. Kiem tra lien ket voi bang showtime (neu da ton tai trong DB)
    IF to_regclass('public.showtime') IS NOT NULL THEN
        IF NEW.status IN ('inactive', 'ended') AND OLD.status IS DISTINCT FROM NEW.status THEN
            EXECUTE
                'SELECT COUNT(*)
                 FROM public.showtime
                 WHERE movie_id = $1
                   AND deleted_at IS NULL
                   AND status::TEXT IN (''open'', ''upcoming'', ''full'')
                   AND start_time > now()'
            INTO v_active_showtimes
            USING NEW.id;

            IF v_active_showtimes > 0 THEN
                RAISE EXCEPTION 'Không thể chuyển phim "%" sang trạng thái "%" vì còn % suất chiếu sắp tới đang mở bán/đầy vé.',
                    NEW.title, NEW.status, v_active_showtimes;
            END IF;
        END IF;

        IF NEW.release_date IS DISTINCT FROM OLD.release_date
           OR NEW.end_date IS DISTINCT FROM OLD.end_date
        THEN
            EXECUTE
                'SELECT
                    MIN((start_time AT TIME ZONE ''Asia/Ho_Chi_Minh'')::DATE),
                    MAX((start_time AT TIME ZONE ''Asia/Ho_Chi_Minh'')::DATE)
                 FROM public.showtime
                 WHERE movie_id = $1
                   AND deleted_at IS NULL
                   AND status::TEXT IN (''open'', ''upcoming'', ''full'')'
            INTO v_earliest_date, v_latest_date
            USING NEW.id;

            IF v_earliest_date IS NOT NULL AND NEW.release_date > v_earliest_date THEN
                RAISE EXCEPTION 'Ngày khởi chiếu mới (%) không thể muộn hơn ngày của suất chiếu đã lên lịch sớm nhất (%).',
                    NEW.release_date, v_earliest_date;
            END IF;

            IF v_latest_date IS NOT NULL AND NEW.end_date IS NOT NULL AND NEW.end_date < v_latest_date THEN
                RAISE EXCEPTION 'Ngày kết thúc chiếu mới (%) không thể sớm hơn ngày của suất chiếu đã lên lịch muộn nhất (%).',
                    NEW.end_date, v_latest_date;
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_movie_update_schedule ON public.movie;
CREATE TRIGGER trg_validate_movie_update_schedule
BEFORE UPDATE OF status, release_date, end_date, duration_minutes ON public.movie
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_validate_movie_update_schedule();


-- =============================================================================
-- MUC 2.2.2: TRIGGERS TINH THUOC TINH DAN XUAT (CHUOI B -> A VA is_now_showing)
-- + Thuoc tinh dan xuat EERD: movie.is_now_showing
-- + Thuoc tinh B1: movie.total_formats        = COUNT(format active trong movie_format)
-- + Thuoc tinh B2: movie.max_format_surcharge = MAX(format.surcharge cua cac format active)
-- + Thuoc tinh A : movie.movie_tier (tinh tu B1 va B2):
--     'blockbuster' neu total_formats >= 3 hoac max_format_surcharge >= 50000
--     'featured'    neu total_formats >= 2 hoac max_format_surcharge >= 30000
--     'standard'    truong hop con lai
-- =============================================================================

CREATE OR REPLACE FUNCTION public.fn_trg_sync_movie_is_now_showing()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_today DATE := (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE;
BEGIN
    NEW.is_now_showing := (
        NEW.deleted_at IS NULL
        AND NEW.status = 'now_showing'
        AND NEW.release_date <= v_today
        AND (NEW.end_date IS NULL OR NEW.end_date >= v_today)
    );
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_movie_is_now_showing ON public.movie;
CREATE TRIGGER trg_sync_movie_is_now_showing
BEFORE INSERT OR UPDATE OF status, release_date, end_date, deleted_at ON public.movie
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_sync_movie_is_now_showing();


CREATE OR REPLACE FUNCTION public.fn_helper_recalc_movie_format_stats(
    p_movie_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_total_formats INT;
    v_max_surcharge NUMERIC(12, 2);
    v_movie_tier    VARCHAR(20);
BEGIN
    -- Buoc 1: Tinh 2 thuoc tinh dan xuat co so B1 va B2 truoc
    SELECT
        COUNT(f.id)::INT,
        COALESCE(MAX(f.surcharge), 0.00)::NUMERIC(12, 2)
    INTO v_total_formats, v_max_surcharge
    FROM public.movie_format mf
    JOIN public.format f ON f.id = mf.format_id
    WHERE mf.movie_id = p_movie_id
      AND f.is_active IS TRUE
      AND f.deleted_at IS NULL;

    -- Buoc 2: Tinh thuoc tinh dan xuat cap 2 (A = movie_tier) tu B1 va B2
    IF v_total_formats >= 3 OR v_max_surcharge >= 50000 THEN
        v_movie_tier := 'blockbuster';
    ELSIF v_total_formats >= 2 OR v_max_surcharge >= 30000 THEN
        v_movie_tier := 'featured';
    ELSE
        v_movie_tier := 'standard';
    END IF;

    UPDATE public.movie
    SET total_formats        = v_total_formats,
        max_format_surcharge = v_max_surcharge,
        movie_tier           = v_movie_tier,
        updated_at           = now()
    WHERE id = p_movie_id;
END;
$$;


CREATE OR REPLACE FUNCTION public.fn_trg_sync_movie_stats_from_movie_format()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        PERFORM public.fn_helper_recalc_movie_format_stats(OLD.movie_id);
        RETURN OLD;
    END IF;

    PERFORM public.fn_helper_recalc_movie_format_stats(NEW.movie_id);

    IF TG_OP = 'UPDATE' AND OLD.movie_id IS DISTINCT FROM NEW.movie_id THEN
        PERFORM public.fn_helper_recalc_movie_format_stats(OLD.movie_id);
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_movie_stats_from_movie_format ON public.movie_format;
CREATE TRIGGER trg_sync_movie_stats_from_movie_format
AFTER INSERT OR UPDATE OR DELETE ON public.movie_format
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_sync_movie_stats_from_movie_format();


CREATE OR REPLACE FUNCTION public.fn_trg_sync_movie_stats_from_format()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_movie_rec RECORD;
BEGIN
    FOR v_movie_rec IN
        SELECT DISTINCT movie_id
        FROM public.movie_format
        WHERE format_id = NEW.id
    LOOP
        PERFORM public.fn_helper_recalc_movie_format_stats(v_movie_rec.movie_id);
    END LOOP;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_movie_stats_from_format ON public.format;
CREATE TRIGGER trg_sync_movie_stats_from_format
AFTER UPDATE OF surcharge, is_active, deleted_at ON public.format
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_sync_movie_stats_from_format();

-- Dong bo gia tri dan xuat cho cac ban ghi phim da co san trong DB
DO $$
DECLARE
    v_m RECORD;
BEGIN
    UPDATE public.movie SET status = status WHERE deleted_at IS NULL;
    FOR v_m IN SELECT id FROM public.movie WHERE deleted_at IS NULL LOOP
        PERFORM public.fn_helper_recalc_movie_format_stats(v_m.id);
    END LOOP;
END;
$$;

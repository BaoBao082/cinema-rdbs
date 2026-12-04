-- =============================================================================
-- BTL2 - MODULE 2: MOVIE & FORMAT (Nguyen Gia Bao - 2452127)
-- FILE: 03_movie_module_procedures.sql
-- MUC 2.1 (CRUD cho bang public.movie) & MUC 2.3 (2 Stored Procedures truy van)
-- =============================================================================

SET client_encoding = 'UTF8';

-- =============================================================================
-- MUC 2.1: STORED PROCEDURES INSERT / UPDATE / DELETE CHO BANG public.movie
-- =============================================================================

DROP PROCEDURE IF EXISTS public.sp_insert_movie;
CREATE OR REPLACE PROCEDURE public.sp_insert_movie(
    p_title             VARCHAR,
    p_description       TEXT,
    p_duration_minutes  INT,
    p_age_rating        VARCHAR,
    p_release_date      DATE,
    p_end_date          DATE    DEFAULT NULL,
    p_status            VARCHAR DEFAULT 'coming_soon',
    p_original_language VARCHAR DEFAULT 'vi',
    p_director          VARCHAR DEFAULT NULL,
    p_poster_url        VARCHAR DEFAULT NULL,
    p_trailer_url       VARCHAR DEFAULT NULL,
    p_genres            TEXT[]  DEFAULT NULL,
    p_actors            TEXT[]  DEFAULT NULL,
    p_format_ids        UUID[]  DEFAULT NULL,
    INOUT p_new_id      UUID    DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_clean_title VARCHAR;
    v_status      VARCHAR;
    v_item        TEXT;
    v_fmt_id      UUID;
    v_fmt_active  BOOLEAN;
BEGIN
    IF p_title IS NULL OR char_length(trim(p_title)) < 2 THEN
        RAISE EXCEPTION 'Tên phim không được để trống và phải có ít nhất 2 ký tự.';
    END IF;
    v_clean_title := trim(p_title);

    IF p_description IS NULL OR char_length(trim(p_description)) < 10 THEN
        RAISE EXCEPTION 'Mô tả phim không được để trống và phải có ít nhất 10 ký tự.';
    END IF;

    IF p_duration_minutes IS NULL OR p_duration_minutes < 15 OR p_duration_minutes > 480 THEN
        RAISE EXCEPTION 'Thời lượng phim (%) không hợp lệ. Phim chiếu rạp phải từ 15 đến 480 phút.',
            COALESCE(p_duration_minutes::TEXT, 'NULL');
    END IF;

    IF p_age_rating IS NULL OR upper(trim(p_age_rating)) NOT IN ('P', 'K', 'C13', 'C16', 'C18', 'T13', 'T16', 'T18') THEN
        RAISE EXCEPTION 'Nhãn phân loại độ tuổi "%" không hợp lệ. Chỉ chấp nhận: P, K, C13, C16, C18, T13, T16, T18.',
            COALESCE(p_age_rating, 'NULL');
    END IF;

    IF p_original_language IS NULL OR char_length(trim(p_original_language)) < 2 THEN
        RAISE EXCEPTION 'Ngôn ngữ gốc (original_language) phải có ít nhất 2 ký tự.';
    END IF;

    v_status := lower(trim(COALESCE(p_status, 'coming_soon')));
    IF v_status NOT IN ('coming_soon', 'now_showing', 'ended', 'inactive') THEN
        RAISE EXCEPTION 'Trạng thái phim "%" không hợp lệ (chỉ nhận coming_soon, now_showing, ended, inactive).', v_status;
    END IF;

    IF p_release_date IS NULL OR p_release_date < DATE '1900-01-01' THEN
        RAISE EXCEPTION 'Ngày khởi chiếu (release_date) không được để trống và phải từ năm 1900 trở đi.';
    END IF;

    IF p_end_date IS NOT NULL AND p_end_date < p_release_date THEN
        RAISE EXCEPTION 'Ngày kết thúc chiếu (%) phải lớn hơn hoặc bằng ngày khởi chiếu (%).', p_end_date, p_release_date;
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.movie
        WHERE lower(trim(title)) = lower(v_clean_title)
          AND EXTRACT(YEAR FROM release_date) = EXTRACT(YEAR FROM p_release_date)
          AND deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'Phim "%" phát hành năm % đã tồn tại trong hệ thống.',
            v_clean_title, EXTRACT(YEAR FROM p_release_date)::INT;
    END IF;

    IF p_trailer_url IS NOT NULL AND trim(p_trailer_url) <> '' THEN
        IF NOT (trim(p_trailer_url) ~* '^https?://') THEN
            RAISE EXCEPTION 'Đường dẫn trailer "%" không hợp lệ (cần bắt đầu bằng http:// hoặc https://).', p_trailer_url;
        END IF;
    END IF;

    IF p_poster_url IS NOT NULL AND trim(p_poster_url) <> '' THEN
        IF NOT (trim(p_poster_url) ~* '^(https?://|/)') THEN
            RAISE EXCEPTION 'Đường dẫn poster "%" không hợp lệ (cần bắt đầu bằng http://, https:// hoặc /).', p_poster_url;
        END IF;
    END IF;

    p_new_id := public.uuid_generate_v4();
    INSERT INTO public.movie (
        id, title, description, duration_minutes, age_rating, original_language,
        director, poster_url, trailer_url, status, release_date, end_date,
        created_at, updated_at
    )
    VALUES (
        p_new_id,
        v_clean_title,
        trim(p_description),
        p_duration_minutes,
        upper(trim(p_age_rating)),
        trim(p_original_language),
        NULLIF(trim(COALESCE(p_director, '')), ''),
        NULLIF(trim(COALESCE(p_poster_url, '')), ''),
        NULLIF(trim(COALESCE(p_trailer_url, '')), ''),
        v_status::public.movie_status_enum,
        p_release_date,
        p_end_date,
        now(),
        now()
    );

    -- Chen the loai da tri (movie_genre)
    IF p_genres IS NOT NULL AND array_length(p_genres, 1) > 0 THEN
        FOREACH v_item IN ARRAY p_genres LOOP
            IF v_item IS NOT NULL AND char_length(trim(v_item)) >= 2 THEN
                INSERT INTO public.movie_genre (movie_id, genre)
                VALUES (p_new_id, trim(v_item))
                ON CONFLICT (movie_id, genre) DO NOTHING;
            END IF;
        END LOOP;
    END IF;

    -- Chen dien vien da tri (movie_actor)
    IF p_actors IS NOT NULL AND array_length(p_actors, 1) > 0 THEN
        FOREACH v_item IN ARRAY p_actors LOOP
            IF v_item IS NOT NULL AND char_length(trim(v_item)) >= 2 THEN
                INSERT INTO public.movie_actor (movie_id, actor)
                VALUES (p_new_id, trim(v_item))
                ON CONFLICT (movie_id, actor) DO NOTHING;
            END IF;
        END LOOP;
    END IF;

    -- Gan dinh dang chieu (movie_format)
    IF p_format_ids IS NOT NULL AND array_length(p_format_ids, 1) > 0 THEN
        FOREACH v_fmt_id IN ARRAY p_format_ids LOOP
            SELECT is_active INTO v_fmt_active
            FROM public.format
            WHERE id = v_fmt_id AND deleted_at IS NULL;

            IF NOT FOUND THEN
                RAISE EXCEPTION 'Không tìm thấy định dạng chiếu có id = %.', v_fmt_id;
            END IF;

            IF v_fmt_active IS NOT TRUE THEN
                RAISE EXCEPTION 'Định dạng chiếu id = % hiện đã ngừng áp dụng, không thể gán cho phim.', v_fmt_id;
            END IF;

            INSERT INTO public.movie_format (movie_id, format_id)
            VALUES (p_new_id, v_fmt_id)
            ON CONFLICT (movie_id, format_id) DO NOTHING;
        END LOOP;
    END IF;
END;
$$;


-- Quy uoc cap nhat/xoa trang truong tuy chon trong sp_update_movie:
--   + Truyen NULL : giu nguyen gia tri hien tai
--   + Truyen ''   : xoa trang ve NULL (director, poster_url, trailer_url)
--   + p_clear_end_date = TRUE : xoa end_date ve NULL
DROP PROCEDURE IF EXISTS public.sp_update_movie;
CREATE OR REPLACE PROCEDURE public.sp_update_movie(
    p_movie_id          UUID,
    p_title             VARCHAR DEFAULT NULL,
    p_description       TEXT    DEFAULT NULL,
    p_duration_minutes  INT     DEFAULT NULL,
    p_age_rating        VARCHAR DEFAULT NULL,
    p_release_date      DATE    DEFAULT NULL,
    p_end_date          DATE    DEFAULT NULL,
    p_clear_end_date    BOOLEAN DEFAULT FALSE,
    p_status            VARCHAR DEFAULT NULL,
    p_original_language VARCHAR DEFAULT NULL,
    p_director          VARCHAR DEFAULT NULL,
    p_poster_url        VARCHAR DEFAULT NULL,
    p_trailer_url       VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_movie   RECORD;
    v_final_title VARCHAR;
    v_final_rel   DATE;
    v_final_end   DATE;
    v_status      VARCHAR;
BEGIN
    IF p_movie_id IS NULL THEN
        RAISE EXCEPTION 'Mã phim (p_movie_id) không được để trống.';
    END IF;

    SELECT id, title, release_date, end_date, deleted_at
    INTO v_old_movie
    FROM public.movie
    WHERE id = p_movie_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy phim có id = %.', p_movie_id;
    END IF;

    IF v_old_movie.deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'Phim "%" đã bị xóa trước đó, không thể cập nhật.', v_old_movie.title;
    END IF;

    IF p_title IS NOT NULL AND char_length(trim(p_title)) < 2 THEN
        RAISE EXCEPTION 'Tên phim phải có ít nhất 2 ký tự.';
    END IF;

    IF p_description IS NOT NULL AND char_length(trim(p_description)) < 10 THEN
        RAISE EXCEPTION 'Mô tả phim phải có ít nhất 10 ký tự.';
    END IF;

    IF p_duration_minutes IS NOT NULL AND (p_duration_minutes < 15 OR p_duration_minutes > 480) THEN
        RAISE EXCEPTION 'Thời lượng phim (%) không hợp lệ. Phải từ 15 đến 480 phút.', p_duration_minutes;
    END IF;

    IF p_age_rating IS NOT NULL AND upper(trim(p_age_rating)) NOT IN ('P', 'K', 'C13', 'C16', 'C18', 'T13', 'T16', 'T18') THEN
        RAISE EXCEPTION 'Nhãn phân loại độ tuổi "%" không hợp lệ.', p_age_rating;
    END IF;

    IF p_original_language IS NOT NULL AND char_length(trim(p_original_language)) < 2 THEN
        RAISE EXCEPTION 'Ngôn ngữ gốc phải có ít nhất 2 ký tự.';
    END IF;

    IF p_status IS NOT NULL THEN
        v_status := lower(trim(p_status));
        IF v_status NOT IN ('coming_soon', 'now_showing', 'ended', 'inactive') THEN
            RAISE EXCEPTION 'Trạng thái phim "%" không hợp lệ.', p_status;
        END IF;
    END IF;

    IF p_release_date IS NOT NULL AND p_release_date < DATE '1900-01-01' THEN
        RAISE EXCEPTION 'Ngày khởi chiếu phải từ năm 1900 trở đi.';
    END IF;

    v_final_title := COALESCE(trim(p_title), v_old_movie.title);
    v_final_rel   := COALESCE(p_release_date, v_old_movie.release_date);
    v_final_end   := CASE
                        WHEN p_clear_end_date IS TRUE THEN NULL
                        ELSE COALESCE(p_end_date, v_old_movie.end_date)
                     END;

    IF v_final_end IS NOT NULL AND v_final_end < v_final_rel THEN
        RAISE EXCEPTION 'Ngày kết thúc chiếu (%) phải lớn hơn hoặc bằng ngày khởi chiếu (%).', v_final_end, v_final_rel;
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.movie
        WHERE lower(trim(title)) = lower(v_final_title)
          AND EXTRACT(YEAR FROM release_date) = EXTRACT(YEAR FROM v_final_rel)
          AND id <> p_movie_id
          AND deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'Đã tồn tại phim khác mang tên "%" phát hành trong năm %.',
            v_final_title, EXTRACT(YEAR FROM v_final_rel)::INT;
    END IF;

    IF p_trailer_url IS NOT NULL AND trim(p_trailer_url) <> '' AND NOT (trim(p_trailer_url) ~* '^https?://') THEN
        RAISE EXCEPTION 'Đường dẫn trailer "%" không hợp lệ.', p_trailer_url;
    END IF;

    IF p_poster_url IS NOT NULL AND trim(p_poster_url) <> '' AND NOT (trim(p_poster_url) ~* '^(https?://|/)') THEN
        RAISE EXCEPTION 'Đường dẫn poster "%" không hợp lệ.', p_poster_url;
    END IF;

    UPDATE public.movie
    SET title             = v_final_title,
        description       = COALESCE(trim(p_description), description),
        duration_minutes  = COALESCE(p_duration_minutes, duration_minutes),
        age_rating        = COALESCE(upper(trim(p_age_rating)), age_rating),
        original_language = COALESCE(trim(p_original_language), original_language),
        status            = COALESCE(v_status::public.movie_status_enum, status),
        release_date      = v_final_rel,
        end_date          = v_final_end,
        director          = CASE
                                WHEN p_director IS NULL THEN director
                                WHEN trim(p_director) = '' THEN NULL
                                ELSE trim(p_director)
                            END,
        poster_url        = CASE
                                WHEN p_poster_url IS NULL THEN poster_url
                                WHEN trim(p_poster_url) = '' THEN NULL
                                ELSE trim(p_poster_url)
                            END,
        trailer_url       = CASE
                                WHEN p_trailer_url IS NULL THEN trailer_url
                                WHEN trim(p_trailer_url) = '' THEN NULL
                                ELSE trim(p_trailer_url)
                            END,
        updated_at        = now()
    WHERE id = p_movie_id;
END;
$$;


-- Quy tac xoa phim (sp_delete_movie):
-- - KHONG CHO XOA: Khi phim dang co suat chieu o trang thai 'open', 'upcoming' hoac 'full'
--   (tranh huy ngang lich chieu dang mo ban / da ban het ve va gay loi don dat ve cua khach).
-- - XOA MEM (Soft Delete): Khi phim da tung co lich su suat chieu trong bang showtime
--   (bao toan toan ven tham chieu khoa ngoai va lich su doanh thu ban ve).
-- - XOA CUNG (Hard Delete): Khi phim chua tung duoc xep bat ky suat chieu nao
--   (don dep du lieu nhap nham, ON DELETE CASCADE tu don movie_format, movie_genre, movie_actor, movie_image).
DROP PROCEDURE IF EXISTS public.sp_delete_movie;
CREATE OR REPLACE PROCEDURE public.sp_delete_movie(
    p_movie_id UUID
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_movie_title      VARCHAR;
    v_deleted_at       TIMESTAMPTZ;
    v_active_showtimes INT := 0;
    v_total_showtimes  INT := 0;
BEGIN
    IF p_movie_id IS NULL THEN
        RAISE EXCEPTION 'Mã phim cần xóa không được để trống.';
    END IF;

    SELECT title, deleted_at
    INTO v_movie_title, v_deleted_at
    FROM public.movie
    WHERE id = p_movie_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy phim có id = %.', p_movie_id;
    END IF;

    IF v_deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'Phim "%" đã được xóa trước đó.', v_movie_title;
    END IF;

    IF to_regclass('public.showtime') IS NOT NULL THEN
        EXECUTE
            'SELECT COUNT(*)
             FROM public.showtime
             WHERE movie_id = $1
               AND deleted_at IS NULL
               AND status::TEXT IN (''open'', ''upcoming'', ''full'')'
        INTO v_active_showtimes
        USING p_movie_id;

        IF v_active_showtimes > 0 THEN
            RAISE EXCEPTION 'Không thể xóa phim "%" vì hiện còn % suất chiếu đang mở bán, sắp chiếu hoặc đã đầy vé (open/upcoming/full).',
                v_movie_title, v_active_showtimes;
        END IF;

        EXECUTE 'SELECT COUNT(*) FROM public.showtime WHERE movie_id = $1'
        INTO v_total_showtimes
        USING p_movie_id;
    END IF;

    IF v_total_showtimes > 0 THEN
        UPDATE public.movie
        SET status     = 'inactive',
            deleted_at = now(),
            updated_at = now()
        WHERE id = p_movie_id;
    ELSE
        DELETE FROM public.movie WHERE id = p_movie_id;
    END IF;
END;
$$;


-- =============================================================================
-- MUC 2.3: 2 STORED PROCEDURES TRUY VAN HIEN THI DU LIEU
-- =============================================================================

-- SP 1: Join nhieu bang (movie, movie_format, format, movie_genre) + WHERE + ORDER BY
-- Loc dung f.is_active = TRUE va khong lam bien LEFT JOIN thanh INNER JOIN
DROP PROCEDURE IF EXISTS public.sp_get_movies_with_formats;
CREATE OR REPLACE PROCEDURE public.sp_get_movies_with_formats(
    p_keyword     VARCHAR DEFAULT NULL,
    p_age_rating  VARCHAR DEFAULT NULL,
    p_format_name VARCHAR DEFAULT NULL,
    p_status      VARCHAR DEFAULT NULL,
    p_sort_by     VARCHAR DEFAULT 'release_desc',
    INOUT p_refcursor REFCURSOR DEFAULT 'cur_movies_formats'
)
LANGUAGE plpgsql
AS $$
BEGIN
    OPEN p_refcursor FOR
        SELECT
            m.id                   AS movie_id,
            m.title                AS movie_title,
            m.duration_minutes,
            m.age_rating,
            m.original_language,
            m.director,
            m.status::TEXT         AS status,
            m.release_date,
            m.end_date,
            m.is_now_showing,
            m.total_formats,
            m.max_format_surcharge,
            m.movie_tier,
            COALESCE(g.genre_list, 'Chưa phân loại') AS genres,
            f.id                   AS format_id,
            f.format_name          AS format_name,
            f.surcharge            AS format_surcharge
        FROM public.movie m
        LEFT JOIN (
            SELECT movie_id, STRING_AGG(genre, ', ' ORDER BY genre) AS genre_list
            FROM public.movie_genre
            GROUP BY movie_id
        ) g ON g.movie_id = m.id
        LEFT JOIN public.movie_format mf ON mf.movie_id = m.id
        LEFT JOIN public.format f        ON f.id = mf.format_id
                                        AND f.deleted_at IS NULL
                                        AND f.is_active IS TRUE
        WHERE m.deleted_at IS NULL
          AND (p_keyword IS NULL OR trim(p_keyword) = ''
               OR m.title ILIKE '%' || trim(p_keyword) || '%'
               OR COALESCE(m.director, '') ILIKE '%' || trim(p_keyword) || '%'
               OR COALESCE(g.genre_list, '') ILIKE '%' || trim(p_keyword) || '%')
          AND (p_age_rating IS NULL OR trim(p_age_rating) = ''
               OR upper(m.age_rating) = upper(trim(p_age_rating)))
          AND (p_status IS NULL OR trim(p_status) = ''
               OR m.status::TEXT = lower(trim(p_status)))
          AND (p_format_name IS NULL OR trim(p_format_name) = ''
               OR EXISTS (
                   SELECT 1
                   FROM public.movie_format mf2
                   JOIN public.format f2 ON f2.id = mf2.format_id
                   WHERE mf2.movie_id = m.id
                     AND f2.deleted_at IS NULL
                     AND f2.is_active IS TRUE
                     AND f2.format_name ILIKE '%' || trim(p_format_name) || '%'
               ))
        ORDER BY
            CASE WHEN p_sort_by = 'duration_desc'  THEN m.duration_minutes END DESC NULLS LAST,
            CASE WHEN p_sort_by = 'surcharge_desc' THEN f.surcharge END DESC NULLS LAST,
            CASE WHEN p_sort_by = 'title_asc'      THEN m.title END ASC NULLS LAST,
            m.release_date DESC,
            m.title ASC,
            f.surcharge DESC NULLS LAST;
END;
$$;


-- SP 2: Aggregate (COUNT, SUM, AVG) + GROUP BY + HAVING + WHERE + ORDER BY + Join >= 2 bang
-- Dong bo p_from_date/p_to_date tren ca showtime.start_time va booking.created_at
DROP PROCEDURE IF EXISTS public.sp_report_movie_performance;
CREATE OR REPLACE PROCEDURE public.sp_report_movie_performance(
    p_age_rating  VARCHAR     DEFAULT NULL,
    p_format_name VARCHAR     DEFAULT NULL,
    p_from_date   TIMESTAMPTZ DEFAULT NULL,
    p_to_date     TIMESTAMPTZ DEFAULT NULL,
    p_min_formats INT         DEFAULT 0,
    p_min_revenue NUMERIC     DEFAULT 0,
    INOUT p_refcursor REFCURSOR DEFAULT 'cur_movie_report'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_has_showtime BOOLEAN := (to_regclass('public.showtime') IS NOT NULL);
    v_has_booking  BOOLEAN := (to_regclass('public.booking') IS NOT NULL);
    v_sql          TEXT;
BEGIN
    IF p_from_date IS NOT NULL AND p_to_date IS NOT NULL AND p_from_date > p_to_date THEN
        RAISE EXCEPTION 'Ngày bắt đầu (%) phải nhỏ hơn hoặc bằng ngày kết thúc (%).', p_from_date, p_to_date;
    END IF;

    IF COALESCE(p_min_formats, 0) < 0 OR COALESCE(p_min_revenue, 0) < 0 THEN
        RAISE EXCEPTION 'Số định dạng tối thiểu và doanh thu tối thiểu không được âm.';
    END IF;

    IF v_has_showtime AND v_has_booking THEN
        v_sql := $q$
            WITH format_stats AS (
                SELECT
                    mf.movie_id,
                    COUNT(DISTINCT f.id)::INT                                      AS supported_formats_count,
                    COALESCE(STRING_AGG(DISTINCT f.format_name, ', '), 'Chưa gán') AS format_list,
                    COALESCE(ROUND(AVG(f.surcharge), 0), 0)::NUMERIC(12, 2)        AS avg_format_surcharge
                FROM public.movie_format mf
                JOIN public.format f
                  ON f.id = mf.format_id
                 AND f.deleted_at IS NULL
                 AND f.is_active IS TRUE
                GROUP BY mf.movie_id
            )
            SELECT
                m.id                                                                 AS movie_id,
                m.title                                                              AS movie_title,
                m.age_rating,
                m.duration_minutes,
                m.status::TEXT                                                       AS status,
                m.movie_tier,
                COALESCE(fs.supported_formats_count, 0)                              AS supported_formats_count,
                COALESCE(fs.format_list, 'Chưa gán')                                 AS format_list,
                COALESCE(fs.avg_format_surcharge, 0.00)::NUMERIC(12, 2)              AS avg_format_surcharge,
                COUNT(DISTINCT s.id)::INT                                            AS total_showtimes,
                COUNT(DISTINCT b.id)::INT                                            AS confirmed_bookings,
                COALESCE(SUM(CASE WHEN b.id IS NOT NULL THEN b.final_amount ELSE 0 END), 0)::NUMERIC(12, 2)
                                                                                     AS total_revenue
            FROM public.movie m
            LEFT JOIN format_stats fs ON fs.movie_id = m.id
            LEFT JOIN public.showtime s ON s.movie_id = m.id
                                       AND s.deleted_at IS NULL
                                       AND ($3::TIMESTAMPTZ IS NULL OR s.start_time >= $3)
                                       AND ($4::TIMESTAMPTZ IS NULL OR s.start_time <= $4)
            LEFT JOIN public.booking b  ON b.showtime_id = s.id
                                       AND b.deleted_at IS NULL
                                       AND b.status::TEXT = 'confirmed'
                                       AND ($3::TIMESTAMPTZ IS NULL OR b.created_at >= $3)
                                       AND ($4::TIMESTAMPTZ IS NULL OR b.created_at <= $4)
            WHERE m.deleted_at IS NULL
              AND ($1::VARCHAR IS NULL OR trim($1) = '' OR upper(m.age_rating) = upper(trim($1)))
              AND ($2::VARCHAR IS NULL OR trim($2) = ''
                   OR EXISTS (
                       SELECT 1
                       FROM public.movie_format mf2
                       JOIN public.format f2 ON f2.id = mf2.format_id
                       WHERE mf2.movie_id = m.id
                         AND f2.deleted_at IS NULL
                         AND f2.is_active IS TRUE
                         AND f2.format_name ILIKE '%' || trim($2) || '%'
                   ))
            GROUP BY
                m.id, m.title, m.age_rating, m.duration_minutes, m.status, m.movie_tier,
                fs.supported_formats_count, fs.format_list, fs.avg_format_surcharge
            HAVING COALESCE(fs.supported_formats_count, 0) >= COALESCE($5, 0)
               AND COALESCE(SUM(CASE WHEN b.id IS NOT NULL THEN b.final_amount ELSE 0 END), 0) >= COALESCE($6, 0)
            ORDER BY total_revenue DESC, supported_formats_count DESC, m.title ASC
        $q$;
        OPEN p_refcursor FOR EXECUTE v_sql
            USING p_age_rating, p_format_name, p_from_date, p_to_date, p_min_formats, p_min_revenue;
    ELSE
        OPEN p_refcursor FOR
            SELECT
                m.id                                                                 AS movie_id,
                m.title                                                              AS movie_title,
                m.age_rating,
                m.duration_minutes,
                m.status::TEXT                                                       AS status,
                m.movie_tier,
                COUNT(DISTINCT f.id)::INT                                            AS supported_formats_count,
                COALESCE(STRING_AGG(DISTINCT f.format_name, ', '), 'Chưa gán')       AS format_list,
                COALESCE(ROUND(AVG(f.surcharge), 0), 0)::NUMERIC(12, 2)              AS avg_format_surcharge,
                0::INT                                                               AS total_showtimes,
                0::INT                                                               AS confirmed_bookings,
                0.00::NUMERIC(12, 2)                                                 AS total_revenue
            FROM public.movie m
            LEFT JOIN public.movie_format mf ON mf.movie_id = m.id
            LEFT JOIN public.format f        ON f.id = mf.format_id
                                            AND f.deleted_at IS NULL
                                            AND f.is_active IS TRUE
            WHERE m.deleted_at IS NULL
              AND (p_age_rating IS NULL OR trim(p_age_rating) = ''
                   OR upper(m.age_rating) = upper(trim(p_age_rating)))
              AND (p_format_name IS NULL OR trim(p_format_name) = ''
                   OR EXISTS (
                       SELECT 1
                       FROM public.movie_format mf2
                       JOIN public.format f2 ON f2.id = mf2.format_id
                       WHERE mf2.movie_id = m.id
                         AND f2.deleted_at IS NULL
                         AND f2.is_active IS TRUE
                         AND f2.format_name ILIKE '%' || trim(p_format_name) || '%'
                   ))
            GROUP BY m.id, m.title, m.age_rating, m.duration_minutes, m.status, m.movie_tier
            HAVING COUNT(DISTINCT f.id) >= COALESCE(p_min_formats, 0)
               AND 0 >= COALESCE(p_min_revenue, 0)
            ORDER BY supported_formats_count DESC, avg_format_surcharge DESC, m.title ASC;
    END IF;
END;
$$;

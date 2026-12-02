-- BTL2 - Module 2: Movie & Format
-- Nguyen Gia Bao - 2452127
-- Muc 2.1 (CRUD cho bang movie) & Muc 2.3 (2 Stored Procedures truy van du lieu)

-- =============================================================================
-- MUC 2.1: STORED PROCEDURES INSERT / UPDATE / DELETE CHO BANG movie
-- =============================================================================

CREATE OR REPLACE PROCEDURE sp_insert_movie(
    p_name          VARCHAR,
    p_description   TEXT,
    p_duration      INT,
    p_rated         VARCHAR,
    p_release_date  TIMESTAMPTZ,
    p_is_active     BOOLEAN DEFAULT TRUE,
    p_display_order INT     DEFAULT 0,
    p_languages     TEXT    DEFAULT 'vi',
    p_countries     TEXT    DEFAULT NULL,
    p_genres        TEXT    DEFAULT NULL,
    p_directors     TEXT    DEFAULT NULL,
    p_actors        TEXT    DEFAULT NULL,
    p_trailer_url   VARCHAR DEFAULT NULL,
    p_poster_url    VARCHAR DEFAULT NULL,
    p_format_ids    UUID[]  DEFAULT NULL,
    INOUT p_new_id  UUID    DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_clean_name VARCHAR;
    v_fmt_id     UUID;
    v_fmt_active BOOLEAN;
BEGIN
    IF p_name IS NULL OR char_length(trim(p_name)) < 2 THEN
        RAISE EXCEPTION 'Tên phim không được để trống và phải có ít nhất 2 ký tự.';
    END IF;
    v_clean_name := trim(p_name);

    IF p_description IS NULL OR char_length(trim(p_description)) < 10 THEN
        RAISE EXCEPTION 'Mô tả phim không được để trống và phải có ít nhất 10 ký tự.';
    END IF;

    IF p_duration IS NULL OR p_duration < 15 OR p_duration > 480 THEN
        RAISE EXCEPTION 'Thời lượng phim (%) không hợp lệ. Phim chiếu rạp phải từ 15 đến 480 phút.', COALESCE(p_duration::TEXT, 'NULL');
    END IF;

    IF p_rated IS NULL OR upper(trim(p_rated)) NOT IN ('P', 'K', 'C13', 'C16', 'C18', 'T13', 'T16', 'T18') THEN
        RAISE EXCEPTION 'Nhãn phân loại độ tuổi "%" không hợp lệ. Chỉ chấp nhận: P, K, C13, C16, C18, T13, T16, T18.', COALESCE(p_rated, 'NULL');
    END IF;

    IF p_release_date IS NULL OR p_release_date < '1900-01-01 00:00:00+00'::TIMESTAMPTZ THEN
        RAISE EXCEPTION 'Ngày khởi chiếu không được để trống và phải từ năm 1900 trở đi.';
    END IF;

    IF EXISTS (
        SELECT 1 FROM "movie"
        WHERE lower(trim("name")) = lower(v_clean_name)
          AND EXTRACT(YEAR FROM "release_date") = EXTRACT(YEAR FROM p_release_date)
          AND "deleted_at" IS NULL
    ) THEN
        RAISE EXCEPTION 'Phim "%" phát hành năm % đã tồn tại trong hệ thống.',
            v_clean_name, EXTRACT(YEAR FROM p_release_date)::INT;
    END IF;

    IF p_display_order IS NULL OR p_display_order < 0 THEN
        RAISE EXCEPTION 'Thứ tự hiển thị (display_order) không được âm.';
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

    p_new_id := gen_random_uuid();
    INSERT INTO "movie" (
        "id", "name", "description", "duration", "rated", "is_active", "display_order",
        "languages", "release_date", "countries", "genres", "directors", "actors",
        "trailer_url", "poster_url", "created_at", "updated_at"
    )
    VALUES (
        p_new_id,
        v_clean_name,
        trim(p_description),
        p_duration,
        upper(trim(p_rated)),
        COALESCE(p_is_active, TRUE),
        p_display_order,
        NULLIF(trim(COALESCE(p_languages, '')), ''),
        p_release_date,
        NULLIF(trim(COALESCE(p_countries, '')), ''),
        NULLIF(trim(COALESCE(p_genres, '')), ''),
        NULLIF(trim(COALESCE(p_directors, '')), ''),
        NULLIF(trim(COALESCE(p_actors, '')), ''),
        NULLIF(trim(COALESCE(p_trailer_url, '')), ''),
        NULLIF(trim(COALESCE(p_poster_url, '')), ''),
        now(),
        now()
    );

    -- Neu nguoi dung truyen danh sach format_ids thi kiem tra va gan vao movie_format
    IF p_format_ids IS NOT NULL AND array_length(p_format_ids, 1) > 0 THEN
        FOREACH v_fmt_id IN ARRAY p_format_ids LOOP
            SELECT "is_active" INTO v_fmt_active
            FROM "format"
            WHERE "id" = v_fmt_id AND "deleted_at" IS NULL;

            IF NOT FOUND THEN
                RAISE EXCEPTION 'Không tìm thấy định dạng chiếu có id = %.', v_fmt_id;
            END IF;

            IF v_fmt_active IS NOT TRUE THEN
                RAISE EXCEPTION 'Định dạng chiếu id = % hiện đã ngừng áp dụng, không thể gán cho phim.', v_fmt_id;
            END IF;

            INSERT INTO "movie_format" ("format_id", "movie_id")
            VALUES (v_fmt_id, p_new_id)
            ON CONFLICT ("format_id", "movie_id") DO NOTHING;
        END LOOP;
    END IF;
END;
$$;


CREATE OR REPLACE PROCEDURE sp_update_movie(
    p_movie_id      UUID,
    p_name          VARCHAR     DEFAULT NULL,
    p_description   TEXT        DEFAULT NULL,
    p_duration      INT         DEFAULT NULL,
    p_rated         VARCHAR     DEFAULT NULL,
    p_release_date  TIMESTAMPTZ DEFAULT NULL,
    p_is_active     BOOLEAN     DEFAULT NULL,
    p_display_order INT         DEFAULT NULL,
    p_languages     TEXT        DEFAULT NULL,
    p_countries     TEXT        DEFAULT NULL,
    p_genres        TEXT        DEFAULT NULL,
    p_directors     TEXT        DEFAULT NULL,
    p_actors        TEXT        DEFAULT NULL,
    p_trailer_url   VARCHAR     DEFAULT NULL,
    p_poster_url    VARCHAR     DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_old_movie  RECORD;
    v_final_name VARCHAR;
    v_final_rel  TIMESTAMPTZ;
BEGIN
    IF p_movie_id IS NULL THEN
        RAISE EXCEPTION 'Mã phim (p_movie_id) không được để trống.';
    END IF;

    SELECT "id", "name", "release_date", "deleted_at"
    INTO v_old_movie
    FROM "movie"
    WHERE "id" = p_movie_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy phim có id = %.', p_movie_id;
    END IF;

    IF v_old_movie.deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'Phim "%" đã bị xóa trước đó, không thể cập nhật.', v_old_movie.name;
    END IF;

    IF p_name IS NOT NULL AND char_length(trim(p_name)) < 2 THEN
        RAISE EXCEPTION 'Tên phim phải có ít nhất 2 ký tự.';
    END IF;

    IF p_description IS NOT NULL AND char_length(trim(p_description)) < 10 THEN
        RAISE EXCEPTION 'Mô tả phim phải có ít nhất 10 ký tự.';
    END IF;

    IF p_duration IS NOT NULL AND (p_duration < 15 OR p_duration > 480) THEN
        RAISE EXCEPTION 'Thời lượng phim (%) không hợp lệ. Phải từ 15 đến 480 phút.', p_duration;
    END IF;

    IF p_rated IS NOT NULL AND upper(trim(p_rated)) NOT IN ('P', 'K', 'C13', 'C16', 'C18', 'T13', 'T16', 'T18') THEN
        RAISE EXCEPTION 'Nhãn phân loại độ tuổi "%" không hợp lệ.', p_rated;
    END IF;

    IF p_release_date IS NOT NULL AND p_release_date < '1900-01-01 00:00:00+00'::TIMESTAMPTZ THEN
        RAISE EXCEPTION 'Ngày khởi chiếu phải từ năm 1900 trở đi.';
    END IF;

    v_final_name := COALESCE(trim(p_name), v_old_movie.name);
    v_final_rel  := COALESCE(p_release_date, v_old_movie.release_date);

    IF EXISTS (
        SELECT 1 FROM "movie"
        WHERE lower(trim("name")) = lower(v_final_name)
          AND EXTRACT(YEAR FROM "release_date") = EXTRACT(YEAR FROM v_final_rel)
          AND "id" <> p_movie_id
          AND "deleted_at" IS NULL
    ) THEN
        RAISE EXCEPTION 'Đã tồn tại phim khác mang tên "%" phát hành trong năm %.',
            v_final_name, EXTRACT(YEAR FROM v_final_rel)::INT;
    END IF;

    IF p_display_order IS NOT NULL AND p_display_order < 0 THEN
        RAISE EXCEPTION 'Thứ tự hiển thị (display_order) không được âm.';
    END IF;

    IF p_trailer_url IS NOT NULL AND trim(p_trailer_url) <> '' AND NOT (trim(p_trailer_url) ~* '^https?://') THEN
        RAISE EXCEPTION 'Đường dẫn trailer "%" không hợp lệ.', p_trailer_url;
    END IF;

    IF p_poster_url IS NOT NULL AND trim(p_poster_url) <> '' AND NOT (trim(p_poster_url) ~* '^(https?://|/)') THEN
        RAISE EXCEPTION 'Đường dẫn poster "%" không hợp lệ.', p_poster_url;
    END IF;

    UPDATE "movie"
    SET "name"          = v_final_name,
        "description"   = COALESCE(trim(p_description), "description"),
        "duration"      = COALESCE(p_duration, "duration"),
        "rated"         = COALESCE(upper(trim(p_rated)), "rated"),
        "release_date"  = v_final_rel,
        "is_active"     = COALESCE(p_is_active, "is_active"),
        "display_order" = COALESCE(p_display_order, "display_order"),
        "languages"     = COALESCE(NULLIF(trim(p_languages), ''), "languages"),
        "countries"     = COALESCE(NULLIF(trim(p_countries), ''), "countries"),
        "genres"        = COALESCE(NULLIF(trim(p_genres), ''), "genres"),
        "directors"     = COALESCE(NULLIF(trim(p_directors), ''), "directors"),
        "actors"        = COALESCE(NULLIF(trim(p_actors), ''), "actors"),
        "trailer_url"   = COALESCE(NULLIF(trim(p_trailer_url), ''), "trailer_url"),
        "poster_url"    = COALESCE(NULLIF(trim(p_poster_url), ''), "poster_url"),
        "updated_at"    = now()
    WHERE "id" = p_movie_id;
END;
$$;


-- Quy tac xoa phim (sp_delete_movie):
-- - KHONG CHO XOA: Khi phim dang co suat chieu o trang thai 'open' hoac 'upcoming'
--   (tranh huy ngang lich chieu dang mo ban ve va gay loi don dat ve cua khach).
-- - XOA MEM (Soft Delete): Khi phim da tung co lich su suat chieu trong bang showtime
--   (bao toan toan ven tham chieu khoa ngoai va lich su doanh thu ban ve).
-- - XOA CUNG (Hard Delete): Khi phim chua tung duoc xep bat ky suat chieu nao
--   (don dep du lieu nhap nham, xoa lien ket o movie_format truoc roi xoa phim).
CREATE OR REPLACE PROCEDURE sp_delete_movie(
    p_movie_id UUID
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_movie_name        VARCHAR;
    v_deleted_at        TIMESTAMPTZ;
    v_active_showtimes  INT;
    v_total_showtimes   INT;
BEGIN
    IF p_movie_id IS NULL THEN
        RAISE EXCEPTION 'Mã phim cần xóa không được để trống.';
    END IF;

    SELECT "name", "deleted_at"
    INTO v_movie_name, v_deleted_at
    FROM "movie"
    WHERE "id" = p_movie_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy phim có id = %.', p_movie_id;
    END IF;

    IF v_deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'Phim "%" đã được xóa trước đó.', v_movie_name;
    END IF;

    SELECT COUNT(*)
    INTO v_active_showtimes
    FROM "showtime"
    WHERE "movie_id" = p_movie_id
      AND "deleted_at" IS NULL
      AND "status" IN ('open', 'upcoming');

    IF v_active_showtimes > 0 THEN
        RAISE EXCEPTION 'Không thể xóa phim "%" vì hiện còn % suất chiếu đang mở bán hoặc sắp chiếu (open/upcoming).',
            v_movie_name, v_active_showtimes;
    END IF;

    SELECT COUNT(*)
    INTO v_total_showtimes
    FROM "showtime"
    WHERE "movie_id" = p_movie_id;

    IF v_total_showtimes > 0 THEN
        UPDATE "movie"
        SET "is_active"  = FALSE,
            "deleted_at" = now(),
            "updated_at" = now()
        WHERE "id" = p_movie_id;
    ELSE
        DELETE FROM "movie_format" WHERE "movie_id" = p_movie_id;
        DELETE FROM "movie" WHERE "id" = p_movie_id;
    END IF;
END;
$$;


-- =============================================================================
-- MUC 2.3: 2 STORED PROCEDURES TRUY VAN HIEN THI DU LIEU
-- =============================================================================

-- SP 1: Join 3 bang (movie, movie_format, format) + WHERE + ORDER BY
CREATE OR REPLACE PROCEDURE sp_get_movies_with_formats(
    p_keyword     VARCHAR DEFAULT NULL,
    p_rated       VARCHAR DEFAULT NULL,
    p_format_name VARCHAR DEFAULT NULL,
    p_is_active   BOOLEAN DEFAULT NULL,
    p_sort_by     VARCHAR DEFAULT 'release_desc',
    INOUT p_refcursor REFCURSOR DEFAULT 'cur_movies_formats'
)
LANGUAGE plpgsql
AS $$
BEGIN
    OPEN p_refcursor FOR
        SELECT
            m."id"                   AS movie_id,
            m."name"                 AS movie_name,
            m."duration",
            m."rated",
            m."release_date",
            m."genres",
            m."directors",
            m."is_active",
            m."total_formats",
            m."max_format_surcharge",
            m."movie_tier",
            f."id"                   AS format_id,
            f."name"                 AS format_name,
            f."price"                AS format_surcharge
        FROM "movie" m
        LEFT JOIN "movie_format" mf ON mf."movie_id" = m."id"
        LEFT JOIN "format" f        ON f."id" = mf."format_id" AND f."deleted_at" IS NULL
        WHERE m."deleted_at" IS NULL
          AND (p_keyword IS NULL OR trim(p_keyword) = ''
               OR m."name" ILIKE '%' || trim(p_keyword) || '%'
               OR COALESCE(m."genres", '') ILIKE '%' || trim(p_keyword) || '%'
               OR COALESCE(m."directors", '') ILIKE '%' || trim(p_keyword) || '%')
          AND (p_rated IS NULL OR trim(p_rated) = '' OR upper(m."rated") = upper(trim(p_rated)))
          AND (p_format_name IS NULL OR trim(p_format_name) = ''
               OR f."name" ILIKE '%' || trim(p_format_name) || '%')
          AND (p_is_active IS NULL OR m."is_active" = p_is_active)
        ORDER BY
            CASE WHEN p_sort_by = 'duration_desc' THEN m."duration" END DESC NULLS LAST,
            CASE WHEN p_sort_by = 'price_desc'    THEN f."price" END DESC NULLS LAST,
            CASE WHEN p_sort_by = 'name_asc'      THEN m."name" END ASC NULLS LAST,
            m."release_date" DESC,
            m."display_order" ASC,
            f."price" DESC NULLS LAST;
END;
$$;


-- SP 2: Aggregate (COUNT, SUM, AVG) + GROUP BY + HAVING + WHERE + ORDER BY + Join >= 2 bang
CREATE OR REPLACE PROCEDURE sp_report_movie_performance(
    p_rated          VARCHAR     DEFAULT NULL,
    p_format_name    VARCHAR     DEFAULT NULL,
    p_from_date      TIMESTAMPTZ DEFAULT NULL,
    p_to_date        TIMESTAMPTZ DEFAULT NULL,
    p_min_formats    INT         DEFAULT 0,
    p_min_revenue    NUMERIC     DEFAULT 0,
    INOUT p_refcursor REFCURSOR  DEFAULT 'cur_movie_report'
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_from_date IS NOT NULL AND p_to_date IS NOT NULL AND p_from_date > p_to_date THEN
        RAISE EXCEPTION 'Ngày bắt đầu (%) phải nhỏ hơn hoặc bằng ngày kết thúc (%).', p_from_date, p_to_date;
    END IF;

    IF COALESCE(p_min_formats, 0) < 0 OR COALESCE(p_min_revenue, 0) < 0 THEN
        RAISE EXCEPTION 'Số định dạng tối thiểu và doanh thu tối thiểu không được âm.';
    END IF;

    OPEN p_refcursor FOR
        WITH format_stats AS (
            SELECT
                mf."movie_id",
                COUNT(DISTINCT f."id")::INT                               AS supported_formats_count,
                COALESCE(STRING_AGG(DISTINCT f."name", ', '), 'Chưa gán') AS format_list,
                COALESCE(ROUND(AVG(f."price"), 0), 0)::INT                AS avg_format_surcharge
            FROM "movie_format" mf
            JOIN "format" f
              ON f."id" = mf."format_id"
             AND f."deleted_at" IS NULL
             AND f."is_active" = TRUE
            GROUP BY mf."movie_id"
        )
        SELECT
            m."id"                                                                           AS movie_id,
            m."name"                                                                         AS movie_name,
            m."rated",
            m."duration",
            m."movie_tier",
            COALESCE(fs."supported_formats_count", 0)                                        AS supported_formats_count,
            COALESCE(fs."format_list", 'Chưa gán')                                           AS format_list,
            COALESCE(fs."avg_format_surcharge", 0)                                           AS avg_format_surcharge,
            COUNT(DISTINCT s."id")::INT                                                      AS total_showtimes,
            COUNT(DISTINCT b."id")::INT                                                      AS confirmed_bookings,
            COALESCE(SUM(CASE WHEN b."id" IS NOT NULL THEN b."final_amount" ELSE 0 END), 0)::NUMERIC(12, 2)
                                                                                             AS total_revenue
        FROM "movie" m
        LEFT JOIN format_stats fs ON fs."movie_id" = m."id"
        LEFT JOIN "showtime" s    ON s."movie_id" = m."id" AND s."deleted_at" IS NULL
        LEFT JOIN "booking" b     ON b."showtime_id" = s."id"
                                 AND b."deleted_at" IS NULL
                                 AND b."status" = 'confirmed'
                                 AND (p_from_date IS NULL OR b."created_at" >= p_from_date)
                                 AND (p_to_date IS NULL OR b."created_at" <= p_to_date)
        WHERE m."deleted_at" IS NULL
          AND (p_rated IS NULL OR trim(p_rated) = '' OR upper(m."rated") = upper(trim(p_rated)))
          AND (p_format_name IS NULL OR trim(p_format_name) = ''
               OR EXISTS (
                   SELECT 1
                   FROM "movie_format" mf2
                   JOIN "format" f2 ON f2."id" = mf2."format_id"
                   WHERE mf2."movie_id" = m."id"
                     AND f2."deleted_at" IS NULL
                     AND f2."name" ILIKE '%' || trim(p_format_name) || '%'
               ))
        GROUP BY
            m."id", m."name", m."rated", m."duration", m."movie_tier",
            fs."supported_formats_count", fs."format_list", fs."avg_format_surcharge"
        HAVING COALESCE(fs."supported_formats_count", 0) >= COALESCE(p_min_formats, 0)
           AND COALESCE(SUM(CASE WHEN b."id" IS NOT NULL THEN b."final_amount" ELSE 0 END), 0) >= COALESCE(p_min_revenue, 0)
        ORDER BY total_revenue DESC, supported_formats_count DESC, m."name" ASC;
END;
$$;

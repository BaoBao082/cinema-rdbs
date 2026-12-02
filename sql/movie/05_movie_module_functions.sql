-- BTL2 - Module 2: Movie & Format
-- Nguyen Gia Bao - 2452127
-- Muc 2.4: 2 Functions su dung CURSOR + LOOP + IF + Validate tham so

-- Function 1: Uoc tinh khoang gia ve (min/max/avg) cua mot phim theo tat ca dinh dang ho tro
CREATE OR REPLACE FUNCTION fn_estimate_movie_ticket_price_range(
    p_movie_id       UUID,
    p_seat_surcharge NUMERIC DEFAULT 0
)
RETURNS TABLE (
    movie_name       VARCHAR,
    format_count     INT,
    min_ticket_price NUMERIC(12, 2),
    max_ticket_price NUMERIC(12, 2),
    avg_ticket_price NUMERIC(12, 2),
    price_segment    TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_movie_name  VARCHAR;
    v_base_price  NUMERIC(12, 2);

    cur_formats CURSOR FOR
        SELECT f."name", f."price"
        FROM "movie_format" mf
        JOIN "format" f ON f."id" = mf."format_id"
        WHERE mf."movie_id" = p_movie_id
          AND f."is_active" = TRUE
          AND f."deleted_at" IS NULL
        ORDER BY f."price" ASC;

    v_fmt_rec     RECORD;
    v_count       INT            := 0;
    v_curr_price  NUMERIC(12, 2);
    v_min_price   NUMERIC(12, 2) := NULL;
    v_max_price   NUMERIC(12, 2) := NULL;
    v_sum_price   NUMERIC(12, 2) := 0;
    v_avg_price   NUMERIC(12, 2) := 0;
    v_segment     TEXT;
BEGIN
    IF p_movie_id IS NULL THEN
        RAISE EXCEPTION 'Mã phim (p_movie_id) không được để trống.';
    END IF;

    IF p_seat_surcharge IS NULL OR p_seat_surcharge < 0 THEN
        RAISE EXCEPTION 'Phụ thu loại ghế (p_seat_surcharge) không được âm.';
    END IF;

    SELECT "name" INTO v_movie_name
    FROM "movie"
    WHERE "id" = p_movie_id AND "deleted_at" IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy phim có id = %.', p_movie_id;
    END IF;

    -- Lay gia co ban trung binh tu showtime cua phim (mac dinh 90.000 neu chua xep suat chieu)
    SELECT COALESCE(ROUND(AVG("base_price"), 2), 90000.00)
    INTO v_base_price
    FROM "showtime"
    WHERE "movie_id" = p_movie_id
      AND "deleted_at" IS NULL
      AND "status" <> 'cancelled';

    OPEN cur_formats;
    LOOP
        FETCH cur_formats INTO v_fmt_rec;
        EXIT WHEN NOT FOUND;

        v_count := v_count + 1;
        v_curr_price := v_base_price + COALESCE(v_fmt_rec.price, 0) + p_seat_surcharge;
        v_sum_price := v_sum_price + v_curr_price;

        IF v_min_price IS NULL OR v_curr_price < v_min_price THEN
            v_min_price := v_curr_price;
        END IF;

        IF v_max_price IS NULL OR v_curr_price > v_max_price THEN
            v_max_price := v_curr_price;
        END IF;
    END LOOP;
    CLOSE cur_formats;

    IF v_count = 0 THEN
        v_min_price := v_base_price + p_seat_surcharge;
        v_max_price := v_base_price + p_seat_surcharge;
        v_avg_price := v_base_price + p_seat_surcharge;
        v_segment   := 'Chưa gán định dạng (dùng giá cơ bản)';
    ELSE
        v_avg_price := ROUND(v_sum_price / v_count, 2);
        IF v_max_price >= 160000 THEN
            v_segment := 'Cao cấp (IMAX / 4DX)';
        ELSIF v_max_price >= 120000 THEN
            v_segment := 'Trung cấp (3D / ScreenX)';
        ELSE
            v_segment := 'Phổ thông (2D)';
        END IF;
    END IF;

    RETURN QUERY SELECT
        v_movie_name,
        v_count,
        v_min_price,
        v_max_price,
        v_avg_price,
        v_segment;
END;
$$;


-- Function 2: Danh gia hieu qua khai thac cua mot dinh dang chieu trong nam chi dinh
CREATE OR REPLACE FUNCTION fn_evaluate_format_performance(
    p_format_id   UUID,
    p_target_year INT
)
RETURNS TABLE (
    format_name        VARCHAR,
    surcharge          INT,
    total_movies       INT,
    total_showtimes    INT,
    total_revenue      NUMERIC(12, 2),
    high_revenue_count INT,
    performance_rating TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_fmt_name    VARCHAR;
    v_fmt_price   INT;

    cur_format_movies CURSOR FOR
        SELECT
            m."id" AS movie_id,
            COUNT(DISTINCT s."id")::INT AS showtime_cnt,
            COALESCE(SUM(CASE WHEN b."id" IS NOT NULL THEN b."final_amount" ELSE 0 END), 0)::NUMERIC(12, 2) AS movie_rev
        FROM "movie_format" mf
        JOIN "movie" m ON m."id" = mf."movie_id" AND m."deleted_at" IS NULL
        LEFT JOIN "showtime" s ON s."movie_id" = m."id"
                              AND s."deleted_at" IS NULL
                              AND EXTRACT(YEAR FROM s."start_time") = p_target_year
        LEFT JOIN "booking" b  ON b."showtime_id" = s."id"
                              AND b."deleted_at" IS NULL
                              AND b."status" = 'confirmed'
        WHERE mf."format_id" = p_format_id
        GROUP BY m."id";

    v_rec          RECORD;
    v_movies       INT            := 0;
    v_showtimes    INT            := 0;
    v_revenue      NUMERIC(12, 2) := 0;
    v_high_rev_cnt INT            := 0;
    v_rating       TEXT;
BEGIN
    IF p_format_id IS NULL THEN
        RAISE EXCEPTION 'Mã định dạng chiếu (p_format_id) không được để trống.';
    END IF;

    IF p_target_year IS NULL OR p_target_year < 2000 OR p_target_year > 2100 THEN
        RAISE EXCEPTION 'Năm thống kê (%) không hợp lệ (chỉ chấp nhận từ 2000 đến 2100).', COALESCE(p_target_year::TEXT, 'NULL');
    END IF;

    SELECT "name", "price"
    INTO v_fmt_name, v_fmt_price
    FROM "format"
    WHERE "id" = p_format_id AND "deleted_at" IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy định dạng chiếu có id = %.', p_format_id;
    END IF;

    OPEN cur_format_movies;
    LOOP
        FETCH cur_format_movies INTO v_rec;
        EXIT WHEN NOT FOUND;

        v_movies    := v_movies + 1;
        v_showtimes := v_showtimes + v_rec.showtime_cnt;
        v_revenue   := v_revenue + v_rec.movie_rev;

        IF v_rec.movie_rev >= 200000 THEN
            v_high_rev_cnt := v_high_rev_cnt + 1;
        END IF;
    END LOOP;
    CLOSE cur_format_movies;

    IF v_movies = 0 THEN
        v_rating := 'Chưa có phim hỗ trợ';
    ELSIF v_showtimes = 0 THEN
        v_rating := 'Chưa có suất chiếu trong năm';
    ELSIF v_revenue >= 500000 THEN
        v_rating := 'Rất hiệu quả';
    ELSIF v_revenue >= 150000 THEN
        v_rating := 'Ổn định';
    ELSE
        v_rating := 'Cần đẩy mạnh lịch chiếu';
    END IF;

    RETURN QUERY SELECT
        v_fmt_name,
        v_fmt_price,
        v_movies,
        v_showtimes,
        v_revenue,
        v_high_rev_cnt,
        v_rating;
END;
$$;

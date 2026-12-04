-- =============================================================================
-- BTL2 - MODULE 2: MOVIE & FORMAT (Nguyen Gia Bao - 2452127)
-- FILE: 06_movie_module_demo_tests.sql
-- Chay thong suot tu dau toi cuoi tren DB sach (sau khi chay 01 -> 05)
-- Negative tests dung co v_failed de KHONG tu nuot loi FAIL
-- =============================================================================

SET client_encoding = 'UTF8';

-- 0. KIEM TRA SO DONG DU LIEU MAU >= 5 DONG/BANG (MUC 1.2)
SELECT 'format'       AS table_name, COUNT(*) AS row_count FROM public.format       WHERE deleted_at IS NULL
UNION ALL
SELECT 'movie',                      COUNT(*) FROM public.movie                     WHERE deleted_at IS NULL
UNION ALL
SELECT 'movie_format',               COUNT(*) FROM public.movie_format
UNION ALL
SELECT 'movie_genre',                COUNT(*) FROM public.movie_genre
UNION ALL
SELECT 'movie_actor',                COUNT(*) FROM public.movie_actor
UNION ALL
SELECT 'movie_image',                COUNT(*) FROM public.movie_image;


-- 1. TEST MUC 2.1: CRUD STORED PROCEDURES (INSERT, UPDATE, CLEAR NULL, DELETE)
DO $$
DECLARE
    v_new_id UUID;
    v_rec    RECORD;
    v_failed BOOLEAN;
BEGIN
    -- 1.1 INSERT thanh cong + gan genres, actors, formats
    CALL public.sp_insert_movie(
        'Interstellar Re-release',
        'Hanh trinh vuot qua lo sau khong gian de tim hanh tinh moi cho nhan loai.',
        169, 'T13', DATE '2026-11-15', DATE '2026-12-31', 'now_showing', 'en',
        'Christopher Nolan',
        'https://www.cgv.vn/media/interstellar.jpg',
        'https://www.youtube.com/watch?v=zSWdZVtXT7E',
        ARRAY['Khoa hoc vien tuong', 'Phieu luu'],
        ARRAY['Matthew McConaughey', 'Anne Hathaway'],
        ARRAY['21111111-1111-4111-8111-111111111101', '21111111-1111-4111-8111-111111111103']::UUID[],
        v_new_id
    );
    RAISE NOTICE '[PASS 1.1] sp_insert_movie created id = %', v_new_id;

    -- 1.2 UPDATE + xoa trang trailer_url ve NULL bang '' va xoa end_date bang p_clear_end_date = TRUE
    CALL public.sp_update_movie(
        v_new_id,
        'Interstellar IMAX Edition',
        'Phien ban IMAX dac biet ky niem 10 nam cong chieu toan cau.',
        170, 'T13', NULL, NULL, TRUE, NULL, NULL, NULL, NULL, ''
    );
    SELECT title, trailer_url, end_date, total_formats, max_format_surcharge, movie_tier, is_now_showing
    INTO v_rec FROM public.movie WHERE id = v_new_id;
    ASSERT v_rec.trailer_url IS NULL, 'trailer_url phai duoc xoa ve NULL';
    ASSERT v_rec.end_date IS NULL, 'end_date phai duoc xoa ve NULL';
    ASSERT v_rec.movie_tier = 'blockbuster', 'movie_tier phai la blockbuster';
    RAISE NOTICE '[PASS 1.2] sp_update_movie title=%, tier=%, is_now_showing=%',
        v_rec.title, v_rec.movie_tier, v_rec.is_now_showing;

    -- 1.3 DELETE (Hard delete vi chua co showtime)
    CALL public.sp_delete_movie(v_new_id);
    ASSERT NOT EXISTS (SELECT 1 FROM public.movie WHERE id = v_new_id), 'Hard delete phai xoa dong movie';
    RAISE NOTICE '[PASS 1.3] sp_delete_movie hard-deleted id = %', v_new_id;

    -- 1.4 Negative tests cho Muc 2.1
    v_failed := FALSE;
    BEGIN
        CALL public.sp_insert_movie('A', 'Mo ta du dai hon 10 ky tu', 120, 'P', DATE '2026-10-01');
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 1.4a] Bat loi ten ngan: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 1.4a: Khong chan ten phim < 2 ky tu'; END IF;

    v_failed := FALSE;
    BEGIN
        CALL public.sp_insert_movie('Phim Sai Thoi Luong', 'Mo ta du dai hon 10 ky tu', 5, 'P', DATE '2026-10-01');
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 1.4b] Bat loi thoi luong: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 1.4b: Khong chan thoi luong < 15'; END IF;

    v_failed := FALSE;
    BEGIN
        CALL public.sp_insert_movie('Phim Sai Nhan', 'Mo ta du dai hon 10 ky tu', 120, 'R21', DATE '2026-10-01');
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 1.4c] Bat loi nhan tuoi: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 1.4c: Khong chan nhan tuoi sai'; END IF;

    v_failed := FALSE;
    BEGIN
        CALL public.sp_delete_movie('00000000-0000-0000-0000-000000000000'::UUID);
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 1.4d] Bat loi xoa UUID khong ton tai: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 1.4d: Khong chan xoa UUID khong ton tai'; END IF;
END;
$$;


-- 2. TEST MUC 2.2: TRIGGERS (2.2.1 & 2.2.2)

-- 2.2.2: Xem thuoc tinh dan xuat hien tai
SELECT title, duration_minutes, total_formats, max_format_surcharge, movie_tier, is_now_showing
FROM public.movie
WHERE id IN (
    '22222222-2222-4222-8222-222222222201',
    '22222222-2222-4222-8222-222222222203',
    '22222222-2222-4222-8222-222222222204'
)
ORDER BY title;

-- 2.2.2: Test INSERT, UPDATE doi movie_id, va DELETE tren movie_format + UPDATE tren format
DO $$
DECLARE
    v_tier_mai  VARCHAR;
    v_tier_io2  VARCHAR;
    v_surch_io2 NUMERIC;
BEGIN
    -- Them IMAX Laser (55.000) cho 'Mai' -> blockbuster
    INSERT INTO public.movie_format (movie_id, format_id)
    VALUES ('22222222-2222-4222-8222-222222222203', '21111111-1111-4111-8111-111111111103');
    SELECT movie_tier INTO v_tier_mai FROM public.movie WHERE id = '22222222-2222-4222-8222-222222222203';
    ASSERT v_tier_mai = 'blockbuster', 'Mai phai len blockbuster sau khi gan IMAX';

    -- UPDATE doi movie_id tu 'Mai' sang 'Inside Out 2' -> Mai quay ve standard, Inside Out 2 len blockbuster
    UPDATE public.movie_format
    SET movie_id = '22222222-2222-4222-8222-222222222204'
    WHERE movie_id  = '22222222-2222-4222-8222-222222222203'
      AND format_id = '21111111-1111-4111-8111-111111111103';

    SELECT movie_tier INTO v_tier_mai FROM public.movie WHERE id = '22222222-2222-4222-8222-222222222203';
    SELECT movie_tier INTO v_tier_io2 FROM public.movie WHERE id = '22222222-2222-4222-8222-222222222204';
    ASSERT v_tier_mai = 'standard', 'OLD.movie_id (Mai) phai quay ve standard';
    ASSERT v_tier_io2 = 'blockbuster', 'NEW.movie_id (Inside Out 2) phai len blockbuster';

    -- Xoa IMAX khoi Inside Out 2 -> quay lai featured (2D + 3D)
    DELETE FROM public.movie_format
    WHERE movie_id  = '22222222-2222-4222-8222-222222222204'
      AND format_id = '21111111-1111-4111-8111-111111111103';
    SELECT movie_tier INTO v_tier_io2 FROM public.movie WHERE id = '22222222-2222-4222-8222-222222222204';
    ASSERT v_tier_io2 = 'featured', 'Inside Out 2 phai quay lai featured';

    -- Test UPDATE format.surcharge (3D Digital: 30000 -> 52000 -> tra lai 30000) dong bo movie_tier
    UPDATE public.format SET surcharge = 52000 WHERE id = '21111111-1111-4111-8111-111111111102';
    SELECT max_format_surcharge, movie_tier INTO v_surch_io2, v_tier_io2
    FROM public.movie WHERE id = '22222222-2222-4222-8222-222222222204';
    ASSERT v_surch_io2 = 52000 AND v_tier_io2 = 'blockbuster', 'Trigger tren format phai dong bo len Inside Out 2';

    UPDATE public.format SET surcharge = 30000 WHERE id = '21111111-1111-4111-8111-111111111102';
    RAISE NOTICE '[PASS 2.2.2] Chuoi trigger dan xuat B1, B2 -> A (INSERT/UPDATE/DELETE movie_format & UPDATE format) hoat dong chinh xac.';
END;
$$;

-- 2.2.1: Test chan vi pham nghiep vu tren movie_format, format va movie
DO $$
DECLARE
    v_failed BOOLEAN;
BEGIN
    -- Case A: Gan dinh dang ngung hoat dong ('35mm Film') cho phim 'Mai'
    v_failed := FALSE;
    BEGIN
        INSERT INTO public.movie_format (movie_id, format_id)
        VALUES ('22222222-2222-4222-8222-222222222203', '21111111-1111-4111-8111-111111111106');
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 2.2.1a] Trigger chan format inactive: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 2.2.1a: Khong chan dinh dang inactive'; END IF;

    -- Case B: Gan dinh dang cao cap IMAX Laser (55.000) cho phim ngan 35 phut
    v_failed := FALSE;
    BEGIN
        INSERT INTO public.movie_format (movie_id, format_id)
        VALUES ('22222222-2222-4222-8222-222222222206', '21111111-1111-4111-8111-111111111103');
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 2.2.1b] Trigger chan phim ngan gan IMAX: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 2.2.1b: Khong chan phim < 60 phut gan IMAX'; END IF;

    -- Case C: Nang gia 2D Digital len 60.000 trong khi dang gan voi phim ngan 35 phut
    v_failed := FALSE;
    BEGIN
        UPDATE public.format
        SET surcharge = 60000
        WHERE id = '21111111-1111-4111-8111-111111111101';
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 2.2.1c] Trigger chan UPDATE format.surcharge: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 2.2.1c: Khong chan nang surcharge >= 50000 tren format dang gan phim ngan'; END IF;

    -- Case D: Giam thoi luong Dune 2 xuong 45 phut trong khi dang ho tro IMAX/4DX
    v_failed := FALSE;
    BEGIN
        UPDATE public.movie
        SET duration_minutes = 45
        WHERE id = '22222222-2222-4222-8222-222222222201';
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 2.2.1d] Trigger chan giam duration_minutes: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 2.2.1d: Khong chan giam duration < 60 khi dang co format >= 50000'; END IF;
END;
$$;


-- 3. TEST MUC 2.3: 2 STORED PROCEDURES TRUY VAN HIEN THI DU LIEU
BEGIN;
CALL public.sp_get_movies_with_formats(NULL, NULL, NULL, 'now_showing', 'release_desc', 'cur_movies_formats');
FETCH ALL FROM "cur_movies_formats";
COMMIT;

BEGIN;
CALL public.sp_report_movie_performance(NULL, NULL, NULL, NULL, 1, 0, 'cur_movie_report');
FETCH ALL FROM "cur_movie_report";
COMMIT;


-- 4. TEST MUC 2.4: 2 FUNCTIONS (CURSOR + LOOP + IF) — dung UUID hop le trong 02_
SELECT * FROM public.fn_estimate_movie_ticket_price_range('22222222-2222-4222-8222-222222222201', 20000);
SELECT * FROM public.fn_evaluate_format_performance('21111111-1111-4111-8111-111111111101', 2026);
SELECT * FROM public.fn_evaluate_format_performance('21111111-1111-4111-8111-111111111103', 2026);

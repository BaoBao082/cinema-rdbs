-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 2: MOVIE & FORMAT (Nguyễn Gia Bảo - 2452127)
-- FILE: 06_movie_module_demo_tests.sql
-- Chạy thông suốt từ đầu tới cuối trên DB sạch (sau khi chạy 01 -> 05)
-- Các negative test dùng cờ v_failed để KHÔNG tự nuốt lỗi FAIL
-- =============================================================================

SET client_encoding = 'UTF8';

-- 0. KIỂM TRA SỐ DÒNG DỮ LIỆU MẪU >= 5 DÒNG/BẢNG (MỤC 1.2)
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


-- 1. TEST MỤC 2.1: CRUD STORED PROCEDURES (INSERT, UPDATE, XÓA TRẮNG NULL, DELETE)
DO $$
DECLARE
    v_new_id UUID;
    v_rec    RECORD;
    v_failed BOOLEAN;
BEGIN
    -- 1.1 INSERT thành công + gán genres, actors, formats
    CALL public.sp_insert_movie(
        'Interstellar: Hố Đen Tử Thần (Tái Chiếu)',
        'Hành trình vượt qua lỗ sâu không gian để tìm kiếm hành tinh mới cho nhân loại của nhóm phi hành gia.',
        169, 'T13', DATE '2026-11-15', DATE '2026-12-31', 'now_showing', 'en',
        'Christopher Nolan',
        'https://cdn.cgv.vn/movies/interstellar-poster.jpg',
        'https://www.youtube.com/watch?v=zSWdZVtXT7E',
        ARRAY['Khoa học viễn tưởng', 'Phiêu lưu'],
        ARRAY['Matthew McConaughey', 'Anne Hathaway'],
        ARRAY['700d4f46-ef05-4743-9f44-3488ded67262', 'd2687a66-1cd5-4172-a3c3-442f5f9986eb']::UUID[],
        v_new_id
    );
    RAISE NOTICE '[PASS 1.1] sp_insert_movie đã tạo phim id = %', v_new_id;

    -- 1.2 UPDATE + xóa trắng trailer_url về NULL bằng '' và xóa end_date bằng p_clear_end_date = TRUE
    CALL public.sp_update_movie(
        v_new_id,
        'Interstellar: Phiên Bản IMAX Đặc Biệt',
        'Phiên bản IMAX kỷ niệm 10 năm công chiếu toàn cầu với chất lượng hình ảnh phục dựng 4K.',
        170, 'T13', NULL, NULL, TRUE, NULL, NULL, NULL, NULL, ''
    );
    SELECT title, trailer_url, end_date, total_formats, max_format_surcharge, movie_tier, is_now_showing
    INTO v_rec FROM public.movie WHERE id = v_new_id;
    ASSERT v_rec.trailer_url IS NULL, 'trailer_url phải được xóa về NULL';
    ASSERT v_rec.end_date IS NULL, 'end_date phải được xóa về NULL';
    ASSERT v_rec.movie_tier = 'blockbuster', 'movie_tier phải là blockbuster';
    RAISE NOTICE '[PASS 1.2] sp_update_movie title=%, tier=%, is_now_showing=%',
        v_rec.title, v_rec.movie_tier, v_rec.is_now_showing;

    -- 1.3 DELETE (Hard delete vì chưa có suất chiếu trong showtime)
    CALL public.sp_delete_movie(v_new_id);
    ASSERT NOT EXISTS (SELECT 1 FROM public.movie WHERE id = v_new_id), 'Hard delete phải xóa dòng movie';
    RAISE NOTICE '[PASS 1.3] sp_delete_movie đã xóa cứng phim id = %', v_new_id;

    -- 1.4 Negative tests cho Mục 2.1
    v_failed := FALSE;
    BEGIN
        CALL public.sp_insert_movie('A', 'Mô tả phim đủ dài hơn 10 ký tự hợp lệ.', 120, 'P', DATE '2026-10-01');
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 1.4a] Bắt lỗi tên ngắn: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 1.4a: Không chặn tên phim < 2 ký tự'; END IF;

    v_failed := FALSE;
    BEGIN
        CALL public.sp_insert_movie('Phim Sai Thời Lượng', 'Mô tả phim đủ dài hơn 10 ký tự hợp lệ.', 5, 'P', DATE '2026-10-01');
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 1.4b] Bắt lỗi thời lượng: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 1.4b: Không chặn thời lượng < 15 phút'; END IF;

    v_failed := FALSE;
    BEGIN
        CALL public.sp_insert_movie('Phim Sai Nhãn Tuổi', 'Mô tả phim đủ dài hơn 10 ký tự hợp lệ.', 120, 'R21', DATE '2026-10-01');
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 1.4c] Bắt lỗi nhãn tuổi: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 1.4c: Không chặn nhãn tuổi sai'; END IF;

    v_failed := FALSE;
    BEGIN
        CALL public.sp_delete_movie('00000000-0000-0000-0000-000000000000'::UUID);
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 1.4d] Bắt lỗi xóa UUID không tồn tại: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 1.4d: Không chặn xóa UUID không tồn tại'; END IF;
END;
$$;


-- 2. TEST MỤC 2.2: TRIGGERS (2.2.1 & 2.2.2)

-- 2.2.2: Xem thuộc tính dẫn xuất hiện tại của 3 phim tiêu biểu
SELECT title, duration_minutes, total_formats, max_format_surcharge, movie_tier, is_now_showing
FROM public.movie
WHERE id IN (
    '9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73',
    '5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25',
    'e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47'
)
ORDER BY title;

-- 2.2.2: Test INSERT, UPDATE đổi movie_id, và DELETE trên movie_format + UPDATE trên format
DO $$
DECLARE
    v_tier_mai  VARCHAR;
    v_tier_io2  VARCHAR;
    v_surch_io2 NUMERIC;
BEGIN
    -- Thêm IMAX Laser (55.000đ) cho 'Mai' -> lên blockbuster
    INSERT INTO public.movie_format (movie_id, format_id)
    VALUES ('5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25', 'd2687a66-1cd5-4172-a3c3-442f5f9986eb');
    SELECT movie_tier INTO v_tier_mai FROM public.movie WHERE id = '5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25';
    ASSERT v_tier_mai = 'blockbuster', 'Mai phải lên blockbuster sau khi gán IMAX';

    -- UPDATE đổi movie_id từ 'Mai' sang 'Những Mảnh Ghép Cảm Xúc 2'
    UPDATE public.movie_format
    SET movie_id = 'e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47'
    WHERE movie_id  = '5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25'
      AND format_id = 'd2687a66-1cd5-4172-a3c3-442f5f9986eb';

    SELECT movie_tier INTO v_tier_mai FROM public.movie WHERE id = '5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25';
    SELECT movie_tier INTO v_tier_io2 FROM public.movie WHERE id = 'e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47';
    ASSERT v_tier_mai = 'standard', 'OLD.movie_id (Mai) phải quay về standard';
    ASSERT v_tier_io2 = 'blockbuster', 'NEW.movie_id (Những Mảnh Ghép Cảm Xúc 2) phải lên blockbuster';

    -- Xóa IMAX khỏi 'Những Mảnh Ghép Cảm Xúc 2' -> quay lại featured (2D + 3D)
    DELETE FROM public.movie_format
    WHERE movie_id  = 'e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47'
      AND format_id = 'd2687a66-1cd5-4172-a3c3-442f5f9986eb';
    SELECT movie_tier INTO v_tier_io2 FROM public.movie WHERE id = 'e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47';
    ASSERT v_tier_io2 = 'featured', 'Những Mảnh Ghép Cảm Xúc 2 phải quay lại featured';

    -- Test UPDATE format.surcharge (3D Digital: 30.000đ -> 52.000đ -> trả lại 30.000đ) đồng bộ movie_tier
    UPDATE public.format SET surcharge = 52000 WHERE id = '7f5c7346-f9d2-47e4-85ee-de71bc147f4c';
    SELECT max_format_surcharge, movie_tier INTO v_surch_io2, v_tier_io2
    FROM public.movie WHERE id = 'e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47';
    ASSERT v_surch_io2 = 52000 AND v_tier_io2 = 'blockbuster', 'Trigger trên format phải đồng bộ lên Những Mảnh Ghép Cảm Xúc 2';

    UPDATE public.format SET surcharge = 30000 WHERE id = '7f5c7346-f9d2-47e4-85ee-de71bc147f4c';
    RAISE NOTICE '[PASS 2.2.2] Chuỗi trigger dẫn xuất B1, B2 -> A (INSERT/UPDATE/DELETE movie_format & UPDATE format) hoạt động chính xác.';
END;
$$;

-- 2.2.1: Test chặn vi phạm nghiệp vụ trên movie_format, format và movie
DO $$
DECLARE
    v_failed BOOLEAN;
BEGIN
    -- Case A: Gán định dạng ngừng hoạt động ('35mm Film') cho phim 'Mai'
    v_failed := FALSE;
    BEGIN
        INSERT INTO public.movie_format (movie_id, format_id)
        VALUES ('5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25', 'f4c91e7a-3b62-4d8e-a514-9c2d7e60b831');
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 2.2.1a] Trigger chặn format inactive: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 2.2.1a: Không chặn định dạng inactive'; END IF;

    -- Case B: Gán định dạng cao cấp IMAX Laser (55.000đ) cho phim ngắn 'Khu Vườn Ngôn Từ' (46 phút)
    v_failed := FALSE;
    BEGIN
        INSERT INTO public.movie_format (movie_id, format_id)
        VALUES ('b82d5f47-7a19-4e63-9c48-1d5a7f3e8b94', 'd2687a66-1cd5-4172-a3c3-442f5f9986eb');
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 2.2.1b] Trigger chặn phim ngắn gán IMAX: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 2.2.1b: Không chặn phim < 60 phút gán IMAX'; END IF;

    -- Case C: Nâng giá 2D Digital lên 60.000đ trong khi đang gắn với phim ngắn 'Khu Vườn Ngôn Từ' (46 phút)
    v_failed := FALSE;
    BEGIN
        UPDATE public.format
        SET surcharge = 60000
        WHERE id = '700d4f46-ef05-4743-9f44-3488ded67262';
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 2.2.1c] Trigger chặn UPDATE format.surcharge: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 2.2.1c: Không chặn nâng surcharge >= 50000 trên format đang gắn phim ngắn'; END IF;

    -- Case D: Giảm thời lượng 'Dune 2' xuống 45 phút trong khi đang hỗ trợ IMAX/4DX
    v_failed := FALSE;
    BEGIN
        UPDATE public.movie
        SET duration_minutes = 45
        WHERE id = '9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73';
    EXCEPTION WHEN OTHERS THEN
        v_failed := TRUE;
        RAISE NOTICE '[PASS 2.2.1d] Trigger chặn giảm duration_minutes: %', SQLERRM;
    END;
    IF NOT v_failed THEN RAISE EXCEPTION 'FAIL 2.2.1d: Không chặn giảm duration < 60 khi đang có format >= 50000'; END IF;
END;
$$;


-- 3. TEST MỤC 2.3: 2 STORED PROCEDURES TRUY VẤN HIỂN THỊ DỮ LIỆU
BEGIN;
CALL public.sp_get_movies_with_formats(NULL, NULL, NULL, 'now_showing', 'release_desc', 'cur_movies_formats');
FETCH ALL FROM "cur_movies_formats";
COMMIT;

BEGIN;
CALL public.sp_report_movie_performance(NULL, NULL, NULL, NULL, 1, 0, 'cur_movie_report');
FETCH ALL FROM "cur_movie_report";
COMMIT;


-- 4. TEST MỤC 2.4: 2 FUNCTIONS (CURSOR + LOOP + IF) — dùng UUID hợp lệ trong 02_
SELECT * FROM public.fn_estimate_movie_ticket_price_range('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', 20000);
SELECT * FROM public.fn_evaluate_format_performance('700d4f46-ef05-4743-9f44-3488ded67262', 2026);
SELECT * FROM public.fn_evaluate_format_performance('d2687a66-1cd5-4172-a3c3-442f5f9986eb', 2026);

-- BTL2 - Module 2: Movie & Format
-- Nguyen Gia Bao - 2452127
-- File test & demo bao cao

-- 1. Test Muc 2.1: CRUD Stored Procedures cho bang movie
DO $$
DECLARE
    v_new_id UUID;
BEGIN
    CALL sp_insert_movie(
        'Interstellar Re-release',
        'Hanh trinh vuot qua lo sau khong gian de tim hanh tinh moi cho nhan loai.',
        169, 'T13', '2026-11-15 00:00:00+07', TRUE, 1, 'en,vi', 'US',
        'Khoa hoc vien tuong,Phieu luu', 'Christopher Nolan', 'Matthew McConaughey,Anne Hathaway',
        'https://www.youtube.com/watch?v=zSWdZVtXT7E', 'https://www.cgv.vn/media/interstellar.jpg',
        ARRAY['21111111-1111-4111-8111-111111111101', '21111111-1111-4111-8111-111111111103']::UUID[],
        v_new_id
    );
    RAISE NOTICE 'Created movie id = %', v_new_id;

    CALL sp_update_movie(
        v_new_id,
        'Interstellar IMAX Edition',
        'Phien ban IMAX dac biet ky niem 10 nam cong chieu toan cau.',
        170, 'T13'
    );

    CALL sp_delete_movie(v_new_id);
END;
$$;

-- Case bat loi validation (bo comment tung dong de demo):
-- CALL sp_insert_movie('A', 'Mo ta du dai hon 10 ky tu', 120, 'P', '2026-10-01 00:00:00+07');
-- CALL sp_insert_movie('Phim Sai Thoi Luong', 'Mo ta du dai hon 10 ky tu', 5, 'P', '2026-10-01 00:00:00+07');
-- CALL sp_insert_movie('Phim Sai Nhan', 'Mo ta du dai hon 10 ky tu', 120, 'R21', '2026-10-01 00:00:00+07');
-- CALL sp_delete_movie('00000000-0000-0000-0000-000000000000'::UUID);


-- 2. Test Muc 2.2: Triggers (2.2.1 & 2.2.2)
-- Xem thuoc tinh dan xuat (total_formats, max_format_surcharge, movie_tier) truoc va sau khi them/xoa movie_format
SELECT "name", "duration", "total_formats", "max_format_surcharge", "movie_tier"
FROM "movie"
WHERE "id" IN (
    '22222222-2222-4222-8222-222222222201',
    '22222222-2222-4222-8222-222222222203',
    '22222222-2222-4222-8222-222222222204'
);

-- Them dinh dang IMAX cho phim 'Mai' -> total_formats tang tu 1 len 2, max_format_surcharge len 55000, movie_tier tu len 'blockbuster'
INSERT INTO "movie_format" ("format_id", "movie_id")
VALUES ('21111111-1111-4111-8111-111111111103', '22222222-2222-4222-8222-222222222203')
ON CONFLICT DO NOTHING;

SELECT "name", "total_formats", "max_format_surcharge", "movie_tier"
FROM "movie"
WHERE "id" = '22222222-2222-4222-8222-222222222203';

-- Xoa lai dinh dang IMAX cua 'Mai' -> movie_tier tu quay ve 'standard'
DELETE FROM "movie_format"
WHERE "format_id" = '21111111-1111-4111-8111-111111111103'
  AND "movie_id"  = '22222222-2222-4222-8222-222222222203';

-- Case bat loi Trigger 2.2.1 (bo comment tung dong de demo):
-- Loi 1: Gan dinh dang ngung hoat dong ('35mm Film') cho phim
-- INSERT INTO "movie_format" ("format_id", "movie_id") VALUES ('21111111-1111-4111-8111-111111111106', '22222222-2222-4222-8222-222222222203');
-- Loi 2: Gan dinh dang IMAX cho phim ngan 35 phut
-- INSERT INTO "movie_format" ("format_id", "movie_id") VALUES ('21111111-1111-4111-8111-111111111103', '22222222-2222-4222-8222-222222222206');


-- 3. Test Muc 2.3: 2 Stored Procedures truy van hien thi du lieu
BEGIN;
CALL sp_get_movies_with_formats(NULL, NULL, NULL, TRUE, 'release_desc', 'cur_movies_formats');
FETCH ALL FROM "cur_movies_formats";
COMMIT;

BEGIN;
CALL sp_report_movie_performance(NULL, NULL, NULL, NULL, 1, 0, 'cur_movie_report');
FETCH ALL FROM "cur_movie_report";
COMMIT;


-- 4. Test Muc 2.4: 2 Functions (CURSOR + LOOP + IF)
SELECT * FROM fn_estimate_movie_ticket_price_range('22222222-2222-4222-8222-222222222201', 20000);
-- Test Function 2 tren dinh dang IMAX co suat chieu & doanh thu thuc te (nam 2024 tu seed)
SELECT * FROM fn_evaluate_format_performance('d2687a66-1cd5-4172-a3c3-442f5f9986eb', 2024);
-- Test Function 2 tren dinh dang chua co suat chieu trong nam 2026
SELECT * FROM fn_evaluate_format_performance('21111111-1111-4111-8111-111111111103', 2026);

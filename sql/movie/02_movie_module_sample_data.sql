-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 2: MOVIE & FORMAT (Nguyễn Gia Bảo - 2452127)
-- FILE: 02_movie_module_sample_data.sql
-- =============================================================================

SET client_encoding = 'UTF8';

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. NẠP DỮ LIỆU BẢNG FORMAT (6 ĐỊNH DẠNG CHIẾU PHỔ BIẾN TẠI CGV VIỆT NAM)
-- -----------------------------------------------------------------------------
INSERT INTO public.format (
    id, format_name, description, surcharge, is_active
) VALUES
(
    '700d4f46-ef05-4743-9f44-3488ded67262',
    '2D Digital',
    'Định dạng chiếu kỹ thuật số 2D tiêu chuẩn với hình ảnh sắc nét và âm thanh vòm Dolby 7.1.',
    0.00,
    TRUE
),
(
    '7f5c7346-f9d2-47e4-85ee-de71bc147f4c',
    '3D Digital',
    'Định dạng chiếu 3D nổi sử dụng kính phân cực tạo chiều sâu không gian sống động.',
    30000.00,
    TRUE
),
(
    'd2687a66-1cd5-4172-a3c3-442f5f9986eb',
    'IMAX Laser',
    'Công nghệ máy chiếu Laser 4K kết hợp màn hình cong siêu lớn và hệ thống âm thanh vòm IMAX.',
    55000.00,
    TRUE
),
(
    '3d64f331-6f86-4f59-82cb-c48268d106bc',
    '4DX',
    'Phòng chiếu đa giác quan với ghế chuyển động thủy lực kết hợp hiệu ứng gió, nước, mùi hương và ánh sáng.',
    70000.00,
    TRUE
),
(
    '8ac75f0b-202e-454c-a9b8-5ce5b43a74ba',
    'ScreenX',
    'Công nghệ màn hình mở rộng 270 độ phủ kín 3 mặt tường phòng chiếu cho góc nhìn toàn cảnh.',
    40000.00,
    TRUE
),
(
    'f4c91e7a-3b62-4d8e-a514-9c2d7e60b831',
    '35mm Film',
    'Định dạng phim nhựa 35mm truyền thống (đã ngừng áp dụng tại hệ thống rạp hiện đại).',
    20000.00,
    FALSE
)
ON CONFLICT (id) DO UPDATE SET
    format_name = EXCLUDED.format_name,
    description = EXCLUDED.description,
    surcharge   = EXCLUDED.surcharge,
    is_active   = EXCLUDED.is_active,
    updated_at  = now(),
    deleted_at  = NULL;


-- -----------------------------------------------------------------------------
-- 2. NẠP DỮ LIỆU BẢNG MOVIE (6 PHIM CHIẾU RẠP THỰC TẾ)
-- -----------------------------------------------------------------------------
INSERT INTO public.movie (
    id, title, description, duration_minutes, age_rating, original_language,
    director, poster_url, trailer_url, status, release_date, end_date
) VALUES
(
    '9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73',
    'Dune: Hành Tinh Cát - Phần 2',
    'Paul Atreides hợp nhất với Chani và người Fremen trên hành trình trả thù những kẻ đã hủy diệt gia tộc mình, đối mặt lựa chọn giữa tình yêu và số phận vũ trụ.',
    166,
    'T16',
    'en',
    'Denis Villeneuve',
    'https://cdn.cgv.vn/movies/dune-part-2-poster.jpg',
    'https://www.youtube.com/watch?v=Way9Dexny3w',
    'now_showing',
    DATE '2026-03-01',
    DATE '2026-12-31'
),
(
    'c3f82a59-1e74-4b2d-8c61-7a9e3b5d2f18',
    'Thám Tử Lừng Danh Conan: Ngôi Sao 5 Cánh 1 Triệu Đô',
    'Siêu đạo chích Kaito Kid gửi thư tuyên chiến tại thành phố Hakodate, kéo Conan và Heiji Hattori vào cuộc truy tìm bí ẩn thanh kiếm cổ của nhà Hijikata.',
    111,
    'K',
    'ja',
    'Chika Nagaoka',
    'https://cdn.cgv.vn/movies/conan-movie-27-poster.jpg',
    'https://www.youtube.com/watch?v=C4pG3GbhQZw',
    'now_showing',
    DATE '2026-08-02',
    DATE '2026-12-31'
),
(
    '5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25',
    'Mai',
    'Câu chuyện tình yêu nhiều trắc trở giữa Mai - người phụ nữ gần 40 tuổi mang nhiều tổn thương quá khứ - và chàng nhạc sĩ trẻ Dương giữa lòng Sài Gòn.',
    131,
    'T18',
    'vi',
    'Trấn Thành',
    'https://cdn.cgv.vn/movies/mai-2024-poster.jpg',
    'https://www.youtube.com/watch?v=Yz96EBNwMGw',
    'now_showing',
    DATE '2026-02-10',
    DATE '2026-12-31'
),
(
    'e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47',
    'Những Mảnh Ghép Cảm Xúc 2',
    'Khi Riley bước vào tuổi dậy thì, trụ sở cảm xúc bất ngờ đón chào những thành viên mới đầy hỗn loạn như Lo Âu, Ganh Tị, Xấu Hổ và Chán Nản.',
    96,
    'P',
    'en',
    'Kelsey Mann',
    'https://cdn.cgv.vn/movies/inside-out-2-poster.jpg',
    'https://www.youtube.com/watch?v=LEjhY15eCx0',
    'now_showing',
    DATE '2026-06-14',
    DATE '2026-12-31'
),
(
    '3f9a1c68-4e72-4d5b-a831-5c7d2e9b4f62',
    'Quật Mộ Trùng Ma',
    'Hai pháp sư trẻ cùng thầy phong thủy và chuyên gia tang lễ Hàn Quốc nhận lời khai quật ngôi mộ cổ bí ẩn của một gia tộc giàu có, vô tình giải phóng thế lực đáng sợ.',
    134,
    'T16',
    'ko',
    'Jang Jae-hyun',
    'https://cdn.cgv.vn/movies/exhuma-poster.jpg',
    'https://www.youtube.com/watch?v=7LH-TIcPqks',
    'ended',
    DATE '2026-03-15',
    DATE '2026-06-30'
),
(
    'b82d5f47-7a19-4e63-9c48-1d5a7f3e8b94',
    'Khu Vườn Ngôn Từ',
    'Suất chiếu đặc biệt của tác phẩm hoạt hình ngắn kể về những cuộc gặp gỡ tình cờ dưới cơn mưa mùa hạ tại công viên Shinjuku giữa cậu học sinh Takao và cô gái bí ẩn Yukari.',
    46,
    'P',
    'ja',
    'Makoto Shinkai',
    'https://cdn.cgv.vn/movies/garden-of-words-poster.jpg',
    'https://www.youtube.com/watch?v=FMabhvDoolc',
    'coming_soon',
    DATE '2026-12-20',
    DATE '2027-01-31'
)
ON CONFLICT (id) DO UPDATE SET
    title             = EXCLUDED.title,
    description       = EXCLUDED.description,
    duration_minutes  = EXCLUDED.duration_minutes,
    age_rating        = EXCLUDED.age_rating,
    original_language = EXCLUDED.original_language,
    director          = EXCLUDED.director,
    poster_url        = EXCLUDED.poster_url,
    trailer_url       = EXCLUDED.trailer_url,
    status            = EXCLUDED.status,
    release_date      = EXCLUDED.release_date,
    end_date          = EXCLUDED.end_date,
    updated_at        = now(),
    deleted_at        = NULL;


-- -----------------------------------------------------------------------------
-- 3. NẠP DỮ LIỆU BẢNG MOVIE_FORMAT (12 DÒNG LIÊN KẾT PHIM - ĐỊNH DẠNG CHIẾU)
-- -----------------------------------------------------------------------------
INSERT INTO public.movie_format (movie_id, format_id) VALUES
    -- Dune 2: 2D, IMAX Laser, 4DX, ScreenX -> 4 định dạng, phụ thu cao nhất 70.000đ -> blockbuster
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', '700d4f46-ef05-4743-9f44-3488ded67262'),
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', 'd2687a66-1cd5-4172-a3c3-442f5f9986eb'),
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', '3d64f331-6f86-4f59-82cb-c48268d106bc'),
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', '8ac75f0b-202e-454c-a9b8-5ce5b43a74ba'),
    -- Conan Movie 27: 2D, 4DX -> 2 định dạng, phụ thu cao nhất 70.000đ -> blockbuster
    ('c3f82a59-1e74-4b2d-8c61-7a9e3b5d2f18', '700d4f46-ef05-4743-9f44-3488ded67262'),
    ('c3f82a59-1e74-4b2d-8c61-7a9e3b5d2f18', '3d64f331-6f86-4f59-82cb-c48268d106bc'),
    -- Mai: 2D Digital -> 1 định dạng, phụ thu 0đ -> standard
    ('5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25', '700d4f46-ef05-4743-9f44-3488ded67262'),
    -- Những Mảnh Ghép Cảm Xúc 2: 2D, 3D -> 2 định dạng, phụ thu cao nhất 30.000đ -> featured
    ('e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47', '700d4f46-ef05-4743-9f44-3488ded67262'),
    ('e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47', '7f5c7346-f9d2-47e4-85ee-de71bc147f4c'),
    -- Quật Mộ Trùng Ma: 2D, ScreenX -> 2 định dạng, phụ thu cao nhất 40.000đ -> featured
    ('3f9a1c68-4e72-4d5b-a831-5c7d2e9b4f62', '700d4f46-ef05-4743-9f44-3488ded67262'),
    ('3f9a1c68-4e72-4d5b-a831-5c7d2e9b4f62', '8ac75f0b-202e-454c-a9b8-5ce5b43a74ba'),
    -- Khu Vườn Ngôn Từ (46 phút < 60 phút): chỉ hỗ trợ 2D Digital -> standard
    ('b82d5f47-7a19-4e63-9c48-1d5a7f3e8b94', '700d4f46-ef05-4743-9f44-3488ded67262')
ON CONFLICT (movie_id, format_id) DO NOTHING;


-- -----------------------------------------------------------------------------
-- 4. NẠP DỮ LIỆU BẢNG MOVIE_GENRE (15 DÒNG THỂ LOẠI ĐA TRỊ)
-- -----------------------------------------------------------------------------
INSERT INTO public.movie_genre (movie_id, genre) VALUES
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', 'Khoa học viễn tưởng'),
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', 'Hành động'),
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', 'Phiêu lưu'),
    ('c3f82a59-1e74-4b2d-8c61-7a9e3b5d2f18', 'Hoạt hình'),
    ('c3f82a59-1e74-4b2d-8c61-7a9e3b5d2f18', 'Trinh thám'),
    ('c3f82a59-1e74-4b2d-8c61-7a9e3b5d2f18', 'Hành động'),
    ('5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25', 'Tâm lý'),
    ('5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25', 'Tình cảm'),
    ('e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47', 'Hoạt hình'),
    ('e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47', 'Gia đình'),
    ('e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47', 'Hài hước'),
    ('3f9a1c68-4e72-4d5b-a831-5c7d2e9b4f62', 'Kinh dị'),
    ('3f9a1c68-4e72-4d5b-a831-5c7d2e9b4f62', 'Bí ẩn'),
    ('b82d5f47-7a19-4e63-9c48-1d5a7f3e8b94', 'Hoạt hình'),
    ('b82d5f47-7a19-4e63-9c48-1d5a7f3e8b94', 'Lãng mạn')
ON CONFLICT (movie_id, genre) DO NOTHING;


-- -----------------------------------------------------------------------------
-- 5. NẠP DỮ LIỆU BẢNG MOVIE_ACTOR (18 DÒNG DIỄN VIÊN ĐA TRỊ)
-- -----------------------------------------------------------------------------
INSERT INTO public.movie_actor (movie_id, actor) VALUES
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', 'Timothée Chalamet'),
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', 'Zendaya'),
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', 'Rebecca Ferguson'),
    ('c3f82a59-1e74-4b2d-8c61-7a9e3b5d2f18', 'Minami Takayama'),
    ('c3f82a59-1e74-4b2d-8c61-7a9e3b5d2f18', 'Wakana Yamazaki'),
    ('c3f82a59-1e74-4b2d-8c61-7a9e3b5d2f18', 'Kappei Yamaguchi'),
    ('5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25', 'Phương Anh Đào'),
    ('5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25', 'Tuấn Trần'),
    ('5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25', 'Hồng Đào'),
    ('e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47', 'Amy Poehler'),
    ('e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47', 'Maya Hawke'),
    ('e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47', 'Phyllis Smith'),
    ('3f9a1c68-4e72-4d5b-a831-5c7d2e9b4f62', 'Choi Min-sik'),
    ('3f9a1c68-4e72-4d5b-a831-5c7d2e9b4f62', 'Kim Go-eun'),
    ('3f9a1c68-4e72-4d5b-a831-5c7d2e9b4f62', 'Lee Do-hyun'),
    ('b82d5f47-7a19-4e63-9c48-1d5a7f3e8b94', 'Miyu Irino'),
    ('b82d5f47-7a19-4e63-9c48-1d5a7f3e8b94', 'Kana Hanazawa'),
    ('b82d5f47-7a19-4e63-9c48-1d5a7f3e8b94', 'Fumi Hirano')
ON CONFLICT (movie_id, actor) DO NOTHING;


-- -----------------------------------------------------------------------------
-- 6. NẠP DỮ LIỆU BẢNG MOVIE_IMAGE (12 DÒNG ẢNH QUẢNG BÁ PHIM)
-- -----------------------------------------------------------------------------
INSERT INTO public.movie_image (movie_id, image_order, image_url, image_type) VALUES
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', 1, 'https://cdn.cgv.vn/movies/dune-part-2-poster.jpg', 'poster'),
    ('9a4e7c12-6d3b-48f1-9b5a-2e8c1d4f6a73', 2, 'https://cdn.cgv.vn/movies/dune-part-2-banner.jpg', 'banner'),
    ('c3f82a59-1e74-4b2d-8c61-7a9e3b5d2f18', 1, 'https://cdn.cgv.vn/movies/conan-movie-27-poster.jpg', 'poster'),
    ('c3f82a59-1e74-4b2d-8c61-7a9e3b5d2f18', 2, 'https://cdn.cgv.vn/movies/conan-movie-27-banner.jpg', 'banner'),
    ('5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25', 1, 'https://cdn.cgv.vn/movies/mai-2024-poster.jpg', 'poster'),
    ('5d7b9e31-8a42-4c16-b209-4f6a8c3e7d25', 2, 'https://cdn.cgv.vn/movies/mai-2024-still-01.jpg', 'gallery'),
    ('e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47', 1, 'https://cdn.cgv.vn/movies/inside-out-2-poster.jpg', 'poster'),
    ('e1b64d83-9c25-4a7f-83d4-6b2f9e5a1c47', 2, 'https://cdn.cgv.vn/movies/inside-out-2-backdrop.jpg', 'backdrop'),
    ('3f9a1c68-4e72-4d5b-a831-5c7d2e9b4f62', 1, 'https://cdn.cgv.vn/movies/exhuma-poster.jpg', 'poster'),
    ('3f9a1c68-4e72-4d5b-a831-5c7d2e9b4f62', 2, 'https://cdn.cgv.vn/movies/exhuma-gallery-01.jpg', 'gallery'),
    ('b82d5f47-7a19-4e63-9c48-1d5a7f3e8b94', 1, 'https://cdn.cgv.vn/movies/garden-of-words-poster.jpg', 'poster'),
    ('b82d5f47-7a19-4e63-9c48-1d5a7f3e8b94', 2, 'https://cdn.cgv.vn/movies/garden-of-words-backdrop.jpg', 'backdrop')
ON CONFLICT (movie_id, image_order) DO UPDATE SET
    image_url  = EXCLUDED.image_url,
    image_type = EXCLUDED.image_type;


-- -----------------------------------------------------------------------------
-- 7. ĐỒNG BỘ THUỘC TÍNH DẪN XUẤT SAU KHI NẠP DỮ LIỆU (B1, B2 -> A & is_now_showing)
-- -----------------------------------------------------------------------------
WITH format_agg AS (
    SELECT
        m.id AS movie_id,
        COUNT(f.id)::INT AS total_formats,
        COALESCE(MAX(f.surcharge), 0.00)::NUMERIC(12, 2) AS max_format_surcharge
    FROM public.movie m
    LEFT JOIN public.movie_format mf ON mf.movie_id = m.id
    LEFT JOIN public.format f
        ON f.id = mf.format_id
       AND f.is_active IS TRUE
       AND f.deleted_at IS NULL
    WHERE m.deleted_at IS NULL
    GROUP BY m.id
)
UPDATE public.movie m
SET is_now_showing = (
        m.deleted_at IS NULL
        AND m.status = 'now_showing'::public.movie_status_enum
        AND m.release_date <= (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE
        AND (m.end_date IS NULL OR m.end_date >= (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE)
    ),
    total_formats        = fa.total_formats,
    max_format_surcharge = fa.max_format_surcharge,
    movie_tier           = CASE
        WHEN fa.total_formats >= 3 OR fa.max_format_surcharge >= 50000 THEN 'blockbuster'
        WHEN fa.total_formats >= 2 OR fa.max_format_surcharge >= 30000 THEN 'featured'
        ELSE 'standard'
    END,
    updated_at           = now()
FROM format_agg fa
WHERE m.id = fa.movie_id;

COMMIT;

-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 2: MOVIE & FORMAT (Nguyễn Gia Bảo - 2452127)
-- FILE: 02_movie_module_sample_data.sql
-- YÊU CẦU: Mục 1.2 - Dữ liệu mẫu thực tế, có ý nghĩa (>= 5 dòng/bảng cho 6 bảng)
-- Các bảng: format, movie, movie_format, movie_genre, movie_actor, movie_image
-- Chạy lại nhiều lần an toàn (idempotent) với BEGIN ... COMMIT và ON CONFLICT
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
    '21111111-1111-4111-8111-111111111101',
    '2D Digital',
    'Định dạng chiếu kỹ thuật số 2D tiêu chuẩn với hình ảnh sắc nét và âm thanh vòm Dolby 7.1.',
    0.00,
    TRUE
),
(
    '21111111-1111-4111-8111-111111111102',
    '3D Digital',
    'Định dạng chiếu 3D nổi sử dụng kính phân cực tạo chiều sâu không gian sống động.',
    30000.00,
    TRUE
),
(
    '21111111-1111-4111-8111-111111111103',
    'IMAX Laser',
    'Công nghệ máy chiếu Laser 4K kết hợp màn hình cong siêu lớn và hệ thống âm thanh vòm IMAX.',
    55000.00,
    TRUE
),
(
    '21111111-1111-4111-8111-111111111104',
    '4DX',
    'Phòng chiếu đa giác quan với ghế chuyển động thủy lực kết hợp hiệu ứng gió, nước, mùi hương và ánh sáng.',
    70000.00,
    TRUE
),
(
    '21111111-1111-4111-8111-111111111105',
    'ScreenX',
    'Công nghệ màn hình mở rộng 270 độ phủ kín 3 mặt tường phòng chiếu cho góc nhìn toàn cảnh.',
    40000.00,
    TRUE
),
(
    '21111111-1111-4111-8111-111111111106',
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
    '22222222-2222-4222-8222-222222222201',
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
    '22222222-2222-4222-8222-222222222202',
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
    '22222222-2222-4222-8222-222222222203',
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
    '22222222-2222-4222-8222-222222222204',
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
    '22222222-2222-4222-8222-222222222205',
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
    '22222222-2222-4222-8222-222222222206',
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
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111104'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111105'),
    -- Conan Movie 27: 2D, 4DX -> 2 định dạng, phụ thu cao nhất 70.000đ -> blockbuster
    ('22222222-2222-4222-8222-222222222202', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222202', '21111111-1111-4111-8111-111111111104'),
    -- Mai: 2D Digital -> 1 định dạng, phụ thu 0đ -> standard
    ('22222222-2222-4222-8222-222222222203', '21111111-1111-4111-8111-111111111101'),
    -- Những Mảnh Ghép Cảm Xúc 2: 2D, 3D -> 2 định dạng, phụ thu cao nhất 30.000đ -> featured
    ('22222222-2222-4222-8222-222222222204', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222204', '21111111-1111-4111-8111-111111111102'),
    -- Quật Mộ Trùng Ma: 2D, ScreenX -> 2 định dạng, phụ thu cao nhất 40.000đ -> featured
    ('22222222-2222-4222-8222-222222222205', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222205', '21111111-1111-4111-8111-111111111105'),
    -- Khu Vườn Ngôn Từ (46 phút < 60 phút): chỉ hỗ trợ 2D Digital -> standard
    ('22222222-2222-4222-8222-222222222206', '21111111-1111-4111-8111-111111111101')
ON CONFLICT (movie_id, format_id) DO NOTHING;


-- -----------------------------------------------------------------------------
-- 4. NẠP DỮ LIỆU BẢNG MOVIE_GENRE (15 DÒNG THỂ LOẠI ĐA TRỊ)
-- -----------------------------------------------------------------------------
INSERT INTO public.movie_genre (movie_id, genre) VALUES
    ('22222222-2222-4222-8222-222222222201', 'Khoa học viễn tưởng'),
    ('22222222-2222-4222-8222-222222222201', 'Hành động'),
    ('22222222-2222-4222-8222-222222222201', 'Phiêu lưu'),
    ('22222222-2222-4222-8222-222222222202', 'Hoạt hình'),
    ('22222222-2222-4222-8222-222222222202', 'Trinh thám'),
    ('22222222-2222-4222-8222-222222222202', 'Hành động'),
    ('22222222-2222-4222-8222-222222222203', 'Tâm lý'),
    ('22222222-2222-4222-8222-222222222203', 'Tình cảm'),
    ('22222222-2222-4222-8222-222222222204', 'Hoạt hình'),
    ('22222222-2222-4222-8222-222222222204', 'Gia đình'),
    ('22222222-2222-4222-8222-222222222204', 'Hài hước'),
    ('22222222-2222-4222-8222-222222222205', 'Kinh dị'),
    ('22222222-2222-4222-8222-222222222205', 'Bí ẩn'),
    ('22222222-2222-4222-8222-222222222206', 'Hoạt hình'),
    ('22222222-2222-4222-8222-222222222206', 'Lãng mạn')
ON CONFLICT (movie_id, genre) DO NOTHING;


-- -----------------------------------------------------------------------------
-- 5. NẠP DỮ LIỆU BẢNG MOVIE_ACTOR (18 DÒNG DIỄN VIÊN ĐA TRỊ)
-- -----------------------------------------------------------------------------
INSERT INTO public.movie_actor (movie_id, actor) VALUES
    ('22222222-2222-4222-8222-222222222201', 'Timothée Chalamet'),
    ('22222222-2222-4222-8222-222222222201', 'Zendaya'),
    ('22222222-2222-4222-8222-222222222201', 'Rebecca Ferguson'),
    ('22222222-2222-4222-8222-222222222202', 'Minami Takayama'),
    ('22222222-2222-4222-8222-222222222202', 'Wakana Yamazaki'),
    ('22222222-2222-4222-8222-222222222202', 'Kappei Yamaguchi'),
    ('22222222-2222-4222-8222-222222222203', 'Phương Anh Đào'),
    ('22222222-2222-4222-8222-222222222203', 'Tuấn Trần'),
    ('22222222-2222-4222-8222-222222222203', 'Hồng Đào'),
    ('22222222-2222-4222-8222-222222222204', 'Amy Poehler'),
    ('22222222-2222-4222-8222-222222222204', 'Maya Hawke'),
    ('22222222-2222-4222-8222-222222222204', 'Phyllis Smith'),
    ('22222222-2222-4222-8222-222222222205', 'Choi Min-sik'),
    ('22222222-2222-4222-8222-222222222205', 'Kim Go-eun'),
    ('22222222-2222-4222-8222-222222222205', 'Lee Do-hyun'),
    ('22222222-2222-4222-8222-222222222206', 'Miyu Irino'),
    ('22222222-2222-4222-8222-222222222206', 'Kana Hanazawa'),
    ('22222222-2222-4222-8222-222222222206', 'Fumi Hirano')
ON CONFLICT (movie_id, actor) DO NOTHING;


-- -----------------------------------------------------------------------------
-- 6. NẠP DỮ LIỆU BẢNG MOVIE_IMAGE (12 DÒNG ẢNH QUẢNG BÁ PHIM)
-- -----------------------------------------------------------------------------
INSERT INTO public.movie_image (movie_id, image_order, image_url, image_type) VALUES
    ('22222222-2222-4222-8222-222222222201', 1, 'https://cdn.cgv.vn/movies/dune-part-2-poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222201', 2, 'https://cdn.cgv.vn/movies/dune-part-2-banner.jpg', 'banner'),
    ('22222222-2222-4222-8222-222222222202', 1, 'https://cdn.cgv.vn/movies/conan-movie-27-poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222202', 2, 'https://cdn.cgv.vn/movies/conan-movie-27-banner.jpg', 'banner'),
    ('22222222-2222-4222-8222-222222222203', 1, 'https://cdn.cgv.vn/movies/mai-2024-poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222203', 2, 'https://cdn.cgv.vn/movies/mai-2024-still-01.jpg', 'gallery'),
    ('22222222-2222-4222-8222-222222222204', 1, 'https://cdn.cgv.vn/movies/inside-out-2-poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222204', 2, 'https://cdn.cgv.vn/movies/inside-out-2-backdrop.jpg', 'backdrop'),
    ('22222222-2222-4222-8222-222222222205', 1, 'https://cdn.cgv.vn/movies/exhuma-poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222205', 2, 'https://cdn.cgv.vn/movies/exhuma-gallery-01.jpg', 'gallery'),
    ('22222222-2222-4222-8222-222222222206', 1, 'https://cdn.cgv.vn/movies/garden-of-words-poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222206', 2, 'https://cdn.cgv.vn/movies/garden-of-words-backdrop.jpg', 'backdrop')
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

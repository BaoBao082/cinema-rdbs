-- =============================================================================
-- BTL2 - MODULE 2: MOVIE & FORMAT (Nguyen Gia Bao - 2452127)
-- FILE: 02_movie_module_sample_data.sql
-- MUC 1.2: Du lieu mau >= 5 dong/bang cho tat ca 6 bang thuoc Phan he Movie & Format
-- Chay lai nhieu lan an toan (idempotent) nho ON CONFLICT ... DO NOTHING
-- =============================================================================

SET client_encoding = 'UTF8';

-- 1. Bang FORMAT (6 dinh dang chieu)
INSERT INTO public.format (id, format_name, description, surcharge, is_active)
VALUES
    ('21111111-1111-4111-8111-111111111101', '2D Digital',  'Dinh dang chieu 2D tieu chuan', 0.00, TRUE),
    ('21111111-1111-4111-8111-111111111102', '3D Digital',  'Dinh dang chieu 3D su dung kinh phan cuc', 30000.00, TRUE),
    ('21111111-1111-4111-8111-111111111103', 'IMAX Laser',  'Man hinh cong sieu lon cung am thanh vom IMAX', 55000.00, TRUE),
    ('21111111-1111-4111-8111-111111111104', '4DX Motion',  'Ghe chuyen dong ket hop hieu ung moi truong 4D', 70000.00, TRUE),
    ('21111111-1111-4111-8111-111111111105', 'ScreenX 270', 'Man hinh mo rong 270 do bao quanh phong chieu', 40000.00, TRUE),
    ('21111111-1111-4111-8111-111111111106', '35mm Film',   'Dinh dang phim nhua cu da ngung ap dung', 20000.00, FALSE)
ON CONFLICT (id) DO NOTHING;

-- 2. Bang MOVIE (6 phim thuc te)
INSERT INTO public.movie (
    id, title, description, duration_minutes, age_rating, original_language,
    director, poster_url, trailer_url, status, release_date, end_date
)
VALUES
    (
        '22222222-2222-4222-8222-222222222201',
        'Dune: Hanh Tinh Cat - Phan 2',
        'Paul Atreides hop nhat voi nguoi Fremen tren hanh trinh tra thu nhung ke huy diet gia toc minh.',
        166, 'T16', 'en', 'Denis Villeneuve',
        'https://www.cgv.vn/media/catalog/dune2.jpg',
        'https://www.youtube.com/watch?v=Way9Dexny3w',
        'now_showing', DATE '2026-03-01', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222202',
        'Conan Movie 27: Ngoi Sao 5 Canh 1 Trieu Do',
        'Kaito Kid gui thu tuyen chien tai Hakodate va vuong vao bi an thanh kiem co cua nha Hijikata.',
        111, 'K', 'ja', 'Chika Nagaoka',
        'https://www.cgv.vn/media/catalog/conan27.jpg',
        'https://www.youtube.com/watch?v=conan27',
        'now_showing', DATE '2026-08-02', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222203',
        'Mai',
        'Cau chuyen tinh yeu nhieu trac tro giua Mai va Duong giua long Sai Gon nhieu dinh kien.',
        131, 'T18', 'vi', 'Tran Thanh',
        'https://www.cgv.vn/media/catalog/mai.jpg',
        'https://www.youtube.com/watch?v=mai_trailer',
        'now_showing', DATE '2026-02-10', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222204',
        'Inside Out 2: Nhung Manh Ghep Cam Xuc 2',
        'Riley buoc vao tuoi day thi va trung tam cam xuc don chao them Lo Au cung nhieu cam xuc moi.',
        96, 'P', 'en', 'Kelsey Mann',
        'https://www.cgv.vn/media/catalog/insideout2.jpg',
        'https://www.youtube.com/watch?v=LEjhY15eCx0',
        'now_showing', DATE '2026-06-14', DATE '2026-12-31'
    ),
    (
        '22222222-2222-4222-8222-222222222205',
        'Exhuma: Quat Mo Trung Ma',
        'Nhom phap su va thay phong thuy Han Quoc mo khoa ngoi mo co bi nguyen rua cua mot gia toc giau co.',
        134, 'T16', 'ko', 'Jang Jae-hyun',
        'https://www.cgv.vn/media/catalog/exhuma.jpg',
        'https://www.youtube.com/watch?v=exhuma_trailer',
        'ended', DATE '2026-03-15', DATE '2026-06-30'
    ),
    (
        '22222222-2222-4222-8222-222222222206',
        'Phim Ngan Doc Lap: Sai Gon Mua',
        'Phim ngan nghe thuat ke ve mot buoi chieu mua tai quan 10 TP.HCM.',
        35, 'P', 'vi', 'Nguyen Minh Khoi',
        'https://www.cgv.vn/media/catalog/sgmua.jpg',
        'https://www.youtube.com/watch?v=sgmua',
        'coming_soon', DATE '2026-12-20', DATE '2027-01-31'
    )
ON CONFLICT (id) DO NOTHING;

-- 3. Bang MOVIE_FORMAT (12 dong lien ket phim - dinh dang chieu)
INSERT INTO public.movie_format (movie_id, format_id)
VALUES
    -- Dune 2: 2D, IMAX, 4DX, ScreenX -> 4 dinh dang, max 70000 -> blockbuster
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111103'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111104'),
    ('22222222-2222-4222-8222-222222222201', '21111111-1111-4111-8111-111111111105'),
    -- Conan 27: 2D, 4DX -> 2 dinh dang, max 70000 -> blockbuster
    ('22222222-2222-4222-8222-222222222202', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222202', '21111111-1111-4111-8111-111111111104'),
    -- Mai: 2D -> 1 dinh dang, max 0 -> standard
    ('22222222-2222-4222-8222-222222222203', '21111111-1111-4111-8111-111111111101'),
    -- Inside Out 2: 2D, 3D -> 2 dinh dang, max 30000 -> featured
    ('22222222-2222-4222-8222-222222222204', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222204', '21111111-1111-4111-8111-111111111102'),
    -- Exhuma: 2D, ScreenX -> 2 dinh dang, max 40000 -> featured
    ('22222222-2222-4222-8222-222222222205', '21111111-1111-4111-8111-111111111101'),
    ('22222222-2222-4222-8222-222222222205', '21111111-1111-4111-8111-111111111105'),
    -- Phim ngan 35 phut: chi 2D -> 1 dinh dang, max 0 -> standard
    ('22222222-2222-4222-8222-222222222206', '21111111-1111-4111-8111-111111111101')
ON CONFLICT (movie_id, format_id) DO NOTHING;

-- 4. Bang MOVIE_GENRE (12 dong)
INSERT INTO public.movie_genre (movie_id, genre)
VALUES
    ('22222222-2222-4222-8222-222222222201', 'Khoa hoc vien tuong'),
    ('22222222-2222-4222-8222-222222222201', 'Hanh dong'),
    ('22222222-2222-4222-8222-222222222201', 'Phieu luu'),
    ('22222222-2222-4222-8222-222222222202', 'Hoat hinh'),
    ('22222222-2222-4222-8222-222222222202', 'Trinh tham'),
    ('22222222-2222-4222-8222-222222222203', 'Tam ly'),
    ('22222222-2222-4222-8222-222222222203', 'Tinh cam'),
    ('22222222-2222-4222-8222-222222222204', 'Hoat hinh'),
    ('22222222-2222-4222-8222-222222222204', 'Gia dinh'),
    ('22222222-2222-4222-8222-222222222205', 'Kinh di'),
    ('22222222-2222-4222-8222-222222222205', 'Bi an'),
    ('22222222-2222-4222-8222-222222222206', 'Nghe thuat')
ON CONFLICT (movie_id, genre) DO NOTHING;

-- 5. Bang MOVIE_ACTOR (12 dong)
INSERT INTO public.movie_actor (movie_id, actor)
VALUES
    ('22222222-2222-4222-8222-222222222201', 'Timothee Chalamet'),
    ('22222222-2222-4222-8222-222222222201', 'Zendaya'),
    ('22222222-2222-4222-8222-222222222202', 'Minami Takayama'),
    ('22222222-2222-4222-8222-222222222202', 'Wakana Yamazaki'),
    ('22222222-2222-4222-8222-222222222203', 'Phuong Anh Dao'),
    ('22222222-2222-4222-8222-222222222203', 'Tuan Tran'),
    ('22222222-2222-4222-8222-222222222204', 'Amy Poehler'),
    ('22222222-2222-4222-8222-222222222204', 'Maya Hawke'),
    ('22222222-2222-4222-8222-222222222205', 'Choi Min-sik'),
    ('22222222-2222-4222-8222-222222222205', 'Kim Go-eun'),
    ('22222222-2222-4222-8222-222222222206', 'Le Thanh Tu'),
    ('22222222-2222-4222-8222-222222222206', 'Tran Gia Huy')
ON CONFLICT (movie_id, actor) DO NOTHING;

-- 6. Bang MOVIE_IMAGE (8 dong)
INSERT INTO public.movie_image (movie_id, image_order, image_url, image_type)
VALUES
    ('22222222-2222-4222-8222-222222222201', 1, 'https://www.cgv.vn/media/catalog/dune2_poster.jpg',   'poster'),
    ('22222222-2222-4222-8222-222222222201', 2, 'https://www.cgv.vn/media/catalog/dune2_banner.jpg',   'banner'),
    ('22222222-2222-4222-8222-222222222202', 1, 'https://www.cgv.vn/media/catalog/conan27_poster.jpg', 'poster'),
    ('22222222-2222-4222-8222-222222222203', 1, 'https://www.cgv.vn/media/catalog/mai_poster.jpg',     'poster'),
    ('22222222-2222-4222-8222-222222222203', 2, 'https://www.cgv.vn/media/catalog/mai_still1.jpg',     'gallery'),
    ('22222222-2222-4222-8222-222222222204', 1, 'https://www.cgv.vn/media/catalog/insideout2_p.jpg',   'poster'),
    ('22222222-2222-4222-8222-222222222205', 1, 'https://www.cgv.vn/media/catalog/exhuma_poster.jpg',  'poster'),
    ('22222222-2222-4222-8222-222222222206', 1, 'https://www.cgv.vn/media/catalog/sgmua_poster.jpg',   'poster')
ON CONFLICT (movie_id, image_order) DO NOTHING;

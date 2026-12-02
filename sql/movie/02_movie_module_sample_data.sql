-- BTL2 - Module 2: Movie & Format
-- Nguyen Gia Bao - 2452127
-- Muc 1.2: Du lieu mau >= 5 dong/bang cho format, movie, movie_format

-- 1. Du lieu mau bang format (6 dinh dang chieu)
INSERT INTO "format" ("id", "name", "description", "price", "is_active")
VALUES
    ('21111111-1111-4111-8111-111111111101', '2D Digital', 'Dinh dang chieu 2D tieu chuan', 0, true),
    ('21111111-1111-4111-8111-111111111102', '3D Digital', 'Dinh dang chieu 3D su dung kinh phan cuc', 30000, true),
    ('21111111-1111-4111-8111-111111111103', 'IMAX Laser', 'Man hinh cong sieu lon cung am thanh vom IMAX', 55000, true),
    ('21111111-1111-4111-8111-111111111104', '4DX Motion', 'Ghe chuyen dong ket hop hieu ung moi truong 4D', 70000, true),
    ('21111111-1111-4111-8111-111111111105', 'ScreenX 270', 'Man hinh mo rong 270 do bao quanh phong chieu', 40000, true),
    ('21111111-1111-4111-8111-111111111106', '35mm Film', 'Dinh dang phim nhua cu da ngung ap dung', 20000, false)
ON CONFLICT ("id") DO NOTHING;

-- 2. Du lieu mau bang movie (6 phim thuc te)
INSERT INTO "movie" (
    "id", "name", "description", "duration", "rated", "is_active", "display_order",
    "languages", "release_date", "countries", "genres", "directors", "actors",
    "trailer_url", "poster_url"
)
VALUES
    (
        '22222222-2222-4222-8222-222222222201',
        'Dune: Hanh Tinh Cat - Phan 2',
        'Paul Atreides hop nhat voi nguoi Fremen tren hanh trinh tra thu nhung ke huy diet gia toc minh.',
        166, 'T16', true, 1,
        'en,vi', '2026-03-01 00:00:00+07', 'US', 'Khoa hoc vien tuong,Hanh dong,Phieu luu',
        'Denis Villeneuve', 'Timothee Chalamet,Zendaya,Rebecca Ferguson',
        'https://www.youtube.com/watch?v=Way9Dexny3w', 'https://www.cgv.vn/media/catalog/dune2.jpg'
    ),
    (
        '22222222-2222-4222-8222-222222222202',
        'Conan Movie 27: Ngoi Sao 5 Canh 1 Trieu Do',
        'Kaito Kid gui thu tuyen chien tai Hakodate va vuong vao bi an thanh kiem co cua nha Hijikata.',
        111, 'K', true, 2,
        'ja,vi', '2026-08-02 00:00:00+07', 'JP', 'Hoat hinh,Trinh tham,Hanh dong',
        'Chika Nagaoka', 'Minami Takayama,Wakana Yamazaki,Ryo Horikawa',
        'https://www.youtube.com/watch?v=conan27', 'https://www.cgv.vn/media/catalog/conan27.jpg'
    ),
    (
        '22222222-2222-4222-8222-222222222203',
        'Mai',
        'Cau chuyen tinh yeu nhieu trac tro giua Mai va Duong giua long Sai Gon nhieu dinh kien.',
        131, 'T18', true, 3,
        'vi', '2026-02-10 00:00:00+07', 'VN', 'Tam ly,Tinh cam',
        'Tran Thanh', 'Phuong Anh Dao,Tuan Tran,Hong Dao',
        'https://www.youtube.com/watch?v=mai_trailer', 'https://www.cgv.vn/media/catalog/mai.jpg'
    ),
    (
        '22222222-2222-4222-8222-222222222204',
        'Inside Out 2: Nhung Manh Ghep Cam Xuc 2',
        'Riley buoc vao tuoi day thi va trung tam cam xuc don chao them Lo Au cung nhieu cam xuc moi.',
        96, 'P', true, 4,
        'en,vi', '2026-06-14 00:00:00+07', 'US', 'Hoat hinh,Gia dinh,Hai',
        'Kelsey Mann', 'Amy Poehler,Maya Hawke,Phyllis Smith',
        'https://www.youtube.com/watch?v=LEjhY15eCx0', 'https://www.cgv.vn/media/catalog/insideout2.jpg'
    ),
    (
        '22222222-2222-4222-8222-222222222205',
        'Exhuma: Quat Mo Trung Ma',
        'Nhom phap su va thay phong thuy Han Quoc mo khoa ngoi mo co bi nguyen rua cua mot gia toc giau co.',
        134, 'T16', true, 5,
        'ko,vi', '2026-03-15 00:00:00+07', 'KR', 'Kinh di,Bi an',
        'Jang Jae-hyun', 'Choi Min-sik,Kim Go-eun,Yoo Hae-jin,Lee Do-hyun',
        'https://www.youtube.com/watch?v=exhuma_trailer', 'https://www.cgv.vn/media/catalog/exhuma.jpg'
    ),
    (
        '22222222-2222-4222-8222-222222222206',
        'Phim Ngan Doc Lap: Sai Gon Mua',
        'Phim ngan nghe thuat ke ve mot buoi chieu mua tai quan 10 TP.HCM.',
        35, 'P', true, 6,
        'vi', '2026-09-20 00:00:00+07', 'VN', 'Tam ly,Nghe thuat',
        'Nguyen Minh Khoi', 'Le Thanh Tu,Tran Gia Huy',
        'https://www.youtube.com/watch?v=sgmua', 'https://www.cgv.vn/media/catalog/sgmua.jpg'
    )
ON CONFLICT ("id") DO NOTHING;

-- 3. Du lieu mau bang movie_format (11 dong lien ket phim - dinh dang chieu)
INSERT INTO "movie_format" ("format_id", "movie_id")
VALUES
    -- Dune 2: 2D, IMAX, 4DX, ScreenX
    ('21111111-1111-4111-8111-111111111101', '22222222-2222-4222-8222-222222222201'),
    ('21111111-1111-4111-8111-111111111103', '22222222-2222-4222-8222-222222222201'),
    ('21111111-1111-4111-8111-111111111104', '22222222-2222-4222-8222-222222222201'),
    ('21111111-1111-4111-8111-111111111105', '22222222-2222-4222-8222-222222222201'),
    -- Conan 27: 2D, 4DX
    ('21111111-1111-4111-8111-111111111101', '22222222-2222-4222-8222-222222222202'),
    ('21111111-1111-4111-8111-111111111104', '22222222-2222-4222-8222-222222222202'),
    -- Mai: 2D
    ('21111111-1111-4111-8111-111111111101', '22222222-2222-4222-8222-222222222203'),
    -- Inside Out 2: 2D, 3D
    ('21111111-1111-4111-8111-111111111101', '22222222-2222-4222-8222-222222222204'),
    ('21111111-1111-4111-8111-111111111102', '22222222-2222-4222-8222-222222222204'),
    -- Exhuma: 2D, ScreenX
    ('21111111-1111-4111-8111-111111111101', '22222222-2222-4222-8222-222222222205'),
    ('21111111-1111-4111-8111-111111111105', '22222222-2222-4222-8222-222222222205'),
    -- Phim ngan 35 phut: chi 2D
    ('21111111-1111-4111-8111-111111111101', '22222222-2222-4222-8222-222222222206')
ON CONFLICT ("format_id", "movie_id") DO NOTHING;

-- Lien ket them dinh dang cho cac phim da co san tu file seed/dump (neu ton tai)
INSERT INTO "movie_format" ("format_id", "movie_id")
SELECT f."id", m."id"
FROM "movie" m
JOIN "format" f ON f."name" IN ('2D', 'IMAX')
WHERE m."deleted_at" IS NULL
  AND m."duration" >= 60
  AND f."is_active" = true
  AND f."deleted_at" IS NULL
  AND NOT EXISTS (
      SELECT 1 FROM "movie_format" mf WHERE mf."movie_id" = m."id"
  )
ON CONFLICT ("format_id", "movie_id") DO NOTHING;

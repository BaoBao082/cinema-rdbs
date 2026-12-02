SET client_encoding = 'UTF8';

BEGIN;

-- 1. NẠP DỮ LIỆU BẢNG TYPE (ĐÚNG 4 PHÂN LỚP RỜI NHAU TRONG EERD)
--    * standard : chỉ điền armrest_type
--    * vip      : chỉ điền recline_angle, has_usb_port
--    * sweetbox : chỉ điền has_divider
--    * deluxe   : chỉ điền footrest_type

INSERT INTO public.type (
    id, name, surcharge, seat_category, armrest_type,
    recline_angle, has_usb_port, has_divider, footrest_type
) VALUES
(
    '22222222-2222-4222-a222-222222222201',
    'Ghế thường', 0.00, 'standard'::public.type_seat_category_enum,
    'Fixed Plastic', NULL, NULL, NULL, NULL
),
(
    '22222222-2222-4222-a222-222222222202',
    'Ghế VIP', 20000.00, 'vip'::public.type_seat_category_enum,
    NULL, 120, TRUE, NULL, NULL
),
(
    '22222222-2222-4222-a222-222222222203',
    'Ghế đôi Sweetbox', 45000.00, 'sweetbox'::public.type_seat_category_enum,
    NULL, NULL, NULL, TRUE, NULL
),
(
    '22222222-2222-4222-a222-222222222204',
    'Ghế Deluxe', 60000.00, 'deluxe'::public.type_seat_category_enum,
    NULL, NULL, NULL, NULL, 'Motorized Legrest'
)
ON CONFLICT (id) DO UPDATE SET
    name          = EXCLUDED.name,
    surcharge     = EXCLUDED.surcharge,
    seat_category = EXCLUDED.seat_category,
    armrest_type  = EXCLUDED.armrest_type,
    recline_angle = EXCLUDED.recline_angle,
    has_usb_port  = EXCLUDED.has_usb_port,
    has_divider   = EXCLUDED.has_divider,
    footrest_type = EXCLUDED.footrest_type,
    updated_at    = now(),
    deleted_at    = NULL;



-- 2. NẠP DỮ LIỆU BẢNG CINEMA (7 CỤM RẠP TP.HCM ĐỊA CHỈ 2 CẤP >= 5 DÒNG)

INSERT INTO public.cinema (
    id, name, house_number, street, district, city,
    phone, description, lat, long, is_active, link_ggmap
) VALUES
(
    '11111111-1111-4111-a111-111111111101',
    'CGV Sư Vạn Hạnh', '11', 'Sư Vạn Hạnh', 'Phường Hoà Hưng', 'TP.HCM',
    '19001530', 'Cụm rạp lớn tích hợp IMAX & 4DX',
    10.7769, 106.6673, TRUE, 'https://maps.google.com/?q=10.7769,106.6673'
),
(
    '11111111-1111-4111-a111-111111111102',
    'CGV Landmark 81', '720A', 'Điện Biên Phủ', 'Phường Thạnh Mỹ Tây', 'TP.HCM',
    '19001530', 'Cụm rạp cao cấp tích hợp IMAX, 4DX và phòng chiếu 3D',
    10.7950, 106.7218, TRUE, 'https://maps.google.com/?q=10.7950,106.7218'
),
(
    '11111111-1111-4111-a111-111111111103',
    'CGV SC VivoCity', '1058', 'Nguyễn Văn Linh', 'Phường Tân Hưng', 'TP.HCM',
    '19001530', 'Cụm rạp IMAX và 4DX khu Nam Sài Gòn',
    10.7289, 106.7001, TRUE, 'https://maps.google.com/?q=10.7289,106.7001'
),
(
    '11111111-1111-4111-a111-111111111104',
    'CGV Hùng Vương Plaza', '126', 'Hồng Bàng', 'Phường Chợ Lớn', 'TP.HCM',
    '19001530', 'Cụm rạp IMAX và phòng chiếu tiêu chuẩn khu Chợ Lớn',
    10.7554, 106.6657, TRUE, 'https://maps.google.com/?q=10.7554,106.6657'
),
(
    '11111111-1111-4111-a111-111111111105',
    'CGV Giga Mall', '240', 'Phạm Văn Đồng', 'Phường Hiệp Bình', 'TP.HCM',
    '19001530', 'Tổ hợp giải trí Phạm Văn Đồng với phòng chiếu 4DX',
    10.8277, 106.7197, TRUE, 'https://maps.google.com/?q=10.8277,106.7197'
),
(
    '11111111-1111-4111-a111-111111111106',
    'CGV Vincom Thủ Đức', '216', 'Võ Văn Ngân', 'Phường Thủ Đức', 'TP.HCM',
    '19001530', 'CGV trung tâm khu vực Thủ Đức',
    10.8517, 106.7621, TRUE, 'https://maps.google.com/?q=10.8517,106.7621'
),
(
    '11111111-1111-4111-a111-111111111107',
    'CGV Pearl Plaza', '561A', 'Điện Biên Phủ', 'Phường Thạnh Mỹ Tây', 'TP.HCM',
    '19001530', 'Cụm rạp tiêu chuẩn quốc tế',
    10.7981, 106.7190, TRUE, 'https://maps.google.com/?q=10.7981,106.7190'
)
ON CONFLICT (id) DO UPDATE SET
    name         = EXCLUDED.name,
    house_number = EXCLUDED.house_number,
    street       = EXCLUDED.street,
    district     = EXCLUDED.district,
    city         = EXCLUDED.city,
    phone        = EXCLUDED.phone,
    description  = EXCLUDED.description,
    lat          = EXCLUDED.lat,
    long         = EXCLUDED.long,
    is_active    = EXCLUDED.is_active,
    link_ggmap   = EXCLUDED.link_ggmap,
    updated_at   = now(),
    deleted_at   = NULL;



-- 3. NẠP DỮ LIỆU BẢNG CINEMA_IMAGE (8 ẢNH >= 5 DÒNG)

INSERT INTO public.cinema_image (cinema_id, image_url) VALUES
('11111111-1111-4111-a111-111111111101', 'https://cdn.cgv.vn/cinemas/su-van-hanh-lobby.jpg'),
('11111111-1111-4111-a111-111111111101', 'https://cdn.cgv.vn/cinemas/su-van-hanh-imax.jpg'),
('11111111-1111-4111-a111-111111111102', 'https://cdn.cgv.vn/cinemas/landmark-81-imax.jpg'),
('11111111-1111-4111-a111-111111111103', 'https://cdn.cgv.vn/cinemas/vivo-city-4dx.jpg'),
('11111111-1111-4111-a111-111111111104', 'https://cdn.cgv.vn/cinemas/hung-vuong-lobby.jpg'),
('11111111-1111-4111-a111-111111111105', 'https://cdn.cgv.vn/cinemas/giga-mall-4dx.jpg'),
('11111111-1111-4111-a111-111111111106', 'https://cdn.cgv.vn/cinemas/vincom-thu-duc-lobby.jpg'),
('11111111-1111-4111-a111-111111111107', 'https://cdn.cgv.vn/cinemas/pearl-plaza-lobby.jpg')
ON CONFLICT (cinema_id, image_url) DO NOTHING;


-- 4. NẠP DỮ LIỆU BẢNG ROOM (31 PHÒNG) & BẢNG SEAT (3.276 GHẾ) BẰNG CHUỖI CTE
--    Quy tắc phân lớp ROOM (EERD Option 8A):
--      * standard : chỉ điền is_3d_supported
--      * imax     : chỉ điền screen_size, projector_type
--      * 4dx      : chỉ điền water_effect_enabled, motion_intensity
--    Sơ đồ bố trí ghế (tương thích hoàn toàn với Trigger nghiệp vụ Mục 2.2.1):
--      * IMAX     (12x12 = 144 ghế): A-C standard | D-I vip | J-K deluxe | L sweetbox
--      * 4DX      (10x10 = 100 ghế): A-B standard | C-G vip | H-J deluxe (không lắp sweetbox)
--      * Standard (10x10 = 100 ghế): A-D standard | E-I vip | J sweetbox (không lắp deluxe)

WITH room_seed(
    cinema_id, room_no, name, status, room_type,
    is_3d_supported, screen_size, projector_type, water_effect_enabled, motion_intensity
) AS (
    VALUES
        -- CGV Sư Vạn Hạnh (5 phòng, 544 ghế -> Flagship)
        ('11111111-1111-4111-a111-111111111101'::UUID, 1, 'IMAX Theater',  'active', 'imax',     NULL::BOOLEAN, '22m x 12m',  'Dual 4K Laser IMAX', NULL::BOOLEAN, NULL::VARCHAR),
        ('11111111-1111-4111-a111-111111111101'::UUID, 2, '4DX Theater',   'active', '4dx',      NULL,          NULL,         NULL,                 TRUE,          'High'),
        ('11111111-1111-4111-a111-111111111101'::UUID, 3, 'Cinema 03',     'active', 'standard', TRUE,          NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111101'::UUID, 4, 'Cinema 04',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111101'::UUID, 5, 'Cinema 05',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),

        -- CGV Landmark 81 (5 phòng, 544 ghế -> Flagship)
        ('11111111-1111-4111-a111-111111111102'::UUID, 1, 'IMAX Landmark', 'active', 'imax',     NULL,          '22m x 12m',  'IMAX with Laser',    NULL,          NULL),
        ('11111111-1111-4111-a111-111111111102'::UUID, 2, '4DX Landmark',  'active', '4dx',      NULL,          NULL,         NULL,                 TRUE,          'High'),
        ('11111111-1111-4111-a111-111111111102'::UUID, 3, 'Cinema 03',     'active', 'standard', TRUE,          NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111102'::UUID, 4, 'Cinema 04',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111102'::UUID, 5, 'Cinema 05',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),

        -- CGV SC VivoCity (5 phòng, 544 ghế -> Flagship)
        ('11111111-1111-4111-a111-111111111103'::UUID, 1, 'IMAX Vivo',     'active', 'imax',     NULL,          '21m x 11m',  'Dual 4K Laser IMAX', NULL,          NULL),
        ('11111111-1111-4111-a111-111111111103'::UUID, 2, '4DX Vivo',      'active', '4dx',      NULL,          NULL,         NULL,                 TRUE,          'Medium'),
        ('11111111-1111-4111-a111-111111111103'::UUID, 3, 'Cinema 03',     'active', 'standard', TRUE,          NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111103'::UUID, 4, 'Cinema 04',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111103'::UUID, 5, 'Cinema 05',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),

        -- CGV Hùng Vương Plaza (4 phòng, 444 ghế -> Premium)
        ('11111111-1111-4111-a111-111111111104'::UUID, 1, 'IMAX Chợ Lớn',  'active', 'imax',     NULL,          '20m x 11m',  'IMAX 4K Laser',      NULL,          NULL),
        ('11111111-1111-4111-a111-111111111104'::UUID, 2, 'Cinema 02',     'active', 'standard', TRUE,          NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111104'::UUID, 3, 'Cinema 03',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111104'::UUID, 4, 'Cinema 04',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),

        -- CGV Giga Mall (4 phòng, 400 ghế -> Premium)
        ('11111111-1111-4111-a111-111111111105'::UUID, 1, '4DX Giga',      'active', '4dx',      NULL,          NULL,         NULL,                 TRUE,          'Medium'),
        ('11111111-1111-4111-a111-111111111105'::UUID, 2, 'Cinema 02',     'active', 'standard', TRUE,          NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111105'::UUID, 3, 'Cinema 03',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111105'::UUID, 4, 'Cinema 04',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),

        -- CGV Vincom Thủ Đức (4 phòng, 400 ghế -> Standard)
        ('11111111-1111-4111-a111-111111111106'::UUID, 1, 'Cinema 01',     'active', 'standard', TRUE,          NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111106'::UUID, 2, 'Cinema 02',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111106'::UUID, 3, 'Cinema 03',     'active', 'standard', TRUE,          NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111106'::UUID, 4, 'Cinema 04',     'active', 'standard', FALSE,         NULL,         NULL,                 NULL,          NULL),

        -- CGV Pearl Plaza (4 phòng: 3 active + 1 maintenance -> Standard)
        ('11111111-1111-4111-a111-111111111107'::UUID, 1, 'Cinema 01',     'active',      'standard', TRUE,     NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111107'::UUID, 2, 'Cinema 02',     'active',      'standard', FALSE,    NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111107'::UUID, 3, 'Cinema 03',     'active',      'standard', FALSE,    NULL,         NULL,                 NULL,          NULL),
        ('11111111-1111-4111-a111-111111111107'::UUID, 4, 'Cinema 04',     'maintenance', 'standard', FALSE,    NULL,         NULL,                 NULL,          NULL)
),
upserted_rooms AS (
    INSERT INTO public.room (
        cinema_id, room_no, name, status, room_type,
        is_3d_supported, screen_size, projector_type, water_effect_enabled, motion_intensity
    )
    SELECT
        rs.cinema_id,
        rs.room_no,
        rs.name,
        rs.status::public.room_status_enum,
        rs.room_type::public.room_room_type_enum,
        rs.is_3d_supported,
        rs.screen_size,
        rs.projector_type,
        rs.water_effect_enabled,
        rs.motion_intensity
    FROM room_seed rs
    ON CONFLICT (cinema_id, room_no) DO UPDATE SET
        name                 = EXCLUDED.name,
        status               = EXCLUDED.status,
        room_type            = EXCLUDED.room_type,
        is_3d_supported      = EXCLUDED.is_3d_supported,
        screen_size          = EXCLUDED.screen_size,
        projector_type       = EXCLUDED.projector_type,
        water_effect_enabled = EXCLUDED.water_effect_enabled,
        motion_intensity     = EXCLUDED.motion_intensity,
        updated_at           = now(),
        deleted_at           = NULL
    RETURNING cinema_id, room_no, room_type
)
INSERT INTO public.seat (cinema_id, room_no, "row", col, type_id)
SELECT
    ur.cinema_id,
    ur.room_no,
    row_char,
    col_num,
    (
        CASE
            WHEN ur.room_type = 'imax'::public.room_room_type_enum THEN
                CASE
                    WHEN row_char IN ('A','B','C')             THEN '22222222-2222-4222-a222-222222222201'::UUID -- standard
                    WHEN row_char IN ('D','E','F','G','H','I') THEN '22222222-2222-4222-a222-222222222202'::UUID -- vip
                    WHEN row_char IN ('J','K')                 THEN '22222222-2222-4222-a222-222222222204'::UUID -- deluxe
                    ELSE                                            '22222222-2222-4222-a222-222222222203'::UUID -- sweetbox
                END
            WHEN ur.room_type = '4dx'::public.room_room_type_enum THEN
                CASE
                    WHEN row_char IN ('A','B')                 THEN '22222222-2222-4222-a222-222222222201'::UUID -- standard
                    WHEN row_char IN ('C','D','E','F','G')     THEN '22222222-2222-4222-a222-222222222202'::UUID -- vip
                    ELSE                                            '22222222-2222-4222-a222-222222222204'::UUID -- deluxe
                END
            ELSE
                CASE
                    WHEN row_char IN ('A','B','C','D')         THEN '22222222-2222-4222-a222-222222222201'::UUID -- standard
                    WHEN row_char IN ('E','F','G','H','I')     THEN '22222222-2222-4222-a222-222222222202'::UUID -- vip
                    ELSE                                            '22222222-2222-4222-a222-222222222203'::UUID -- sweetbox
                END
        END
    ) AS type_id
FROM upserted_rooms ur
CROSS JOIN LATERAL unnest(
    CASE
        WHEN ur.room_type = 'imax'::public.room_room_type_enum
            THEN ARRAY['A','B','C','D','E','F','G','H','I','J','K','L']
        ELSE     ARRAY['A','B','C','D','E','F','G','H','I','J']
    END
) AS row_char
CROSS JOIN LATERAL generate_series(
    1,
    CASE
        WHEN ur.room_type = 'imax'::public.room_room_type_enum THEN 12
        ELSE 10
    END
) AS col_num
ON CONFLICT (cinema_id, room_no, "row", col) DO UPDATE SET
    type_id    = EXCLUDED.type_id,
    updated_at = now(),
    deleted_at = NULL;



-- 5. ĐỒNG BỘ LẠI THUỘC TÍNH DẪN XUẤT (CHỈ TÍNH BẢN GHI CHƯA XÓA MỀM)
--    room.total_seats -> cinema.total_rooms & cinema.total_capacity

UPDATE public.room r
SET total_seats = (
        SELECT COUNT(*)
        FROM public.seat s
        WHERE s.cinema_id  = r.cinema_id
          AND s.room_no    = r.room_no
          AND s.deleted_at IS NULL
    ),
    updated_at = now()
WHERE r.deleted_at IS NULL;

UPDATE public.cinema c
SET total_rooms = (
        SELECT COUNT(*)
        FROM public.room r
        WHERE r.cinema_id  = c.id
          AND r.deleted_at IS NULL
    ),
    total_capacity = COALESCE((
        SELECT SUM(r.total_seats)
        FROM public.room r
        WHERE r.cinema_id  = c.id
          AND r.deleted_at IS NULL
    ), 0),
    updated_at = now()
WHERE c.deleted_at IS NULL;

COMMIT;
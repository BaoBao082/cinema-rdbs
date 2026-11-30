SET client_encoding = 'UTF8';

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. KHỞI TẠO CÁC KIỂU ENUM (ĐỒNG BỘ EERD & QUY ƯỚC TYPEORM)

-- Trạng thái vận hành phòng chiếu (ROOM.status)
DO $$ BEGIN
    CREATE TYPE public.room_status_enum AS ENUM (
        'active', 'maintenance', 'inactive'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- Phân lớp rời nhau (Disjoint, Total) của ROOM trong EERD:
--   STANDARD_FORMAT | IMAX_FORMAT | 4DX_FORMAT
DO $$ BEGIN
    CREATE TYPE public.room_room_type_enum AS ENUM (
        'standard', 'imax', '4dx'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- Phân lớp rời nhau (Disjoint, Total) của TYPE trong EERD:
--   STANDARD_SEAT | VIP_SEAT | SWEETBOX_SEAT | DELUXE_SEAT
DO $$ BEGIN
    CREATE TYPE public.type_seat_category_enum AS ENUM (
        'standard', 'vip', 'sweetbox', 'deluxe'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;



-- 2. TẠO CÁC BẢNG THUỘC PHÂN HỆ 2 THEO ĐÚNG THỨ TỰ PHỤ THUỘC KHÓA NGOẠI

-- 2.1 BẢNG CINEMA (Thực thể mạnh - Địa chỉ tách 4 cột theo Mapping)
CREATE TABLE IF NOT EXISTS public.cinema (
    id              UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    name            VARCHAR(200) NOT NULL,
    house_number    VARCHAR(50)  NOT NULL,
    street          VARCHAR(150) NOT NULL,
    district        VARCHAR(100) NOT NULL,
    city            VARCHAR(100) NOT NULL,
    phone           VARCHAR(20)  NOT NULL,
    description     TEXT,
    lat             DOUBLE PRECISION,
    long            DOUBLE PRECISION,
    is_active       BOOLEAN DEFAULT TRUE NOT NULL,
    link_ggmap      VARCHAR(500),
    -- Thuộc tính dẫn xuất phục vụ Trigger chuỗi B -> A (Mục 2.2.2)
    total_rooms     INTEGER DEFAULT 0 NOT NULL,
    total_capacity  INTEGER DEFAULT 0 NOT NULL,
    -- Cột Audit & Soft Delete chuẩn TypeORM / Backend
    created_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at      TIMESTAMPTZ,
    CONSTRAINT PK_cinema PRIMARY KEY (id)
);

-- 2.2 BẢNG CINEMA_IMAGE (Thuộc tính đa trị image_url tách từ CINEMA)
CREATE TABLE IF NOT EXISTS public.cinema_image (
    cinema_id       UUID NOT NULL,
    image_url       VARCHAR(500) NOT NULL,
    created_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    CONSTRAINT PK_cinema_image PRIMARY KEY (cinema_id, image_url),
    CONSTRAINT FK_cinema_image_cinema FOREIGN KEY (cinema_id)
        REFERENCES public.cinema(id) ON DELETE CASCADE
);

-- 2.3 BẢNG TYPE (Ánh xạ Option 8A: 1 bảng chung cho TYPE và 4 lớp con rời nhau)
--   * standard : armrest_type
--   * vip      : recline_angle, has_usb_port
--   * sweetbox : has_divider
--   * deluxe   : footrest_type
CREATE TABLE IF NOT EXISTS public.type (
    id              UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    name            VARCHAR(100) NOT NULL,
    surcharge       NUMERIC(12,2) DEFAULT 0.00 NOT NULL,
    seat_category   public.type_seat_category_enum NOT NULL,
    armrest_type    VARCHAR(50),
    recline_angle   INTEGER,
    has_usb_port    BOOLEAN,
    has_divider     BOOLEAN,
    footrest_type   VARCHAR(50),
    -- Cột Audit & Soft Delete chuẩn TypeORM / Backend
    created_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at      TIMESTAMPTZ,
    CONSTRAINT PK_type PRIMARY KEY (id)
);

-- 2.4 BẢNG ROOM (Thực thể yếu phụ thuộc CINEMA + Ánh xạ Option 8A cho 3 lớp con)
--   * PK tổ hợp : (cinema_id, room_no) -> ánh xạ @PrimaryColumn() trong TypeORM
--   * standard  : is_3d_supported
--   * imax      : screen_size, projector_type
--   * 4dx       : water_effect_enabled, motion_intensity
--   * Dẫn xuất  : total_seats (thuộc tính oval nét đứt trên EERD)
CREATE TABLE IF NOT EXISTS public.room (
    cinema_id            UUID NOT NULL,
    room_no              INTEGER NOT NULL,
    name                 VARCHAR(100) NOT NULL,
    status               public.room_status_enum DEFAULT 'active'::public.room_status_enum NOT NULL,
    room_type            public.room_room_type_enum NOT NULL,
    is_3d_supported      BOOLEAN,
    screen_size          VARCHAR(50),
    projector_type       VARCHAR(100),
    water_effect_enabled BOOLEAN,
    motion_intensity     VARCHAR(50),
    total_seats          INTEGER DEFAULT 0 NOT NULL,
    -- Cột Audit & Soft Delete chuẩn TypeORM / Backend
    created_at           TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at           TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at           TIMESTAMPTZ,
    CONSTRAINT PK_room PRIMARY KEY (cinema_id, room_no),
    CONSTRAINT FK_room_cinema FOREIGN KEY (cinema_id)
        REFERENCES public.cinema(id) ON DELETE CASCADE
);

-- 2.5 BẢNG SEAT (Thực thể yếu phụ thuộc ROOM qua (cinema_id, room_no), tham chiếu TYPE)
--   * PK tổ hợp 4 cột: (cinema_id, room_no, "row", col)
CREATE TABLE IF NOT EXISTS public.seat (
    cinema_id       UUID NOT NULL,
    room_no         INTEGER NOT NULL,
    "row"           VARCHAR(5) NOT NULL,
    col             INTEGER NOT NULL,
    type_id         UUID NOT NULL,
    -- Cột Audit & Soft Delete chuẩn TypeORM / Backend
    created_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at      TIMESTAMPTZ,
    CONSTRAINT PK_seat PRIMARY KEY (cinema_id, room_no, "row", col),
    CONSTRAINT FK_seat_room FOREIGN KEY (cinema_id, room_no)
        REFERENCES public.room(cinema_id, room_no) ON DELETE CASCADE,
    CONSTRAINT FK_seat_type FOREIGN KEY (type_id)
        REFERENCES public.type(id)
);



-- 3. ĐỒNG BỘ CỘT & ÁP DỤNG RÀNG BUỘC CHECK / SEMANTIC CONSTRAINTS QUA ALTER TABLE
--    (Đảm bảo áp dụng đầy đủ kể cả khi bảng đã tồn tại từ TypeORM migration)


-- 3.1 Đồng bộ cột dẫn xuất & audit (an toàn khi chạy lại)
ALTER TABLE public.cinema ADD COLUMN IF NOT EXISTS total_rooms    INTEGER DEFAULT 0 NOT NULL;
ALTER TABLE public.cinema ADD COLUMN IF NOT EXISTS total_capacity INTEGER DEFAULT 0 NOT NULL;
ALTER TABLE public.cinema ADD COLUMN IF NOT EXISTS created_at     TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.cinema ADD COLUMN IF NOT EXISTS updated_at     TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.cinema ADD COLUMN IF NOT EXISTS deleted_at     TIMESTAMPTZ;

ALTER TABLE public.type   ADD COLUMN IF NOT EXISTS created_at     TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.type   ADD COLUMN IF NOT EXISTS updated_at     TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.type   ADD COLUMN IF NOT EXISTS deleted_at     TIMESTAMPTZ;

ALTER TABLE public.room   ADD COLUMN IF NOT EXISTS total_seats    INTEGER DEFAULT 0 NOT NULL;
ALTER TABLE public.room   ADD COLUMN IF NOT EXISTS created_at     TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.room   ADD COLUMN IF NOT EXISTS updated_at     TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.room   ADD COLUMN IF NOT EXISTS deleted_at     TIMESTAMPTZ;

ALTER TABLE public.seat   ADD COLUMN IF NOT EXISTS created_at     TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.seat   ADD COLUMN IF NOT EXISTS updated_at     TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.seat   ADD COLUMN IF NOT EXISTS deleted_at     TIMESTAMPTZ;

-- 3.2 Ràng buộc bảng CINEMA
ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS CK_cinema_name_not_empty;
ALTER TABLE public.cinema ADD CONSTRAINT CK_cinema_name_not_empty
    CHECK (length(trim(name)) >= 2);

ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS CK_cinema_address_not_empty;
ALTER TABLE public.cinema ADD CONSTRAINT CK_cinema_address_not_empty
    CHECK (
        trim(house_number) <> ''
        AND trim(street) <> ''
        AND trim(district) <> ''
        AND trim(city) <> ''
    );

ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS CK_cinema_phone_format;
ALTER TABLE public.cinema ADD CONSTRAINT CK_cinema_phone_format
    CHECK (phone ~ '^[0-9]{8,15}$');

ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS CK_cinema_lat_range;
ALTER TABLE public.cinema ADD CONSTRAINT CK_cinema_lat_range
    CHECK (lat IS NULL OR (lat >= -90 AND lat <= 90));

ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS CK_cinema_long_range;
ALTER TABLE public.cinema ADD CONSTRAINT CK_cinema_long_range
    CHECK (long IS NULL OR (long >= -180 AND long <= 180));

ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS CK_cinema_link_ggmap;
ALTER TABLE public.cinema ADD CONSTRAINT CK_cinema_link_ggmap
    CHECK (link_ggmap IS NULL OR trim(link_ggmap) = '' OR link_ggmap ~* '^https?://');

ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS CK_cinema_stats_non_negative;
ALTER TABLE public.cinema ADD CONSTRAINT CK_cinema_stats_non_negative
    CHECK (total_rooms >= 0 AND total_capacity >= 0);

-- 3.3 Ràng buộc bảng CINEMA_IMAGE
ALTER TABLE public.cinema_image DROP CONSTRAINT IF EXISTS CK_cinema_image_url_format;
ALTER TABLE public.cinema_image ADD CONSTRAINT CK_cinema_image_url_format
    CHECK (image_url ~* '^https?://');

-- 3.4 Ràng buộc bảng TYPE (kiểm tra miền giá trị + toàn vẹn phân lớp rời nhau EERD)
ALTER TABLE public.type DROP CONSTRAINT IF EXISTS CK_type_name_not_empty;
ALTER TABLE public.type ADD CONSTRAINT CK_type_name_not_empty
    CHECK (length(trim(name)) >= 2);

ALTER TABLE public.type DROP CONSTRAINT IF EXISTS CK_type_surcharge_non_negative;
ALTER TABLE public.type ADD CONSTRAINT CK_type_surcharge_non_negative
    CHECK (surcharge >= 0);

ALTER TABLE public.type DROP CONSTRAINT IF EXISTS CK_type_recline_angle_range;
ALTER TABLE public.type ADD CONSTRAINT CK_type_recline_angle_range
    CHECK (recline_angle IS NULL OR (recline_angle >= 0 AND recline_angle <= 180));

ALTER TABLE public.type DROP CONSTRAINT IF EXISTS CK_type_specialization_disjoint;
ALTER TABLE public.type ADD CONSTRAINT CK_type_specialization_disjoint
    CHECK (
        (
            seat_category = 'standard'::public.type_seat_category_enum
            AND armrest_type IS NOT NULL AND trim(armrest_type) <> ''
            AND recline_angle IS NULL AND has_usb_port IS NULL
            AND has_divider IS NULL AND footrest_type IS NULL
        ) OR (
            seat_category = 'vip'::public.type_seat_category_enum
            AND recline_angle IS NOT NULL AND has_usb_port IS NOT NULL
            AND armrest_type IS NULL AND has_divider IS NULL AND footrest_type IS NULL
        ) OR (
            seat_category = 'sweetbox'::public.type_seat_category_enum
            AND has_divider IS NOT NULL
            AND armrest_type IS NULL AND recline_angle IS NULL
            AND has_usb_port IS NULL AND footrest_type IS NULL
        ) OR (
            seat_category = 'deluxe'::public.type_seat_category_enum
            AND footrest_type IS NOT NULL AND trim(footrest_type) <> ''
            AND armrest_type IS NULL AND recline_angle IS NULL
            AND has_usb_port IS NULL AND has_divider IS NULL
        )
    );

-- 3.5 Ràng buộc bảng ROOM (kiểm tra miền giá trị + toàn vẹn phân lớp rời nhau EERD)
ALTER TABLE public.room DROP CONSTRAINT IF EXISTS CK_room_no_positive;
ALTER TABLE public.room ADD CONSTRAINT CK_room_no_positive
    CHECK (room_no > 0);

ALTER TABLE public.room DROP CONSTRAINT IF EXISTS CK_room_name_not_empty;
ALTER TABLE public.room ADD CONSTRAINT CK_room_name_not_empty
    CHECK (length(trim(name)) >= 2);

ALTER TABLE public.room DROP CONSTRAINT IF EXISTS CK_room_total_seats_non_negative;
ALTER TABLE public.room ADD CONSTRAINT CK_room_total_seats_non_negative
    CHECK (total_seats >= 0);

ALTER TABLE public.room DROP CONSTRAINT IF EXISTS CK_room_specialization_disjoint;
ALTER TABLE public.room ADD CONSTRAINT CK_room_specialization_disjoint
    CHECK (
        (
            room_type = 'standard'::public.room_room_type_enum
            AND is_3d_supported IS NOT NULL
            AND screen_size IS NULL AND projector_type IS NULL
            AND water_effect_enabled IS NULL AND motion_intensity IS NULL
        ) OR (
            room_type = 'imax'::public.room_room_type_enum
            AND screen_size IS NOT NULL AND trim(screen_size) <> ''
            AND projector_type IS NOT NULL AND trim(projector_type) <> ''
            AND is_3d_supported IS NULL
            AND water_effect_enabled IS NULL AND motion_intensity IS NULL
        ) OR (
            room_type = '4dx'::public.room_room_type_enum
            AND water_effect_enabled IS NOT NULL
            AND motion_intensity IS NOT NULL AND trim(motion_intensity) <> ''
            AND is_3d_supported IS NULL
            AND screen_size IS NULL AND projector_type IS NULL
        )
    );

-- 3.6 Ràng buộc bảng SEAT
ALTER TABLE public.seat DROP CONSTRAINT IF EXISTS CK_seat_row_format;
ALTER TABLE public.seat ADD CONSTRAINT CK_seat_row_format
    CHECK ("row" ~ '^[A-Z]{1,2}$');

ALTER TABLE public.seat DROP CONSTRAINT IF EXISTS CK_seat_col_positive;
ALTER TABLE public.seat ADD CONSTRAINT CK_seat_col_positive
    CHECK (col > 0);



-- 4. CHỈ MỤC DUY NHẤT TƯƠNG THÍCH SOFT DELETE & TỐI ƯU HÓA TRUY VẤN (INDEXES)


-- Partial Unique Indexes: chống trùng tên (không phân biệt hoa/thường) trên bản ghi đang hoạt động,
-- nhưng vẫn cho phép tạo mới lại tên đó nếu bản ghi cũ đã xóa mềm (deleted_at IS NOT NULL).
CREATE UNIQUE INDEX IF NOT EXISTS UQ_cinema_name_active
    ON public.cinema (lower(trim(name)))
    WHERE deleted_at IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UQ_type_name_active
    ON public.type (lower(trim(name)))
    WHERE deleted_at IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UQ_room_cinema_name_active
    ON public.room (cinema_id, lower(trim(name)))
    WHERE deleted_at IS NULL;

-- Partial B-Tree Indexes phục vụ các API tìm kiếm & báo cáo thực tế
CREATE INDEX IF NOT EXISTS IDX_cinema_city_district_active
    ON public.cinema (city, district)
    WHERE deleted_at IS NULL AND is_active = TRUE;

CREATE INDEX IF NOT EXISTS IDX_room_type_status_active
    ON public.room (room_type, status)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS IDX_seat_room_active
    ON public.seat (cinema_id, room_no)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS IDX_seat_type_id_active
    ON public.seat (type_id)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS IDX_type_seat_category_active
    ON public.type (seat_category)
    WHERE deleted_at IS NULL;
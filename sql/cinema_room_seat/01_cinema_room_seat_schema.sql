SET client_encoding = 'UTF8';

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. KHỞI TẠO CÁC KIỂU ENUM (ĐỒNG BỘ TYPEORM ENTITIES & PHÂN LOẠI EERD)

-- Phân loại phòng chiếu theo EERD (đúng 3 loại): standard, imax, 4dx
DO $$ BEGIN
    CREATE TYPE public.room_room_type_enum AS ENUM (
        'standard', 'imax', '4dx'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- Đảm bảo đủ 3 giá trị EERD nếu enum đã được tạo trước đó từ TypeORM migration
ALTER TYPE public.room_room_type_enum ADD VALUE IF NOT EXISTS 'standard';
ALTER TYPE public.room_room_type_enum ADD VALUE IF NOT EXISTS 'imax';
ALTER TYPE public.room_room_type_enum ADD VALUE IF NOT EXISTS '4dx';

-- Phân loại hạng ghế theo EERD (đúng 4 loại): standard, vip, sweetbox, deluxe
DO $$ BEGIN
    CREATE TYPE public.seat_type_code_enum AS ENUM (
        'standard', 'vip', 'sweetbox', 'deluxe'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- 2. TẠO CÁC BẢNG THUỘC PHÂN HỆ 2 (NẾU CHƯA TỒN TẠI - CHUẨN TYPEORM ENTITIES)

-- 2.1 BẢNG CINEMA
CREATE TABLE IF NOT EXISTS public.cinema (
    id              UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    created_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at      TIMESTAMPTZ DEFAULT now(),
    deleted_at      TIMESTAMPTZ,
    name            VARCHAR NOT NULL,
    phone           VARCHAR NOT NULL,
    address         VARCHAR NOT NULL,
    ward            VARCHAR,
    city            VARCHAR,
    fax             VARCHAR,
    hotline         VARCHAR,
    image_urls      VARCHAR[],
    description     TEXT,
    lat             DOUBLE PRECISION,
    long            DOUBLE PRECISION,
    link_ggmap      VARCHAR,
    is_active       BOOLEAN DEFAULT true NOT NULL,
    -- Thuộc tính dẫn xuất phục vụ Trigger chuỗi B -> A (Mục 2.2.2)
    total_rooms     INTEGER DEFAULT 0 NOT NULL,
    total_capacity  INTEGER DEFAULT 0 NOT NULL,
    CONSTRAINT PK_cinema PRIMARY KEY (id)
);

-- 2.2 BẢNG SEAT_TYPE (cho phép nhiều biến thể cùng code EERD, duy nhất theo name active)
CREATE TABLE IF NOT EXISTS public.seat_type (
    id              UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    created_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at      TIMESTAMPTZ DEFAULT now(),
    deleted_at      TIMESTAMPTZ,
    name            VARCHAR(100) NOT NULL,
    code            public.seat_type_code_enum DEFAULT 'standard'::public.seat_type_code_enum NOT NULL,
    surcharge       NUMERIC(12,2) DEFAULT 0 NOT NULL,
    color           VARCHAR(20),
    description     TEXT,
    is_active       BOOLEAN DEFAULT true NOT NULL,
    CONSTRAINT PK_seat_type PRIMARY KEY (id)
);

-- 2.3 BẢNG ROOM
CREATE TABLE IF NOT EXISTS public.room (
    id              UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    created_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at      TIMESTAMPTZ DEFAULT now(),
    deleted_at      TIMESTAMPTZ,
    name            VARCHAR NOT NULL,
    cinema_id       UUID NOT NULL,
    room_type       public.room_room_type_enum,
    -- Thuộc tính dẫn xuất phục vụ Trigger chuỗi B -> A (Mục 2.2.2)
    total_seats     INTEGER DEFAULT 0 NOT NULL,
    CONSTRAINT PK_room PRIMARY KEY (id),
    CONSTRAINT FK_room_cinema FOREIGN KEY (cinema_id) REFERENCES public.cinema(id)
);

-- 2.4 BẢNG SEAT
CREATE TABLE IF NOT EXISTS public.seat (
    id              UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    created_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at      TIMESTAMPTZ DEFAULT now(),
    deleted_at      TIMESTAMPTZ,
    room_id         UUID NOT NULL,
    seat_type_id    UUID NOT NULL,
    "row"           VARCHAR(10) NOT NULL,
    col             VARCHAR(10) NOT NULL,
    CONSTRAINT PK_seat PRIMARY KEY (id),
    CONSTRAINT FK_seat_room FOREIGN KEY (room_id) REFERENCES public.room(id),
    CONSTRAINT FK_seat_seat_type FOREIGN KEY (seat_type_id) REFERENCES public.seat_type(id)
);



-- 3. ĐỒNG BỘ CỘT DẪN XUẤT & ÁP DỤNG RÀNG BUỘC CHECK / UNIQUE QUA ALTER TABLE
--    (An toàn khi chạy đè lên database đã chạy TypeORM migrations, kể cả psql -1)


-- 3.1 Đồng bộ cột dẫn xuất (nếu bảng đã được tạo từ TypeORM migration)
ALTER TABLE public.cinema ADD COLUMN IF NOT EXISTS total_rooms    INTEGER DEFAULT 0 NOT NULL;
ALTER TABLE public.cinema ADD COLUMN IF NOT EXISTS total_capacity INTEGER DEFAULT 0 NOT NULL;
ALTER TABLE public.room   ADD COLUMN IF NOT EXISTS total_seats    INTEGER DEFAULT 0 NOT NULL;

-- 3.2 Ràng buộc bảng CINEMA
ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS chk_cinema_name_not_empty;
ALTER TABLE public.cinema ADD CONSTRAINT chk_cinema_name_not_empty
    CHECK (length(trim(name)) >= 2);

ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS chk_cinema_address_not_empty;
ALTER TABLE public.cinema ADD CONSTRAINT chk_cinema_address_not_empty
    CHECK (trim(address) <> '');

-- Cho phép khoảng trắng (tương thích dữ liệu Booking: '1900 2099', '028 3899 9988')
-- nhưng tổng số chữ số phải từ 8 đến 15
ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS chk_cinema_phone_format;
ALTER TABLE public.cinema ADD CONSTRAINT chk_cinema_phone_format
    CHECK (
        phone ~ '^[0-9 ]+$'
        AND length(replace(phone, ' ', '')) BETWEEN 8 AND 15
    );

ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS chk_cinema_lat_range;
ALTER TABLE public.cinema ADD CONSTRAINT chk_cinema_lat_range
    CHECK (lat IS NULL OR (lat >= -90 AND lat <= 90));

ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS chk_cinema_long_range;
ALTER TABLE public.cinema ADD CONSTRAINT chk_cinema_long_range
    CHECK (long IS NULL OR (long >= -180 AND long <= 180));

ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS chk_cinema_link_ggmap;
ALTER TABLE public.cinema ADD CONSTRAINT chk_cinema_link_ggmap
    CHECK (link_ggmap IS NULL OR trim(link_ggmap) = '' OR link_ggmap ~* '^https?://');

ALTER TABLE public.cinema DROP CONSTRAINT IF EXISTS chk_cinema_stats_non_negative;
ALTER TABLE public.cinema ADD CONSTRAINT chk_cinema_stats_non_negative
    CHECK (total_rooms >= 0 AND total_capacity >= 0);

-- 3.3 Ràng buộc bảng SEAT_TYPE (đúng 4 mã code EERD, nới UNIQUE(code) để đủ >= 5 dòng)
DO $$
DECLARE
    v_conname TEXT;
BEGIN
    FOR v_conname IN
        SELECT con.conname
        FROM pg_constraint con
        JOIN pg_class rel ON rel.oid = con.conrelid
        JOIN pg_namespace nsp ON nsp.oid = rel.relnamespace
        WHERE nsp.nspname = 'public'
          AND rel.relname = 'seat_type'
          AND con.contype = 'u'
          AND pg_get_constraintdef(con.oid) = 'UNIQUE (code)'
    LOOP
        EXECUTE format('ALTER TABLE public.seat_type DROP CONSTRAINT IF EXISTS %I', v_conname);
    END LOOP;
END $$;

ALTER TABLE public.seat_type DROP CONSTRAINT IF EXISTS chk_seat_type_name_not_empty;
ALTER TABLE public.seat_type ADD CONSTRAINT chk_seat_type_name_not_empty
    CHECK (length(trim(name)) >= 2);

ALTER TABLE public.seat_type DROP CONSTRAINT IF EXISTS chk_seat_type_code_eerd;
ALTER TABLE public.seat_type ADD CONSTRAINT chk_seat_type_code_eerd
    CHECK (code::TEXT IN ('standard', 'vip', 'sweetbox', 'deluxe'));

ALTER TABLE public.seat_type DROP CONSTRAINT IF EXISTS chk_seat_type_surcharge_non_negative;
ALTER TABLE public.seat_type ADD CONSTRAINT chk_seat_type_surcharge_non_negative
    CHECK (surcharge >= 0);

ALTER TABLE public.seat_type DROP CONSTRAINT IF EXISTS chk_seat_type_color_hex;
ALTER TABLE public.seat_type ADD CONSTRAINT chk_seat_type_color_hex
    CHECK (color IS NULL OR color ~* '^#[0-9A-F]{6}$');

-- 3.4 Ràng buộc bảng ROOM (đúng 3 loại phòng theo EERD)
-- Gắn NOT VALID tại File 01 để tránh lỗi 55P04 khi chạy 1 transaction với ALTER TYPE ADD VALUE;
-- bước UPDATE chuẩn hóa dữ liệu cũ và VALIDATE CONSTRAINT được thực hiện ở đầu File 02.
ALTER TABLE public.room DROP CONSTRAINT IF EXISTS chk_room_name_not_empty;
ALTER TABLE public.room ADD CONSTRAINT chk_room_name_not_empty
    CHECK (length(trim(name)) >= 2);

ALTER TABLE public.room DROP CONSTRAINT IF EXISTS chk_room_type_eerd;
ALTER TABLE public.room ADD CONSTRAINT chk_room_type_eerd
    CHECK (room_type IS NULL OR room_type::TEXT IN ('standard', 'imax', '4dx')) NOT VALID;

ALTER TABLE public.room DROP CONSTRAINT IF EXISTS chk_room_total_seats_non_negative;
ALTER TABLE public.room ADD CONSTRAINT chk_room_total_seats_non_negative
    CHECK (total_seats >= 0);

ALTER TABLE public.room DROP CONSTRAINT IF EXISTS uq_room_cinema_name;
ALTER TABLE public.room ADD CONSTRAINT uq_room_cinema_name
    UNIQUE (cinema_id, name);

-- 3.5 Ràng buộc bảng SEAT
ALTER TABLE public.seat DROP CONSTRAINT IF EXISTS chk_seat_row_format;
ALTER TABLE public.seat ADD CONSTRAINT chk_seat_row_format
    CHECK ("row" ~ '^[A-Z]{1,2}$');

ALTER TABLE public.seat DROP CONSTRAINT IF EXISTS chk_seat_col_format;
ALTER TABLE public.seat ADD CONSTRAINT chk_seat_col_format
    CHECK (col ~ '^0*[1-9][0-9]*$');

ALTER TABLE public.seat DROP CONSTRAINT IF EXISTS uq_seat_room_position;
ALTER TABLE public.seat ADD CONSTRAINT uq_seat_room_position
    UNIQUE (room_id, "row", col);



-- 4. CHỈ MỤC TỐI ƯU HÓA TRUY VẤN (INDEXES)

CREATE UNIQUE INDEX IF NOT EXISTS UQ_cinema_name_active
    ON public.cinema (lower(trim(name)))
    WHERE deleted_at IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UQ_seat_type_name_active
    ON public.seat_type (lower(trim(name)))
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS IDX_cinema_city_ward_active
    ON public.cinema (city, ward)
    WHERE deleted_at IS NULL AND is_active = true;

CREATE INDEX IF NOT EXISTS IDX_room_cinema_id
    ON public.room (cinema_id);

CREATE INDEX IF NOT EXISTS IDX_room_type_active
    ON public.room (room_type)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS IDX_seat_room_id
    ON public.seat (room_id);

CREATE INDEX IF NOT EXISTS IDX_seat_seat_type_id
    ON public.seat (seat_type_id);

CREATE INDEX IF NOT EXISTS IDX_seat_type_code
    ON public.seat_type (code);
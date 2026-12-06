-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 5 (PHÂN HỆ 4): BOOKING, COMBO & PAYMENT (THÀNH VIÊN 5)
-- FILE: 01_booking_module_schema.sql
-- YÊU CẦU: Mục 1.1 - Tạo toàn bộ bảng thiết kế từ BTL1 (RDBS-CGV-Main-mapping.drawio.xml
--          & RDBS-CGV-Main.drawio.xml), PK, FK, UNIQUE, CHECK & Ràng buộc ngữ nghĩa.
-- DANH SÁCH 12 BẢNG THUỘC PHÂN HỆ THÀNH VIÊN 5:
--   1. public.combo
--   2. public.promotion
--   3. public.percentage_promo    (Chuyên biệt hóa của promotion)
--   4. public.fixed_amount_promo  (Chuyên biệt hóa của promotion)
--   5. public.free_combo_promo    (Chuyên biệt hóa của promotion)
--   6. public.promotion_combo     (N:M giữa promotion và combo)
--   7. public.booking
--   8. public.booking_detail      (PK tổ hợp (booking_id, ticket_no), FK -> seat)
--   9. public.booking_combo       (PK tổ hợp (booking_id, combo_id))
--  10. public.payment
--  11. public.online_payment      (Chuyên biệt hóa của payment)
--  12. public.offline_payment     (Chuyên biệt hóa của payment)
-- =============================================================================

SET client_encoding = 'UTF8';

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- =============================================================================
-- 1. KHỞI TẠO CÁC KIỂU ENUM (ĐỒNG BỘ VỚI EERD & MAPPING)
-- =============================================================================

DO $$ BEGIN
    CREATE TYPE public.combo_status_enum AS ENUM ('active', 'inactive');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
    CREATE TYPE public.promotion_discount_type_enum AS ENUM (
        'percentage', 'fixed_amount', 'free_combo'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
    CREATE TYPE public.promotion_status_enum AS ENUM (
        'active', 'inactive', 'expired'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
    CREATE TYPE public.booking_status_enum AS ENUM (
        'pending', 'confirmed', 'cancelled', 'expired', 'refunded'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
    CREATE TYPE public.booking_detail_status_enum AS ENUM (
        'active', 'used', 'cancelled'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
    CREATE TYPE public.payment_method_enum AS ENUM (
        'credit_card', 'momo', 'zalopay', 'vnpay', 'banking',
        'cgv_giftcard', 'cgv_point', 'cash', 'shopeepay'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
    CREATE TYPE public.payment_status_enum AS ENUM (
        'pending', 'success', 'failed', 'refunded'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;


-- =============================================================================
-- 2. TẠO 12 BẢNG PHÂN HỆ BOOKING, COMBO & PAYMENT THEO EERD & MAPPING
-- =============================================================================

-- 2.1 COMBO (id, name, description, unit_price, image_url, status)
CREATE TABLE IF NOT EXISTS public.combo (
    id          UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    name        VARCHAR(200) NOT NULL,
    description TEXT,
    unit_price  NUMERIC(12,2) NOT NULL,
    image_url   VARCHAR(500),
    status      public.combo_status_enum DEFAULT 'active'::public.combo_status_enum NOT NULL,
    created_at  TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at  TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at  TIMESTAMPTZ,
    CONSTRAINT PK_combo PRIMARY KEY (id)
);

-- 2.2 PROMOTION (id, code, name, discount_type, min_order_value, start_time, end_time, status + giới hạn lượt)
CREATE TABLE IF NOT EXISTS public.promotion (
    id              UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    code            VARCHAR(100),
    name            VARCHAR(200) NOT NULL,
    discount_type   public.promotion_discount_type_enum NOT NULL,
    min_order_value NUMERIC(12,2) DEFAULT 0,
    start_time      TIMESTAMPTZ NOT NULL,
    end_time        TIMESTAMPTZ NOT NULL,
    status          public.promotion_status_enum DEFAULT 'active'::public.promotion_status_enum NOT NULL,
    usage_limit     INTEGER,
    used_count      INTEGER DEFAULT 0 NOT NULL,
    per_user_limit  INTEGER,
    created_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at      TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at      TIMESTAMPTZ,
    CONSTRAINT PK_promotion PRIMARY KEY (id)
);

-- 2.3 PERCENTAGE_PROMO (Chuyên biệt hóa Disjoint/Total từ PROMOTION)
CREATE TABLE IF NOT EXISTS public.percentage_promo (
    promotion_id UUID NOT NULL,
    percentage   NUMERIC(5,2) NOT NULL,
    max_discount NUMERIC(12,2),
    CONSTRAINT PK_percentage_promo PRIMARY KEY (promotion_id),
    CONSTRAINT FK_percentage_promo_promotion FOREIGN KEY (promotion_id)
        REFERENCES public.promotion(id) ON DELETE CASCADE
);

-- 2.4 FIXED_AMOUNT_PROMO (Chuyên biệt hóa Disjoint/Total từ PROMOTION)
CREATE TABLE IF NOT EXISTS public.fixed_amount_promo (
    promotion_id   UUID NOT NULL,
    fixed_discount NUMERIC(12,2) NOT NULL,
    CONSTRAINT PK_fixed_amount_promo PRIMARY KEY (promotion_id),
    CONSTRAINT FK_fixed_amount_promo_promotion FOREIGN KEY (promotion_id)
        REFERENCES public.promotion(id) ON DELETE CASCADE
);

-- 2.5 FREE_COMBO_PROMO (Chuyên biệt hóa Disjoint/Total từ PROMOTION)
CREATE TABLE IF NOT EXISTS public.free_combo_promo (
    promotion_id  UUID NOT NULL,
    free_quantity INTEGER DEFAULT 1 NOT NULL,
    CONSTRAINT PK_free_combo_promo PRIMARY KEY (promotion_id),
    CONSTRAINT FK_free_combo_promo_promotion FOREIGN KEY (promotion_id)
        REFERENCES public.promotion(id) ON DELETE CASCADE
);

-- 2.6 PROMOTION_COMBO (Bảng liên kết N:M VALID_FOR giữa PROMOTION và COMBO)
CREATE TABLE IF NOT EXISTS public.promotion_combo (
    promotion_id UUID NOT NULL,
    combo_id     UUID NOT NULL,
    CONSTRAINT PK_promotion_combo PRIMARY KEY (promotion_id, combo_id),
    CONSTRAINT FK_promotion_combo_promotion FOREIGN KEY (promotion_id)
        REFERENCES public.promotion(id) ON DELETE CASCADE,
    CONSTRAINT FK_promotion_combo_combo FOREIGN KEY (combo_id)
        REFERENCES public.combo(id) ON DELETE CASCADE
);

-- 2.7 BOOKING (EERD + Mapping + tương thích Module 1 sql/user: final_amount, created_at)
--   * booking_time, expire_at, confirmed_at, invoice_receiver_id theo Mapping
--   * ticket_total, combo_total, final_amount theo EERD (RDBS-CGV-Main.drawio.xml)
--   * created_at đồng bộ với booking_time để tương thích truy vấn của Module 1 (users)
CREATE TABLE IF NOT EXISTS public.booking (
    id                  UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    booking_code        VARCHAR(50) NOT NULL,
    booking_time        TIMESTAMPTZ DEFAULT now() NOT NULL,
    status              public.booking_status_enum DEFAULT 'pending'::public.booking_status_enum NOT NULL,
    ticket_total        NUMERIC(12,2) DEFAULT 0 NOT NULL,
    combo_total         NUMERIC(12,2) DEFAULT 0 NOT NULL,
    discount_amount     NUMERIC(12,2) DEFAULT 0 NOT NULL,
    final_amount        NUMERIC(12,2) DEFAULT 0 NOT NULL,
    points_used         INTEGER DEFAULT 0 NOT NULL,
    points_earned       INTEGER DEFAULT 0 NOT NULL,
    expire_at           TIMESTAMPTZ,
    confirmed_at        TIMESTAMPTZ,
    user_id             UUID NOT NULL,
    showtime_id         UUID NOT NULL,
    promotion_id        UUID,
    invoice_receiver_id UUID,
    created_at          TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at          TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at          TIMESTAMPTZ,
    CONSTRAINT PK_booking PRIMARY KEY (id),
    CONSTRAINT FK_booking_promotion FOREIGN KEY (promotion_id)
        REFERENCES public.promotion(id) ON DELETE RESTRICT
);

-- 2.8 BOOKING_DETAIL (PK tổ hợp (booking_id, ticket_no), tham chiếu SEAT(cinema_id, room_no, row, col))
CREATE TABLE IF NOT EXISTS public.booking_detail (
    booking_id UUID NOT NULL,
    ticket_no  INTEGER NOT NULL,
    price      NUMERIC(12,2) NOT NULL,
    status     public.booking_detail_status_enum DEFAULT 'active'::public.booking_detail_status_enum NOT NULL,
    qrcode     VARCHAR(255),
    cinema_id  UUID NOT NULL,
    room_no    INTEGER NOT NULL,
    "row"      VARCHAR(5) NOT NULL,
    col        INTEGER NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT PK_booking_detail PRIMARY KEY (booking_id, ticket_no),
    CONSTRAINT FK_booking_detail_booking FOREIGN KEY (booking_id)
        REFERENCES public.booking(id) ON DELETE CASCADE
);

-- 2.9 BOOKING_COMBO (PK tổ hợp (booking_id, combo_id) + thuộc tính dẫn xuất subtotal trong EERD)
CREATE TABLE IF NOT EXISTS public.booking_combo (
    booking_id UUID NOT NULL,
    combo_id   UUID NOT NULL,
    quantity   INTEGER DEFAULT 1 NOT NULL,
    unit_price NUMERIC(12,2) NOT NULL,
    subtotal   NUMERIC(12,2) NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT PK_booking_combo PRIMARY KEY (booking_id, combo_id),
    CONSTRAINT FK_booking_combo_booking FOREIGN KEY (booking_id)
        REFERENCES public.booking(id) ON DELETE CASCADE,
    CONSTRAINT FK_booking_combo_combo FOREIGN KEY (combo_id)
        REFERENCES public.combo(id) ON DELETE RESTRICT
);

-- 2.10 PAYMENT (id, booking_id, amount, method, status, paid_at)
CREATE TABLE IF NOT EXISTS public.payment (
    id         UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    booking_id UUID NOT NULL,
    amount     NUMERIC(12,2) NOT NULL,
    method     public.payment_method_enum NOT NULL,
    status     public.payment_status_enum DEFAULT 'pending'::public.payment_status_enum NOT NULL,
    paid_at    TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at TIMESTAMPTZ,
    CONSTRAINT PK_payment PRIMARY KEY (id),
    CONSTRAINT FK_payment_booking FOREIGN KEY (booking_id)
        REFERENCES public.booking(id) ON DELETE CASCADE
);

-- 2.11 ONLINE_PAYMENT (Chuyên biệt hóa của PAYMENT)
CREATE TABLE IF NOT EXISTS public.online_payment (
    payment_id       UUID NOT NULL,
    provider         VARCHAR(50) NOT NULL,
    transaction_id   VARCHAR(100),
    gateway_response VARCHAR(1000),
    CONSTRAINT PK_online_payment PRIMARY KEY (payment_id),
    CONSTRAINT FK_online_payment_payment FOREIGN KEY (payment_id)
        REFERENCES public.payment(id) ON DELETE CASCADE
);

-- 2.12 OFFLINE_PAYMENT (Chuyên biệt hóa của PAYMENT)
CREATE TABLE IF NOT EXISTS public.offline_payment (
    payment_id UUID NOT NULL,
    receipt_no VARCHAR(100) NOT NULL,
    CONSTRAINT PK_offline_payment PRIMARY KEY (payment_id),
    CONSTRAINT FK_offline_payment_payment FOREIGN KEY (payment_id)
        REFERENCES public.payment(id) ON DELETE CASCADE
);


-- =============================================================================
-- 3. ÁP DỤNG RÀNG BUỘC KHÓA NGOẠI LIÊN PHÂN HỆ AN TOÀN & CÁC RÀNG BUỘC CHECK
-- =============================================================================

-- 3.1 Gắn khóa ngoại tới các phân hệ khác khi các bảng tương ứng đã tồn tại trong DB
DO $$
BEGIN
    IF to_regclass('public.users') IS NOT NULL THEN
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'fk_booking_users') THEN
            ALTER TABLE public.booking
                ADD CONSTRAINT FK_booking_users FOREIGN KEY (user_id)
                REFERENCES public.users(id) ON DELETE RESTRICT;
        END IF;
    END IF;

    IF to_regclass('public.showtime') IS NOT NULL THEN
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'fk_booking_showtime') THEN
            ALTER TABLE public.booking
                ADD CONSTRAINT FK_booking_showtime FOREIGN KEY (showtime_id)
                REFERENCES public.showtime(id) ON DELETE RESTRICT;
        END IF;
    END IF;

    IF to_regclass('public.invoice_receiver') IS NOT NULL THEN
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public' AND table_name = 'invoice_receiver' AND column_name = 'receiver_id'
        ) AND NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'fk_booking_invoice_receiver') THEN
            ALTER TABLE public.booking
                ADD CONSTRAINT FK_booking_invoice_receiver FOREIGN KEY (invoice_receiver_id)
                REFERENCES public.invoice_receiver(receiver_id) ON DELETE SET NULL;
        END IF;
    END IF;

    IF to_regclass('public.seat') IS NOT NULL THEN
        IF EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public' AND table_name = 'seat' AND column_name = 'cinema_id'
        ) AND EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public' AND table_name = 'seat' AND column_name = 'room_no'
        ) AND NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'fk_booking_detail_seat') THEN
            ALTER TABLE public.booking_detail
                ADD CONSTRAINT FK_booking_detail_seat FOREIGN KEY (cinema_id, room_no, "row", col)
                REFERENCES public.seat(cinema_id, room_no, "row", col) ON DELETE RESTRICT;
        END IF;
    END IF;
END $$;

-- 3.2 COMBO CHECKs
ALTER TABLE public.combo DROP CONSTRAINT IF EXISTS CK_combo_name_not_empty;
ALTER TABLE public.combo ADD CONSTRAINT CK_combo_name_not_empty
    CHECK (length(trim(name)) >= 2);

ALTER TABLE public.combo DROP CONSTRAINT IF EXISTS CK_combo_unit_price_non_negative;
ALTER TABLE public.combo ADD CONSTRAINT CK_combo_unit_price_non_negative
    CHECK (unit_price >= 0);

-- 3.3 PROMOTION & SUBCLASS CHECKs
ALTER TABLE public.promotion DROP CONSTRAINT IF EXISTS CK_promotion_name_not_empty;
ALTER TABLE public.promotion ADD CONSTRAINT CK_promotion_name_not_empty
    CHECK (length(trim(name)) >= 2);

ALTER TABLE public.promotion DROP CONSTRAINT IF EXISTS CK_promotion_code_format;
ALTER TABLE public.promotion ADD CONSTRAINT CK_promotion_code_format
    CHECK (code IS NULL OR length(trim(code)) >= 2);

ALTER TABLE public.promotion DROP CONSTRAINT IF EXISTS CK_promotion_min_order_value;
ALTER TABLE public.promotion ADD CONSTRAINT CK_promotion_min_order_value
    CHECK (min_order_value IS NULL OR min_order_value >= 0);

ALTER TABLE public.promotion DROP CONSTRAINT IF EXISTS CK_promotion_time_range;
ALTER TABLE public.promotion ADD CONSTRAINT CK_promotion_time_range
    CHECK (end_time > start_time);

ALTER TABLE public.promotion DROP CONSTRAINT IF EXISTS CK_promotion_usage_count;
ALTER TABLE public.promotion ADD CONSTRAINT CK_promotion_usage_count
    CHECK (used_count >= 0 AND (usage_limit IS NULL OR (usage_limit > 0 AND used_count <= usage_limit)));

ALTER TABLE public.promotion DROP CONSTRAINT IF EXISTS CK_promotion_per_user_limit;
ALTER TABLE public.promotion ADD CONSTRAINT CK_promotion_per_user_limit
    CHECK (per_user_limit IS NULL OR per_user_limit > 0);

ALTER TABLE public.percentage_promo DROP CONSTRAINT IF EXISTS CK_percentage_promo_range;
ALTER TABLE public.percentage_promo ADD CONSTRAINT CK_percentage_promo_range
    CHECK (percentage > 0 AND percentage <= 100);

ALTER TABLE public.percentage_promo DROP CONSTRAINT IF EXISTS CK_percentage_promo_max_discount;
ALTER TABLE public.percentage_promo ADD CONSTRAINT CK_percentage_promo_max_discount
    CHECK (max_discount IS NULL OR max_discount >= 0);

ALTER TABLE public.fixed_amount_promo DROP CONSTRAINT IF EXISTS CK_fixed_amount_promo_positive;
ALTER TABLE public.fixed_amount_promo ADD CONSTRAINT CK_fixed_amount_promo_positive
    CHECK (fixed_discount > 0);

ALTER TABLE public.free_combo_promo DROP CONSTRAINT IF EXISTS CK_free_combo_promo_positive;
ALTER TABLE public.free_combo_promo ADD CONSTRAINT CK_free_combo_promo_positive
    CHECK (free_quantity > 0);

-- 3.4 BOOKING CHECKs
ALTER TABLE public.booking DROP CONSTRAINT IF EXISTS CK_booking_code_not_empty;
ALTER TABLE public.booking ADD CONSTRAINT CK_booking_code_not_empty
    CHECK (length(trim(booking_code)) >= 3);

ALTER TABLE public.booking DROP CONSTRAINT IF EXISTS CK_booking_ticket_total;
ALTER TABLE public.booking ADD CONSTRAINT CK_booking_ticket_total
    CHECK (ticket_total >= 0);

ALTER TABLE public.booking DROP CONSTRAINT IF EXISTS CK_booking_combo_total;
ALTER TABLE public.booking ADD CONSTRAINT CK_booking_combo_total
    CHECK (combo_total >= 0);

ALTER TABLE public.booking DROP CONSTRAINT IF EXISTS CK_booking_discount_amount;
ALTER TABLE public.booking ADD CONSTRAINT CK_booking_discount_amount
    CHECK (discount_amount >= 0);

ALTER TABLE public.booking DROP CONSTRAINT IF EXISTS CK_booking_final_amount;
ALTER TABLE public.booking ADD CONSTRAINT CK_booking_final_amount
    CHECK (final_amount >= 0);

ALTER TABLE public.booking DROP CONSTRAINT IF EXISTS CK_booking_points_used;
ALTER TABLE public.booking ADD CONSTRAINT CK_booking_points_used
    CHECK (points_used >= 0);

ALTER TABLE public.booking DROP CONSTRAINT IF EXISTS CK_booking_points_earned;
ALTER TABLE public.booking ADD CONSTRAINT CK_booking_points_earned
    CHECK (points_earned >= 0);

ALTER TABLE public.booking DROP CONSTRAINT IF EXISTS CK_booking_confirmed_time;
ALTER TABLE public.booking ADD CONSTRAINT CK_booking_confirmed_time
    CHECK (status <> 'confirmed'::public.booking_status_enum OR confirmed_at IS NOT NULL);

-- 3.5 BOOKING_DETAIL CHECKs
ALTER TABLE public.booking_detail DROP CONSTRAINT IF EXISTS CK_booking_detail_ticket_no;
ALTER TABLE public.booking_detail ADD CONSTRAINT CK_booking_detail_ticket_no
    CHECK (ticket_no > 0);

ALTER TABLE public.booking_detail DROP CONSTRAINT IF EXISTS CK_booking_detail_price;
ALTER TABLE public.booking_detail ADD CONSTRAINT CK_booking_detail_price
    CHECK (price >= 0);

ALTER TABLE public.booking_detail DROP CONSTRAINT IF EXISTS CK_booking_detail_seat_coords;
ALTER TABLE public.booking_detail ADD CONSTRAINT CK_booking_detail_seat_coords
    CHECK (room_no > 0 AND "row" ~ '^[A-Z]{1,2}$' AND col > 0);

-- 3.6 BOOKING_COMBO CHECKs
ALTER TABLE public.booking_combo DROP CONSTRAINT IF EXISTS CK_booking_combo_quantity;
ALTER TABLE public.booking_combo ADD CONSTRAINT CK_booking_combo_quantity
    CHECK (quantity > 0);

ALTER TABLE public.booking_combo DROP CONSTRAINT IF EXISTS CK_booking_combo_unit_price;
ALTER TABLE public.booking_combo ADD CONSTRAINT CK_booking_combo_unit_price
    CHECK (unit_price >= 0);

ALTER TABLE public.booking_combo DROP CONSTRAINT IF EXISTS CK_booking_combo_subtotal;
ALTER TABLE public.booking_combo ADD CONSTRAINT CK_booking_combo_subtotal
    CHECK (subtotal = quantity * unit_price);

-- 3.7 PAYMENT & SUBCLASS CHECKs
ALTER TABLE public.payment DROP CONSTRAINT IF EXISTS CK_payment_amount;
ALTER TABLE public.payment ADD CONSTRAINT CK_payment_amount
    CHECK (amount > 0);

ALTER TABLE public.payment DROP CONSTRAINT IF EXISTS CK_payment_paid_at;
ALTER TABLE public.payment ADD CONSTRAINT CK_payment_paid_at
    CHECK (status <> 'success'::public.payment_status_enum OR paid_at IS NOT NULL);

ALTER TABLE public.online_payment DROP CONSTRAINT IF EXISTS CK_online_payment_provider;
ALTER TABLE public.online_payment ADD CONSTRAINT CK_online_payment_provider
    CHECK (length(trim(provider)) >= 2);

ALTER TABLE public.offline_payment DROP CONSTRAINT IF EXISTS CK_offline_payment_receipt_no;
ALTER TABLE public.offline_payment ADD CONSTRAINT CK_offline_payment_receipt_no
    CHECK (length(trim(receipt_no)) >= 3);


-- =============================================================================
-- 4. CHỈ MỤC DUY NHẤT HỖ TRỢ SOFT DELETE & TỐI ƯU TRUY VẤN
-- =============================================================================

CREATE UNIQUE INDEX IF NOT EXISTS UQ_combo_name_active
    ON public.combo (lower(trim(name)))
    WHERE deleted_at IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UQ_promotion_code_active
    ON public.promotion (upper(trim(code)))
    WHERE deleted_at IS NULL AND code IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS UQ_booking_code_active
    ON public.booking (booking_code)
    WHERE deleted_at IS NULL;

-- Partial Unique Index tương thích Soft Delete cho booking_detail (trả ghế & cho phép đặt lại)
CREATE UNIQUE INDEX IF NOT EXISTS UQ_booking_detail_booking_seat_active
    ON public.booking_detail (booking_id, cinema_id, room_no, "row", col)
    WHERE deleted_at IS NULL AND status <> 'cancelled'::public.booking_detail_status_enum;

CREATE INDEX IF NOT EXISTS IDX_booking_user_id_active
    ON public.booking (user_id) WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS IDX_booking_showtime_status_active
    ON public.booking (showtime_id, status) WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS IDX_booking_detail_seat_active
    ON public.booking_detail (cinema_id, room_no, "row", col) WHERE deleted_at IS NULL AND status <> 'cancelled'::public.booking_detail_status_enum;

CREATE INDEX IF NOT EXISTS IDX_booking_combo_active
    ON public.booking_combo (booking_id, combo_id) WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS IDX_payment_booking_status_active
    ON public.payment (booking_id, status) WHERE deleted_at IS NULL;

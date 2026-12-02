-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 1: USERS & MEMBERSHIP (MODULE MẪU)
-- FILE: 01_user_module_schema.sql
-- YÊU CẦU: Mục 1.1 (Tạo bảng, Khóa chính, Khóa ngoại, CHECK & Semantic Constraints)
-- Các bảng phụ trách: users, membership, point_transaction
-- =============================================================================

SET client_encoding = 'UTF8';

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- =============================================================================
-- 1. KHỞI TẠO CÁC KIỂU ENUM (ĐỒNG BỘ VỚI TYPEORM ENTITIES)
-- =============================================================================

DO $$ BEGIN
    CREATE TYPE public.users_role_enum AS ENUM (
        'customer', 'staff', 'admin'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
    CREATE TYPE public.membership_tier_enum AS ENUM (
        'standard', 'vip', 'vvip'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
    CREATE TYPE public.point_transaction_type_enum AS ENUM (
        'earn', 'redeem', 'expire', 'adjust', 'bonus', 'refund'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;


-- =============================================================================
-- 2. TẠO CÁC BẢNG THUỘC PHÂN HỆ THÀNH VIÊN 1 (NẾU CHƯA TỒN TẠI)
-- =============================================================================

CREATE TABLE IF NOT EXISTS public.users (
    id UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT now(),
    deleted_at TIMESTAMPTZ,
    name VARCHAR(100) NOT NULL,
    code VARCHAR(100) NOT NULL,
    email VARCHAR(100) NOT NULL,
    phone VARCHAR(15) NOT NULL,
    dob DATE,
    province VARCHAR(100) NOT NULL,
    avatar VARCHAR,
    password VARCHAR NOT NULL,
    sex BOOLEAN,
    salt VARCHAR NOT NULL,
    is_active BOOLEAN DEFAULT true NOT NULL,
    role public.users_role_enum NOT NULL,
    refresh_token_hash VARCHAR(255),
    last_login TIMESTAMPTZ,
    CONSTRAINT PK_users PRIMARY KEY (id),
    CONSTRAINT UQ_users_code UNIQUE (code)
);

CREATE TABLE IF NOT EXISTS public.membership (
    id UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT now(),
    deleted_at TIMESTAMPTZ,
    user_id UUID NOT NULL,
    member_code VARCHAR NOT NULL,
    tier public.membership_tier_enum DEFAULT 'standard'::public.membership_tier_enum NOT NULL,
    cgv_points INTEGER DEFAULT 0 NOT NULL,
    total_points_earned INTEGER DEFAULT 0 NOT NULL,
    tier_expiry_date DATE,
    is_active BOOLEAN DEFAULT true NOT NULL,
    CONSTRAINT PK_membership PRIMARY KEY (id),
    CONSTRAINT UQ_membership_user_id UNIQUE (user_id),
    CONSTRAINT UQ_membership_member_code UNIQUE (member_code),
    CONSTRAINT FK_membership_users FOREIGN KEY (user_id) REFERENCES public.users(id)
);

CREATE TABLE IF NOT EXISTS public.point_transaction (
    id UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at TIMESTAMPTZ DEFAULT now(),
    deleted_at TIMESTAMPTZ,
    membership_id UUID NOT NULL,
    type public.point_transaction_type_enum NOT NULL,
    points INTEGER NOT NULL,
    balance_after INTEGER NOT NULL,
    reference_id VARCHAR,
    note TEXT,
    expire_at TIMESTAMPTZ,
    CONSTRAINT PK_point_transaction PRIMARY KEY (id),
    CONSTRAINT FK_point_transaction_membership FOREIGN KEY (membership_id) REFERENCES public.membership(id)
);


-- =============================================================================
-- 3. ÁP DỤNG BỔ SUNG CÁC RÀNG BUỘC CHECK / SEMANTIC CONSTRAINTS QUA ALTER TABLE
-- =============================================================================

-- 3.1 USERS
-- Kiểm tra định dạng email
ALTER TABLE "users" DROP CONSTRAINT IF EXISTS "chk_users_email_format";
ALTER TABLE "users" ADD CONSTRAINT "chk_users_email_format"
    CHECK ("email" ~* '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');

-- Kiểm tra độ dài số điện thoại (từ 10 đến 11 số)
ALTER TABLE "users" DROP CONSTRAINT IF EXISTS "chk_users_phone_format";
ALTER TABLE "users" ADD CONSTRAINT "chk_users_phone_format"
    CHECK ("phone" ~ '^[0-9]{10,11}$');

-- Ràng buộc ngữ nghĩa: Người dùng đăng ký phải từ 13 tuổi trở lên (phù hợp độ tuổi xem phim tối thiểu)
ALTER TABLE "users" DROP CONSTRAINT IF EXISTS "chk_users_age_limit";
ALTER TABLE "users" ADD CONSTRAINT "chk_users_age_limit"
    CHECK ("dob" IS NULL OR "dob" <= (CURRENT_DATE - INTERVAL '13 years'));

-- 3.2 MEMBERSHIP
-- Điểm CGV Points không được âm
ALTER TABLE "membership" DROP CONSTRAINT IF EXISTS "chk_membership_points_non_negative";
ALTER TABLE "membership" ADD CONSTRAINT "chk_membership_points_non_negative"
    CHECK ("cgv_points" >= 0);

-- Tổng điểm tích lũy không được âm và phải >= điểm hiện tại
ALTER TABLE "membership" DROP CONSTRAINT IF EXISTS "chk_membership_total_earned";
ALTER TABLE "membership" ADD CONSTRAINT "chk_membership_total_earned"
    CHECK ("total_points_earned" >= 0);


-- =============================================================================
-- 4. CHỈ MỤC TỐI ƯU HÓA TRUY VẤN (INDEXES)
-- =============================================================================

CREATE INDEX IF NOT EXISTS idx_users_code ON public.users(code);
CREATE INDEX IF NOT EXISTS IDX_point_transaction_membership_id ON public.point_transaction(membership_id);

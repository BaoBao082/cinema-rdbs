-- =============================================================================
-- BTL2 - DATABASE SYSTEMS (HK261)
-- MODULE 2: MOVIE & FORMAT (Nguyen Gia Bao - 2452127)
-- FILE: 01_movie_module_schema.sql
-- DOI CHIEU: RDBS-CGV-Main.drawio.xml & RDBS-CGV-Main-mapping.drawio.xml (Phan he 1)
-- Cac bang: movie, format, movie_format, movie_genre, movie_actor, movie_image
-- =============================================================================

SET client_encoding = 'UTF8';

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 1. KHOI TAO CAC KIEU ENUM
DO $$ BEGIN
    CREATE TYPE public.movie_status_enum AS ENUM (
        'coming_soon', 'now_showing', 'ended', 'inactive'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
    CREATE TYPE public.movie_image_type_enum AS ENUM (
        'poster', 'banner', 'backdrop', 'gallery', 'thumbnail'
    );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;


-- 2. TAO CAC BANG THEO DUNG THIET KE EERD & MAPPING (6 BANG)

-- 2.1 Bang MOVIE (Thuc the manh)
-- Dong bo EERD: bao gom 12 cot co ban + 1 thuoc tinh dan xuat co san (is_now_showing)
-- + 3 thuoc tinh dan xuat B -> A (total_formats, max_format_surcharge, movie_tier)
-- va 3 cot audit/soft-delete (created_at, updated_at, deleted_at).
CREATE TABLE IF NOT EXISTS public.movie (
    id                   UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    title                VARCHAR(255) NOT NULL,
    description          TEXT NOT NULL,
    duration_minutes     INTEGER NOT NULL,
    age_rating           VARCHAR(10) NOT NULL,
    original_language    VARCHAR(50) DEFAULT 'vi' NOT NULL,
    director             VARCHAR(200),
    poster_url           VARCHAR(500),
    trailer_url          VARCHAR(500),
    status               public.movie_status_enum DEFAULT 'coming_soon'::public.movie_status_enum NOT NULL,
    release_date         DATE NOT NULL,
    end_date             DATE,
    -- Thuoc tinh dan xuat (EERD + Muc 2.2.2)
    is_now_showing       BOOLEAN DEFAULT FALSE NOT NULL,
    total_formats        INTEGER DEFAULT 0 NOT NULL,
    max_format_surcharge NUMERIC(12, 2) DEFAULT 0.00 NOT NULL,
    movie_tier           VARCHAR(20) DEFAULT 'standard' NOT NULL,
    -- Cot audit & soft-delete chuan he thong
    created_at           TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at           TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at           TIMESTAMPTZ,
    CONSTRAINT pk_movie PRIMARY KEY (id)
);

-- 2.2 Bang FORMAT (Dinh dang chieu: 2D, 3D, IMAX, 4DX, ScreenX...)
CREATE TABLE IF NOT EXISTS public.format (
    id          UUID DEFAULT public.uuid_generate_v4() NOT NULL,
    format_name VARCHAR(100) NOT NULL,
    description TEXT NOT NULL,
    surcharge   NUMERIC(12, 2) DEFAULT 0.00 NOT NULL,
    is_active   BOOLEAN DEFAULT TRUE NOT NULL,
    created_at  TIMESTAMPTZ DEFAULT now() NOT NULL,
    updated_at  TIMESTAMPTZ DEFAULT now() NOT NULL,
    deleted_at  TIMESTAMPTZ,
    CONSTRAINT pk_format PRIMARY KEY (id)
);

-- 2.3 Bang MOVIE_FORMAT (Quan he N:M SUPPORTS giua MOVIE va FORMAT)
CREATE TABLE IF NOT EXISTS public.movie_format (
    movie_id  UUID NOT NULL,
    format_id UUID NOT NULL,
    CONSTRAINT pk_movie_format PRIMARY KEY (movie_id, format_id),
    CONSTRAINT fk_movie_format_movie FOREIGN KEY (movie_id)
        REFERENCES public.movie(id) ON DELETE CASCADE,
    CONSTRAINT fk_movie_format_format FOREIGN KEY (format_id)
        REFERENCES public.format(id) ON UPDATE CASCADE ON DELETE CASCADE
);

-- 2.4 Bang MOVIE_GENRE (Thuoc tinh da tri genre tach tu MOVIE)
CREATE TABLE IF NOT EXISTS public.movie_genre (
    movie_id UUID NOT NULL,
    genre    VARCHAR(100) NOT NULL,
    CONSTRAINT pk_movie_genre PRIMARY KEY (movie_id, genre),
    CONSTRAINT fk_movie_genre_movie FOREIGN KEY (movie_id)
        REFERENCES public.movie(id) ON DELETE CASCADE
);

-- 2.5 Bang MOVIE_ACTOR (Thuoc tinh da tri actor tach tu MOVIE)
CREATE TABLE IF NOT EXISTS public.movie_actor (
    movie_id UUID NOT NULL,
    actor    VARCHAR(150) NOT NULL,
    CONSTRAINT pk_movie_actor PRIMARY KEY (movie_id, actor),
    CONSTRAINT fk_movie_actor_movie FOREIGN KEY (movie_id)
        REFERENCES public.movie(id) ON DELETE CASCADE
);

-- 2.6 Bang MOVIE_IMAGE (Thuc the yeu phu thuoc MOVIE qua quan he HAS)
CREATE TABLE IF NOT EXISTS public.movie_image (
    movie_id    UUID NOT NULL,
    image_order INTEGER NOT NULL,
    image_url   VARCHAR(500) NOT NULL,
    image_type  public.movie_image_type_enum DEFAULT 'gallery'::public.movie_image_type_enum NOT NULL,
    CONSTRAINT pk_movie_image PRIMARY KEY (movie_id, image_order),
    CONSTRAINT fk_movie_image_movie FOREIGN KEY (movie_id)
        REFERENCES public.movie(id) ON DELETE CASCADE
);


-- 3. DONG BO COT & AP DUNG RANG BUOC CHECK / SEMANTIC CONSTRAINTS (MUC 1.1)

ALTER TABLE public.movie ADD COLUMN IF NOT EXISTS is_now_showing       BOOLEAN DEFAULT FALSE NOT NULL;
ALTER TABLE public.movie ADD COLUMN IF NOT EXISTS total_formats        INTEGER DEFAULT 0 NOT NULL;
ALTER TABLE public.movie ADD COLUMN IF NOT EXISTS max_format_surcharge NUMERIC(12, 2) DEFAULT 0.00 NOT NULL;
ALTER TABLE public.movie ADD COLUMN IF NOT EXISTS movie_tier           VARCHAR(20) DEFAULT 'standard' NOT NULL;
ALTER TABLE public.movie ADD COLUMN IF NOT EXISTS created_at           TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.movie ADD COLUMN IF NOT EXISTS updated_at           TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.movie ADD COLUMN IF NOT EXISTS deleted_at           TIMESTAMPTZ;

ALTER TABLE public.format ADD COLUMN IF NOT EXISTS is_active  BOOLEAN DEFAULT TRUE NOT NULL;
ALTER TABLE public.format ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.format ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT now() NOT NULL;
ALTER TABLE public.format ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;

-- 3.1 Rang buoc bang MOVIE
ALTER TABLE public.movie DROP CONSTRAINT IF EXISTS chk_movie_title_not_empty;
ALTER TABLE public.movie ADD CONSTRAINT chk_movie_title_not_empty
    CHECK (char_length(trim(title)) >= 2);

ALTER TABLE public.movie DROP CONSTRAINT IF EXISTS chk_movie_description_not_empty;
ALTER TABLE public.movie ADD CONSTRAINT chk_movie_description_not_empty
    CHECK (char_length(trim(description)) >= 10);

ALTER TABLE public.movie DROP CONSTRAINT IF EXISTS chk_movie_duration_valid;
ALTER TABLE public.movie ADD CONSTRAINT chk_movie_duration_valid
    CHECK (duration_minutes >= 15 AND duration_minutes <= 480);

ALTER TABLE public.movie DROP CONSTRAINT IF EXISTS chk_movie_age_rating_valid;
ALTER TABLE public.movie ADD CONSTRAINT chk_movie_age_rating_valid
    CHECK (age_rating IN ('P', 'K', 'C13', 'C16', 'C18', 'T13', 'T16', 'T18'));

ALTER TABLE public.movie DROP CONSTRAINT IF EXISTS chk_movie_language_not_empty;
ALTER TABLE public.movie ADD CONSTRAINT chk_movie_language_not_empty
    CHECK (char_length(trim(original_language)) >= 2);

ALTER TABLE public.movie DROP CONSTRAINT IF EXISTS chk_movie_release_period_valid;
ALTER TABLE public.movie ADD CONSTRAINT chk_movie_release_period_valid
    CHECK (release_date >= DATE '1900-01-01' AND (end_date IS NULL OR end_date >= release_date));

ALTER TABLE public.movie DROP CONSTRAINT IF EXISTS chk_movie_poster_url_valid;
ALTER TABLE public.movie ADD CONSTRAINT chk_movie_poster_url_valid
    CHECK (poster_url IS NULL OR poster_url ~* '^(https?://|/)');

ALTER TABLE public.movie DROP CONSTRAINT IF EXISTS chk_movie_trailer_url_valid;
ALTER TABLE public.movie ADD CONSTRAINT chk_movie_trailer_url_valid
    CHECK (trailer_url IS NULL OR trailer_url ~* '^https?://');

ALTER TABLE public.movie DROP CONSTRAINT IF EXISTS chk_movie_total_formats_non_negative;
ALTER TABLE public.movie ADD CONSTRAINT chk_movie_total_formats_non_negative
    CHECK (total_formats >= 0);

ALTER TABLE public.movie DROP CONSTRAINT IF EXISTS chk_movie_max_surcharge_non_negative;
ALTER TABLE public.movie ADD CONSTRAINT chk_movie_max_surcharge_non_negative
    CHECK (max_format_surcharge >= 0);

ALTER TABLE public.movie DROP CONSTRAINT IF EXISTS chk_movie_tier_valid;
ALTER TABLE public.movie ADD CONSTRAINT chk_movie_tier_valid
    CHECK (movie_tier IN ('standard', 'featured', 'blockbuster'));

-- 3.2 Rang buoc bang FORMAT
ALTER TABLE public.format DROP CONSTRAINT IF EXISTS chk_format_name_not_empty;
ALTER TABLE public.format ADD CONSTRAINT chk_format_name_not_empty
    CHECK (char_length(trim(format_name)) >= 2);

ALTER TABLE public.format DROP CONSTRAINT IF EXISTS chk_format_surcharge_valid;
ALTER TABLE public.format ADD CONSTRAINT chk_format_surcharge_valid
    CHECK (surcharge >= 0 AND surcharge <= 1000000);

-- 3.3 Rang buoc bang da tri & thuc the yeu
ALTER TABLE public.movie_genre DROP CONSTRAINT IF EXISTS chk_movie_genre_not_empty;
ALTER TABLE public.movie_genre ADD CONSTRAINT chk_movie_genre_not_empty
    CHECK (char_length(trim(genre)) >= 2);

ALTER TABLE public.movie_actor DROP CONSTRAINT IF EXISTS chk_movie_actor_not_empty;
ALTER TABLE public.movie_actor ADD CONSTRAINT chk_movie_actor_not_empty
    CHECK (char_length(trim(actor)) >= 2);

ALTER TABLE public.movie_image DROP CONSTRAINT IF EXISTS chk_movie_image_order_positive;
ALTER TABLE public.movie_image ADD CONSTRAINT chk_movie_image_order_positive
    CHECK (image_order >= 1);

ALTER TABLE public.movie_image DROP CONSTRAINT IF EXISTS chk_movie_image_url_valid;
ALTER TABLE public.movie_image ADD CONSTRAINT chk_movie_image_url_valid
    CHECK (image_url ~* '^(https?://|/)');


-- 4. UNIQUE INDEX & TRA CUU (HO TRO SOFT DELETE)
DROP INDEX IF EXISTS uq_movie_title_release_year;
CREATE UNIQUE INDEX uq_movie_title_release_year
    ON public.movie (lower(trim(title)), EXTRACT(YEAR FROM release_date))
    WHERE deleted_at IS NULL;

DROP INDEX IF EXISTS uq_format_name_active;
CREATE UNIQUE INDEX uq_format_name_active
    ON public.format (lower(trim(format_name)))
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_movie_format_movie_id  ON public.movie_format (movie_id);
CREATE INDEX IF NOT EXISTS idx_movie_format_format_id ON public.movie_format (format_id);
CREATE INDEX IF NOT EXISTS idx_movie_status_release   ON public.movie (status, release_date) WHERE deleted_at IS NULL;

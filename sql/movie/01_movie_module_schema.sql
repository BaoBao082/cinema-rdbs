-- BTL2 - Module 2: Movie & Format
-- Nguyen Gia Bao - 2452127
-- Muc 1.1: Rang buoc CHECK & thuoc tinh dan xuat cho bang movie, format, movie_format

-- 1. Rang buoc CHECK cho bang movie
ALTER TABLE "movie" DROP CONSTRAINT IF EXISTS "chk_movie_name_not_empty";
ALTER TABLE "movie" ADD CONSTRAINT "chk_movie_name_not_empty"
    CHECK (char_length(trim("name")) >= 2);

ALTER TABLE "movie" DROP CONSTRAINT IF EXISTS "chk_movie_duration_valid";
ALTER TABLE "movie" ADD CONSTRAINT "chk_movie_duration_valid"
    CHECK ("duration" >= 15 AND "duration" <= 480);

ALTER TABLE "movie" DROP CONSTRAINT IF EXISTS "chk_movie_rated_valid";
ALTER TABLE "movie" ADD CONSTRAINT "chk_movie_rated_valid"
    CHECK ("rated" IN ('P', 'K', 'C13', 'C16', 'C18', 'T13', 'T16', 'T18'));

ALTER TABLE "movie" DROP CONSTRAINT IF EXISTS "chk_movie_display_order_non_negative";
ALTER TABLE "movie" ADD CONSTRAINT "chk_movie_display_order_non_negative"
    CHECK ("display_order" >= 0);

-- Bo sung cac cot thuoc tinh dan xuat tren bang movie (phuc vu Muc 2.2.2)
ALTER TABLE "movie" ADD COLUMN IF NOT EXISTS "total_formats" INT NOT NULL DEFAULT 0;
ALTER TABLE "movie" ADD COLUMN IF NOT EXISTS "max_format_surcharge" INT NOT NULL DEFAULT 0;
ALTER TABLE "movie" ADD COLUMN IF NOT EXISTS "movie_tier" VARCHAR(20) NOT NULL DEFAULT 'standard';

ALTER TABLE "movie" DROP CONSTRAINT IF EXISTS "chk_movie_total_formats_non_negative";
ALTER TABLE "movie" ADD CONSTRAINT "chk_movie_total_formats_non_negative"
    CHECK ("total_formats" >= 0);

ALTER TABLE "movie" DROP CONSTRAINT IF EXISTS "chk_movie_max_surcharge_non_negative";
ALTER TABLE "movie" ADD CONSTRAINT "chk_movie_max_surcharge_non_negative"
    CHECK ("max_format_surcharge" >= 0);

ALTER TABLE "movie" DROP CONSTRAINT IF EXISTS "chk_movie_tier_valid";
ALTER TABLE "movie" ADD CONSTRAINT "chk_movie_tier_valid"
    CHECK ("movie_tier" IN ('standard', 'featured', 'blockbuster'));

-- 2. Rang buoc CHECK cho bang format
ALTER TABLE "format" DROP CONSTRAINT IF EXISTS "chk_format_name_not_empty";
ALTER TABLE "format" ADD CONSTRAINT "chk_format_name_not_empty"
    CHECK (char_length(trim("name")) >= 2);

ALTER TABLE "format" DROP CONSTRAINT IF EXISTS "chk_format_price_valid";
ALTER TABLE "format" ADD CONSTRAINT "chk_format_price_valid"
    CHECK ("price" >= 0 AND "price" <= 1000000);

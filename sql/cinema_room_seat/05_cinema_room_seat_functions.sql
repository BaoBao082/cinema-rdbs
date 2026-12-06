SET client_encoding = 'UTF8';

-- Dọn các chữ ký hàm cũ (tránh xung đột overload hoặc đổi cấu trúc RETURNS TABLE)
DROP FUNCTION IF EXISTS public.fn_calc_room_max_revenue(UUID, INT, NUMERIC);
DROP FUNCTION IF EXISTS public.fn_calc_room_max_revenue(UUID, NUMERIC);
DROP FUNCTION IF EXISTS public.fn_classify_cinema_tier(UUID);

-- 2.4.1 HÀM 1: TÍNH DOANH THU TỐI ĐA CỦA 1 PHÒNG CHIẾU KHI LẤP ĐẦY 100% GHẾ
-- (fn_calc_room_max_revenue)
-- Nhận khóa chính phòng p_room_id (UUID) chuẩn TypeORM và giá vé cơ bản.
-- Dùng IF/ELSIF xác định phụ phí theo 3 loại phòng EERD (imax, 4dx, standard),
-- mở CURSOR + LOOP duyệt từng ghế đang hoạt động (JOIN public.seat_type) để
-- tính tổng doanh thu tối đa và thống kê cơ cấu ghế thường / ghế phụ thu.


CREATE OR REPLACE FUNCTION public.fn_calc_room_max_revenue(
    p_room_id    UUID,
    p_base_price NUMERIC
)
RETURNS TABLE (
    cinema_name      VARCHAR,
    room_id          UUID,
    room_name        VARCHAR,
    room_type        TEXT,
    total_seats      INT,
    standard_seats   INT,
    premium_seats    INT,
    format_surcharge NUMERIC(12,2),
    max_revenue      NUMERIC(14,2),
    revenue_summary  TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
    cur_seats CURSOR FOR
        SELECT st.surcharge, st.code
        FROM public.seat s
        INNER JOIN public.seat_type st ON st.id = s.seat_type_id
        WHERE s.room_id     = p_room_id
          AND s.deleted_at  IS NULL
          AND st.deleted_at IS NULL
          AND st.is_active  = TRUE;

    v_rec               RECORD;
    v_cinema_name       VARCHAR;
    v_room_name         VARCHAR;
    v_room_type         public.room_room_type_enum;
    v_format_surcharge  NUMERIC(12,2) := 0;
    v_seat_cnt          INT := 0;
    v_standard_seat_cnt INT := 0;
    v_premium_seat_cnt  INT := 0;
    v_total_revenue     NUMERIC(14,2) := 0;
BEGIN
    -- 1. Validate tham số đầu vào
    IF p_room_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi tham số: Mã phòng chiếu (p_room_id) không được để NULL!';
    END IF;

    IF p_base_price IS NULL OR p_base_price <= 0 THEN
        RAISE EXCEPTION 'Lỗi tham số: Giá vé cơ bản (p_base_price) phải lớn hơn 0 (Giá trị: %)!', p_base_price;
    END IF;

    SELECT c.name, r.name, r.room_type
    INTO v_cinema_name, v_room_name, v_room_type
    FROM public.room r
    INNER JOIN public.cinema c ON c.id = r.cinema_id
    WHERE r.id         = p_room_id
      AND r.deleted_at IS NULL
      AND c.deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Phòng chiếu ID "%" không tồn tại hoặc đã bị xóa!', p_room_id;
    END IF;

    -- 2. Xác định phụ phí định dạng phòng theo đúng 3 loại EERD bằng IF / ELSIF
    IF v_room_type = 'imax'::public.room_room_type_enum THEN
        v_format_surcharge := 50000;
    ELSIF v_room_type = '4dx'::public.room_room_type_enum THEN
        v_format_surcharge := 40000;
    ELSE
        v_format_surcharge := 0;
    END IF;

    -- 3. Mở CURSOR và duyệt từng ghế bằng LOOP + IF
    OPEN cur_seats;
    LOOP
        FETCH cur_seats INTO v_rec;
        EXIT WHEN NOT FOUND;

        v_seat_cnt := v_seat_cnt + 1;

        IF v_rec.code = 'standard'::public.seat_type_code_enum THEN
            v_standard_seat_cnt := v_standard_seat_cnt + 1;
        ELSE
            v_premium_seat_cnt := v_premium_seat_cnt + 1;
        END IF;

        v_total_revenue := v_total_revenue
                         + p_base_price
                         + v_format_surcharge
                         + COALESCE(v_rec.surcharge, 0);
    END LOOP;
    CLOSE cur_seats;

    -- 4. Trả về bảng kết quả
    cinema_name      := v_cinema_name;
    room_id          := p_room_id;
    room_name        := v_room_name;
    room_type        := COALESCE(v_room_type::TEXT, 'standard');
    total_seats      := v_seat_cnt;
    standard_seats   := v_standard_seat_cnt;
    premium_seats    := v_premium_seat_cnt;
    format_surcharge := v_format_surcharge;
    max_revenue      := v_total_revenue;
    revenue_summary  := format(
        '%s - %s (%s): %s ghế (%s thường, %s phụ thu), Phụ phí phòng: %s VNĐ, Doanh thu tối đa: %s VNĐ',
        v_cinema_name, v_room_name, COALESCE(v_room_type::TEXT, 'standard'), v_seat_cnt,
        v_standard_seat_cnt, v_premium_seat_cnt, v_format_surcharge, v_total_revenue
    );

    RETURN NEXT;
END;
$$;


-- 2.4.2 HÀM 2: PHÂN HẠNG CỤM RẠP (Flagship / Premium / Standard / Empty / Inactive)
-- (fn_classify_cinema_tier)
-- Mở CURSOR duyệt toàn bộ phòng chưa xóa mềm thuộc cụm rạp, dùng LOOP + IF/ELSIF
-- phân loại đúng 3 loại phòng EERD (imax, 4dx, standard) và cộng tổng sức chứa
-- để xếp hạng cụm rạp.


CREATE OR REPLACE FUNCTION public.fn_classify_cinema_tier(
    p_cinema_id UUID
)
RETURNS TABLE (
    cinema_name         VARCHAR,
    ward                VARCHAR,
    city                VARCHAR,
    total_rooms         INT,
    imax_rooms          INT,
    four_dx_rooms       INT,
    standard_rooms      INT,
    premium_rooms       INT,
    total_capacity      INT,
    cinema_tier         VARCHAR(30),
    classification_note TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
    cur_rooms CURSOR FOR
        SELECT r.room_type, r.total_seats
        FROM public.room r
        WHERE r.cinema_id  = p_cinema_id
          AND r.deleted_at IS NULL;

    v_rec            RECORD;
    v_cinema         RECORD;
    v_total_rooms    INT := 0;
    v_imax_rooms     INT := 0;
    v_4dx_rooms      INT := 0;
    v_standard_rooms INT := 0;
    v_premium_rooms  INT := 0;
    v_total_capacity INT := 0;
    v_tier           VARCHAR(30);
BEGIN
    -- 1. Validate tham số đầu vào
    IF p_cinema_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi tham số: Mã cụm rạp (p_cinema_id) không được để NULL!';
    END IF;

    SELECT c.name, c.ward, c.city, c.is_active
    INTO v_cinema
    FROM public.cinema c
    WHERE c.id         = p_cinema_id
      AND c.deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Cụm rạp ID "%" không tồn tại hoặc đã bị xóa!', p_cinema_id;
    END IF;

    -- 2. Mở CURSOR và xử lý LOOP / IF phân loại theo đúng 3 loại phòng EERD
    OPEN cur_rooms;
    LOOP
        FETCH cur_rooms INTO v_rec;
        EXIT WHEN NOT FOUND;

        v_total_rooms    := v_total_rooms + 1;
        v_total_capacity := v_total_capacity + COALESCE(v_rec.total_seats, 0);

        IF v_rec.room_type = 'imax'::public.room_room_type_enum THEN
            v_imax_rooms    := v_imax_rooms + 1;
            v_premium_rooms := v_premium_rooms + 1;
        ELSIF v_rec.room_type = '4dx'::public.room_room_type_enum THEN
            v_4dx_rooms     := v_4dx_rooms + 1;
            v_premium_rooms := v_premium_rooms + 1;
        ELSE
            v_standard_rooms := v_standard_rooms + 1;
        END IF;
    END LOOP;
    CLOSE cur_rooms;

    -- 3. Phân hạng cụm rạp bằng IF / ELSIF
    IF v_cinema.is_active = FALSE THEN
        v_tier := 'Inactive';
    ELSIF v_total_rooms = 0 THEN
        v_tier := 'Empty';
    ELSIF v_premium_rooms >= 2 AND v_total_capacity >= 400 THEN
        v_tier := 'Flagship';
    ELSIF v_premium_rooms >= 1 THEN
        v_tier := 'Premium';
    ELSE
        v_tier := 'Standard';
    END IF;

    -- 4. Trả về bảng kết quả
    cinema_name         := v_cinema.name;
    ward                := v_cinema.ward;
    city                := v_cinema.city;
    total_rooms         := v_total_rooms;
    imax_rooms          := v_imax_rooms;
    four_dx_rooms       := v_4dx_rooms;
    standard_rooms      := v_standard_rooms;
    premium_rooms       := v_premium_rooms;
    total_capacity      := v_total_capacity;
    cinema_tier         := v_tier;
    classification_note := format(
        'Cụm rạp %s xếp hạng [%s]: %s phòng (%s IMAX, %s 4DX, %s Standard), tổng sức chứa %s ghế.',
        v_cinema.name, v_tier, v_total_rooms, v_imax_rooms,
        v_4dx_rooms, v_standard_rooms, v_total_capacity
    );

    RETURN NEXT;
END;
$$;
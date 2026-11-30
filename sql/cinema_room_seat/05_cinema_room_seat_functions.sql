SET client_encoding = 'UTF8';

-- Dọn chữ ký cũ (nếu có thay đổi cấu trúc cột RETURNS TABLE từ bản trước)
DROP FUNCTION IF EXISTS public.fn_calc_room_max_revenue(UUID, INT, NUMERIC);
DROP FUNCTION IF EXISTS public.fn_classify_cinema_tier(UUID);

-- 2.4.1 HÀM 1: TÍNH DOANH THU TỐI ĐA CỦA 1 PHÒNG CHIẾU KHI LẤP ĐẦY 100% GHẾ
-- (fn_calc_room_max_revenue)
-- Nhận khóa tổ hợp phòng (p_cinema_id, p_room_no) đúng theo Mapping.
-- Sử dụng IF/ELSIF xác định phụ phí định dạng theo 3 lớp con EERD (imax, 4dx,
-- standard kèm thuộc tính is_3d_supported), mở CURSOR + LOOP duyệt từng ghế
-- còn hoạt động (JOIN public.type) để cộng dồn doanh thu và thống kê cơ cấu ghế.

CREATE OR REPLACE FUNCTION public.fn_calc_room_max_revenue(
    p_cinema_id  UUID,
    p_room_no    INT,
    p_base_price NUMERIC
)
RETURNS TABLE (
    cinema_name      VARCHAR(200),
    room_no          INT,
    room_name        VARCHAR(100),
    room_type        TEXT,
    room_status      TEXT,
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
        SELECT t.surcharge, t.seat_category
        FROM public.seat s
        INNER JOIN public.type t ON t.id = s.type_id
        WHERE s.cinema_id  = p_cinema_id
          AND s.room_no    = p_room_no
          AND s.deleted_at IS NULL
          AND t.deleted_at IS NULL;

    v_rec               RECORD;
    v_cinema_name       VARCHAR(200);
    v_room_name         VARCHAR(100);
    v_room_type         public.room_room_type_enum;
    v_room_status       public.room_status_enum;
    v_is_3d             BOOLEAN;
    v_format_surcharge  NUMERIC(12,2) := 0;
    v_seat_cnt          INT := 0;
    v_standard_seat_cnt INT := 0;
    v_premium_seat_cnt  INT := 0;
    v_total_revenue     NUMERIC(14,2) := 0;
BEGIN
    -- 1. Validate tham số đầu vào
    IF p_cinema_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi tham số: Mã cụm rạp (p_cinema_id) không được để NULL!';
    END IF;

    IF p_room_no IS NULL OR p_room_no <= 0 THEN
        RAISE EXCEPTION 'Lỗi tham số: Số phòng (p_room_no) phải lớn hơn 0 (Giá trị: %)!', p_room_no;
    END IF;

    IF p_base_price IS NULL OR p_base_price <= 0 THEN
        RAISE EXCEPTION 'Lỗi tham số: Giá vé cơ bản (p_base_price) phải lớn hơn 0 (Giá trị: %)!', p_base_price;
    END IF;

    SELECT c.name, r.name, r.room_type, r.status, r.is_3d_supported
    INTO v_cinema_name, v_room_name, v_room_type, v_room_status, v_is_3d
    FROM public.room r
    INNER JOIN public.cinema c ON c.id = r.cinema_id
    WHERE r.cinema_id  = p_cinema_id
      AND r.room_no    = p_room_no
      AND r.deleted_at IS NULL
      AND c.deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Phòng số % tại cụm rạp ID "%" không tồn tại hoặc đã bị xóa!',
            p_room_no, p_cinema_id;
    END IF;

    -- 2. Xác định phụ phí định dạng phòng chiếu theo 3 lớp con EERD bằng IF / ELSIF
    IF v_room_type = 'imax'::public.room_room_type_enum THEN
        v_format_surcharge := 50000;
    ELSIF v_room_type = '4dx'::public.room_room_type_enum THEN
        v_format_surcharge := 40000;
    ELSIF v_room_type = 'standard'::public.room_room_type_enum AND v_is_3d IS TRUE THEN
        v_format_surcharge := 20000;
    ELSE
        v_format_surcharge := 0;
    END IF;

    -- 3. Mở CURSOR và duyệt từng ghế bằng LOOP + IF
    OPEN cur_seats;
    LOOP
        FETCH cur_seats INTO v_rec;
        EXIT WHEN NOT FOUND;

        v_seat_cnt := v_seat_cnt + 1;

        IF v_rec.seat_category = 'standard'::public.type_seat_category_enum THEN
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
    room_no          := p_room_no;
    room_name        := v_room_name;
    room_type        := v_room_type::TEXT;
    room_status      := v_room_status::TEXT;
    total_seats      := v_seat_cnt;
    standard_seats   := v_standard_seat_cnt;
    premium_seats    := v_premium_seat_cnt;
    format_surcharge := v_format_surcharge;
    max_revenue      := v_total_revenue;
    revenue_summary  := format(
        '%s - %s (%s): %s ghế (%s thường, %s phụ thu), Phụ phí phòng: %s VNĐ, Doanh thu tối đa: %s VNĐ',
        v_cinema_name, v_room_name, v_room_type, v_seat_cnt,
        v_standard_seat_cnt, v_premium_seat_cnt, v_format_surcharge, v_total_revenue
    );

    RETURN NEXT;
END;
$$;



-- 2.4.2 HÀM 2: PHÂN HẠNG CỤM RẠP (Flagship / Premium / Standard / Empty / Inactive)
-- (fn_classify_cinema_tier)
-- Sử dụng CURSOR duyệt toàn bộ phòng chưa xóa mềm thuộc cụm rạp, LOOP + IF
-- tách biệt phòng 'active', 'maintenance', 'inactive', đếm số phòng định dạng
-- cao cấp ('imax', '4dx') và tổng sức chứa hoạt động để xếp hạng cụm rạp.

CREATE OR REPLACE FUNCTION public.fn_classify_cinema_tier(
    p_cinema_id UUID
)
RETURNS TABLE (
    cinema_name         VARCHAR(200),
    district            VARCHAR(100),
    city                VARCHAR(100),
    active_rooms        INT,
    maintenance_rooms   INT,
    inactive_rooms      INT,
    premium_rooms       INT,
    active_capacity     INT,
    cinema_tier         VARCHAR(30),
    classification_note TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
    cur_rooms CURSOR FOR
        SELECT r.room_type, r.status, r.total_seats
        FROM public.room r
        WHERE r.cinema_id  = p_cinema_id
          AND r.deleted_at IS NULL;

    v_rec               RECORD;
    v_cinema            RECORD;
    v_active_rooms      INT := 0;
    v_maintenance_rooms INT := 0;
    v_inactive_rooms    INT := 0;
    v_premium_rooms     INT := 0;
    v_active_capacity   INT := 0;
    v_tier              VARCHAR(30);
BEGIN
    -- 1. Validate tham số đầu vào
    IF p_cinema_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi tham số: Mã cụm rạp (p_cinema_id) không được để NULL!';
    END IF;

    SELECT c.name, c.district, c.city, c.is_active
    INTO v_cinema
    FROM public.cinema c
    WHERE c.id         = p_cinema_id
      AND c.deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Cụm rạp ID "%" không tồn tại hoặc đã bị xóa!', p_cinema_id;
    END IF;

    -- 2. Mở CURSOR và xử lý LOOP / IF phân loại trạng thái & định dạng từng phòng
    OPEN cur_rooms;
    LOOP
        FETCH cur_rooms INTO v_rec;
        EXIT WHEN NOT FOUND;

        IF v_rec.status = 'active'::public.room_status_enum THEN
            v_active_rooms    := v_active_rooms + 1;
            v_active_capacity := v_active_capacity + COALESCE(v_rec.total_seats, 0);

            IF v_rec.room_type IN ('imax'::public.room_room_type_enum, '4dx'::public.room_room_type_enum) THEN
                v_premium_rooms := v_premium_rooms + 1;
            END IF;
        ELSIF v_rec.status = 'maintenance'::public.room_status_enum THEN
            v_maintenance_rooms := v_maintenance_rooms + 1;
        ELSIF v_rec.status = 'inactive'::public.room_status_enum THEN
            v_inactive_rooms := v_inactive_rooms + 1;
        END IF;
    END LOOP;
    CLOSE cur_rooms;

    -- 3. Phân hạng cụm rạp bằng IF / ELSIF
    IF v_cinema.is_active = FALSE THEN
        v_tier := 'Inactive';
    ELSIF v_active_rooms = 0 THEN
        v_tier := 'Empty';
    ELSIF v_premium_rooms >= 2 AND v_active_capacity >= 400 THEN
        v_tier := 'Flagship';
    ELSIF v_premium_rooms >= 1 THEN
        v_tier := 'Premium';
    ELSE
        v_tier := 'Standard';
    END IF;

    -- 4. Trả về bảng kết quả
    cinema_name         := v_cinema.name;
    district            := v_cinema.district;
    city                := v_cinema.city;
    active_rooms        := v_active_rooms;
    maintenance_rooms   := v_maintenance_rooms;
    inactive_rooms      := v_inactive_rooms;
    premium_rooms       := v_premium_rooms;
    active_capacity     := v_active_capacity;
    cinema_tier         := v_tier;
    classification_note := format(
        'Cụm rạp %s xếp hạng [%s]: %s phòng hoạt động (%s phòng IMAX/4DX, %s bảo trì, %s ngưng hoạt động), tổng sức chứa hoạt động %s ghế.',
        v_cinema.name, v_tier, v_active_rooms, v_premium_rooms,
        v_maintenance_rooms, v_inactive_rooms, v_active_capacity
    );

    RETURN NEXT;
END;
$$;
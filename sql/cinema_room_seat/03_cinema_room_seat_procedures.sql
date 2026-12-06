SET client_encoding = 'UTF8';

-- 0. DỌN CÁC CHỮ KÝ THỦ TỤC / HÀM CŨ (TRÁNH XUNG ĐỘT OVERLOAD TRÊN cinema_rdbs)

DROP PROCEDURE IF EXISTS public.sp_insert_cinema(
    VARCHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR,
    TEXT, DOUBLE PRECISION, DOUBLE PRECISION, VARCHAR, BOOLEAN
);
DROP PROCEDURE IF EXISTS public.sp_insert_cinema(
    VARCHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR,
    TEXT, DOUBLE PRECISION, DOUBLE PRECISION, BOOLEAN, VARCHAR, UUID
);
DROP PROCEDURE IF EXISTS public.sp_update_cinema(
    UUID, VARCHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR,
    TEXT, DOUBLE PRECISION, DOUBLE PRECISION, VARCHAR, BOOLEAN
);
DROP PROCEDURE IF EXISTS public.sp_update_cinema(
    UUID, VARCHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR, VARCHAR,
    TEXT, DOUBLE PRECISION, DOUBLE PRECISION, BOOLEAN, VARCHAR
);
DROP PROCEDURE IF EXISTS public.sp_delete_cinema(UUID);

DROP FUNCTION IF EXISTS public.sp_search_cinema_rooms(VARCHAR, VARCHAR, BOOLEAN);
DROP FUNCTION IF EXISTS public.sp_report_cinema_capacity(VARCHAR, INT);

DROP PROCEDURE IF EXISTS public.sp_search_cinema_rooms(
    VARCHAR, VARCHAR, VARCHAR, VARCHAR, BOOLEAN, VARCHAR, VARCHAR, VARCHAR, REFCURSOR
);



-- MỤC 2.1: STORED PROCEDURES INSERT / UPDATE / DELETE CHO BẢNG CINEMA


-- 2.1.1 THỦ TỤC THÊM MỚI CỤM RẠP (sp_insert_cinema)
-- Kiểm tra đầy đủ: tên >= 2 ký tự & không trùng tên rạp đang tồn tại (deleted_at IS NULL),
-- địa chỉ không rỗng, SĐT gồm chữ số & khoảng trắng (tổng 8-15 chữ số),
-- tọa độ lat [-90, 90] / long [-180, 180], link Google Maps bắt đầu bằng http(s)://.
-- Trả về UUID cụm rạp mới tạo qua tham số INOUT p_new_cinema_id.

CREATE OR REPLACE PROCEDURE public.sp_insert_cinema(
    p_name                VARCHAR(200),
    p_phone               VARCHAR(20),
    p_address             VARCHAR(500),
    p_ward                VARCHAR(100)     DEFAULT NULL,
    p_city                VARCHAR(100)     DEFAULT NULL,
    p_fax                 VARCHAR(20)      DEFAULT NULL,
    p_hotline             VARCHAR(20)      DEFAULT NULL,
    p_image_urls          VARCHAR[]        DEFAULT NULL,
    p_description         TEXT             DEFAULT NULL,
    p_lat                 DOUBLE PRECISION DEFAULT NULL,
    p_long                DOUBLE PRECISION DEFAULT NULL,
    p_link_ggmap          VARCHAR(500)     DEFAULT NULL,
    p_is_active           BOOLEAN          DEFAULT TRUE,
    INOUT p_new_cinema_id UUID             DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. Validate tên cụm rạp (chỉ so trùng với các rạp chưa bị xóa mềm)
    IF p_name IS NULL OR length(trim(p_name)) < 2 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu [name]: Tên cụm rạp không được để trống và phải có ít nhất 2 ký tự!';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.cinema
        WHERE lower(trim(name)) = lower(trim(p_name))
          AND deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'Lỗi trùng lặp [name]: Cụm rạp "%" đã tồn tại trên hệ thống!', trim(p_name);
    END IF;

    -- 2. Validate địa chỉ & số điện thoại (đồng bộ chk_cinema_phone_format)
    IF p_address IS NULL OR trim(p_address) = '' THEN
        RAISE EXCEPTION 'Lỗi nhập liệu [address]: Địa chỉ cụm rạp không được để trống!';
    END IF;

    IF p_phone IS NULL
       OR trim(p_phone) !~ '^[0-9 ]+$'
       OR length(replace(trim(p_phone), ' ', '')) NOT BETWEEN 8 AND 15 THEN
        RAISE EXCEPTION 'Lỗi định dạng [phone]: Số điện thoại "%" không hợp lệ (chỉ gồm chữ số và khoảng trắng, tổng 8-15 chữ số)!',
            COALESCE(p_phone, 'NULL');
    END IF;

    -- 3. Validate tọa độ địa lý & đường dẫn Google Maps
    IF p_lat IS NOT NULL AND (p_lat < -90 OR p_lat > 90) THEN
        RAISE EXCEPTION 'Lỗi tọa độ [lat]: Vĩ độ % nằm ngoài phạm vi hợp lệ [-90, 90]!', p_lat;
    END IF;

    IF p_long IS NOT NULL AND (p_long < -180 OR p_long > 180) THEN
        RAISE EXCEPTION 'Lỗi tọa độ [long]: Kinh độ % nằm ngoài phạm vi hợp lệ [-180, 180]!', p_long;
    END IF;

    IF p_link_ggmap IS NOT NULL AND trim(p_link_ggmap) <> ''
       AND trim(p_link_ggmap) !~* '^https?://' THEN
        RAISE EXCEPTION 'Lỗi định dạng [link_ggmap]: Đường dẫn "%" phải bắt đầu bằng http:// hoặc https://!', p_link_ggmap;
    END IF;

    -- 4. Thực hiện INSERT
    p_new_cinema_id := COALESCE(p_new_cinema_id, public.uuid_generate_v4());

    INSERT INTO public.cinema (
        id, name, phone, address, ward, city, fax, hotline,
        image_urls, description, lat, long, link_ggmap, is_active,
        created_at, updated_at
    ) VALUES (
        p_new_cinema_id,
        trim(p_name),
        trim(p_phone),
        trim(p_address),
        NULLIF(trim(p_ward), ''),
        NULLIF(trim(p_city), ''),
        NULLIF(trim(p_fax), ''),
        NULLIF(trim(p_hotline), ''),
        p_image_urls,
        p_description,
        p_lat,
        p_long,
        NULLIF(trim(p_link_ggmap), ''),
        COALESCE(p_is_active, TRUE),
        now(),
        now()
    );

    RAISE NOTICE '>>> Thêm mới cụm rạp "%" thành công (ID: %).', trim(p_name), p_new_cinema_id;
END;
$$;


-- 2.1.2 THỦ TỤC CẬP NHẬT CỤM RẠP (sp_update_cinema)
-- Hỗ trợ Partial Update (tham số truyền NULL sẽ giữ nguyên giá trị cũ).
-- Ràng buộc nghiệp vụ:
--   - Chỉ cho phép cập nhật bản ghi tồn tại và chưa xóa mềm (deleted_at IS NULL).
--   - Kiểm tra đầy đủ tính hợp lệ dữ liệu và chống trùng tên với rạp đang hoạt động khác.
--   - Chặn chuyển is_active = FALSE nếu bảng SHOWTIME (qua room_id) vẫn còn suất chiếu
--     đang mở bán / đã đầy / sắp chiếu ('upcoming', 'open', 'full') tại cụm rạp này.

CREATE OR REPLACE PROCEDURE public.sp_update_cinema(
    p_cinema_id     UUID,
    p_name          VARCHAR(200)     DEFAULT NULL,
    p_phone         VARCHAR(20)      DEFAULT NULL,
    p_address       VARCHAR(500)     DEFAULT NULL,
    p_ward          VARCHAR(100)     DEFAULT NULL,
    p_city          VARCHAR(100)     DEFAULT NULL,
    p_fax           VARCHAR(20)      DEFAULT NULL,
    p_hotline       VARCHAR(20)      DEFAULT NULL,
    p_image_urls    VARCHAR[]        DEFAULT NULL,
    p_description   TEXT             DEFAULT NULL,
    p_lat           DOUBLE PRECISION DEFAULT NULL,
    p_long          DOUBLE PRECISION DEFAULT NULL,
    p_link_ggmap    VARCHAR(500)     DEFAULT NULL,
    p_is_active     BOOLEAN          DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_cinema           RECORD;
    v_target_name      VARCHAR(200);
    v_target_phone     VARCHAR(20);
    v_target_address   VARCHAR(500);
    v_target_ward      VARCHAR(100);
    v_target_city      VARCHAR(100);
    v_target_fax       VARCHAR(20);
    v_target_hotline   VARCHAR(20);
    v_target_lat       DOUBLE PRECISION;
    v_target_long      DOUBLE PRECISION;
    v_target_link      VARCHAR(500);
    v_target_active    BOOLEAN;
    v_active_showtimes INT := 0;
BEGIN
    -- 1. Kiểm tra cụm rạp tồn tại và chưa bị xóa mềm
    IF p_cinema_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi tham số [p_cinema_id]: Mã cụm rạp không được để trống!';
    END IF;

    SELECT * INTO v_cinema
    FROM public.cinema
    WHERE id = p_cinema_id
      AND deleted_at IS NULL;

    IF v_cinema.id IS NULL THEN
        RAISE EXCEPTION 'Không tìm thấy: Cụm rạp với ID "%" không tồn tại hoặc đã bị xóa!', p_cinema_id;
    END IF;

    -- 2. Xác định giá trị đích (NULL -> giữ nguyên giá trị cũ)
    v_target_name    := COALESCE(trim(p_name), v_cinema.name);
    v_target_phone   := COALESCE(trim(p_phone), v_cinema.phone);
    v_target_address := COALESCE(trim(p_address), v_cinema.address);
    v_target_ward    := CASE WHEN p_ward IS NULL THEN v_cinema.ward ELSE NULLIF(trim(p_ward), '') END;
    v_target_city    := CASE WHEN p_city IS NULL THEN v_cinema.city ELSE NULLIF(trim(p_city), '') END;
    v_target_fax     := CASE WHEN p_fax IS NULL THEN v_cinema.fax ELSE NULLIF(trim(p_fax), '') END;
    v_target_hotline := CASE WHEN p_hotline IS NULL THEN v_cinema.hotline ELSE NULLIF(trim(p_hotline), '') END;
    v_target_lat     := COALESCE(p_lat, v_cinema.lat);
    v_target_long    := COALESCE(p_long, v_cinema.long);
    v_target_link    := CASE WHEN p_link_ggmap IS NULL THEN v_cinema.link_ggmap ELSE NULLIF(trim(p_link_ggmap), '') END;
    v_target_active  := COALESCE(p_is_active, v_cinema.is_active);

    -- 3. Validate dữ liệu sau khi cập nhật
    IF length(v_target_name) < 2 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu [name]: Tên cụm rạp phải có ít nhất 2 ký tự!';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.cinema
        WHERE lower(trim(name)) = lower(v_target_name)
          AND id <> p_cinema_id
          AND deleted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'Lỗi trùng lặp [name]: Tên cụm rạp "%" đã được sử dụng bởi rạp khác!', v_target_name;
    END IF;

    IF v_target_address = '' THEN
        RAISE EXCEPTION 'Lỗi nhập liệu [address]: Địa chỉ cụm rạp không được để rỗng!';
    END IF;

    IF v_target_phone !~ '^[0-9 ]+$'
       OR length(replace(v_target_phone, ' ', '')) NOT BETWEEN 8 AND 15 THEN
        RAISE EXCEPTION 'Lỗi định dạng [phone]: Số điện thoại "%" không hợp lệ (chỉ gồm chữ số và khoảng trắng, tổng 8-15 chữ số)!', v_target_phone;
    END IF;

    IF v_target_lat IS NOT NULL AND (v_target_lat < -90 OR v_target_lat > 90) THEN
        RAISE EXCEPTION 'Lỗi tọa độ [lat]: Vĩ độ % nằm ngoài phạm vi hợp lệ [-90, 90]!', v_target_lat;
    END IF;

    IF v_target_long IS NOT NULL AND (v_target_long < -180 OR v_target_long > 180) THEN
        RAISE EXCEPTION 'Lỗi tọa độ [long]: Kinh độ % nằm ngoài phạm vi hợp lệ [-180, 180]!', v_target_long;
    END IF;

    IF v_target_link IS NOT NULL AND v_target_link !~* '^https?://' THEN
        RAISE EXCEPTION 'Lỗi định dạng [link_ggmap]: Đường dẫn "%" phải bắt đầu bằng http:// hoặc https://!', v_target_link;
    END IF;

    -- 4. Ràng buộc nghiệp vụ: chặn ngưng hoạt động nếu còn suất chiếu đang mở bán / đã đầy / sắp chiếu
    IF v_cinema.is_active = TRUE AND v_target_active = FALSE
       AND to_regclass('public.showtime') IS NOT NULL THEN
        EXECUTE '
            SELECT COUNT(*)
            FROM public.showtime st
            INNER JOIN public.room r ON r.id = st.room_id
            WHERE r.cinema_id = $1
              AND st.deleted_at IS NULL
              AND st.status::TEXT IN (''upcoming'', ''open'', ''full'')
        ' INTO v_active_showtimes USING p_cinema_id;

        IF v_active_showtimes > 0 THEN
            RAISE EXCEPTION 'Lỗi nghiệp vụ [is_active]: Không thể ngưng hoạt động rạp "%" vì vẫn còn % suất chiếu đang mở bán, đã đầy hoặc sắp chiếu!',
                v_cinema.name, v_active_showtimes;
        END IF;
    END IF;

    -- 5. Thực hiện UPDATE đồng bộ updated_at
    UPDATE public.cinema
    SET name        = v_target_name,
        phone       = v_target_phone,
        address     = v_target_address,
        ward        = v_target_ward,
        city        = v_target_city,
        fax         = v_target_fax,
        hotline     = v_target_hotline,
        image_urls  = COALESCE(p_image_urls, image_urls),
        description = COALESCE(p_description, description),
        lat         = v_target_lat,
        long        = v_target_long,
        link_ggmap  = v_target_link,
        is_active   = v_target_active,
        updated_at  = now()
    WHERE id = p_cinema_id;

    RAISE NOTICE '>>> Cập nhật cụm rạp "%" thành công (is_active: %).', v_target_name, v_target_active;
END;
$$;


-- 2.1.3 THỦ TỤC XÓA CỤM RẠP (sp_delete_cinema)
-- Quy định nghiệp vụ:
--   * BỊ CẤM XÓA:
--     (1) Cụm rạp đang hoạt động (is_active = TRUE).
--     (2) Cụm rạp đang liên kết với suất chiếu trong SHOWTIME (xóa mềm chỉ kiểm tra
--         suất chiếu chưa xóa mềm st.deleted_at IS NULL; xóa cứng kiểm tra mọi bản ghi).
--     (3) Cụm rạp có ghế đã phát sinh vé trong BOOKING_DETAIL (khi xóa cứng).
--   * Hỗ trợ cả 2 chế độ:
--     - p_hard_delete = TRUE  (mặc định): xóa cứng tường minh theo thứ tự seat -> room -> cinema.
--     - p_hard_delete = FALSE (Backend) : xóa mềm (set deleted_at = now()) theo chuỗi seat -> room -> cinema.

CREATE OR REPLACE PROCEDURE public.sp_delete_cinema(
    p_cinema_id   UUID,
    p_hard_delete BOOLEAN DEFAULT TRUE
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_name           VARCHAR(200);
    v_is_active      BOOLEAN;
    v_hard_delete    BOOLEAN := COALESCE(p_hard_delete, TRUE);
    v_showtime_count INT := 0;
    v_booking_count  INT := 0;
BEGIN
    -- 1. Kiểm tra cụm rạp tồn tại và chưa bị xóa mềm
    IF p_cinema_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi tham số [p_cinema_id]: Mã cụm rạp cần xóa không được để trống!';
    END IF;

    SELECT name, is_active INTO v_name, v_is_active
    FROM public.cinema
    WHERE id = p_cinema_id
      AND deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy: Cụm rạp với ID "%" không tồn tại hoặc đã bị xóa!', p_cinema_id;
    END IF;

    -- 2. Chặn xóa cụm rạp đang hoạt động
    IF v_is_active = TRUE THEN
        RAISE EXCEPTION 'CHÍNH SÁCH VẬN HÀNH TỪ CHỐI: Cụm rạp "%" đang hoạt động (is_active = TRUE). Phải chuyển sang ngưng hoạt động trước khi xóa!', v_name;
    END IF;

    -- 3. Chặn xóa cụm rạp có suất chiếu liên kết trong SHOWTIME
    --    (Soft-delete bỏ qua suất chiếu đã xóa mềm; Hard-delete kiểm tra tất cả để bảo toàn FK)
    IF to_regclass('public.showtime') IS NOT NULL THEN
        EXECUTE '
            SELECT COUNT(*)
            FROM public.showtime st
            INNER JOIN public.room r ON r.id = st.room_id
            WHERE r.cinema_id = $1
              AND ($2 = TRUE OR st.deleted_at IS NULL)
        ' INTO v_showtime_count USING p_cinema_id, v_hard_delete;

        IF v_showtime_count > 0 THEN
            RAISE EXCEPTION 'CHÍNH SÁCH TOÀN VẸN TỪ CHỐI: Cụm rạp "%" đang liên kết với % suất chiếu trong SHOWTIME, không thể xóa!',
                v_name, v_showtime_count;
        END IF;
    END IF;

    -- 4. Thực hiện xóa (cứng hoặc mềm theo thứ tự phụ thuộc khóa ngoại)
    IF v_hard_delete THEN
        IF to_regclass('public.booking_detail') IS NOT NULL THEN
            EXECUTE '
                SELECT COUNT(*)
                FROM public.booking_detail bd
                INNER JOIN public.seat s ON s.id = bd.seat_id
                INNER JOIN public.room r ON r.id = s.room_id
                WHERE r.cinema_id = $1
            ' INTO v_booking_count USING p_cinema_id;

            IF v_booking_count > 0 THEN
                RAISE EXCEPTION 'CHÍNH SÁCH TOÀN VẸN TỪ CHỐI: Cụm rạp "%" có % ghế đã gắn với hóa đơn đặt vé, không thể xóa cứng!',
                    v_name, v_booking_count;
            END IF;
        END IF;

        DELETE FROM public.seat
        WHERE room_id IN (SELECT id FROM public.room WHERE cinema_id = p_cinema_id);

        DELETE FROM public.room WHERE cinema_id = p_cinema_id;
        DELETE FROM public.cinema WHERE id = p_cinema_id;

        RAISE NOTICE '>>> Đã xóa cứng thành công cụm rạp "%" (ID: %).', v_name, p_cinema_id;
    ELSE
        UPDATE public.seat
        SET deleted_at = now(), updated_at = now()
        WHERE room_id IN (SELECT id FROM public.room WHERE cinema_id = p_cinema_id)
          AND deleted_at IS NULL;

        UPDATE public.room
        SET deleted_at = now(), updated_at = now()
        WHERE cinema_id = p_cinema_id
          AND deleted_at IS NULL;

        UPDATE public.cinema
        SET deleted_at = now(), updated_at = now()
        WHERE id = p_cinema_id;

        RAISE NOTICE '>>> Đã xóa mềm (soft delete) thành công cụm rạp "%" (ID: %).', v_name, p_cinema_id;
    END IF;
END;
$$;



-- MỤC 2.3: STORED PROCEDURES TRUY VẤN DỮ LIỆU (TRẢ VỀ REFCURSOR)


-- 2.3.1 THỦ TỤC 1: TRA CỨU & TÌM KIẾM DANH SÁCH PHÒNG CHIẾU THEO CỤM RẠP
-- (sp_search_cinema_rooms)
-- JOIN 2 bảng (cinema + room) + WHERE (nhiều tham số lọc + deleted_at IS NULL)
-- + ORDER BY động. Chỉ chấp nhận đúng 3 loại phòng EERD: ('standard', 'imax', '4dx').

CREATE OR REPLACE PROCEDURE public.sp_search_cinema_rooms(
    p_city       VARCHAR(100) DEFAULT NULL,
    p_ward       VARCHAR(100) DEFAULT NULL,
    p_room_type  VARCHAR(20)  DEFAULT NULL,
    p_is_active  BOOLEAN      DEFAULT NULL,
    p_search     VARCHAR(100) DEFAULT NULL,
    p_sort_by    VARCHAR(30)  DEFAULT 'cinema_name',
    p_sort_dir   VARCHAR(4)   DEFAULT 'ASC',
    INOUT p_refcursor REFCURSOR = 'cur_cinema_rooms'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_search_pattern VARCHAR(120);
    v_sort_col       VARCHAR(30);
    v_sort_order     VARCHAR(4);
BEGIN
    IF p_room_type IS NOT NULL AND length(trim(p_room_type)) > 0
       AND lower(trim(p_room_type)) NOT IN ('standard', 'imax', '4dx') THEN
        RAISE EXCEPTION 'Tham số lọc không hợp lệ: Loại phòng "%" phải thuộc đúng 3 loại EERD (standard, imax, 4dx)!', p_room_type;
    END IF;

    v_search_pattern := CASE
        WHEN p_search IS NOT NULL AND length(trim(p_search)) > 0 THEN '%' || lower(trim(p_search)) || '%'
        ELSE NULL
    END;

    v_sort_col   := COALESCE(lower(trim(p_sort_by)), 'cinema_name');
    v_sort_order := CASE WHEN upper(trim(COALESCE(p_sort_dir, 'ASC'))) = 'DESC' THEN 'DESC' ELSE 'ASC' END;

    OPEN p_refcursor FOR
        SELECT
            c.id                                         AS cinema_id,
            c.name                                       AS cinema_name,
            c.address                                    AS full_address,
            c.ward,
            c.city,
            c.is_active,
            COALESCE(array_length(c.image_urls, 1), 0)   AS image_count,
            r.id                                         AS room_id,
            r.name                                       AS room_name,
            r.room_type::TEXT                            AS room_type,
            r.total_seats,
            r.updated_at
        FROM public.cinema c
        INNER JOIN public.room r ON r.cinema_id = c.id
        WHERE c.deleted_at IS NULL
          AND r.deleted_at IS NULL
          AND (p_city IS NULL OR trim(p_city) = '' OR c.city ILIKE '%' || trim(p_city) || '%')
          AND (p_ward IS NULL OR trim(p_ward) = '' OR c.ward ILIKE '%' || trim(p_ward) || '%')
          AND (p_room_type IS NULL OR trim(p_room_type) = '' OR r.room_type::TEXT = lower(trim(p_room_type)))
          AND (p_is_active IS NULL OR c.is_active = p_is_active)
          AND (
              v_search_pattern IS NULL
              OR lower(c.name) LIKE v_search_pattern
              OR lower(c.address) LIKE v_search_pattern
              OR lower(COALESCE(c.ward, '')) LIKE v_search_pattern
              OR lower(r.name) LIKE v_search_pattern
          )
        ORDER BY
            CASE WHEN v_sort_col = 'total_seats' AND v_sort_order = 'ASC'  THEN r.total_seats END ASC,
            CASE WHEN v_sort_col = 'total_seats' AND v_sort_order = 'DESC' THEN r.total_seats END DESC,
            CASE WHEN v_sort_col = 'room_name'   AND v_sort_order = 'ASC'  THEN r.name END ASC,
            CASE WHEN v_sort_col = 'room_name'   AND v_sort_order = 'DESC' THEN r.name END DESC,
            CASE WHEN v_sort_col = 'cinema_name' AND v_sort_order = 'DESC' THEN c.name END DESC,
            c.name ASC,
            r.name ASC;
END;
$$;


-- 2.3.2 THỦ TỤC 2: BÁO CÁO QUY MÔ & PHỤ THU GHẾ THEO CỤM RẠP
-- (sp_report_cinema_capacity)
-- LEFT JOIN 4 bảng: cinema, room, seat, seat_type (giữ lại rạp chưa có phòng/ghế khi p_min_seats = 0).
-- Đầy đủ: COUNT, AVG, MAX cùng WHERE (deleted_at IS NULL), GROUP BY, HAVING, ORDER BY.

CREATE OR REPLACE PROCEDURE public.sp_report_cinema_capacity(
    p_city       VARCHAR(100) DEFAULT NULL,
    p_room_type  VARCHAR(20)  DEFAULT NULL,
    p_min_seats  INT          DEFAULT 0,
    INOUT p_refcursor REFCURSOR = 'cur_cinema_capacity'
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_room_type IS NOT NULL AND length(trim(p_room_type)) > 0
       AND lower(trim(p_room_type)) NOT IN ('standard', 'imax', '4dx') THEN
        RAISE EXCEPTION 'Tham số lọc không hợp lệ: Loại phòng "%" phải thuộc đúng 3 loại EERD (standard, imax, 4dx)!', p_room_type;
    END IF;

    IF COALESCE(p_min_seats, 0) < 0 THEN
        RAISE EXCEPTION 'Lỗi tham số [p_min_seats]: Ngưỡng số ghế tối thiểu không được âm (Giá trị: %)!', p_min_seats;
    END IF;

    OPEN p_refcursor FOR
        SELECT
            c.id                                                                                  AS cinema_id,
            c.name                                                                                AS cinema_name,
            c.ward,
            c.city,
            COUNT(DISTINCT r.id)::INT                                                             AS active_room_count,
            COUNT(st.id)::INT                                                                     AS total_seat_count,
            COUNT(CASE WHEN st.code = 'standard'::public.seat_type_code_enum THEN 1 END)::INT     AS standard_seat_count,
            COUNT(CASE WHEN st.code IN ('vip', 'sweetbox', 'deluxe') THEN 1 END)::INT             AS premium_seat_count,
            ROUND(COALESCE(AVG(st.surcharge), 0), 2)::NUMERIC(12,2)                               AS avg_surcharge,
            COALESCE(MAX(st.surcharge), 0)::NUMERIC(12,2)                                         AS max_surcharge
        FROM public.cinema c
        LEFT JOIN public.room r
            ON r.cinema_id  = c.id
           AND r.deleted_at IS NULL
           AND (p_room_type IS NULL OR trim(p_room_type) = '' OR r.room_type::TEXT = lower(trim(p_room_type)))
        LEFT JOIN public.seat s
            ON s.room_id    = r.id
           AND s.deleted_at IS NULL
        LEFT JOIN public.seat_type st
            ON st.id         = s.seat_type_id
           AND st.deleted_at IS NULL
           AND st.is_active  = TRUE
        WHERE c.deleted_at IS NULL
          AND c.is_active  = TRUE
          AND (p_city IS NULL OR trim(p_city) = '' OR c.city ILIKE '%' || trim(p_city) || '%')
        GROUP BY c.id, c.name, c.ward, c.city
        HAVING COUNT(st.id) >= COALESCE(p_min_seats, 0)
        ORDER BY total_seat_count DESC, avg_surcharge DESC, c.name ASC;
END;
$$;
SET client_encoding = 'UTF8';

-- MỤC 2.1 : STORED PROCEDURES INSERT / UPDATE / DELETE CHO BẢNG CINEMA

-- 2.1.1 THỦ TỤC THÊM MỚI CỤM RẠP (sp_insert_cinema)
-- Kiểm tra đầy đủ: tên >= 2 ký tự & không trùng tên rạp đang tồn tại (deleted_at IS NULL),
-- đủ 4 thành phần địa chỉ theo Mapping (house_number, street, district, city),
-- SĐT 8-15 chữ số, tọa độ lat [-90, 90] / long [-180, 180], link Google Maps http(s)://.
-- Trả về UUID cụm rạp mới tạo qua tham số INOUT p_new_cinema_id.

CREATE OR REPLACE PROCEDURE public.sp_insert_cinema(
    p_name                VARCHAR(200),
    p_house_number        VARCHAR(50),
    p_street              VARCHAR(150),
    p_district            VARCHAR(100),
    p_city                VARCHAR(100),
    p_phone               VARCHAR(20),
    p_description         TEXT             DEFAULT NULL,
    p_lat                 DOUBLE PRECISION DEFAULT NULL,
    p_long                DOUBLE PRECISION DEFAULT NULL,
    p_is_active           BOOLEAN          DEFAULT TRUE,
    p_link_ggmap          VARCHAR(500)     DEFAULT NULL,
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

    -- 2. Validate 4 thành phần địa chỉ theo Mapping (house_number, street, district, city)
    IF p_house_number IS NULL OR trim(p_house_number) = '' THEN
        RAISE EXCEPTION 'Lỗi nhập liệu [house_number]: Số nhà không được để trống!';
    END IF;

    IF p_street IS NULL OR trim(p_street) = '' THEN
        RAISE EXCEPTION 'Lỗi nhập liệu [street]: Tên đường không được để trống!';
    END IF;

    IF p_district IS NULL OR trim(p_district) = '' THEN
        RAISE EXCEPTION 'Lỗi nhập liệu [district]: Phường/Xã không được để trống!';
    END IF;

    IF p_city IS NULL OR trim(p_city) = '' THEN
        RAISE EXCEPTION 'Lỗi nhập liệu [city]: Thành phố không được để trống!';
    END IF;

    -- 3. Validate số điện thoại / tổng đài (8-15 chữ số)
    IF p_phone IS NULL OR trim(p_phone) !~ '^[0-9]{8,15}$' THEN
        RAISE EXCEPTION 'Lỗi định dạng [phone]: Số điện thoại "%" không hợp lệ (chỉ gồm 8-15 chữ số)!',
            COALESCE(p_phone, 'NULL');
    END IF;

    -- 4. Validate tọa độ địa lý & đường dẫn Google Maps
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

    -- 5. Thực hiện INSERT
    p_new_cinema_id := COALESCE(p_new_cinema_id, public.uuid_generate_v4());

    INSERT INTO public.cinema (
        id, name, house_number, street, district, city,
        phone, description, lat, long, is_active, link_ggmap,
        created_at, updated_at
    ) VALUES (
        p_new_cinema_id,
        trim(p_name),
        trim(p_house_number),
        trim(p_street),
        trim(p_district),
        trim(p_city),
        trim(p_phone),
        p_description,
        p_lat,
        p_long,
        COALESCE(p_is_active, TRUE),
        NULLIF(trim(p_link_ggmap), ''),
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
--   - Chặn chuyển is_active = FALSE nếu bảng SHOWTIME (Phân hệ 1) vẫn còn suất chiếu
--     đang mở bán / sắp chiếu tại cụm rạp này.

CREATE OR REPLACE PROCEDURE public.sp_update_cinema(
    p_cinema_id     UUID,
    p_name          VARCHAR(200)     DEFAULT NULL,
    p_house_number  VARCHAR(50)      DEFAULT NULL,
    p_street        VARCHAR(150)     DEFAULT NULL,
    p_district      VARCHAR(100)     DEFAULT NULL,
    p_city          VARCHAR(100)     DEFAULT NULL,
    p_phone         VARCHAR(20)      DEFAULT NULL,
    p_description   TEXT             DEFAULT NULL,
    p_lat           DOUBLE PRECISION DEFAULT NULL,
    p_long          DOUBLE PRECISION DEFAULT NULL,
    p_is_active     BOOLEAN          DEFAULT NULL,
    p_link_ggmap    VARCHAR(500)     DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_cinema                 RECORD;
    v_target_name            VARCHAR(200);
    v_target_house           VARCHAR(50);
    v_target_street          VARCHAR(150);
    v_target_district        VARCHAR(100);
    v_target_city            VARCHAR(100);
    v_target_phone           VARCHAR(20);
    v_target_lat             DOUBLE PRECISION;
    v_target_long            DOUBLE PRECISION;
    v_target_active          BOOLEAN;
    v_target_link            VARCHAR(500);
    v_showtime_has_cinema_id BOOLEAN := FALSE;
    v_showtime_has_deleted   BOOLEAN := FALSE;
    v_active_showtimes       INT     := 0;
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

    -- 2. Xác định giá trị đích (NULL -> giữ nguyên giá trị cũ; chuỗi rỗng -> sẽ bị validate chặn)
    v_target_name     := COALESCE(trim(p_name), v_cinema.name);
    v_target_house    := COALESCE(trim(p_house_number), v_cinema.house_number);
    v_target_street   := COALESCE(trim(p_street), v_cinema.street);
    v_target_district := COALESCE(trim(p_district), v_cinema.district);
    v_target_city     := COALESCE(trim(p_city), v_cinema.city);
    v_target_phone    := COALESCE(trim(p_phone), v_cinema.phone);
    v_target_lat      := COALESCE(p_lat, v_cinema.lat);
    v_target_long     := COALESCE(p_long, v_cinema.long);
    v_target_active   := COALESCE(p_is_active, v_cinema.is_active);
    v_target_link     := CASE
        WHEN p_link_ggmap IS NULL THEN v_cinema.link_ggmap
        ELSE NULLIF(trim(p_link_ggmap), '')
    END;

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

    IF v_target_house = '' OR v_target_street = '' OR v_target_district = '' OR v_target_city = '' THEN
        RAISE EXCEPTION 'Lỗi nhập liệu [địa chỉ]: Các cột house_number, street, district, city không được để rỗng!';
    END IF;

    IF v_target_phone !~ '^[0-9]{8,15}$' THEN
        RAISE EXCEPTION 'Lỗi định dạng [phone]: Số điện thoại "%" không hợp lệ (chỉ gồm 8-15 chữ số)!', v_target_phone;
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

    -- 4. Ràng buộc nghiệp vụ: chặn ngưng hoạt động nếu còn suất chiếu đang mở bán / sắp chiếu
    IF v_cinema.is_active = TRUE AND v_target_active = FALSE
       AND to_regclass('public.showtime') IS NOT NULL THEN
        SELECT
            EXISTS (
                SELECT 1 FROM information_schema.columns
                WHERE table_schema = 'public' AND table_name = 'showtime' AND column_name = 'cinema_id'
            ),
            EXISTS (
                SELECT 1 FROM information_schema.columns
                WHERE table_schema = 'public' AND table_name = 'showtime' AND column_name = 'deleted_at'
            )
        INTO v_showtime_has_cinema_id, v_showtime_has_deleted;

        IF v_showtime_has_cinema_id THEN
            IF v_showtime_has_deleted THEN
                EXECUTE 'SELECT COUNT(*) FROM public.showtime WHERE cinema_id = $1 AND deleted_at IS NULL AND status::TEXT IN (''upcoming'', ''open'', ''scheduled'')'
                INTO v_active_showtimes USING p_cinema_id;
            ELSE
                EXECUTE 'SELECT COUNT(*) FROM public.showtime WHERE cinema_id = $1 AND status::TEXT IN (''upcoming'', ''open'', ''scheduled'')'
                INTO v_active_showtimes USING p_cinema_id;
            END IF;

            IF v_active_showtimes > 0 THEN
                RAISE EXCEPTION 'Lỗi nghiệp vụ [is_active]: Không thể ngưng hoạt động rạp "%" vì vẫn còn % suất chiếu đang mở bán hoặc sắp chiếu!',
                    v_cinema.name, v_active_showtimes;
            END IF;
        END IF;
    END IF;

    -- 5. Thực hiện UPDATE đồng bộ updated_at
    UPDATE public.cinema
    SET name         = v_target_name,
        house_number = v_target_house,
        street       = v_target_street,
        district     = v_target_district,
        city         = v_target_city,
        phone        = v_target_phone,
        description  = COALESCE(p_description, description),
        lat          = v_target_lat,
        long         = v_target_long,
        is_active    = v_target_active,
        link_ggmap   = v_target_link,
        updated_at   = now()
    WHERE id = p_cinema_id;

    RAISE NOTICE '>>> Cập nhật cụm rạp "%" thành công (is_active: %).', v_target_name, v_target_active;
END;
$$;



-- 2.1.3 THỦ TỤC XÓA CỤM RẠP (sp_delete_cinema)
-- Quy định nghiệp vụ:
--   * BỊ CẤM XÓA:
--     (1) Cụm rạp đang hoạt động (is_active = TRUE) -> tránh xóa nhầm hệ thống đang vận hành.
--     (2) Cụm rạp đã phát sinh suất chiếu trong bảng SHOWTIME -> bảo toàn lịch sử vé & doanh thu.
--   * ĐƯỢC PHÉP XÓA:
--     Cụm rạp đã chuyển is_active = FALSE và chưa từng có suất chiếu nào.
--   * Hỗ trợ cả 2 chế độ:
--     - p_hard_delete = TRUE  (mặc định): xóa cứng tường minh theo thứ tự khóa ngoại.
--     - p_hard_delete = FALSE (Backend) : xóa mềm (set deleted_at = now()) theo chuỗi seat -> room -> cinema.

CREATE OR REPLACE PROCEDURE public.sp_delete_cinema(
    p_cinema_id   UUID,
    p_hard_delete BOOLEAN DEFAULT TRUE
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_name                   VARCHAR(200);
    v_is_active              BOOLEAN;
    v_showtime_has_cinema_id BOOLEAN := FALSE;
    v_showtime_count         INT     := 0;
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

    -- 3. Chặn xóa cụm rạp có suất chiếu liên kết trong SHOWTIME (bảo toàn lịch sử vé)
    IF to_regclass('public.showtime') IS NOT NULL THEN
        SELECT EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = 'public' AND table_name = 'showtime' AND column_name = 'cinema_id'
        ) INTO v_showtime_has_cinema_id;

        IF v_showtime_has_cinema_id THEN
            EXECUTE 'SELECT COUNT(*) FROM public.showtime WHERE cinema_id = $1'
            INTO v_showtime_count USING p_cinema_id;

            IF v_showtime_count > 0 THEN
                RAISE EXCEPTION 'CHÍNH SÁCH TOÀN VẸN TỪ CHỐI: Cụm rạp "%" đang liên kết với % suất chiếu trong SHOWTIME, không thể xóa!',
                    v_name, v_showtime_count;
            END IF;
        END IF;
    END IF;

    -- 4. Thực hiện xóa (cứng hoặc mềm theo thứ tự phụ thuộc khóa ngoại)
    IF COALESCE(p_hard_delete, TRUE) THEN
        DELETE FROM public.seat WHERE cinema_id = p_cinema_id;
        DELETE FROM public.room WHERE cinema_id = p_cinema_id;
        DELETE FROM public.cinema_image WHERE cinema_id = p_cinema_id;
        DELETE FROM public.cinema WHERE id = p_cinema_id;

        RAISE NOTICE '>>> Đã xóa cứng thành công cụm rạp "%" (ID: %).', v_name, p_cinema_id;
    ELSE
        UPDATE public.seat
        SET deleted_at = now(), updated_at = now()
        WHERE cinema_id = p_cinema_id AND deleted_at IS NULL;

        UPDATE public.room
        SET deleted_at = now(), updated_at = now()
        WHERE cinema_id = p_cinema_id AND deleted_at IS NULL;

        UPDATE public.cinema
        SET deleted_at = now(), updated_at = now()
        WHERE id = p_cinema_id;

        RAISE NOTICE '>>> Đã xóa mềm (soft delete) thành công cụm rạp "%" (ID: %).', v_name, p_cinema_id;
    END IF;
END;
$$;



-- MỤC 2.3 : STORED PROCEDURES TRUY VẤN DỮ LIỆU (TRẢ VỀ REFCURSOR)

-- 2.3.1 THỦ TỤC 1: TRA CỨU & TÌM KIẾM DANH SÁCH PHÒNG CHIẾU THEO CỤM RẠP
-- (sp_search_cinema_rooms)
-- JOIN >= 2 bảng (cinema + room) + WHERE (nhiều tham số lọc + deleted_at IS NULL)
-- + ORDER BY động. Hỗ trợ đúng 3 định dạng phòng EERD: ('standard', 'imax', '4dx').
-- Trả kết quả qua REFCURSOR để NestJS / Application đọc trong transaction (Mục 3.2).

CREATE OR REPLACE PROCEDURE public.sp_search_cinema_rooms(
    p_city       VARCHAR(100) DEFAULT NULL,
    p_district   VARCHAR(100) DEFAULT NULL,
    p_room_type  VARCHAR(20)  DEFAULT NULL,
    p_status     VARCHAR(20)  DEFAULT NULL,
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
        RAISE EXCEPTION 'Tham số lọc không hợp lệ: Loại phòng "%" phải thuộc (standard, imax, 4dx)!', p_room_type;
    END IF;

    IF p_status IS NOT NULL AND length(trim(p_status)) > 0
       AND lower(trim(p_status)) NOT IN ('active', 'maintenance', 'inactive') THEN
        RAISE EXCEPTION 'Tham số lọc không hợp lệ: Trạng thái phòng "%" phải thuộc (active, maintenance, inactive)!', p_status;
    END IF;

    v_search_pattern := CASE
        WHEN p_search IS NOT NULL AND length(trim(p_search)) > 0 THEN '%' || lower(trim(p_search)) || '%'
        ELSE NULL
    END;

    v_sort_col   := COALESCE(lower(trim(p_sort_by)), 'cinema_name');
    v_sort_order := CASE WHEN upper(trim(COALESCE(p_sort_dir, 'ASC'))) = 'DESC' THEN 'DESC' ELSE 'ASC' END;

    OPEN p_refcursor FOR
        SELECT
            c.id               AS cinema_id,
            c.name             AS cinema_name,
            c.house_number || ' ' || c.street || ', ' || c.district || ', ' || c.city AS full_address,
            c.district,
            c.city,
            c.is_active,
            r.room_no,
            r.name             AS room_name,
            r.status::TEXT     AS room_status,
            r.room_type::TEXT  AS room_type,
            r.is_3d_supported,
            r.screen_size,
            r.projector_type,
            r.water_effect_enabled,
            r.motion_intensity,
            r.total_seats,
            (
                SELECT COUNT(*)::INT
                FROM public.cinema_image ci
                WHERE ci.cinema_id = c.id
            ) AS image_count,
            r.updated_at
        FROM public.cinema c
        INNER JOIN public.room r ON r.cinema_id = c.id
        WHERE c.deleted_at IS NULL
          AND r.deleted_at IS NULL
          AND (p_city IS NULL OR trim(p_city) = '' OR c.city ILIKE '%' || trim(p_city) || '%')
          AND (p_district IS NULL OR trim(p_district) = '' OR c.district ILIKE '%' || trim(p_district) || '%')
          AND (p_room_type IS NULL OR trim(p_room_type) = '' OR r.room_type::TEXT = lower(trim(p_room_type)))
          AND (p_status IS NULL OR trim(p_status) = '' OR r.status::TEXT = lower(trim(p_status)))
          AND (p_is_active IS NULL OR c.is_active = p_is_active)
          AND (
              v_search_pattern IS NULL
              OR lower(c.name) LIKE v_search_pattern
              OR lower(c.street) LIKE v_search_pattern
              OR lower(c.district) LIKE v_search_pattern
              OR lower(r.name) LIKE v_search_pattern
          )
        ORDER BY
            CASE WHEN v_sort_col = 'total_seats' AND v_sort_order = 'ASC'  THEN r.total_seats END ASC,
            CASE WHEN v_sort_col = 'total_seats' AND v_sort_order = 'DESC' THEN r.total_seats END DESC,
            CASE WHEN v_sort_col = 'room_no'     AND v_sort_order = 'ASC'  THEN r.room_no END ASC,
            CASE WHEN v_sort_col = 'room_no'     AND v_sort_order = 'DESC' THEN r.room_no END DESC,
            CASE WHEN v_sort_col = 'cinema_name' AND v_sort_order = 'DESC' THEN c.name END DESC,
            c.name ASC,
            r.room_no ASC;
END;
$$;



-- 2.3.2 THỦ TỤC 2: BÁO CÁO QUY MÔ & PHỤ THU GHẾ THEO CỤM RẠP
-- (sp_report_cinema_capacity)
-- JOIN 4 bảng theo Mapping: cinema, room, seat (qua cinema_id + room_no), type (qua type_id)
-- Đầy đủ: COUNT, AVG, MAX cùng WHERE (deleted_at IS NULL), GROUP BY, HAVING, ORDER BY.
-- Trả kết quả qua REFCURSOR để hiển thị lên màn hình báo cáo (Mục 3.3).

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
        RAISE EXCEPTION 'Tham số lọc không hợp lệ: Loại phòng "%" phải thuộc (standard, imax, 4dx)!', p_room_type;
    END IF;

    IF COALESCE(p_min_seats, 0) < 0 THEN
        RAISE EXCEPTION 'Lỗi tham số [p_min_seats]: Ngưỡng số ghế tối thiểu không được âm (Giá trị: %)!', p_min_seats;
    END IF;

    OPEN p_refcursor FOR
        SELECT
            c.id                                       AS cinema_id,
            c.name                                     AS cinema_name,
            c.district,
            c.city,
            COUNT(DISTINCT r.room_no)::INT             AS active_room_count,
            COUNT(s."row")::INT                        AS total_seat_count,
            COUNT(CASE WHEN t.seat_category = 'standard'::public.type_seat_category_enum THEN 1 END)::INT AS standard_seat_count,
            COUNT(CASE WHEN t.seat_category IN ('vip', 'sweetbox', 'deluxe') THEN 1 END)::INT AS premium_seat_count,
            ROUND(AVG(t.surcharge), 2)::NUMERIC(12,2)  AS avg_surcharge,
            MAX(t.surcharge)::NUMERIC(12,2)            AS max_surcharge
        FROM public.cinema c
        INNER JOIN public.room r ON r.cinema_id = c.id
        INNER JOIN public.seat s ON s.cinema_id = r.cinema_id AND s.room_no = r.room_no
        INNER JOIN public.type t ON t.id = s.type_id
        WHERE c.deleted_at IS NULL
          AND r.deleted_at IS NULL
          AND s.deleted_at IS NULL
          AND t.deleted_at IS NULL
          AND c.is_active = TRUE
          AND r.status = 'active'::public.room_status_enum
          AND (p_city IS NULL OR trim(p_city) = '' OR c.city ILIKE '%' || trim(p_city) || '%')
          AND (p_room_type IS NULL OR trim(p_room_type) = '' OR r.room_type::TEXT = lower(trim(p_room_type)))
        GROUP BY c.id, c.name, c.district, c.city
        HAVING COUNT(s."row") >= COALESCE(p_min_seats, 0)
        ORDER BY total_seat_count DESC, avg_surcharge DESC, c.name ASC;
END;
$$;
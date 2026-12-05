-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 03_showtime_module_procedures.sql
-- YÊU CẦU: Mục 2.1 (CRUD Procedures cho bảng SHOWTIME) & Mục 2.3 (Query Procedures)
--
-- Ghi chú PostgreSQL: PROCEDURE không trả về tập kết quả, nên các "procedure chỉ
-- hiển thị dữ liệu" (2.3) viết bằng FUNCTION ... RETURNS TABLE (tiền tố sp_),
-- gọi bằng SELECT * FROM sp_xxx(...). Insert/Update/Delete (2.1) là PROCEDURE thật (CALL).
-- =============================================================================

-- =============================================================================
-- MỤC 2.1: STORED PROCEDURES INSERT / UPDATE / DELETE CHO BẢNG SHOWTIME
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 0a. Số ghế đã bán/giữ của một suất = số booking_detail còn hiệu lực (active/used)
-- thuộc booking pending/confirmed. Đặt ở file 03 (không phải 04) để sp_delete_showtime
-- chạy độc lập được; file 04 (trigger) và 05 (function) dùng lại hàm này.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_showtime_sold_seats(p_showtime_id UUID)
RETURNS INT
LANGUAGE sql STABLE AS $$
    SELECT COUNT(*)::INT
    FROM booking_detail bd
    JOIN booking b ON b.id = bd.booking_id
    WHERE b.showtime_id = p_showtime_id
      AND b.deleted_at IS NULL AND bd.deleted_at IS NULL
      AND bd.status IN ('active', 'used')
      AND b.status IN ('pending', 'confirmed');
$$;

-- -----------------------------------------------------------------------------
-- 0b. Hàm kiểm tra dữ liệu đầu vào dùng chung cho insert & update.
-- Các quy tắc liên bảng phức tạp (trùng lịch phòng, ngày khởi chiếu...) do trigger
-- trg_showtime_validate (file 04) đảm nhiệm, không lặp lại ở đây.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_check_showtime_input(
    p_movie_id UUID, p_room_id UUID, p_start TIMESTAMPTZ, p_end TIMESTAMPTZ,
    p_language TEXT, p_subtitle_type TEXT, p_base_price NUMERIC)
RETURNS VOID
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_movie_name TEXT;
    v_duration   INT;
    v_active     BOOLEAN;
BEGIN
    IF p_movie_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Phải chọn phim cho suất chiếu!';
    END IF;
    SELECT name, duration, is_active INTO v_movie_name, v_duration, v_active
    FROM movie WHERE id = p_movie_id AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Phim có id "%" không tồn tại hoặc đã bị xóa!', p_movie_id;
    END IF;
    IF v_active IS NOT TRUE THEN      -- is_active NULL cũng bị coi là ngừng hoạt động
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Phim "%" đang ngừng hoạt động, không thể xếp suất chiếu!', v_movie_name;
    END IF;

    IF p_room_id IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Phải chọn phòng chiếu cho suất chiếu!';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM room r JOIN cinema c ON c.id = r.cinema_id
                   WHERE r.id = p_room_id AND r.deleted_at IS NULL AND c.deleted_at IS NULL) THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Phòng chiếu có id "%" không tồn tại hoặc rạp đã bị xóa!', p_room_id;
    END IF;
    IF EXISTS (SELECT 1 FROM room r JOIN cinema c ON c.id = r.cinema_id
               WHERE r.id = p_room_id AND c.is_active = FALSE) THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Rạp của phòng chiếu này đang ngừng hoạt động!';
    END IF;

    IF p_start IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Giờ bắt đầu không được để trống!';
    END IF;
    IF p_end IS NULL AND v_duration > 360 THEN
        -- giờ kết thúc sẽ được tự tính = giờ bắt đầu + thời lượng phim -> kiểm tra trước ở đây
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Phim "%" dài % phút, vượt quá giới hạn 6 tiếng cho một suất chiếu!', v_movie_name, v_duration;
    END IF;
    IF p_end IS NOT NULL THEN
        IF p_end <= p_start THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Giờ kết thúc (%) phải sau giờ bắt đầu (%)!', p_end, p_start;
        END IF;
        IF p_end - p_start < v_duration * INTERVAL '1 minute' THEN
            RAISE EXCEPTION 'Lỗi nghiệp vụ: Suất chiếu ngắn hơn thời lượng phim "%" (% phút)!', v_movie_name, v_duration;
        END IF;
        IF p_end - p_start > INTERVAL '6 hours' THEN
            RAISE EXCEPTION 'Lỗi nhập liệu: Một suất chiếu không được dài quá 6 tiếng!';
        END IF;
    END IF;

    IF p_language IS NULL OR p_language !~ '^[a-z]{2,3}$' THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Mã ngôn ngữ "%" không hợp lệ (ví dụ: vi, en, ko)!', p_language;
    END IF;
    IF p_subtitle_type IS NOT NULL AND p_subtitle_type NOT IN ('subtitled', 'dubbed', 'original') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Kiểu phụ đề "%" không hợp lệ (subtitled / dubbed / original)!', p_subtitle_type;
    END IF;
    IF p_language <> 'vi' AND p_subtitle_type IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Phim ngôn ngữ "%" phải chọn kiểu phụ đề / lồng tiếng / tiếng gốc!', p_language;
    END IF;

    IF p_base_price IS NULL OR p_base_price <= 0 OR p_base_price > 1000000 THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Giá vé cơ bản phải lớn hơn 0 và không vượt quá 1.000.000 VNĐ (nhận được: %)!', p_base_price;
    END IF;
END;
$$;

-- -----------------------------------------------------------------------------
-- 1. PROCEDURE THÊM SUẤT CHIẾU (sp_insert_showtime)
-- Nếu không truyền giờ kết thúc, tự tính = giờ bắt đầu + thời lượng phim.
-- Suất mới luôn có trạng thái upcoming/open và phải bắt đầu trong tương lai.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_insert_showtime(
    p_movie_id UUID,
    p_room_id UUID,
    p_start_time TIMESTAMPTZ,
    p_end_time TIMESTAMPTZ DEFAULT NULL,
    p_language TEXT DEFAULT 'vi',
    p_subtitle_type TEXT DEFAULT NULL,
    p_base_price NUMERIC DEFAULT 90000,
    p_status TEXT DEFAULT 'upcoming',
    INOUT p_new_id UUID DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_end      TIMESTAMPTZ := p_end_time;
    v_duration INT;
BEGIN
    IF p_start_time IS NOT NULL AND p_start_time <= now() THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Suất chiếu mới phải bắt đầu trong tương lai (nhận được: %)!', p_start_time;
    END IF;
    IF p_status IS NULL OR p_status NOT IN ('upcoming', 'open') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Suất chiếu mới chỉ được tạo với trạng thái upcoming hoặc open (nhận được: %)!', p_status;
    END IF;

    PERFORM fn_check_showtime_input(p_movie_id, p_room_id, p_start_time, p_end_time,
                                    p_language, p_subtitle_type, p_base_price);

    IF v_end IS NULL THEN
        SELECT duration INTO v_duration FROM movie WHERE id = p_movie_id AND deleted_at IS NULL;
        v_end := p_start_time + v_duration * INTERVAL '1 minute';
    END IF;

    INSERT INTO showtime (movie_id, room_id, start_time, end_time, language, subtitle_type,
                          status, base_price, is_active)
    VALUES (p_movie_id, p_room_id, p_start_time, v_end, p_language,
            p_subtitle_type::showtime_subtitle_type_enum,
            p_status::showtime_status_enum, p_base_price, TRUE)
    RETURNING id INTO p_new_id;
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. PROCEDURE CẬP NHẬT SUẤT CHIẾU (sp_update_showtime)
-- - Không sửa suất đã kết thúc / đã hủy.
-- - Trạng thái "full" do hệ thống tự tính từ số ghế trống nên không được set tay.
--   Nếu suất đang "full" mà người dùng truyền upcoming/open (vd: chỉ sửa giá vé) thì
--   GIỮ NGUYÊN "full" và chỉ ghi nhớ trạng thái muốn quay về khi có ghế trống lại.
-- - Chỉ được đặt "ended" khi suất đã bắt đầu (start_time <= now()).
-- - available_seats/status được trigger trg_showtime_init_seats (file 04) tính lại ngay khi UPDATE
--   (đổi phòng, hoặc set tay upcoming/open khi suất đã hết ghế).
-- - Suất đã có vé: trigger trg_showtime_validate chặn đổi phim/phòng/giờ.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_update_showtime(
    p_id UUID,
    p_movie_id UUID,
    p_room_id UUID,
    p_start_time TIMESTAMPTZ,
    p_end_time TIMESTAMPTZ,
    p_language TEXT,
    p_subtitle_type TEXT,
    p_base_price NUMERIC,
    p_status TEXT,
    p_is_active BOOLEAN DEFAULT TRUE
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status     showtime_status_enum;
    v_new_status showtime_status_enum;
    v_before     showtime_status_enum;
BEGIN
    SELECT status INTO v_status FROM showtime WHERE id = p_id AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Suất chiếu có id "%" không tồn tại hoặc đã bị xóa!', p_id;
    END IF;
    IF v_status IN ('ended', 'cancelled') THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Suất chiếu đã ở trạng thái "%" nên không thể chỉnh sửa!', v_status;
    END IF;
    IF p_status IS NULL OR p_status NOT IN ('upcoming', 'open', 'ended', 'cancelled') THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Trạng thái "%" không hợp lệ hoặc do hệ thống tự tính (full)! Chỉ chấp nhận upcoming / open / ended / cancelled.', p_status;
    END IF;

    PERFORM fn_check_showtime_input(p_movie_id, p_room_id, p_start_time, p_end_time,
                                    p_language, p_subtitle_type, p_base_price);
    IF p_end_time IS NULL THEN
        RAISE EXCEPTION 'Lỗi nhập liệu: Giờ kết thúc không được để trống khi cập nhật!';
    END IF;
    IF p_status = 'ended' AND p_start_time > now() THEN
        RAISE EXCEPTION 'Lỗi nghiệp vụ: Không thể đặt trạng thái "ended" cho suất chưa bắt đầu (giờ bắt đầu: %)!', p_start_time;
    END IF;

    v_new_status := p_status::showtime_status_enum;
    v_before     := NULL;
    IF v_status = 'full' AND p_status IN ('upcoming', 'open') THEN
        -- suất đang hết ghế: giữ "full", chỉ nhớ trạng thái sẽ quay về khi có ghế trống
        v_new_status := 'full';
        v_before     := p_status::showtime_status_enum;
    END IF;

    UPDATE showtime
    SET movie_id = p_movie_id, room_id = p_room_id,
        start_time = p_start_time, end_time = p_end_time,
        language = p_language, subtitle_type = p_subtitle_type::showtime_subtitle_type_enum,
        base_price = p_base_price, status = v_new_status,
        status_before_full = v_before,
        is_active = COALESCE(p_is_active, TRUE), updated_at = now()
    WHERE id = p_id;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. PROCEDURE XÓA SUẤT CHIẾU (sp_delete_showtime)
-- MỤC ĐÍCH: Cho phép xóa suất chiếu xếp nhầm / không còn dùng, nhưng không làm mất
-- dữ liệu đặt vé và lịch sử chiếu.
-- KHÔNG cho xóa khi:
--   * Suất đã ở trạng thái ended (cần giữ lịch sử chiếu để thống kê doanh thu).
--   * Suất đã bắt đầu hoặc đã qua giờ chiếu.
--   * Suất còn vé hợp lệ (booking pending/confirmed có ghế active/used): khách đã
--     trả tiền hoặc đang giữ chỗ -> phải hủy/hoàn vé trước.
-- CHO xóa khi: suất chưa chiếu và không có vé hợp lệ. Thực hiện xóa mềm
-- (deleted_at = now()) để các booking cũ vẫn giữ được khóa ngoại.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_delete_showtime(p_id UUID)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status showtime_status_enum;
    v_start  TIMESTAMPTZ;
    v_sold   INT;
BEGIN
    SELECT status, start_time INTO v_status, v_start
    FROM showtime WHERE id = p_id AND deleted_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Lỗi ràng buộc: Suất chiếu có id "%" không tồn tại hoặc đã bị xóa!', p_id;
    END IF;
    IF v_status = 'ended' THEN
        RAISE EXCEPTION 'Không thể xóa: Suất chiếu đã kết thúc, cần giữ lại để thống kê lịch sử!';
    END IF;
    IF v_start <= now() THEN
        RAISE EXCEPTION 'Không thể xóa: Suất chiếu đã bắt đầu hoặc đã qua giờ chiếu (%)!', v_start;
    END IF;

    v_sold := fn_showtime_sold_seats(p_id);
    IF v_sold > 0 THEN
        RAISE EXCEPTION 'Không thể xóa: Suất chiếu đã có % vé còn hiệu lực, hãy hủy/hoàn vé trước!', v_sold;
    END IF;

    UPDATE showtime SET deleted_at = now(), is_active = FALSE, updated_at = now() WHERE id = p_id;
END;
$$;

-- =============================================================================
-- MỤC 2.3: STORED PROCEDURES CHỈ HIỂN THỊ DỮ LIỆU
-- =============================================================================

-- -----------------------------------------------------------------------------
-- SP 1: Danh sách suất chiếu (JOIN showtime + movie + room + cinema, WHERE + ORDER BY).
-- Liên quan bảng SHOWTIME của mục 2.1. Tham số NULL = bỏ qua điều kiện.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION sp_search_showtimes(
    p_keyword   TEXT        DEFAULT NULL,   -- tên phim hoặc tên rạp
    p_cinema_id UUID        DEFAULT NULL,
    p_room_id   UUID        DEFAULT NULL,
    p_from      TIMESTAMPTZ DEFAULT NULL,
    p_to        TIMESTAMPTZ DEFAULT NULL,
    p_status    TEXT        DEFAULT NULL,
    p_max_price NUMERIC     DEFAULT NULL)
RETURNS TABLE (
    showtime_id UUID, movie_id UUID, movie_name TEXT, cinema_id UUID, cinema_name TEXT,
    room_id UUID, room_name TEXT, start_time TIMESTAMPTZ, end_time TIMESTAMPTZ,
    language TEXT, subtitle_type TEXT, status TEXT, base_price NUMERIC,
    available_seats INT, is_active BOOLEAN)
LANGUAGE sql STABLE AS $$
    SELECT s.id, m.id, m.name::TEXT, c.id, c.name::TEXT, r.id, r.name::TEXT,
           s.start_time, s.end_time, s.language::TEXT, s.subtitle_type::TEXT,
           s.status::TEXT, s.base_price, s.available_seats, s.is_active
    FROM showtime s
    JOIN movie  m ON m.id = s.movie_id
    JOIN room   r ON r.id = s.room_id
    JOIN cinema c ON c.id = r.cinema_id
    WHERE s.deleted_at IS NULL AND m.deleted_at IS NULL
      AND r.deleted_at IS NULL AND c.deleted_at IS NULL
      AND (p_keyword   IS NULL OR m.name ILIKE '%' || p_keyword || '%' OR c.name ILIKE '%' || p_keyword || '%')
      AND (p_cinema_id IS NULL OR c.id = p_cinema_id)
      AND (p_room_id   IS NULL OR r.id = p_room_id)
      AND (p_from      IS NULL OR s.start_time >= p_from)
      AND (p_to        IS NULL OR s.start_time <  p_to)
      AND (p_status    IS NULL OR s.status::TEXT = p_status)
      AND (p_max_price IS NULL OR s.base_price <= p_max_price)
    ORDER BY s.start_time, c.name, r.name;
$$;

-- -----------------------------------------------------------------------------
-- SP 2: Thống kê theo phim (JOIN nhiều bảng + COUNT/SUM + GROUP BY + HAVING + WHERE + ORDER BY).
-- Số suất, số vé bán ra, doanh thu vé (booking đã confirmed) của từng phim.
-- HAVING lọc theo số suất tối thiểu và doanh thu tối thiểu do người dùng nhập.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION sp_stat_showtimes_by_movie(
    p_from          TIMESTAMPTZ DEFAULT NULL,
    p_to            TIMESTAMPTZ DEFAULT NULL,
    p_cinema_id     UUID        DEFAULT NULL,
    p_min_showtimes INT         DEFAULT 1,
    p_min_revenue   NUMERIC     DEFAULT 0)
RETURNS TABLE (movie_id UUID, movie_name TEXT, total_showtimes BIGINT, tickets_sold BIGINT,
               revenue NUMERIC, first_show TIMESTAMPTZ)
LANGUAGE sql STABLE AS $$
    SELECT m.id, m.name::TEXT,
           COUNT(DISTINCT s.id),
           COUNT(bd.id),
           COALESCE(SUM(bd.price), 0),
           MIN(s.start_time)
    FROM showtime s
    JOIN movie  m ON m.id = s.movie_id
    JOIN room   r ON r.id = s.room_id
    JOIN cinema c ON c.id = r.cinema_id
    LEFT JOIN booking b ON b.showtime_id = s.id AND b.status = 'confirmed' AND b.deleted_at IS NULL
    LEFT JOIN booking_detail bd ON bd.booking_id = b.id AND bd.status IN ('active', 'used') AND bd.deleted_at IS NULL
    WHERE s.deleted_at IS NULL AND s.status <> 'cancelled'
      AND m.deleted_at IS NULL AND r.deleted_at IS NULL AND c.deleted_at IS NULL
      AND (p_from      IS NULL OR s.start_time >= p_from)
      AND (p_to        IS NULL OR s.start_time <  p_to)
      AND (p_cinema_id IS NULL OR c.id = p_cinema_id)
    GROUP BY m.id, m.name
    HAVING COUNT(DISTINCT s.id) >= COALESCE(p_min_showtimes, 1)
       AND COALESCE(SUM(bd.price), 0) >= COALESCE(p_min_revenue, 0)
    ORDER BY 5 DESC, 2;
$$;

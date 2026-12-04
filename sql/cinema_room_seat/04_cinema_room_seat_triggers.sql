SET client_encoding = 'UTF8';

-- Dọn chữ ký hàm phụ trợ cũ (nếu có từ bản khóa tổ hợp trước đó)
DROP FUNCTION IF EXISTS public.fn_recalculate_room_total_seats(UUID, INT);


-- MỤC 2.2.1: TRIGGER KIỂM TRA RÀNG BUỘC NGHIỆP VỤ (BUSINESS CONSTRAINT TRIGGER)
-- Quy tắc nghiệp vụ liên bảng (seat <-> room <-> cinema <-> seat_type):
--   1. Phòng 'standard' KHÔNG được lắp ghế hạng 'deluxe' (chỉ dành cho imax/4dx).
--   2. Phòng '4dx' KHÔNG được lắp ghế đôi 'sweetbox' (xung đột hệ thống rung thủy lực).
--   3. Không cho lắp/chuyển/khôi phục ghế vào phòng hoặc cụm rạp đã xóa mềm, hoặc gán
--      loại ghế đã bị xóa mềm / ngưng kích hoạt (is_active = FALSE).
--   4. Không cho thêm/chuyển/khôi phục phòng vào cụm rạp đã xóa mềm; không cho khôi phục
--      phòng nếu bên trong còn ghế trỏ tới loại ghế đã bị xóa mềm / ngưng kích hoạt.
--   5. Không cho xóa mềm hoặc vô hiệu hóa loại ghế đang có ghế hoạt động sử dụng.


-- Trigger 1a: Kiểm tra tương thích & toàn vẹn khi INSERT / UPDATE / KHÔI PHỤC trên bảng SEAT
CREATE OR REPLACE FUNCTION public.fn_trg_check_seat_room_compat()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_room_type         public.room_room_type_enum;
    v_room_name         VARCHAR;
    v_room_deleted_at   TIMESTAMPTZ;
    v_cinema_deleted_at TIMESTAMPTZ;
    v_seat_code         public.seat_type_code_enum;
    v_type_name         VARCHAR(100);
    v_type_active       BOOLEAN;
    v_type_deleted_at   TIMESTAMPTZ;
BEGIN
    -- Nếu đang xóa mềm ghế thì bỏ qua kiểm tra tương thích
    IF NEW.deleted_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    -- 1. Kiểm tra phòng chiếu và cụm rạp cha tồn tại & chưa bị xóa mềm
    SELECT r.room_type, r.name, r.deleted_at, c.deleted_at
    INTO v_room_type, v_room_name, v_room_deleted_at, v_cinema_deleted_at
    FROM public.room r
    INNER JOIN public.cinema c ON c.id = r.cinema_id
    WHERE r.id = NEW.room_id;

    IF v_room_name IS NULL OR v_room_deleted_at IS NOT NULL OR v_cinema_deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'Không tìm thấy: Phòng chiếu ID "%" không tồn tại hoặc phòng/cụm rạp đã bị xóa mềm!',
            NEW.room_id;
    END IF;

    -- 2. Kiểm tra loại ghế (seat_type) tồn tại, đang hoạt động và chưa bị xóa mềm
    SELECT code, name, is_active, deleted_at
    INTO v_seat_code, v_type_name, v_type_active, v_type_deleted_at
    FROM public.seat_type
    WHERE id = NEW.seat_type_id;

    IF v_seat_code IS NULL OR v_type_deleted_at IS NOT NULL OR v_type_active = FALSE THEN
        RAISE EXCEPTION 'Không tìm thấy: Loại ghế ID "%" không tồn tại, đã ngưng kích hoạt hoặc đã bị xóa mềm!',
            NEW.seat_type_id;
    END IF;

    -- 3. Kiểm tra luật tương thích Loại phòng (EERD) - Hạng ghế (EERD)
    IF v_room_type = 'standard'::public.room_room_type_enum
       AND v_seat_code = 'deluxe'::public.seat_type_code_enum THEN
        RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Phòng chiếu thường "%" (standard) không được phép lắp đặt ghế hạng "deluxe" ("%")!',
            v_room_name, v_type_name;
    END IF;

    IF v_room_type = '4dx'::public.room_room_type_enum
       AND v_seat_code = 'sweetbox'::public.seat_type_code_enum THEN
        RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Phòng 4DX "%" không hỗ trợ ghế đôi "sweetbox" ("%") do xung đột hệ thống rung lắc thủy lực!',
            v_room_name, v_type_name;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_seat_room_compat ON public.seat;
CREATE TRIGGER trg_seat_room_compat
BEFORE INSERT OR UPDATE OF room_id, seat_type_id, deleted_at
ON public.seat
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_check_seat_room_compat();


-- Trigger 1b: Kiểm tra cụm rạp cha & tương thích ghế khi INSERT / UPDATE / KHÔI PHỤC ROOM
CREATE OR REPLACE FUNCTION public.fn_trg_check_room_type_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_cinema_id         UUID;
    v_cinema_deleted_at TIMESTAMPTZ;
    v_bad_count         INT := 0;
BEGIN
    -- Nếu đang xóa mềm phòng thì không cần kiểm tra tương thích ghế
    IF NEW.deleted_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    -- 1. Chặn thêm mới / chuyển rạp / khôi phục phòng vào cụm rạp không tồn tại hoặc đã xóa mềm
    IF TG_OP = 'INSERT'
       OR NEW.cinema_id IS DISTINCT FROM OLD.cinema_id
       OR (OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL) THEN
        SELECT id, deleted_at INTO v_cinema_id, v_cinema_deleted_at
        FROM public.cinema
        WHERE id = NEW.cinema_id;

        IF v_cinema_id IS NULL OR v_cinema_deleted_at IS NOT NULL THEN
            RAISE EXCEPTION 'Không tìm thấy: Cụm rạp ID "%" không tồn tại hoặc đã bị xóa mềm, không thể gán phòng "%"!',
                NEW.cinema_id, NEW.name;
        END IF;
    END IF;

    -- 2. Khi khôi phục phòng, chặn nếu bên trong còn ghế active trỏ tới seat_type đã tắt/xóa mềm
    IF TG_OP = 'UPDATE' AND OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL THEN
        SELECT COUNT(*) INTO v_bad_count
        FROM public.seat s
        INNER JOIN public.seat_type st ON st.id = s.seat_type_id
        WHERE s.room_id    = NEW.id
          AND s.deleted_at IS NULL
          AND (st.deleted_at IS NOT NULL OR st.is_active = FALSE);

        IF v_bad_count > 0 THEN
            RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Không thể khôi phục phòng "%" vì bên trong còn % ghế đang dùng loại ghế đã bị xóa mềm hoặc ngưng kích hoạt!',
                NEW.name, v_bad_count;
        END IF;
    END IF;

    -- 3. Kiểm tra xung đột loại ghế đang hoạt động bên trong phòng khi đổi room_type hoặc khôi phục
    IF TG_OP = 'UPDATE'
       AND (
           NEW.room_type IS DISTINCT FROM OLD.room_type
           OR (OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL)
       ) THEN

        IF NEW.room_type = 'standard'::public.room_room_type_enum THEN
            SELECT COUNT(*) INTO v_bad_count
            FROM public.seat s
            INNER JOIN public.seat_type st ON st.id = s.seat_type_id
            WHERE s.room_id     = NEW.id
              AND s.deleted_at  IS NULL
              AND st.deleted_at IS NULL
              AND st.code       = 'deluxe'::public.seat_type_code_enum;

            IF v_bad_count > 0 THEN
                RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Không thể chuyển phòng "%" sang "standard" vì bên trong đang có % ghế hạng deluxe!',
                    NEW.name, v_bad_count;
            END IF;

        ELSIF NEW.room_type = '4dx'::public.room_room_type_enum THEN
            SELECT COUNT(*) INTO v_bad_count
            FROM public.seat s
            INNER JOIN public.seat_type st ON st.id = s.seat_type_id
            WHERE s.room_id     = NEW.id
              AND s.deleted_at  IS NULL
              AND st.deleted_at IS NULL
              AND st.code       = 'sweetbox'::public.seat_type_code_enum;

            IF v_bad_count > 0 THEN
                RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Không thể chuyển phòng "%" sang "4dx" vì bên trong đang có % ghế đôi sweetbox!',
                    NEW.name, v_bad_count;
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_room_type_change_compat ON public.room;
CREATE TRIGGER trg_room_type_change_compat
BEFORE INSERT OR UPDATE OF cinema_id, room_type, deleted_at
ON public.room
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_check_room_type_change();


-- Trigger 1c: Kiểm tra tương thích ngược & bảo vệ xóa mềm / vô hiệu hóa trên bảng SEAT_TYPE
CREATE OR REPLACE FUNCTION public.fn_trg_check_seat_type_code_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_in_use_count   INT := 0;
    v_conflict_count INT := 0;
BEGIN
    -- 1. Chặn xóa mềm hoặc vô hiệu hóa loại ghế nếu vẫn còn ghế hoạt động đang sử dụng
    IF (OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL)
       OR (OLD.is_active = TRUE AND NEW.is_active = FALSE) THEN
        SELECT COUNT(*) INTO v_in_use_count
        FROM public.seat s
        INNER JOIN public.room r ON r.id = s.room_id
        WHERE s.seat_type_id = NEW.id
          AND s.deleted_at   IS NULL
          AND r.deleted_at   IS NULL;

        IF v_in_use_count > 0 THEN
            RAISE EXCEPTION 'CẤM VÔ HIỆU HÓA: Không thể xóa mềm hoặc tắt loại ghế "%" vì đang có % ghế hoạt động tham chiếu đến!',
                NEW.name, v_in_use_count;
        END IF;

        RETURN NEW;
    END IF;

    -- 2. Kiểm tra xung đột phòng khi đổi code của loại ghế đang hoạt động
    IF NEW.deleted_at IS NULL AND NEW.code IS DISTINCT FROM OLD.code THEN
        IF NEW.code = 'deluxe'::public.seat_type_code_enum THEN
            SELECT COUNT(*) INTO v_conflict_count
            FROM public.seat s
            INNER JOIN public.room r ON r.id = s.room_id
            WHERE s.seat_type_id = NEW.id
              AND s.deleted_at   IS NULL
              AND r.deleted_at   IS NULL
              AND r.room_type    = 'standard'::public.room_room_type_enum;

            IF v_conflict_count > 0 THEN
                RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Không thể đổi loại ghế "%" sang "deluxe" vì đang có % ghế lắp trong phòng standard!',
                    NEW.name, v_conflict_count;
            END IF;

        ELSIF NEW.code = 'sweetbox'::public.seat_type_code_enum THEN
            SELECT COUNT(*) INTO v_conflict_count
            FROM public.seat s
            INNER JOIN public.room r ON r.id = s.room_id
            WHERE s.seat_type_id = NEW.id
              AND s.deleted_at   IS NULL
              AND r.deleted_at   IS NULL
              AND r.room_type    = '4dx'::public.room_room_type_enum;

            IF v_conflict_count > 0 THEN
                RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Không thể đổi loại ghế "%" sang "sweetbox" vì đang có % ghế lắp trong phòng 4dx!',
                    NEW.name, v_conflict_count;
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_seat_type_code_change_compat ON public.seat_type;
CREATE TRIGGER trg_seat_type_code_change_compat
BEFORE UPDATE OF code, is_active, deleted_at
ON public.seat_type
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_check_seat_type_code_change();



-- MỤC 2.2.2: TRIGGER TÍNH TOÁN THUỘC TÍNH DẪN XUẤT THEO CHUỖI (B -> A)
-- Thứ tự phụ thuộc (chỉ tính các bản ghi chưa xóa mềm: deleted_at IS NULL):
--   - B  (EERD oval nét đứt): room.total_seats      = COUNT(seat theo room_id)
--   - A1                    : cinema.total_rooms    = COUNT(room theo cinema_id)
--   - A2                    : cinema.total_capacity = SUM(room.total_seats theo cinema_id)
-- Dùng SELECT ... FOR UPDATE trên bản ghi cha trước khi COUNT/SUM để tránh lost update.


CREATE OR REPLACE FUNCTION public.fn_recalculate_room_total_seats(
    p_room_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_total_seats INT := 0;
BEGIN
    -- Khóa hàng phòng chiếu để chống race condition khi thêm/xóa ghế đồng thời
    PERFORM 1
    FROM public.room
    WHERE id = p_room_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN;
    END IF;

    SELECT COUNT(*)::INT INTO v_total_seats
    FROM public.seat
    WHERE room_id    = p_room_id
      AND deleted_at IS NULL;

    UPDATE public.room
    SET total_seats = v_total_seats,
        updated_at  = now()
    WHERE id          = p_room_id
      AND total_seats IS DISTINCT FROM v_total_seats;
END;
$$;

CREATE OR REPLACE FUNCTION public.fn_recalculate_cinema_stats(
    p_cinema_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_total_rooms    INT := 0;
    v_total_capacity INT := 0;
BEGIN
    -- Khóa hàng cụm rạp để chống race condition khi nhiều phòng cập nhật đồng thời
    PERFORM 1
    FROM public.cinema
    WHERE id = p_cinema_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN;
    END IF;

    SELECT
        COUNT(*)::INT,
        COALESCE(SUM(total_seats), 0)::INT
    INTO v_total_rooms, v_total_capacity
    FROM public.room
    WHERE cinema_id  = p_cinema_id
      AND deleted_at IS NULL;

    UPDATE public.cinema
    SET total_rooms    = v_total_rooms,
        total_capacity = v_total_capacity,
        updated_at     = now()
    WHERE id = p_cinema_id
      AND (
          total_rooms    IS DISTINCT FROM v_total_rooms
          OR total_capacity IS DISTINCT FROM v_total_capacity
      );
END;
$$;

-- Trigger bảo vệ thuộc tính dẫn xuất room.total_seats khỏi bị sửa tay trực tiếp
CREATE OR REPLACE FUNCTION public.fn_trg_protect_room_total_seats()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    -- pg_trigger_depth() = 1 nghĩa là câu lệnh INSERT/UPDATE trực tiếp trên bảng room
    -- (không phải lệnh UPDATE nội bộ gọi từ trg_seat_update_room_total_seats)
    IF pg_trigger_depth() = 1 THEN
        IF TG_OP = 'INSERT' THEN
            NEW.total_seats := 0;
        ELSIF NEW.total_seats IS DISTINCT FROM OLD.total_seats THEN
            SELECT COUNT(*)::INT INTO NEW.total_seats
            FROM public.seat
            WHERE room_id    = NEW.id
              AND deleted_at IS NULL;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_room_protect_total_seats ON public.room;
CREATE TRIGGER trg_room_protect_total_seats
BEFORE INSERT OR UPDATE OF total_seats
ON public.room
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_protect_room_total_seats();

-- Trigger 2a: Bắt sự kiện AFTER trên bảng SEAT
CREATE OR REPLACE FUNCTION public.fn_trg_update_room_total_seats()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'DELETE'
       OR (TG_OP = 'UPDATE' AND OLD.room_id IS DISTINCT FROM NEW.room_id) THEN
        PERFORM public.fn_recalculate_room_total_seats(OLD.room_id);
    END IF;

    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        PERFORM public.fn_recalculate_room_total_seats(NEW.room_id);
    END IF;

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_seat_update_room_total_seats ON public.seat;
CREATE TRIGGER trg_seat_update_room_total_seats
AFTER INSERT OR UPDATE OF room_id, deleted_at OR DELETE
ON public.seat
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_update_room_total_seats();

-- Trigger 2b: Bắt sự kiện AFTER trên bảng ROOM
CREATE OR REPLACE FUNCTION public.fn_trg_update_cinema_stats()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'DELETE'
       OR (TG_OP = 'UPDATE' AND OLD.cinema_id IS DISTINCT FROM NEW.cinema_id) THEN
        PERFORM public.fn_recalculate_cinema_stats(OLD.cinema_id);
    END IF;

    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        PERFORM public.fn_recalculate_cinema_stats(NEW.cinema_id);
    END IF;

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_room_update_cinema_stats ON public.room;
CREATE TRIGGER trg_room_update_cinema_stats
AFTER INSERT OR UPDATE OF cinema_id, total_seats, deleted_at OR DELETE
ON public.room
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_update_cinema_stats();



-- MỤC 2.2.3: TRIGGER TỰ ĐỘNG CẬP NHẬT CỘT AUDIT updated_at (CHUẨN TYPEORM)


CREATE OR REPLACE FUNCTION public.fn_trg_set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_cinema_set_updated_at ON public.cinema;
CREATE TRIGGER trg_cinema_set_updated_at
BEFORE UPDATE ON public.cinema
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_set_updated_at();

DROP TRIGGER IF EXISTS trg_seat_type_set_updated_at ON public.seat_type;
CREATE TRIGGER trg_seat_type_set_updated_at
BEFORE UPDATE ON public.seat_type
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_set_updated_at();

DROP TRIGGER IF EXISTS trg_room_set_updated_at ON public.room;
CREATE TRIGGER trg_room_set_updated_at
BEFORE UPDATE ON public.room
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_set_updated_at();

DROP TRIGGER IF EXISTS trg_seat_set_updated_at ON public.seat;
CREATE TRIGGER trg_seat_set_updated_at
BEFORE UPDATE ON public.seat
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_set_updated_at();



-- ĐỒNG BỘ LẠI TOÀN BỘ THUỘC TÍNH DẪN XUẤT HIỆN CÓ (B -> A, CHỈ TÍNH BẢN GHI ACTIVE)


UPDATE public.room r
SET total_seats = sub.seat_cnt
FROM (
    SELECT r2.id AS room_id, COUNT(s.id)::INT AS seat_cnt
    FROM public.room r2
    LEFT JOIN public.seat s
        ON s.room_id    = r2.id
       AND s.deleted_at IS NULL
    GROUP BY r2.id
) sub
WHERE r.id          = sub.room_id
  AND r.total_seats IS DISTINCT FROM sub.seat_cnt;

UPDATE public.cinema c
SET total_rooms    = sub.room_cnt,
    total_capacity = sub.cap_cnt
FROM (
    SELECT c2.id,
           COUNT(r.id)::INT                     AS room_cnt,
           COALESCE(SUM(r.total_seats), 0)::INT AS cap_cnt
    FROM public.cinema c2
    LEFT JOIN public.room r
        ON r.cinema_id  = c2.id
       AND r.deleted_at IS NULL
    GROUP BY c2.id
) sub
WHERE c.id = sub.id
  AND (
      c.total_rooms    IS DISTINCT FROM sub.room_cnt
      OR c.total_capacity IS DISTINCT FROM sub.cap_cnt
  );
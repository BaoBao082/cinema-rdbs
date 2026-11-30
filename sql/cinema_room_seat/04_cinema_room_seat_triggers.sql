SET client_encoding = 'UTF8';


-- MỤC 2.2.1: TRIGGER KIỂM TRA RÀNG BUỘC NGHIỆP VỤ (BUSINESS CONSTRAINT TRIGGER)
-- Quy tắc nghiệp vụ liên bảng (seat <-> room <-> type):
--   1. Phòng 'standard' KHÔNG được lắp ghế hạng 'deluxe' (chỉ dành cho IMAX/4DX).
--   2. Phòng '4dx' KHÔNG được lắp ghế đôi 'sweetbox' (xung đột hệ thống ghế rung thủy lực).
--   3. Không cho phép lắp/chuyển/khôi phục ghế vào phòng đã xóa mềm hoặc đang 'inactive',
--      và không cho gán loại ghế (type) đã bị xóa mềm.
--   4. Không cho phép xóa mềm một loại ghế (type) nếu vẫn còn ghế đang sử dụng loại đó.
-- Giải thích: Cần JOIN đối chiếu liên bảng (seat, room, type, cinema) nên CHECK
-- constraint đơn bảng không thể kiểm tra được.


-- Trigger 1a: Kiểm tra tương thích khi INSERT / UPDATE / KHÔI PHỤC trên bảng SEAT

CREATE OR REPLACE FUNCTION public.fn_trg_check_seat_room_compat()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_room_type       public.room_room_type_enum;
    v_room_status     public.room_status_enum;
    v_room_name       VARCHAR(100);
    v_room_deleted_at TIMESTAMPTZ;
    v_seat_category   public.type_seat_category_enum;
    v_type_name       VARCHAR(100);
    v_type_deleted_at TIMESTAMPTZ;
BEGIN
    -- Nếu đang xóa mềm ghế thì bỏ qua kiểm tra tương thích
    IF NEW.deleted_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    -- 1. Kiểm tra phòng chiếu tồn tại, chưa xóa mềm và không ở trạng thái inactive
    SELECT room_type, status, name, deleted_at
    INTO v_room_type, v_room_status, v_room_name, v_room_deleted_at
    FROM public.room
    WHERE cinema_id = NEW.cinema_id
      AND room_no   = NEW.room_no;

    IF v_room_type IS NULL OR v_room_deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'Lỗi toàn vẹn: Phòng số % thuộc cụm rạp "%" không tồn tại hoặc đã bị xóa mềm!',
            NEW.room_no, NEW.cinema_id;
    END IF;

    IF v_room_status = 'inactive'::public.room_status_enum THEN
        RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Không thể thêm/chuyển/khôi phục ghế vào phòng "%" (số %) đang ở trạng thái "inactive"!',
            v_room_name, NEW.room_no;
    END IF;

    -- 2. Kiểm tra loại ghế (TYPE) tồn tại và chưa xóa mềm
    SELECT seat_category, name, deleted_at
    INTO v_seat_category, v_type_name, v_type_deleted_at
    FROM public.type
    WHERE id = NEW.type_id;

    IF v_seat_category IS NULL OR v_type_deleted_at IS NOT NULL THEN
        RAISE EXCEPTION 'Lỗi toàn vẹn: Loại ghế ID "%" không tồn tại hoặc đã bị xóa mềm!', NEW.type_id;
    END IF;

    -- 3. Kiểm tra luật tương thích Loại phòng (EERD) - Hạng ghế (EERD)
    IF v_room_type = 'standard'::public.room_room_type_enum
       AND v_seat_category = 'deluxe'::public.type_seat_category_enum THEN
        RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Phòng chiếu thường "%" (standard) không được phép lắp đặt ghế hạng "deluxe" ("%")!',
            v_room_name, v_type_name;
    END IF;

    IF v_room_type = '4dx'::public.room_room_type_enum
       AND v_seat_category = 'sweetbox'::public.type_seat_category_enum THEN
        RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Phòng 4DX "%" không hỗ trợ ghế đôi "sweetbox" ("%") do xung đột hệ thống rung lắc thủy lực!',
            v_room_name, v_type_name;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS TRG_seat_room_compat ON public.seat;
CREATE TRIGGER TRG_seat_room_compat
BEFORE INSERT OR UPDATE OF cinema_id, room_no, type_id, deleted_at
ON public.seat
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_check_seat_room_compat();

-- Trigger 1b: Kiểm tra tương thích ngược khi đổi room_type hoặc khôi phục ROOM

CREATE OR REPLACE FUNCTION public.fn_trg_check_room_type_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_cinema_deleted_at TIMESTAMPTZ;
    v_bad_count         INT := 0;
BEGIN
    -- Nếu đang xóa mềm phòng thì không cần kiểm tra tương thích ghế
    IF NEW.deleted_at IS NOT NULL THEN
        RETURN NEW;
    END IF;

    -- Chặn khôi phục phòng nếu cụm rạp cha đã bị xóa mềm
    IF OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL THEN
        SELECT deleted_at INTO v_cinema_deleted_at
        FROM public.cinema
        WHERE id = NEW.cinema_id;

        IF v_cinema_deleted_at IS NOT NULL THEN
            RAISE EXCEPTION 'Lỗi toàn vẹn: Không thể khôi phục phòng "%" (số %) vì cụm rạp cha đang bị xóa mềm!',
                NEW.name, NEW.room_no;
        END IF;
    END IF;

    -- Kiểm tra xung đột loại ghế đang hoạt động bên trong phòng khi đổi room_type hoặc khôi phục
    IF NEW.room_type IS DISTINCT FROM OLD.room_type
       OR (OLD.deleted_at IS NOT NULL AND NEW.deleted_at IS NULL) THEN

        IF NEW.room_type = 'standard'::public.room_room_type_enum THEN
            SELECT COUNT(*) INTO v_bad_count
            FROM public.seat s
            JOIN public.type t ON t.id = s.type_id
            WHERE s.cinema_id  = NEW.cinema_id
              AND s.room_no    = NEW.room_no
              AND s.deleted_at IS NULL
              AND t.deleted_at IS NULL
              AND t.seat_category = 'deluxe'::public.type_seat_category_enum;

            IF v_bad_count > 0 THEN
                RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Không thể chuyển phòng "%" (số %) sang "standard" vì bên trong đang có % ghế hạng deluxe!',
                    NEW.name, NEW.room_no, v_bad_count;
            END IF;

        ELSIF NEW.room_type = '4dx'::public.room_room_type_enum THEN
            SELECT COUNT(*) INTO v_bad_count
            FROM public.seat s
            JOIN public.type t ON t.id = s.type_id
            WHERE s.cinema_id  = NEW.cinema_id
              AND s.room_no    = NEW.room_no
              AND s.deleted_at IS NULL
              AND t.deleted_at IS NULL
              AND t.seat_category = 'sweetbox'::public.type_seat_category_enum;

            IF v_bad_count > 0 THEN
                RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Không thể chuyển phòng "%" (số %) sang "4dx" vì bên trong đang có % ghế đôi sweetbox!',
                    NEW.name, NEW.room_no, v_bad_count;
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS TRG_room_type_change_compat ON public.room;
CREATE TRIGGER TRG_room_type_change_compat
BEFORE UPDATE OF room_type, deleted_at
ON public.room
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_check_room_type_change();



-- Trigger 1c: Kiểm tra tương thích ngược & bảo vệ xóa mềm trên bảng TYPE

CREATE OR REPLACE FUNCTION public.fn_trg_check_type_category_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_in_use_count   INT := 0;
    v_conflict_count INT := 0;
BEGIN
    -- 1. Chặn xóa mềm loại ghế nếu vẫn còn ghế hoạt động đang sử dụng
    IF OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL THEN
        SELECT COUNT(*) INTO v_in_use_count
        FROM public.seat s
        JOIN public.room r ON r.cinema_id = s.cinema_id AND r.room_no = s.room_no
        WHERE s.type_id    = NEW.id
          AND s.deleted_at IS NULL
          AND r.deleted_at IS NULL;

        IF v_in_use_count > 0 THEN
            RAISE EXCEPTION 'CẤM XÓA MỀM: Không thể vô hiệu hóa loại ghế "%" vì đang có % ghế hoạt động tham chiếu đến!',
                NEW.name, v_in_use_count;
        END IF;

        RETURN NEW;
    END IF;

    -- 2. Kiểm tra xung đột phòng khi đổi seat_category của loại ghế đang hoạt động
    IF NEW.deleted_at IS NULL AND NEW.seat_category IS DISTINCT FROM OLD.seat_category THEN
        IF NEW.seat_category = 'deluxe'::public.type_seat_category_enum THEN
            SELECT COUNT(*) INTO v_conflict_count
            FROM public.seat s
            JOIN public.room r ON r.cinema_id = s.cinema_id AND r.room_no = s.room_no
            WHERE s.type_id    = NEW.id
              AND s.deleted_at IS NULL
              AND r.deleted_at IS NULL
              AND r.room_type  = 'standard'::public.room_room_type_enum;

            IF v_conflict_count > 0 THEN
                RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Không thể đổi loại ghế "%" sang "deluxe" vì đang có % ghế lắp trong phòng standard!',
                    NEW.name, v_conflict_count;
            END IF;

        ELSIF NEW.seat_category = 'sweetbox'::public.type_seat_category_enum THEN
            SELECT COUNT(*) INTO v_conflict_count
            FROM public.seat s
            JOIN public.room r ON r.cinema_id = s.cinema_id AND r.room_no = s.room_no
            WHERE s.type_id    = NEW.id
              AND s.deleted_at IS NULL
              AND r.deleted_at IS NULL
              AND r.room_type  = '4dx'::public.room_room_type_enum;

            IF v_conflict_count > 0 THEN
                RAISE EXCEPTION 'VI PHẠM NGHIỆP VỤ: Không thể đổi loại ghế "%" sang "sweetbox" vì đang có % ghế lắp trong phòng 4dx!',
                    NEW.name, v_conflict_count;
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS TRG_type_category_change_compat ON public.type;
CREATE TRIGGER TRG_type_category_change_compat
BEFORE UPDATE OF seat_category, deleted_at
ON public.type
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_check_type_category_change();



-- MỤC 2.2.2: TRIGGER TÍNH TOÁN THUỘC TÍNH DẪN XUẤT THEO CHUỖI (B -> A)
-- Thứ tự phụ thuộc (chỉ tính các bản ghi chưa xóa mềm: deleted_at IS NULL):
--   - B  (EERD oval nét đứt): room.total_seats      = COUNT(seat theo cinema_id, room_no)
--   - A1                    : cinema.total_rooms    = COUNT(room theo cinema_id)
--   - A2                    : cinema.total_capacity = SUM(room.total_seats theo cinema_id)
-- Luồng kích hoạt tự động:
--   INSERT/UPDATE(deleted_at, room)/DELETE trên SEAT
--     -> Trigger 2a cập nhật room.total_seats (B)
--     -> Tự kích hoạt Trigger 2b cập nhật cinema.total_rooms & cinema.total_capacity (A)


-- Hàm dùng chung đồng bộ room.total_seats (B) cho 1 phòng
CREATE OR REPLACE FUNCTION public.fn_recalculate_room_total_seats(
    p_cinema_id UUID,
    p_room_no   INT
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_total_seats INT := 0;
BEGIN
    SELECT COUNT(*) INTO v_total_seats
    FROM public.seat
    WHERE cinema_id  = p_cinema_id
      AND room_no    = p_room_no
      AND deleted_at IS NULL;

    UPDATE public.room
    SET total_seats = v_total_seats,
        updated_at  = now()
    WHERE cinema_id   = p_cinema_id
      AND room_no     = p_room_no
      AND total_seats IS DISTINCT FROM v_total_seats;
END;
$$;

-- Hàm dùng chung đồng bộ cinema.total_rooms (A1) & cinema.total_capacity (A2) cho 1 cụm rạp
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

-- Trigger 2a: Bắt sự kiện AFTER trên bảng SEAT (bao gồm xóa mềm / khôi phục deleted_at)
CREATE OR REPLACE FUNCTION public.fn_trg_update_room_total_seats()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'DELETE'
       OR (TG_OP = 'UPDATE' AND (OLD.cinema_id IS DISTINCT FROM NEW.cinema_id OR OLD.room_no IS DISTINCT FROM NEW.room_no)) THEN
        PERFORM public.fn_recalculate_room_total_seats(OLD.cinema_id, OLD.room_no);
    END IF;

    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        PERFORM public.fn_recalculate_room_total_seats(NEW.cinema_id, NEW.room_no);
    END IF;

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS TRG_seat_update_room_total_seats ON public.seat;
CREATE TRIGGER TRG_seat_update_room_total_seats
AFTER INSERT OR UPDATE OF cinema_id, room_no, deleted_at OR DELETE
ON public.seat
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_update_room_total_seats();

-- Trigger 2b: Bắt sự kiện AFTER trên bảng ROOM (bao gồm xóa mềm / khôi phục deleted_at)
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

DROP TRIGGER IF EXISTS TRG_room_update_cinema_stats ON public.room;
CREATE TRIGGER TRG_room_update_cinema_stats
AFTER INSERT OR UPDATE OF cinema_id, total_seats, deleted_at OR DELETE
ON public.room
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_update_cinema_stats();



-- MỤC 2.2.3: TRIGGER TỰ ĐỘNG CẬP NHẬT CỘT AUDIT updated_at (CHUẨN TYPEORM / BACKEND)
-- Đảm bảo mọi câu lệnh UPDATE thuần SQL luôn ghi nhận chính xác thời điểm sửa cuối.


CREATE OR REPLACE FUNCTION public.fn_trg_set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS TRG_cinema_set_updated_at ON public.cinema;
CREATE TRIGGER TRG_cinema_set_updated_at
BEFORE UPDATE ON public.cinema
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_set_updated_at();

DROP TRIGGER IF EXISTS TRG_type_set_updated_at ON public.type;
CREATE TRIGGER TRG_type_set_updated_at
BEFORE UPDATE ON public.type
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_set_updated_at();

DROP TRIGGER IF EXISTS TRG_room_set_updated_at ON public.room;
CREATE TRIGGER TRG_room_set_updated_at
BEFORE UPDATE ON public.room
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_set_updated_at();

DROP TRIGGER IF EXISTS TRG_seat_set_updated_at ON public.seat;
CREATE TRIGGER TRG_seat_set_updated_at
BEFORE UPDATE ON public.seat
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_set_updated_at();



-- ĐỒNG BỘ LẠI TOÀN BỘ THUỘC TÍNH DẪN XUẤT HIỆN CÓ (B -> A, CHỈ TÍNH BẢN GHI ACTIVE)

UPDATE public.room r
SET total_seats = sub.seat_cnt
FROM (
    SELECT r2.cinema_id, r2.room_no, COUNT(s."row")::INT AS seat_cnt
    FROM public.room r2
    LEFT JOIN public.seat s
        ON s.cinema_id  = r2.cinema_id
       AND s.room_no    = r2.room_no
       AND s.deleted_at IS NULL
    GROUP BY r2.cinema_id, r2.room_no
) sub
WHERE r.cinema_id   = sub.cinema_id
  AND r.room_no     = sub.room_no
  AND r.total_seats IS DISTINCT FROM sub.seat_cnt;

UPDATE public.cinema c
SET total_rooms    = sub.room_cnt,
    total_capacity = sub.cap_cnt
FROM (
    SELECT c2.id,
           COUNT(r.room_no)::INT               AS room_cnt,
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
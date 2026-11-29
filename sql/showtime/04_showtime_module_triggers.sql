-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 4: SHOWTIME & SCHEDULING
-- FILE: 04_showtime_module_triggers.sql
-- YÊU CẦU: Mục 2.2 (Trigger ràng buộc nghiệp vụ + Trigger tính thuộc tính dẫn xuất)
-- =============================================================================

-- =============================================================================
-- 0. HÀM DÙNG CHUNG
-- =============================================================================

-- Sức chứa phòng = số ghế còn hoạt động của phòng (bảng seat).
CREATE OR REPLACE FUNCTION fn_room_capacity(p_room_id UUID)
RETURNS INT
LANGUAGE sql STABLE AS $$
    SELECT COUNT(*)::INT FROM seat s WHERE s.room_id = p_room_id AND s.deleted_at IS NULL;
$$;

-- Số ghế đã bán/giữ của một suất = số booking_detail còn hiệu lực (active/used)
-- thuộc booking pending/confirmed.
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

-- =============================================================================
-- MỤC 2.2.1: TRIGGER RÀNG BUỘC NGHIỆP VỤ CHO SHOWTIME
-- -----------------------------------------------------------------------------
-- Các ràng buộc không thể dùng CHECK (phải tra bảng/dòng khác):
--  (a) Hai suất chiếu trong cùng một phòng không được chồng lịch
--      (giữa 2 suất phải cách nhau ít nhất 15 phút để dọn phòng).
--  (b) Phim phải đang hoạt động và suất chiếu không được sớm hơn ngày khởi chiếu của phim.
--  (c) Suất đã có vé còn hiệu lực thì không được đổi phim / phòng / giờ chiếu và không được hủy.
-- Thao tác DML có thể vi phạm: INSERT showtime; UPDATE các cột movie_id, room_id,
-- start_time, end_time, status của showtime.
-- =============================================================================
CREATE OR REPLACE FUNCTION fn_trg_showtime_validate()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_movie    RECORD;
    v_conflict RECORD;
    v_sold     INT;
    c_buffer   CONSTANT INTERVAL := INTERVAL '15 minutes';
    c_tz       CONSTANT TEXT := 'Asia/Ho_Chi_Minh';
BEGIN
    -- (c) Suất đã có vé
    IF TG_OP = 'UPDATE' THEN
        v_sold := fn_showtime_sold_seats(OLD.id);
        IF v_sold > 0 THEN
            IF NEW.movie_id <> OLD.movie_id OR NEW.room_id <> OLD.room_id
               OR NEW.start_time <> OLD.start_time OR NEW.end_time <> OLD.end_time THEN
                RAISE EXCEPTION 'Suất chiếu % đã có % vé còn hiệu lực, không được đổi phim/phòng/giờ chiếu!', OLD.id, v_sold;
            END IF;
            IF NEW.status = 'cancelled' AND OLD.status <> 'cancelled' THEN
                RAISE EXCEPTION 'Suất chiếu % đã có % vé còn hiệu lực, hãy hủy/hoàn vé trước khi hủy suất chiếu!', OLD.id, v_sold;
            END IF;
        END IF;
    END IF;

    -- (a), (b) chỉ cần kiểm tra khi thêm mới hoặc khi đổi các cột liên quan
    IF TG_OP = 'INSERT'
       OR NEW.movie_id <> OLD.movie_id OR NEW.room_id <> OLD.room_id
       OR NEW.start_time <> OLD.start_time OR NEW.end_time <> OLD.end_time THEN

        -- (b) phim
        SELECT name, release_date, is_active INTO v_movie
        FROM movie WHERE id = NEW.movie_id AND deleted_at IS NULL;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Phim có id=% không tồn tại', NEW.movie_id;
        END IF;
        IF NOT v_movie.is_active THEN
            RAISE EXCEPTION 'Phim "%" đang ngừng hoạt động, không thể xếp suất chiếu', v_movie.name;
        END IF;
        IF NEW.start_time < v_movie.release_date THEN
            RAISE EXCEPTION 'Giờ chiếu % sớm hơn ngày khởi chiếu % của phim "%"',
                to_char(NEW.start_time AT TIME ZONE c_tz, 'DD/MM/YYYY HH24:MI'),
                to_char(v_movie.release_date AT TIME ZONE c_tz, 'DD/MM/YYYY'), v_movie.name;
        END IF;

        -- (a) trùng lịch phòng (bỏ qua suất đã hủy / đã xóa mềm)
        IF NEW.status <> 'cancelled' THEN
            SELECT s.start_time, s.end_time, m.name AS movie_name INTO v_conflict
            FROM showtime s JOIN movie m ON m.id = s.movie_id
            WHERE s.room_id = NEW.room_id
              AND s.id <> NEW.id
              AND s.deleted_at IS NULL
              AND s.status <> 'cancelled'
              AND s.start_time < NEW.end_time + c_buffer
              AND s.end_time + c_buffer > NEW.start_time
            ORDER BY s.start_time
            LIMIT 1;
            IF FOUND THEN
                RAISE EXCEPTION 'Phòng chiếu đã có suất "%" từ % đến % (cần cách nhau tối thiểu 15 phút) - bị trùng lịch!',
                    v_conflict.movie_name,
                    to_char(v_conflict.start_time AT TIME ZONE c_tz, 'DD/MM/YYYY HH24:MI'),
                    to_char(v_conflict.end_time   AT TIME ZONE c_tz, 'HH24:MI');
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_showtime_validate ON showtime;
CREATE TRIGGER trg_showtime_validate
BEFORE INSERT OR UPDATE OF movie_id, room_id, start_time, end_time, status ON showtime
FOR EACH ROW EXECUTE FUNCTION fn_trg_showtime_validate();

-- =============================================================================
-- MỤC 2.2.2: TRIGGER TÍNH THUỘC TÍNH DẪN XUẤT
--   showtime.available_seats (B)  ->  showtime.status 'open' <-> 'full' (A)
-- -----------------------------------------------------------------------------
-- available_seats = số ghế của phòng - số ghế đã bán/giữ.
-- Trạng thái suất chiếu được suy ra từ available_seats: hết ghế -> 'full',
-- có ghế lại -> 'open'. Vì A phụ thuộc B nên B được tính TRƯỚC, rồi mới tính A
-- (không giả định available_seats đã có sẵn).
-- DML làm thay đổi giá trị:
--   * showtime  : INSERT, UPDATE room_id            (đổi phòng -> đổi sức chứa)
--   * booking_detail : INSERT, UPDATE status/seat/booking, DELETE (thêm/hủy/đổi ghế)
--   * booking   : UPDATE status/showtime_id/deleted_at (đơn bị hủy, hết hạn, hoàn tiền)
--   * seat      : INSERT, DELETE, UPDATE room_id/deleted_at (đổi sức chứa của phòng)
-- =============================================================================

-- Tính lại cho 1 suất chiếu: bước 1 tính B (available_seats), bước 2 tính A (status)
CREATE OR REPLACE FUNCTION fn_refresh_showtime_seats(p_showtime_id UUID)
RETURNS VOID
LANGUAGE plpgsql AS $$
DECLARE
    v_room       UUID;
    v_status     showtime_status_enum;
    v_capacity   INT;
    v_sold       INT;
    v_available  INT;
    v_new_status showtime_status_enum;
BEGIN
    SELECT room_id, status INTO v_room, v_status FROM showtime WHERE id = p_showtime_id;
    IF NOT FOUND THEN RETURN; END IF;

    -- Bước 1: thuộc tính cơ sở B = available_seats
    v_capacity  := COALESCE(fn_room_capacity(v_room), 0);
    v_sold      := fn_showtime_sold_seats(p_showtime_id);
    v_available := GREATEST(v_capacity - v_sold, 0);

    -- Bước 2: thuộc tính dẫn xuất A = status (chỉ đổi giữa upcoming/open <-> full)
    v_new_status := v_status;
    IF v_status IN ('upcoming', 'open') AND v_available = 0 AND v_capacity > 0 THEN
        v_new_status := 'full';
    ELSIF v_status = 'full' AND v_available > 0 THEN
        v_new_status := 'open';
    END IF;

    UPDATE showtime
    SET available_seats = v_available, status = v_new_status
    WHERE id = p_showtime_id
      AND (available_seats IS DISTINCT FROM v_available OR status <> v_new_status);
END;
$$;

-- Khi thêm suất / đổi phòng: gán available_seats ban đầu
CREATE OR REPLACE FUNCTION fn_trg_showtime_init_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    NEW.available_seats := GREATEST(
        COALESCE(fn_room_capacity(NEW.room_id), 0)
        - CASE WHEN TG_OP = 'INSERT' THEN 0 ELSE fn_showtime_sold_seats(NEW.id) END, 0);
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_showtime_init_seats ON showtime;
CREATE TRIGGER trg_showtime_init_seats
BEFORE INSERT OR UPDATE OF room_id ON showtime
FOR EACH ROW EXECUTE FUNCTION fn_trg_showtime_init_seats();

-- Khi vé (booking_detail) thay đổi
CREATE OR REPLACE FUNCTION fn_trg_booking_detail_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_new UUID;
    v_old UUID;
BEGIN
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        SELECT showtime_id INTO v_new FROM booking WHERE id = NEW.booking_id;
        IF v_new IS NOT NULL THEN PERFORM fn_refresh_showtime_seats(v_new); END IF;
    END IF;
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        SELECT showtime_id INTO v_old FROM booking WHERE id = OLD.booking_id;
        IF v_old IS NOT NULL AND v_old IS DISTINCT FROM v_new THEN
            PERFORM fn_refresh_showtime_seats(v_old);
        END IF;
    END IF;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_booking_detail_seats ON booking_detail;
CREATE TRIGGER trg_booking_detail_seats
AFTER INSERT OR DELETE OR UPDATE OF status, booking_id, seat_id, deleted_at ON booking_detail
FOR EACH ROW EXECUTE FUNCTION fn_trg_booking_detail_seats();

-- Khi đơn đặt vé (booking) đổi trạng thái / suất chiếu
CREATE OR REPLACE FUNCTION fn_trg_booking_seats()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    PERFORM fn_refresh_showtime_seats(NEW.showtime_id);
    IF OLD.showtime_id <> NEW.showtime_id THEN
        PERFORM fn_refresh_showtime_seats(OLD.showtime_id);
    END IF;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_booking_seats ON booking;
CREATE TRIGGER trg_booking_seats
AFTER UPDATE OF status, showtime_id, deleted_at ON booking
FOR EACH ROW EXECUTE FUNCTION fn_trg_booking_seats();

-- Khi ma trận ghế của phòng đổi (thêm / xóa / xóa mềm / chuyển phòng):
-- tính lại cho các suất chưa chiếu của phòng đó
CREATE OR REPLACE FUNCTION fn_trg_seat_capacity()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_room UUID;
    v_id   UUID;
BEGIN
    FOR v_room IN
        SELECT DISTINCT r FROM (VALUES
            (CASE WHEN TG_OP <> 'INSERT' THEN OLD.room_id END),
            (CASE WHEN TG_OP <> 'DELETE' THEN NEW.room_id END)) AS t(r)
        WHERE r IS NOT NULL
    LOOP
        FOR v_id IN
            SELECT id FROM showtime
            WHERE room_id = v_room AND deleted_at IS NULL AND status IN ('upcoming', 'open', 'full')
        LOOP
            PERFORM fn_refresh_showtime_seats(v_id);
        END LOOP;
    END LOOP;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_room_capacity ON room;            -- bản cũ (nếu có)
DROP FUNCTION IF EXISTS fn_trg_room_capacity();
DROP TRIGGER IF EXISTS trg_seat_capacity ON seat;
CREATE TRIGGER trg_seat_capacity
AFTER INSERT OR DELETE OR UPDATE OF room_id, deleted_at ON seat
FOR EACH ROW EXECUTE FUNCTION fn_trg_seat_capacity();

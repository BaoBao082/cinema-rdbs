-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 5 (PHÂN HỆ 4): BOOKING, COMBO & PAYMENT (THÀNH VIÊN 5)
-- FILE: 02_booking_module_sample_data.sql
-- YÊU CẦU: Mục 1.2 - Dữ liệu mẫu có ý nghĩa (>= 5 dòng/bảng cho CẢ 12 BẢNG)
-- Điều kiện: Đã nạp bảng & dữ liệu mẫu của Module 1 (users), Module 3 (cinema,
--            room, seat) và Module 4 (showtime theo EERD).
-- =============================================================================

SET client_encoding = 'UTF8';

BEGIN;

-- Bật cờ seeding nội bộ trong transaction để nạp dữ liệu lịch sử nhất quán
SET LOCAL app.seeding_mode = 'on';

-- =============================================================================
-- 1. NẠP DỮ LIỆU BẢNG COMBO (6 DÒNG >= 5 DÒNG)
-- =============================================================================
INSERT INTO public.combo (id, name, description, unit_price, image_url, status) VALUES
('51111111-1111-4111-8111-111111111101', 'My Combo (Bắp + Nước)',        '1 Bắp Ngọt Lớn 44oz + 1 Pepsi 32oz',                 89000.00,  'https://cdn.cgv.vn/combos/my-combo.jpg',      'active'),
('51111111-1111-4111-8111-111111111102', 'CGV Couple Combo',              '1 Bắp Phô Mai/Caramel Lớn + 2 Pepsi 32oz',            119000.00, 'https://cdn.cgv.vn/combos/couple-combo.jpg',  'active'),
('51111111-1111-4111-8111-111111111103', 'Family Feast Combo',            '2 Bắp Mix (Caramel + Phô Mai) + 4 Nước 32oz',         199000.00, 'https://cdn.cgv.vn/combos/family-combo.jpg',  'active'),
('51111111-1111-4111-8111-111111111104', 'Bắp Caramel Lớn',               '1 Bắp rang bơ vị Caramel size L',                     65000.00,  'https://cdn.cgv.vn/combos/caramel-large.jpg', 'active'),
('51111111-1111-4111-8111-111111111105', 'Nước Ép Dâu Tằm Tươi',          '1 Ly nước ép dâu tằm đá xay 22oz',                    45000.00,  'https://cdn.cgv.vn/combos/mulberry-juice.jpg','active'),
('51111111-1111-4111-8111-111111111106', 'Combo Halloween Giới Hạn',      '1 Xô Bắp Phiên Bản Bí Ngô + 2 Nước (Ngưng bán)',      149000.00, 'https://cdn.cgv.vn/combos/halloween.jpg',     'inactive')
ON CONFLICT (id) DO UPDATE SET
    name        = EXCLUDED.name,
    description = EXCLUDED.description,
    unit_price  = EXCLUDED.unit_price,
    image_url   = EXCLUDED.image_url,
    status      = EXCLUDED.status,
    updated_at  = now(),
    deleted_at  = NULL;


-- =============================================================================
-- 2. NẠP DỮ LIỆU BẢNG PROMOTION (15 DÒNG) & 3 BẢNG CHUYÊN BIỆT HÓA (>= 5 DÒNG/BẢNG)
-- =============================================================================
INSERT INTO public.promotion (
    id, code, name, discount_type, min_order_value,
    start_time, end_time, status, usage_limit, used_count, per_user_limit
) VALUES
-- 5 khuyến mãi phần trăm (PERCENTAGE_PROMO)
('52111111-1111-4111-8111-111111111101', 'SUMMER2026',  'Ưu đãi Thành viên Mùa Hè 20%',         'percentage',   100000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',   1000, 2, 5),
('52111111-1111-4111-8111-111111111102', 'WEEKEND15',   'Cuối Tuần Rộn Ràng Giảm 15%',          'percentage',   120000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',    500, 1, 3),
('52111111-1111-4111-8111-111111111103', 'VIP25PCT',    'Đặc Quyền Hội Viên VIP Giảm 25%',      'percentage',   200000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',    300, 1, 2),
('52111111-1111-4111-8111-111111111104', NULL,          'Tự động Giảm 10% Đơn Đầu Trong Ngày',  'percentage',    50000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',    800, 0, 2),
('52111111-1111-4111-8111-111111111105', 'TET2025EXP',  'Khuyến mãi Tết 2025 (Đã hết hạn)',     'percentage',   100000.00, '2025-01-01 00:00:00+07', '2025-02-15 23:59:59+07', 'expired',   100, 0, 1),
-- 5 khuyến mãi giảm trực tiếp (FIXED_AMOUNT_PROMO)
('52211111-1111-4111-8111-111111111101', 'NEWUSER50K',  'Quà Thành Viên Mới Giảm 50K',          'fixed_amount', 150000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',    500, 1, 3),
('52211111-1111-4111-8111-111111111102', 'MOMO30K',     'Thanh Toán MoMo Giảm Ngay 30K',        'fixed_amount', 120000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',   1000, 1, 4),
('52211111-1111-4111-8111-111111111103', 'ZALO25K',     'Ví ZaloPay Giảm 25K',                  'fixed_amount', 100000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',    800, 0, 2),
('52211111-1111-4111-8111-111111111104', 'MIDNIGHT40K', 'Suất Chiếu Khuya Giảm 40K',            'fixed_amount', 180000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',    200, 0, 2),
('52211111-1111-4111-8111-111111111105', 'PAUSE20K',    'Mã Bảo Trì Tạm Ngưng 20K',             'fixed_amount',  80000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'inactive',  100, 0, 1),
-- 5 khuyến mãi tặng combo (FREE_COMBO_PROMO)
('52311111-1111-4111-8111-111111111101', 'FREESOLO1',   'Tặng 01 Bắp Caramel Cho Đơn >= 200K',  'free_combo',   200000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',    400, 1, 2),
('52311111-1111-4111-8111-111111111102', 'FREEPOP2',    'Tặng 02 My Combo Cho Đơn Nhóm 400K',   'free_combo',   400000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',    200, 0, 1),
('52311111-1111-4111-8111-111111111103', 'DRINKGIFT',   'Tặng 01 Nước Ép Dâu Tằm Cho Đơn 180K', 'free_combo',   180000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',    300, 0, 2),
('52311111-1111-4111-8111-111111111104', 'COUPLETREAT', 'Tặng 01 Couple Combo Cho Đơn IMAX',    'free_combo',   300000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',    150, 0, 1),
('52311111-1111-4111-8111-111111111105', 'FAMILYFREE2', 'Tặng 02 Bắp Caramel Cho Gia Đình',     'free_combo',   350000.00, '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 'active',    250, 0, 2)
ON CONFLICT (id) DO UPDATE SET
    code            = EXCLUDED.code,
    name            = EXCLUDED.name,
    discount_type   = EXCLUDED.discount_type,
    min_order_value = EXCLUDED.min_order_value,
    start_time      = EXCLUDED.start_time,
    end_time        = EXCLUDED.end_time,
    status          = EXCLUDED.status,
    usage_limit     = EXCLUDED.usage_limit,
    used_count      = EXCLUDED.used_count,
    per_user_limit  = EXCLUDED.per_user_limit,
    updated_at      = now(),
    deleted_at      = NULL;

INSERT INTO public.percentage_promo (promotion_id, percentage, max_discount) VALUES
('52111111-1111-4111-8111-111111111101', 20.00, 100000.00),
('52111111-1111-4111-8111-111111111102', 15.00,  60000.00),
('52111111-1111-4111-8111-111111111103', 25.00, 120000.00),
('52111111-1111-4111-8111-111111111104', 10.00,  50000.00),
('52111111-1111-4111-8111-111111111105', 30.00, 150000.00)
ON CONFLICT (promotion_id) DO UPDATE SET
    percentage   = EXCLUDED.percentage,
    max_discount = EXCLUDED.max_discount;

INSERT INTO public.fixed_amount_promo (promotion_id, fixed_discount) VALUES
('52211111-1111-4111-8111-111111111101', 50000.00),
('52211111-1111-4111-8111-111111111102', 30000.00),
('52211111-1111-4111-8111-111111111103', 25000.00),
('52211111-1111-4111-8111-111111111104', 40000.00),
('52211111-1111-4111-8111-111111111105', 20000.00)
ON CONFLICT (promotion_id) DO UPDATE SET
    fixed_discount = EXCLUDED.fixed_discount;

INSERT INTO public.free_combo_promo (promotion_id, free_quantity) VALUES
('52311111-1111-4111-8111-111111111101', 1),
('52311111-1111-4111-8111-111111111102', 2),
('52311111-1111-4111-8111-111111111103', 1),
('52311111-1111-4111-8111-111111111104', 1),
('52311111-1111-4111-8111-111111111105', 2)
ON CONFLICT (promotion_id) DO UPDATE SET
    free_quantity = EXCLUDED.free_quantity;


-- =============================================================================
-- 3. NẠP DỮ LIỆU BẢNG PROMOTION_COMBO (6 DÒNG >= 5 DÒNG)
-- =============================================================================
INSERT INTO public.promotion_combo (promotion_id, combo_id) VALUES
('52311111-1111-4111-8111-111111111101', '51111111-1111-4111-8111-111111111104'),
('52311111-1111-4111-8111-111111111102', '51111111-1111-4111-8111-111111111101'),
('52311111-1111-4111-8111-111111111103', '51111111-1111-4111-8111-111111111105'),
('52311111-1111-4111-8111-111111111104', '51111111-1111-4111-8111-111111111102'),
('52311111-1111-4111-8111-111111111105', '51111111-1111-4111-8111-111111111104'),
('52211111-1111-4111-8111-111111111102', '51111111-1111-4111-8111-111111111101')
ON CONFLICT (promotion_id, combo_id) DO NOTHING;


-- =============================================================================
-- 4. NẠP DỮ LIỆU CHO BOOKING (11 DÒNG), BOOKING_DETAIL (15 DÒNG), BOOKING_COMBO
--    (6 DÒNG), PAYMENT (11 DÒNG), ONLINE_PAYMENT (6 DÒNG), OFFLINE_PAYMENT (5 DÒNG)
-- =============================================================================
DO $$
DECLARE
    v_users       UUID[];
    v_st1         RECORD;
    v_st2         RECORD;
    v_st3         RECORD;
    v_bk_ids      UUID[] := ARRAY[
        '55000000-0000-4000-8000-000000000001'::UUID,
        '55000000-0000-4000-8000-000000000002'::UUID,
        '55000000-0000-4000-8000-000000000003'::UUID,
        '55000000-0000-4000-8000-000000000004'::UUID,
        '55000000-0000-4000-8000-000000000005'::UUID,
        '55000000-0000-4000-8000-000000000006'::UUID,
        '55000000-0000-4000-8000-000000000007'::UUID,
        '55000000-0000-4000-8000-000000000008'::UUID,
        '55000000-0000-4000-8000-000000000009'::UUID,
        '55000000-0000-4000-8000-000000000010'::UUID,
        '55000000-0000-4000-8000-000000000011'::UUID
    ];
    v_pm_ids      UUID[] := ARRAY[
        '56000000-0000-4000-8000-000000000001'::UUID,
        '56000000-0000-4000-8000-000000000002'::UUID,
        '56000000-0000-4000-8000-000000000003'::UUID,
        '56000000-0000-4000-8000-000000000004'::UUID,
        '56000000-0000-4000-8000-000000000005'::UUID,
        '56000000-0000-4000-8000-000000000006'::UUID,
        '56000000-0000-4000-8000-000000000007'::UUID,
        '56000000-0000-4000-8000-000000000008'::UUID,
        '56000000-0000-4000-8000-000000000009'::UUID,
        '56000000-0000-4000-8000-000000000010'::UUID,
        '56000000-0000-4000-8000-000000000011'::UUID
    ];
    v_s1 RECORD; v_s2 RECORD; v_s3 RECORD; v_s4 RECORD; v_s5 RECORD;
    v_s6 RECORD; v_s7 RECORD; v_s8 RECORD; v_s9 RECORD; v_s10 RECORD;
    v_s11 RECORD; v_s12 RECORD; v_s13 RECORD; v_s14 RECORD;
    v_rec RECORD;
BEGIN
    IF to_regclass('public.users') IS NULL
       OR to_regclass('public.showtime') IS NULL
       OR to_regclass('public.seat') IS NULL THEN
        RAISE EXCEPTION 'Chưa có bảng users/showtime/seat. Hãy chạy script 01_ & 02_ của Module 1, 2, 3, 4 trước.';
    END IF;

    SELECT array_agg(id ORDER BY code) INTO v_users
    FROM (SELECT id, code FROM public.users WHERE deleted_at IS NULL AND is_active = TRUE ORDER BY code LIMIT 5) u;

    IF v_users IS NULL OR array_length(v_users, 1) < 3 THEN
        RAISE EXCEPTION 'Cần ít nhất 3 người dùng đang hoạt động trong public.users.';
    END IF;

    -- Lấy tối đa 3 suất chiếu hợp lệ theo EERD (có cinema_id, room_no)
    SELECT id, cinema_id, room_no, base_price, start_time INTO v_st1
    FROM public.showtime
    WHERE deleted_at IS NULL AND status::TEXT NOT IN ('cancelled', 'ended')
    ORDER BY start_time DESC LIMIT 1 OFFSET 0;

    SELECT id, cinema_id, room_no, base_price, start_time INTO v_st2
    FROM public.showtime
    WHERE deleted_at IS NULL AND status::TEXT NOT IN ('cancelled', 'ended')
    ORDER BY start_time DESC LIMIT 1 OFFSET 1;

    SELECT id, cinema_id, room_no, base_price, start_time INTO v_st3
    FROM public.showtime
    WHERE deleted_at IS NULL AND status::TEXT NOT IN ('cancelled', 'ended')
    ORDER BY start_time DESC LIMIT 1 OFFSET 2;

    IF v_st3.id IS NULL THEN
        RAISE EXCEPTION 'Cần ít nhất 3 suất chiếu chưa bị hủy hoặc kết thúc để nạp đơn vé mẫu.';
    END IF;

    -- Lấy 12 ghế đầu liên tiếp của phòng suất 1 (khớp thứ tự A1..A10, B1..B2 không hở 1 ghế)
    FOR v_rec IN
        SELECT s.cinema_id, s.room_no, s."row", s.col,
               (v_st1.base_price + COALESCE(t.surcharge, 0))::NUMERIC(12,2) AS seat_price
        FROM public.seat s
        JOIN public.type t ON t.id = s.type_id
        WHERE s.cinema_id = v_st1.cinema_id AND s.room_no = v_st1.room_no AND s.deleted_at IS NULL
        ORDER BY s."row" ASC, s.col ASC
        LIMIT 12
    LOOP
        IF v_s1 IS NULL THEN v_s1 := v_rec;
        ELSIF v_s2 IS NULL THEN v_s2 := v_rec;
        ELSIF v_s3 IS NULL THEN v_s3 := v_rec;
        ELSIF v_s4 IS NULL THEN v_s4 := v_rec;
        ELSIF v_s5 IS NULL THEN v_s5 := v_rec;
        ELSIF v_s6 IS NULL THEN v_s6 := v_rec;
        ELSIF v_s7 IS NULL THEN v_s7 := v_rec;
        ELSIF v_s8 IS NULL THEN v_s8 := v_rec;
        ELSIF v_s9 IS NULL THEN v_s9 := v_rec;
        ELSIF v_s10 IS NULL THEN v_s10 := v_rec;
        ELSIF v_s11 IS NULL THEN v_s11 := v_rec;
        ELSE v_s12 := v_rec;
        END IF;
    END LOOP;

    IF v_s12 IS NULL THEN
        RAISE EXCEPTION 'Phòng (% - phòng %) cần tối thiểu 12 ghế để nạp booking_detail mẫu.', v_st1.cinema_id, v_st1.room_no;
    END IF;

    -- Mỗi vé phải lấy ghế và giá từ đúng phòng của suất chiếu.
    SELECT s.cinema_id, s.room_no, s."row", s.col,
           (v_st2.base_price + COALESCE(t.surcharge, 0))::NUMERIC(12,2) AS seat_price
    INTO v_s13
    FROM public.seat s
    JOIN public.type t ON t.id = s.type_id
    WHERE s.cinema_id = v_st2.cinema_id AND s.room_no = v_st2.room_no AND s.deleted_at IS NULL
    ORDER BY s."row", s.col
    LIMIT 1;

    SELECT s.cinema_id, s.room_no, s."row", s.col,
           (v_st3.base_price + COALESCE(t.surcharge, 0))::NUMERIC(12,2) AS seat_price
    INTO v_s14
    FROM public.seat s
    JOIN public.type t ON t.id = s.type_id
    WHERE s.cinema_id = v_st3.cinema_id AND s.room_no = v_st3.room_no AND s.deleted_at IS NULL
    ORDER BY s."row", s.col
    LIMIT 1;

    IF v_s13 IS NULL OR v_s14 IS NULL THEN
        RAISE EXCEPTION 'Phòng của suất chiếu mẫu thứ hai và thứ ba phải có ghế còn hoạt động.';
    END IF;

    -- Các bảng chi tiết và thanh toán được xóa theo FK ON DELETE CASCADE.
    DELETE FROM public.booking WHERE id = ANY(v_bk_ids);

    -- Chèn 11 đơn BOOKING bao phủ mọi trạng thái (confirmed, pending, cancelled, expired, refunded)
    INSERT INTO public.booking (
        id, booking_code, booking_time, created_at, status,
        ticket_total, combo_total, discount_amount, final_amount,
        points_used, points_earned, expire_at, confirmed_at,
        user_id, showtime_id, promotion_id
    ) VALUES
    -- 1. Confirmed (Online MoMo + SUMMER2026 20%): 2 ghế + My Combo (89k)
    (v_bk_ids[1], 'BK2026000001', '2026-11-02 17:02:53+07', '2026-11-02 17:02:53+07', 'confirmed',
     v_s1.seat_price + v_s2.seat_price, 89000.00,
     ROUND((v_s1.seat_price + v_s2.seat_price + 89000.00) * 0.20, 2),
     (v_s1.seat_price + v_s2.seat_price + 89000.00) - ROUND((v_s1.seat_price + v_s2.seat_price + 89000.00) * 0.20, 2),
     0, FLOOR(((v_s1.seat_price + v_s2.seat_price + 89000.00) - ROUND((v_s1.seat_price + v_s2.seat_price + 89000.00) * 0.20, 2)) * 0.05 / 1000),
     NULL, '2026-11-02 17:04:00+07', v_users[1], v_st1.id, '52111111-1111-4111-8111-111111111101'),

    -- 2. Confirmed (Online VNPay): 2 ghế + Couple Combo (119k)
    (v_bk_ids[2], 'BK2026000002', '2026-11-02 17:15:00+07', '2026-11-02 17:15:00+07', 'confirmed',
     v_s3.seat_price + v_s4.seat_price, 119000.00, 0.00,
     v_s3.seat_price + v_s4.seat_price + 119000.00,
     0, FLOOR((v_s3.seat_price + v_s4.seat_price + 119000.00) * 0.05 / 1000),
     NULL, '2026-11-02 17:18:00+07', v_users[2], v_st1.id, NULL),

    -- 3. Confirmed (Online ZaloPay + NEWUSER50K): 2 ghế + Family Feast (199k)
    (v_bk_ids[3], 'BK2026000003', '2026-11-02 18:10:00+07', '2026-11-02 18:10:00+07', 'confirmed',
     v_s5.seat_price + v_s6.seat_price, 199000.00, 50000.00,
     GREATEST(0, v_s5.seat_price + v_s6.seat_price + 199000.00 - 50000.00),
     0, FLOOR(GREATEST(0, v_s5.seat_price + v_s6.seat_price + 199000.00 - 50000.00) * 0.05 / 1000),
     NULL, '2026-11-02 18:12:00+07', v_users[3], v_st1.id, '52211111-1111-4111-8111-111111111101'),

    -- 4. Confirmed (Online Credit Card + FREESOLO1 tặng 1 bắp 65k): 2 ghế + Bắp Caramel (65k)
    (v_bk_ids[4], 'BK2026000004', '2026-11-02 19:00:00+07', '2026-11-02 19:00:00+07', 'confirmed',
     v_s7.seat_price + v_s8.seat_price, 65000.00, 65000.00,
     v_s7.seat_price + v_s8.seat_price,
     0, FLOOR((v_s7.seat_price + v_s8.seat_price) * 0.05 / 1000),
     NULL, '2026-11-02 19:03:00+07', v_users[1], v_st1.id, '52311111-1111-4111-8111-111111111101'),

    -- 5. Confirmed (Offline Cash tại quầy #1): 1 ghế + Nước Ép (45k)
    (v_bk_ids[5], 'BK2026000005', '2026-11-05 10:00:00+07', '2026-11-05 10:00:00+07', 'confirmed',
     v_s9.seat_price, 45000.00, 0.00, v_s9.seat_price + 45000.00,
     0, FLOOR((v_s9.seat_price + 45000.00) * 0.05 / 1000),
     NULL, '2026-11-05 10:01:00+07', v_users[2], v_st1.id, NULL),

    -- 6. Confirmed (Offline Cash tại quầy #2): 1 ghế
    (v_bk_ids[6], 'BK2026000006', '2026-11-05 11:00:00+07', '2026-11-05 11:00:00+07', 'confirmed',
     v_s10.seat_price, 0.00, 0.00, v_s10.seat_price,
     0, FLOOR(v_s10.seat_price * 0.05 / 1000),
     NULL, '2026-11-05 11:01:00+07', v_users[3], v_st1.id, NULL),

    -- 7. Confirmed (Offline Cash tại quầy #3): 1 ghế (bên cạnh s10 -> A10/B1 hoặc liền kề)
    (v_bk_ids[7], 'BK2026000007', '2026-11-05 12:00:00+07', '2026-11-05 12:00:00+07', 'confirmed',
     v_s11.seat_price, 0.00, 0.00, v_s11.seat_price,
     0, FLOOR(v_s11.seat_price * 0.05 / 1000),
     NULL, '2026-11-05 12:01:00+07', v_users[1], v_st1.id, NULL),

    -- 8. Pending (đang giữ chỗ 15 phút - Online Banking pending): 1 ghế + Bắp Caramel (65k)
    (v_bk_ids[8], 'BK2026000008', now(), now(), 'pending',
     v_s12.seat_price, 65000.00, 0.00, v_s12.seat_price + 65000.00,
     0, FLOOR((v_s12.seat_price + 65000.00) * 0.05 / 1000),
     now() + INTERVAL '15 minutes', NULL, v_users[2], v_st1.id, NULL),

    -- 9. Refunded (Online MoMo refunded đúng bằng final_amount): 1 ghế ở st2
    (v_bk_ids[9], 'BK2026000009', '2026-11-02 19:30:00+07', '2026-11-02 19:30:00+07', 'refunded',
     v_s13.seat_price, 0.00, 0.00, v_s13.seat_price,
     0, 0, NULL, '2026-11-02 19:32:00+07', v_users[3], v_st2.id, NULL),

    -- 10. Confirmed (Offline Cash tại quầy #4): 1 ghế ở st3
    (v_bk_ids[10], 'BK2026000010', '2026-11-06 09:00:00+07', '2026-11-06 09:00:00+07', 'confirmed',
     v_s14.seat_price, 0.00, 0.00, v_s14.seat_price,
     0, FLOOR(v_s14.seat_price * 0.05 / 1000),
     NULL, '2026-11-06 09:02:00+07', v_users[2], v_st3.id, NULL),

    -- 11. Cancelled (Offline Cash thất bại / hủy tại quầy #5): 1 ghế cancelled
    (v_bk_ids[11], 'BK2026000011', '2026-11-01 08:00:00+07', '2026-11-01 08:00:00+07', 'cancelled',
     0.00, 0.00, 0.00, 0.00,
     0, 0, '2026-11-01 08:15:00+07', NULL, v_users[3], v_st1.id, NULL);

    -- Chèn 15 dòng BOOKING_DETAIL với PK tổ hợp (booking_id, ticket_no)
    INSERT INTO public.booking_detail (
        booking_id, ticket_no, price, status, qrcode, cinema_id, room_no, "row", col
    ) VALUES
    (v_bk_ids[1],  1, v_s1.seat_price,  'active',    'QR-BK2026000001-1', v_s1.cinema_id,  v_s1.room_no,  v_s1."row",  v_s1.col),
    (v_bk_ids[1],  2, v_s2.seat_price,  'active',    'QR-BK2026000001-2', v_s2.cinema_id,  v_s2.room_no,  v_s2."row",  v_s2.col),
    (v_bk_ids[2],  1, v_s3.seat_price,  'active',    'QR-BK2026000002-1', v_s3.cinema_id,  v_s3.room_no,  v_s3."row",  v_s3.col),
    (v_bk_ids[2],  2, v_s4.seat_price,  'active',    'QR-BK2026000002-2', v_s4.cinema_id,  v_s4.room_no,  v_s4."row",  v_s4.col),
    (v_bk_ids[3],  1, v_s5.seat_price,  'active',    'QR-BK2026000003-1', v_s5.cinema_id,  v_s5.room_no,  v_s5."row",  v_s5.col),
    (v_bk_ids[3],  2, v_s6.seat_price,  'active',    'QR-BK2026000003-2', v_s6.cinema_id,  v_s6.room_no,  v_s6."row",  v_s6.col),
    (v_bk_ids[4],  1, v_s7.seat_price,  'active',    'QR-BK2026000004-1', v_s7.cinema_id,  v_s7.room_no,  v_s7."row",  v_s7.col),
    (v_bk_ids[4],  2, v_s8.seat_price,  'active',    'QR-BK2026000004-2', v_s8.cinema_id,  v_s8.room_no,  v_s8."row",  v_s8.col),
    (v_bk_ids[5],  1, v_s9.seat_price,  'active',    'QR-BK2026000005-1', v_s9.cinema_id,  v_s9.room_no,  v_s9."row",  v_s9.col),
    (v_bk_ids[6],  1, v_s10.seat_price, 'used',      'QR-BK2026000006-1', v_s10.cinema_id, v_s10.room_no, v_s10."row", v_s10.col),
    (v_bk_ids[7],  1, v_s11.seat_price, 'active',    'QR-BK2026000007-1', v_s11.cinema_id, v_s11.room_no, v_s11."row", v_s11.col),
    (v_bk_ids[8],  1, v_s12.seat_price, 'active',    'QR-BK2026000008-1', v_s12.cinema_id, v_s12.room_no, v_s12."row", v_s12.col),
    (v_bk_ids[9],  1, v_s13.seat_price, 'cancelled', 'QR-BK2026000009-1', v_s13.cinema_id, v_s13.room_no, v_s13."row", v_s13.col),
    (v_bk_ids[10], 1, v_s14.seat_price, 'active',    'QR-BK2026000010-1', v_s14.cinema_id, v_s14.room_no, v_s14."row", v_s14.col),
    (v_bk_ids[11], 1, v_s3.seat_price, 'cancelled', 'QR-BK2026000011-1', v_s3.cinema_id, v_s3.room_no, v_s3."row", v_s3.col);

    -- Chèn 6 dòng BOOKING_COMBO (>= 5 dòng)
    INSERT INTO public.booking_combo (booking_id, combo_id, quantity, unit_price, subtotal) VALUES
    (v_bk_ids[1], '51111111-1111-4111-8111-111111111101', 1,  89000.00,  89000.00),
    (v_bk_ids[2], '51111111-1111-4111-8111-111111111102', 1, 119000.00, 119000.00),
    (v_bk_ids[3], '51111111-1111-4111-8111-111111111103', 1, 199000.00, 199000.00),
    (v_bk_ids[4], '51111111-1111-4111-8111-111111111104', 1,  65000.00,  65000.00),
    (v_bk_ids[5], '51111111-1111-4111-8111-111111111105', 1,  45000.00,  45000.00),
    (v_bk_ids[8], '51111111-1111-4111-8111-111111111104', 1,  65000.00,  65000.00);

    -- Chèn 11 dòng PAYMENT (6 ONLINE_PAYMENT + 5 OFFLINE_PAYMENT -> mỗi bảng >= 5 dòng)
    INSERT INTO public.payment (id, booking_id, amount, method, status, paid_at) VALUES
    (v_pm_ids[1],  v_bk_ids[1],  (SELECT final_amount FROM public.booking WHERE id = v_bk_ids[1]),  'momo',        'success',  '2026-11-02 17:04:00+07'),
    (v_pm_ids[2],  v_bk_ids[2],  (SELECT final_amount FROM public.booking WHERE id = v_bk_ids[2]),  'vnpay',       'success',  '2026-11-02 17:18:00+07'),
    (v_pm_ids[3],  v_bk_ids[3],  (SELECT final_amount FROM public.booking WHERE id = v_bk_ids[3]),  'zalopay',     'success',  '2026-11-02 18:12:00+07'),
    (v_pm_ids[4],  v_bk_ids[4],  (SELECT final_amount FROM public.booking WHERE id = v_bk_ids[4]),  'credit_card', 'success',  '2026-11-02 19:03:00+07'),
    (v_pm_ids[5],  v_bk_ids[5],  (SELECT final_amount FROM public.booking WHERE id = v_bk_ids[5]),  'cash',        'success',  '2026-11-05 10:01:00+07'),
    (v_pm_ids[6],  v_bk_ids[6],  (SELECT final_amount FROM public.booking WHERE id = v_bk_ids[6]),  'cash',        'success',  '2026-11-05 11:01:00+07'),
    (v_pm_ids[7],  v_bk_ids[7],  (SELECT final_amount FROM public.booking WHERE id = v_bk_ids[7]),  'cash',        'success',  '2026-11-05 12:01:00+07'),
    (v_pm_ids[8],  v_bk_ids[8],  (SELECT final_amount FROM public.booking WHERE id = v_bk_ids[8]),  'banking',     'pending',  NULL),
    (v_pm_ids[9],  v_bk_ids[9],  (SELECT final_amount FROM public.booking WHERE id = v_bk_ids[9]),  'momo',        'refunded', '2026-11-02 19:32:00+07'),
    (v_pm_ids[10], v_bk_ids[10], (SELECT final_amount FROM public.booking WHERE id = v_bk_ids[10]), 'cash',        'success',  '2026-11-06 09:02:00+07'),
    (v_pm_ids[11], v_bk_ids[11], 90000.00,                                                          'cash',        'failed',   NULL);

    INSERT INTO public.online_payment (payment_id, provider, transaction_id, gateway_response) VALUES
    (v_pm_ids[1], 'MOMO',    'MOMO_TXN_20261102_001',   '{"resultCode":0,"message":"Successful"}'),
    (v_pm_ids[2], 'VNPAY',   'VNPAY_TXN_20261102_002',  '{"vnp_ResponseCode":"00","vnp_Message":"Confirm Success"}'),
    (v_pm_ids[3], 'ZALOPAY', 'ZLP_TXN_20261102_003',    '{"returncode":1,"returnmessage":"Success"}'),
    (v_pm_ids[4], 'ONEPAY',  'VISA_TXN_20261102_004',   '{"authCode":"892311","status":"APPROVED"}'),
    (v_pm_ids[8], 'VIETQR',  'VQR_PENDING_2026_008',    '{"status":"Awaiting_OTP"}'),
    (v_pm_ids[9], 'MOMO',    'MOMO_REFUND_20261102_009','{"resultCode":0,"message":"Refunded"}');

    INSERT INTO public.offline_payment (payment_id, receipt_no) VALUES
    (v_pm_ids[5],  'POS-SVH-20261105-001'),
    (v_pm_ids[6],  'POS-SVH-20261105-002'),
    (v_pm_ids[7],  'POS-SVH-20261105-003'),
    (v_pm_ids[10], 'POS-SVH-20261106-004'),
    (v_pm_ids[11], 'POS-SVH-20261101-005-VOID');

    RAISE NOTICE '>>> Nạp dữ liệu mẫu 12 bảng Module 5 thành công (6 combos, 15 promotions, 11 bookings, 15 details, 6 combos-order, 11 payments).';
END $$;

COMMIT;

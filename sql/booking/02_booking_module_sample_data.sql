-- =============================================================================
-- BÀI TẬP LỚN 2 - HỆ CƠ SỞ DỮ LIỆU (HK261)
-- MODULE 5: BOOKING, COMBO & PAYMENT (THÀNH VIÊN 5)
-- FILE: 02_booking_module_sample_data.sql
-- YÊU CẦU: Mục 1.2 - Dữ liệu mẫu thực tế, có ý nghĩa (>= 5 dòng/bảng cho 6 bảng)
-- Dữ liệu thực tế Việt Nam: BHD Star Cineplex Lê Văn Việt, Beta Cinemas Ung Văn Khiêm,
-- CGV Vincom Center Thủ Đức, Nguyễn Văn Hải, Trần Thị Minh Anh, Lê Hoàng Quốc Bảo...
-- =============================================================================

SET client_encoding = 'UTF8';

BEGIN;

-- Bật cờ seeding nội bộ trong transaction để có thể reset dữ liệu mẫu khi chạy lại script
SET LOCAL app.seeding_mode = 'on';

-- =============================================================================
-- A. CHUẨN HÓA DỮ LIỆU THAM CHIẾU KHÓA NGOẠI (RẠP, NGƯỜI DÙNG, SUẤT CHIẾU THỰC TẾ)
-- (Giữ nguyên UUID của cgv-hcmut-plain.sql để đảm bảo toàn vẹn khóa ngoại)
-- =============================================================================

-- 1. Cập nhật tên rạp thực tế tại TP.HCM (nếu tồn tại từ dump)
UPDATE public.cinema
SET name = 'BHD Star Cineplex Lê Văn Việt',
    phone = '1900 2099',
    address = 'Tầng 4, Vincom Plaza Lê Văn Việt, 50 Lê Văn Việt',
    ward = 'Hiệp Phú',
    city = 'TP. Thủ Đức, TP.HCM',
    updated_at = now()
WHERE id = '17a8d0a2-ef0d-452d-a858-2a2f523fd866';

UPDATE public.cinema
SET name = 'Beta Cinemas Ung Văn Khiêm',
    phone = '028 3899 9988',
    address = '26 Ung Văn Khiêm, Phường 25',
    ward = 'Phường 25',
    city = 'Bình Thạnh, TP.HCM',
    updated_at = now()
WHERE id = '371c93f9-33de-426e-a788-d072ff7a85b2';

UPDATE public.cinema
SET name = 'CGV Vincom Center Thủ Đức',
    phone = '1900 6017',
    address = '216 Võ Văn Ngân, Bình Thọ',
    ward = 'Bình Thọ',
    city = 'TP. Thủ Đức, TP.HCM',
    updated_at = now()
WHERE id = 'e6405a51-efc7-424f-9b44-52a85dd72c8a';

-- 2. Cập nhật tên thật & ngày sinh cho người dùng từ dump + bổ sung 2 khách hàng mẫu
UPDATE public.users
SET name = 'Nguyễn Văn Hải',
    email = 'nguyenvanhai@gmail.com',
    phone = '0908123456',
    dob = '2000-05-15',
    province = 'TP.HCM',
    updated_at = now()
WHERE id = 'bb656c14-68e8-4803-a80e-b2ac4e8804a9';

UPDATE public.users
SET name = 'Trần Thị Minh Anh',
    email = 'minhanh.tran@gmail.com',
    phone = '0912456789',
    dob = '1999-09-20',
    province = 'TP.HCM',
    updated_at = now()
WHERE id = '93852855-f0a3-4a81-a1b1-d3af94e8e74f';

UPDATE public.users
SET name = 'Lê Hoàng Quốc Bảo',
    email = 'quocbao.le@gmail.com',
    phone = '0938765432',
    dob = '1997-11-08',
    province = 'Hà Nội',
    updated_at = now()
WHERE id = '6d6512bc-4edf-4e58-84de-1875da7e66fa';

INSERT INTO public.users (
    id, created_at, updated_at, name, code, email, phone, dob, province, password, salt, is_active, role
) VALUES
(
    '11111111-1111-4111-a111-111111111104',
    now(), now(),
    'Phạm Ngọc Thảo Vy', 'CGV000004', 'thaovy.pham@gmail.com', '0977234567',
    '2002-03-10', 'TP.HCM', '$2b$10$mockhashvalue1234567890', 'random_salt_value', true, 'customer'
),
(
    '11111111-1111-4111-a111-111111111105',
    now(), now(),
    'Đỗ Quang Huy', 'CGV000005', 'quanghuy.do@gmail.com', '0989345678',
    '2012-08-22', 'TP.HCM', '$2b$10$mockhashvalue1234567890', 'random_salt_value', true, 'customer'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.membership (
    id, created_at, updated_at, user_id, member_code, tier, cgv_points, total_points_earned, is_active
) VALUES
(
    '6ca8dcc2-a155-43fc-a6b4-40e037080aaf',
    now(), now(), 'bb656c14-68e8-4803-a80e-b2ac4e8804a9', 'MBR000001', 'standard', 500, 500, true
),
(
    '4734649a-8f96-4f39-8199-934b1f125562',
    now(), now(), '93852855-f0a3-4a81-a1b1-d3af94e8e74f', 'MBR000002', 'vip', 6200, 6200, true
),
(
    '6e5483f3-c89d-453f-9ad1-c1d12dcaba7f',
    now(), now(), '6d6512bc-4edf-4e58-84de-1875da7e66fa', 'MBR000003', 'vvip', 25000, 25000, true
),
(
    '22222222-2222-4222-a222-222222222204',
    now(), now(), '11111111-1111-4111-a111-111111111104', 'MBR000004', 'vip', 1200, 1200, true
),
(
    '22222222-2222-4222-a222-222222222205',
    now(), now(), '11111111-1111-4111-a111-111111111105', 'MBR000005', 'standard', 150, 150, true
)
ON CONFLICT (user_id) DO NOTHING;

-- 3. Chuẩn hóa suất chiếu thực tế (gồm suất đã chiếu để thống kê doanh thu & suất sắp chiếu ở tương lai)
UPDATE public.showtime
SET start_time = '2026-11-02 14:00:00+07', end_time = '2026-11-02 17:01:00+07', status = 'ended'
WHERE id = '40dce532-a6b9-455f-83d3-987cefe55d9a';

UPDATE public.showtime
SET start_time = '2026-11-02 15:30:00+07', end_time = '2026-11-02 18:31:00+07', status = 'ended'
WHERE id = 'dfc5161c-d539-418d-a4e6-0229adce3c2d';

UPDATE public.showtime
SET start_time = '2026-11-02 17:30:00+07', end_time = '2026-11-02 19:42:00+07', status = 'ended'
WHERE id = 'dbc92dbe-d49f-4d04-8e2e-41810f620082';

UPDATE public.showtime
SET start_time = '2026-11-05 18:00:00+07', end_time = '2026-11-05 20:12:00+07', status = 'ended'
WHERE id = '03a83c91-fc4e-4211-b989-4f363ebc884a';

-- 2 suất chiếu sắp mở bán trong tương lai (dùng cho luồng đặt vé mới & kiểm thử)
UPDATE public.showtime
SET start_time = now() + INTERVAL '5 days',
    end_time   = now() + INTERVAL '5 days 2 hours',
    status     = 'open',
    is_active  = true
WHERE id = '90359f2d-ff72-4a20-9118-c2601fa82aad';

UPDATE public.showtime
SET start_time = now() + INTERVAL '6 days',
    end_time   = now() + INTERVAL '6 days 2 hours',
    status     = 'open',
    is_active  = true
WHERE id = '0c3a2ed9-8f09-4440-a79b-1c647f2065b1';

-- Bổ sung 1 suất chiếu tương lai tại rạp Beta Cinemas Ung Văn Khiêm (Phim C16 Lật Mặt 7)
INSERT INTO public.showtime (
    id, created_at, updated_at, movie_id, room_id, start_time, end_time,
    language, subtitle_type, status, base_price, is_active
) VALUES (
    '55555555-5555-4555-a555-555555555501',
    now(), now(),
    'ebe7b411-f522-4e53-8c3a-4ecde0d118c4',
    'd973456e-35d3-4054-a5ba-79c2cdcb25c6',
    now() + INTERVAL '7 days',
    now() + INTERVAL '7 days 2 hours 12 minutes',
    'vi', 'subtitled', 'open', 95000.00, true
)
ON CONFLICT (id) DO UPDATE SET
    start_time = EXCLUDED.start_time,
    end_time   = EXCLUDED.end_time,
    status     = 'open',
    is_active  = true;


-- =============================================================================
-- B. DỌN SẠCH DỮ LIỆU MẪU CŨ CỦA PHÂN HỆ THÀNH VIÊN 5 TRƯỚC KHI NẠP LẠI
-- =============================================================================
DELETE FROM public.payment WHERE id IN (
    '0a29e492-2b63-4a0d-a149-13aa79b64454',
    '80b0db4e-139c-487c-bf75-77eaf5e1191c',
    'c9dceffc-2e02-4b1d-b9c8-7168c91fb707',
    'e1111111-1111-4111-a111-111111111111',
    'e2222222-2222-4222-a222-222222222222',
    'e3333333-3333-4333-a333-333333333333'
) OR booking_id IN (SELECT id FROM public.booking WHERE booking_code ~ '^(DEMO_|CONFLICT_|SWEET_ODD_|GAP_B02_|TEST_)');

DELETE FROM public.booking_combo WHERE id IN (
    'b493511c-bbf5-4939-8f25-9f578c23fd3f',
    '22cebe31-6cca-4c42-a830-72ce120eab78',
    '89d719a3-f802-4089-a49c-15b6758da930',
    'c1111111-1111-4111-a111-111111111111',
    'c2222222-2222-4222-a222-222222222222'
) OR booking_id IN (SELECT id FROM public.booking WHERE booking_code ~ '^(DEMO_|CONFLICT_|SWEET_ODD_|GAP_B02_|TEST_)');

DELETE FROM public.booking_detail WHERE id IN (
    'c2fba7e5-d996-4b97-ac74-bba36ea54647',
    '3719de09-5c19-4717-b476-12cf6e81fbc7',
    '7ecdccf1-dacd-464d-83fa-cd0af1db932a',
    'c3c5983d-a496-49c9-9aeb-98fb20e908c6',
    '618d4693-a8cb-486a-991c-8fac3612d00e',
    '4c646a8d-d908-437f-a210-9d6fd66d653d',
    'd1111111-1111-4111-a111-111111111111',
    'd2222222-2222-4222-a222-222222222222',
    'd3333333-3333-4333-a333-333333333333',
    'd4444444-4444-4444-a444-444444444444',
    'd5555555-5555-4555-a555-555555555555',
    'd6666666-6666-4666-a666-666666666666'
) OR booking_id IN (SELECT id FROM public.booking WHERE booking_code ~ '^(DEMO_|CONFLICT_|SWEET_ODD_|GAP_B02_|TEST_)');

DELETE FROM public.booking WHERE id IN (
    '8993f8f5-9255-471f-b9c5-d0daaf04fdf5',
    'ecf3ddb2-70d3-4405-b138-e902f9a3353c',
    '485403d8-6b5f-4719-9455-5fb87cb92f5c',
    'b1111111-1111-4111-a111-111111111111',
    'b2222222-2222-4222-a222-222222222222',
    'b3333333-3333-4333-a333-333333333333',
    'b4444444-4444-4444-a444-444444444444'
) OR booking_code ~ '^(DEMO_|CONFLICT_|SWEET_ODD_|GAP_B02_|TEST_)';


-- =============================================================================
-- 1. NẠP DỮ LIỆU BẢNG COMBO (5 DÒNG THỰC TẾ >= 5 DÒNG)
-- =============================================================================
INSERT INTO public.combo (
    id, created_at, updated_at, name, description, category, size,
    price, image_url, is_available, is_e_combo, display_order
) VALUES
(
    'cb4fb778-334e-4afe-bdf5-981b8a7f69da',
    '2026-10-01 08:00:00+07', '2026-10-01 08:00:00+07',
    'My Combo (Bắp + Nước)', '1 Bắp Ngọt Lớn 44oz + 1 Pepsi 32oz', 'combo', 'M',
    89000.00, 'https://example.com/my-combo.jpg', true, false, 1
),
(
    'cc5ef555-dd69-4657-977f-db9b1c244a47',
    '2026-10-01 08:00:00+07', '2026-10-01 08:00:00+07',
    'CGV Couple Combo', '1 Bắp Phô Mai/Caramel Lớn + 2 Pepsi 32oz', 'combo', 'L',
    119000.00, 'https://example.com/couple-combo.jpg', true, false, 2
),
(
    '56698f25-90b9-43b2-b50b-c4fb132db349',
    '2026-10-01 08:00:00+07', '2026-10-01 08:00:00+07',
    'Family Feast Combo', '2 Bắp Mix (Caramel + Phô Mai) + 4 Nước 32oz', 'combo', 'XL',
    199000.00, 'https://example.com/family-combo.jpg', true, false, 3
),
(
    '012943a4-7c3f-456f-b0f5-446ec2dc71b3',
    '2026-10-01 08:00:00+07', '2026-10-01 08:00:00+07',
    'BHD Star Deluxe Combo', '1 Bắp Lớn + 2 Nước 32oz + 1 Khoai Tây Lắc Phô Mai', 'combo', 'L',
    159000.00, 'https://example.com/deluxe-combo.jpg', true, true, 4
),
(
    'cb555555-5555-4555-a555-555555555555',
    '2026-10-01 08:00:00+07', '2026-10-01 08:00:00+07',
    'Bắp Caramel Lớn', '1 Bắp rang bơ vị Caramel size L', 'popcorn', 'L',
    65000.00, 'https://example.com/popcorn-caramel.jpg', true, true, 5
)
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    description = EXCLUDED.description,
    price = EXCLUDED.price,
    is_available = EXCLUDED.is_available;


-- =============================================================================
-- 2. NẠP DỮ LIỆU BẢNG PROMOTION (5 DÒNG >= 5 DÒNG)
-- =============================================================================
INSERT INTO public.promotion (
    id, created_at, updated_at, name, description, code, type, scope,
    discount_value, max_discount_amount, min_order_amount,
    start_date, end_date, usage_limit, used_count, per_user_limit, is_active
) VALUES
(
    'a3d45699-819d-43ce-945f-3b5c9a06d076',
    '2026-06-01 00:00:00+07', '2026-06-01 00:00:00+07',
    'Ưu đãi Thành viên BHD & CGV 20%', 'Giảm 20% tối đa 100.000đ cho đơn từ 100.000đ', 'SUMMER2024',
    'percentage', 'all', 20.00, 100000.00, 100000.00,
    '2024-06-01 00:00:00+07', '2027-12-31 23:59:59+07', 1000, 151, 5, true
),
(
    'b5e7c943-91b6-4f4a-9846-a92fef15a242',
    '2026-01-01 00:00:00+07', '2026-01-01 00:00:00+07',
    'Quà Thành Viên Mới 50K', 'Giảm trực tiếp 50.000đ cho đơn vé + combo từ 150.000đ', 'NEWUSER50K',
    'fixed_amount', 'all', 50000.00, NULL, 150000.00,
    '2026-01-01 00:00:00+07', '2027-12-31 23:59:59+07', 500, 12, 3, true
),
(
    'a1111111-1111-4111-a111-111111111111',
    '2026-10-01 00:00:00+07', '2026-10-01 00:00:00+07',
    'Thứ 4 Vui Vẻ Beta Ung Văn Khiêm 15%', 'Giảm 15% tối đa 60.000đ cho vé xem phim từ 120.000đ', 'BETA15PCT',
    'percentage', 'ticket_only', 15.00, 60000.00, 120000.00,
    '2026-10-01 00:00:00+07', '2027-06-30 23:59:59+07', 2000, 45, 5, true
),
(
    'a2222222-2222-4222-a222-222222222222',
    '2026-10-15 00:00:00+07', '2026-10-15 00:00:00+07',
    'Giảm 30K Combo Bắp Nước F&B', 'Giảm 30.000đ cho đơn hàng từ 180.000đ', 'COMBO30K',
    'fixed_amount', 'combo_only', 30000.00, NULL, 180000.00,
    '2026-10-15 00:00:00+07', '2027-12-31 23:59:59+07', 300, 8, 3, true
),
(
    'a3333333-3333-4333-a333-333333333333',
    '2025-01-01 00:00:00+07', '2025-01-01 00:00:00+07',
    'Khuyến mãi Tết 2025 (Đã hết hạn)', 'Mã dùng để kiểm thử trường hợp hết hạn', 'TET2025EXP',
    'fixed_amount', 'all', 40000.00, NULL, 100000.00,
    '2025-01-01 00:00:00+07', '2025-02-15 23:59:59+07', 100, 100, 1, false
)
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    description = EXCLUDED.description,
    code = EXCLUDED.code,
    max_discount_amount = EXCLUDED.max_discount_amount,
    min_order_amount = EXCLUDED.min_order_amount,
    start_date = EXCLUDED.start_date,
    end_date = EXCLUDED.end_date,
    per_user_limit = EXCLUDED.per_user_limit,
    is_active = EXCLUDED.is_active;


-- =============================================================================
-- 3. NẠP DỮ LIỆU BẢNG BOOKING (7 ĐƠN ĐẶT VÉ ĐỦ MỌI TRẠNG THÁI)
-- Công thức nhất quán với Trigger 2.2.2:
--   final_amount  = GREATEST(0, ticket_total + combo_total - discount_amount - points_used * 1000)
--   points_earned = FLOOR(final_amount * 0.05 / 1000)
-- =============================================================================
INSERT INTO public.booking (
    id, created_at, updated_at, booking_code, user_id, showtime_id,
    ticket_total, combo_total, discount_amount, final_amount,
    promotion_id, status, expired_at, confirmed_at, points_earned, points_used
) VALUES
-- Đơn 1 (BHD Lê Văn Việt - Phòng 1): Nguyễn Văn Hải, 2 vé A01,A02 (180k) + My Combo (89k), SUMMER2024 (-53.8k) -> 215.2k
(
    '8993f8f5-9255-471f-b9c5-d0daaf04fdf5',
    '2026-11-02 17:02:53.984+07', '2026-11-02 17:02:53.984+07',
    'CGV2026000001',
    'bb656c14-68e8-4803-a80e-b2ac4e8804a9', '40dce532-a6b9-455f-83d3-987cefe55d9a',
    180000.00, 89000.00, 53800.00, 215200.00,
    'a3d45699-819d-43ce-945f-3b5c9a06d076', 'confirmed',
    NULL, '2026-11-02 17:02:53.984+07', 10, 0
),
-- Đơn 2 (BHD Lê Văn Việt - Phòng 2): Trần Thị Minh Anh, 2 vé A03,A04 (180k) + Couple Combo (119k) -> 299k
(
    'ecf3ddb2-70d3-4405-b138-e902f9a3353c',
    '2026-11-02 17:05:10.000+07', '2026-11-02 17:05:10.000+07',
    'CGV2026000002',
    '93852855-f0a3-4a81-a1b1-d3af94e8e74f', 'dfc5161c-d539-418d-a4e6-0229adce3c2d',
    180000.00, 119000.00, 0.00, 299000.00,
    NULL, 'confirmed',
    NULL, '2026-11-02 17:05:10.000+07', 14, 0
),
-- Đơn 3 (BHD Lê Văn Việt - Phòng 1): Lê Hoàng Quốc Bảo, 2 vé A05,A06 (180k) + Family Feast (199k) -> 379k
(
    '485403d8-6b5f-4719-9455-5fb87cb92f5c',
    '2026-11-02 17:12:30.000+07', '2026-11-02 17:12:30.000+07',
    'CGV2026000003',
    '6d6512bc-4edf-4e58-84de-1875da7e66fa', 'dbc92dbe-d49f-4d04-8e2e-41810f620082',
    180000.00, 199000.00, 0.00, 379000.00,
    NULL, 'confirmed',
    NULL, '2026-11-02 17:12:30.000+07', 18, 0
),
-- Đơn 4 (BHD Lê Văn Việt - Phòng 2): Nguyễn Văn Hải, 2 vé VIP D01,D02 (220k) + Deluxe Combo (159k), NEWUSER50K (-50k) -> 329k
(
    'b1111111-1111-4111-a111-111111111111',
    '2026-11-05 10:30:00+07', '2026-11-05 10:35:00+07',
    'CGV2026000004',
    'bb656c14-68e8-4803-a80e-b2ac4e8804a9', '03a83c91-fc4e-4211-b989-4f363ebc884a',
    220000.00, 159000.00, 50000.00, 329000.00,
    'b5e7c943-91b6-4f4a-9846-a92fef15a242', 'confirmed',
    NULL, '2026-11-05 10:35:00+07', 16, 0
),
-- Đơn 5 (Suất tương lai Doraemon - Phòng 1): Trần Thị Minh Anh, 1 vé B01 (90k) + Bắp Caramel (65k) = 155k (pending)
(
    'b2222222-2222-4222-a222-222222222222',
    now(), now(),
    'CGV2026000005',
    '93852855-f0a3-4a81-a1b1-d3af94e8e74f', '90359f2d-ff72-4a20-9118-c2601fa82aad',
    90000.00, 65000.00, 0.00, 155000.00,
    NULL, 'pending',
    now() + INTERVAL '15 minutes', NULL, 7, 0
),
-- Đơn 6 (Đã hủy): Lê Hoàng Quốc Bảo, vé A01 đã hủy
(
    'b3333333-3333-4333-a333-333333333333',
    '2026-11-01 08:00:00+07', '2026-11-01 08:20:00+07',
    'CGV2026000006',
    '6d6512bc-4edf-4e58-84de-1875da7e66fa', '40dce532-a6b9-455f-83d3-987cefe55d9a',
    0.00, 0.00, 0.00, 0.00,
    NULL, 'cancelled',
    '2026-11-01 08:15:00+07', NULL, 0, 0
),
-- Đơn 7 (Beta Ung Văn Khiêm - Đã hoàn tiền): Phạm Ngọc Thảo Vy, 2 vé VIP D01,D02 (230k)
(
    'b4444444-4444-4444-a444-444444444444',
    '2026-11-02 19:00:00+07', '2026-11-02 19:30:00+07',
    'BETA2026000007',
    '11111111-1111-4111-a111-111111111104', '55555555-5555-4555-a555-555555555501',
    230000.00, 0.00, 0.00, 230000.00,
    NULL, 'refunded',
    NULL, '2026-11-02 19:05:00+07', 0, 0
);


-- =============================================================================
-- 4. NẠP DỮ LIỆU BẢNG BOOKING_DETAIL (12 VÉ CHI TIẾT KHỚP ĐÚNG PHÒNG & GIÁ)
-- =============================================================================
INSERT INTO public.booking_detail (
    id, created_at, updated_at, booking_id, seat_id,
    seat_label, seat_type, price, status, qr_code
) VALUES
-- Đơn 1 (Phòng 1): A01, A02 (Ghế thường: 90,000đ)
(
    'c2fba7e5-d996-4b97-ac74-bba36ea54647',
    '2026-11-02 17:02:53.984+07', '2026-11-02 17:02:53.984+07',
    '8993f8f5-9255-471f-b9c5-d0daaf04fdf5',
    'ef1a3285-bf57-406a-a188-4d86e81afe5a', 'A01', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000001-A01'
),
(
    '3719de09-5c19-4717-b476-12cf6e81fbc7',
    '2026-11-02 17:02:53.984+07', '2026-11-02 17:02:53.984+07',
    '8993f8f5-9255-471f-b9c5-d0daaf04fdf5',
    '9e5a1fa8-265b-4c06-99a8-cc6dbd221059', 'A02', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000001-A02'
),
-- Đơn 2 (Phòng 2): A03, A04 (Ghế thường: 90,000đ)
(
    '7ecdccf1-dacd-464d-83fa-cd0af1db932a',
    '2026-11-02 17:05:10.000+07', '2026-11-02 17:05:10.000+07',
    'ecf3ddb2-70d3-4405-b138-e902f9a3353c',
    '63b41e1e-4b68-477f-a398-c6aef954fc47', 'A03', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000002-A03'
),
(
    'c3c5983d-a496-49c9-9aeb-98fb20e908c6',
    '2026-11-02 17:05:10.000+07', '2026-11-02 17:05:10.000+07',
    'ecf3ddb2-70d3-4405-b138-e902f9a3353c',
    'ac306134-15da-46f2-85a2-bd4c83d6d9b7', 'A04', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000002-A04'
),
-- Đơn 3 (Phòng 1): A05, A06 (Ghế thường: 90,000đ)
(
    '618d4693-a8cb-486a-991c-8fac3612d00e',
    '2026-11-02 17:12:30.000+07', '2026-11-02 17:12:30.000+07',
    '485403d8-6b5f-4719-9455-5fb87cb92f5c',
    'd9111a3c-8b5b-466c-a63c-2c317cdd09cd', 'A05', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000003-A05'
),
(
    '4c646a8d-d908-437f-a210-9d6fd66d653d',
    '2026-11-02 17:12:30.000+07', '2026-11-02 17:12:30.000+07',
    '485403d8-6b5f-4719-9455-5fb87cb92f5c',
    'f9b993eb-7b07-43a4-bf3f-f8c4358db93f', 'A06', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000003-A06'
),
-- Đơn 4 (Phòng 2): D01, D02 (Ghế VIP: 90,000 + 20,000 = 110,000đ)
(
    'd1111111-1111-4111-a111-111111111111',
    '2026-11-05 10:30:00+07', '2026-11-05 10:30:00+07',
    'b1111111-1111-4111-a111-111111111111',
    'b1c94372-26a1-4322-af12-a9dc102d3b63', 'D01', 'Ghế VIP', 110000.00, 'active', 'QR-CGV2026000004-D01'
),
(
    'd2222222-2222-4222-a222-222222222222',
    '2026-11-05 10:30:00+07', '2026-11-05 10:30:00+07',
    'b1111111-1111-4111-a111-111111111111',
    'cbdd32ca-2552-4658-8838-53190b76989f', 'D02', 'Ghế VIP', 110000.00, 'active', 'QR-CGV2026000004-D02'
),
-- Đơn 5 (Phòng 1 - Suất tương lai): B01 (Ghế thường: 90,000đ)
(
    'd3333333-3333-4333-a333-333333333333',
    now(), now(),
    'b2222222-2222-4222-a222-222222222222',
    'b3879450-b3fa-490a-9e5b-2efdd45ef1ad', 'B01', 'Ghế thường', 90000.00, 'active', 'QR-CGV2026000005-B01'
),
-- Đơn 6 (Đã hủy): A01 trạng thái cancelled
(
    'd4444444-4444-4444-a444-444444444444',
    '2026-11-01 08:00:00+07', '2026-11-01 08:20:00+07',
    'b3333333-3333-4333-a333-333333333333',
    'ef1a3285-bf57-406a-a188-4d86e81afe5a', 'A01', 'Ghế thường', 90000.00, 'cancelled', 'QR-CGV2026000006-A01'
),
-- Đơn 7 (Beta Ung Văn Khiêm - Phòng d973456e): D01, D02 VIP (95k + 20k = 115,000đ/ghế)
(
    'd5555555-5555-4555-a555-555555555555',
    '2026-11-02 19:00:00+07', '2026-11-02 19:30:00+07',
    'b4444444-4444-4444-a444-444444444444',
    'f09c2497-9629-4d0f-856e-0e70d4e2ad0d', 'D01', 'Ghế VIP', 115000.00, 'cancelled', 'QR-BETA2026000007-D01'
),
(
    'd6666666-6666-4666-a666-666666666666',
    '2026-11-02 19:00:00+07', '2026-11-02 19:30:00+07',
    'b4444444-4444-4444-a444-444444444444',
    'aaefdc33-2930-45ac-be6d-8db49dbef8a0', 'D02', 'Ghế VIP', 115000.00, 'cancelled', 'QR-BETA2026000007-D02'
);


-- =============================================================================
-- 5. NẠP DỮ LIỆU BẢNG BOOKING_COMBO (5 DÒNG >= 5 DÒNG)
-- =============================================================================
INSERT INTO public.booking_combo (
    id, created_at, updated_at, booking_id, combo_id,
    quantity, unit_price, subtotal
) VALUES
(
    'b493511c-bbf5-4939-8f25-9f578c23fd3f',
    '2026-11-02 17:02:53.984+07', '2026-11-02 17:02:53.984+07',
    '8993f8f5-9255-471f-b9c5-d0daaf04fdf5',
    'cb4fb778-334e-4afe-bdf5-981b8a7f69da', 1, 89000.00, 89000.00
),
(
    '22cebe31-6cca-4c42-a830-72ce120eab78',
    '2026-11-02 17:05:10.000+07', '2026-11-02 17:05:10.000+07',
    'ecf3ddb2-70d3-4405-b138-e902f9a3353c',
    'cc5ef555-dd69-4657-977f-db9b1c244a47', 1, 119000.00, 119000.00
),
(
    '89d719a3-f802-4089-a49c-15b6758da930',
    '2026-11-02 17:12:30.000+07', '2026-11-02 17:12:30.000+07',
    '485403d8-6b5f-4719-9455-5fb87cb92f5c',
    '56698f25-90b9-43b2-b50b-c4fb132db349', 1, 199000.00, 199000.00
),
(
    'c1111111-1111-4111-a111-111111111111',
    '2026-11-05 10:30:00+07', '2026-11-05 10:30:00+07',
    'b1111111-1111-4111-a111-111111111111',
    '012943a4-7c3f-456f-b0f5-446ec2dc71b3', 1, 159000.00, 159000.00
),
(
    'c2222222-2222-4222-a222-222222222222',
    now(), now(),
    'b2222222-2222-4222-a222-222222222222',
    'cb555555-5555-4555-a555-555555555555', 1, 65000.00, 65000.00
);


-- =============================================================================
-- 6. NẠP DỮ LIỆU BẢNG PAYMENT (6 DÒNG GIAO DỊCH >= 5 DÒNG)
-- =============================================================================
INSERT INTO public.payment (
    id, created_at, updated_at, booking_id, method,
    amount, status, transaction_id, gateway_response, paid_at
) VALUES
(
    '0a29e492-2b63-4a0d-a149-13aa79b64454',
    '2026-11-02 17:02:53.984+07', '2026-11-02 17:02:53.984+07',
    '8993f8f5-9255-471f-b9c5-d0daaf04fdf5',
    'momo', 215200.00, 'success',
    'MOMO_TXN_20261102_001', '{"partnerCode":"MOMO","resultCode":0,"message":"Successful"}', '2026-11-02 17:02:53.984+07'
),
(
    '80b0db4e-139c-487c-bf75-77eaf5e1191c',
    '2026-11-02 17:05:10.000+07', '2026-11-02 17:05:10.000+07',
    'ecf3ddb2-70d3-4405-b138-e902f9a3353c',
    'vnpay', 299000.00, 'success',
    'VNPAY_TXN_20261102_002', '{"vnp_ResponseCode":"00","vnp_Message":"Confirm Success"}', '2026-11-02 17:05:10.000+07'
),
(
    'c9dceffc-2e02-4b1d-b9c8-7168c91fb707',
    '2026-11-02 17:12:30.000+07', '2026-11-02 17:12:30.000+07',
    '485403d8-6b5f-4719-9455-5fb87cb92f5c',
    'zalopay', 379000.00, 'success',
    'ZP_TXN_20261102_003', '{"returncode":1,"returnmessage":"Giao dich thanh cong"}', '2026-11-02 17:12:30.000+07'
),
(
    'e1111111-1111-4111-a111-111111111111',
    '2026-11-05 10:35:00+07', '2026-11-05 10:35:00+07',
    'b1111111-1111-4111-a111-111111111111',
    'credit_card', 329000.00, 'success',
    'VCB_VISA_20261105_004', '{"authCode":"892311","status":"APPROVED"}', '2026-11-05 10:35:00+07'
),
(
    'e2222222-2222-4222-a222-222222222222',
    now(), now(),
    'b2222222-2222-4222-a222-222222222222',
    'banking', 155000.00, 'pending',
    'VNPAY_PENDING_005', '{"status":"Awaiting_Customer_OTP"}', NULL
),
(
    'e3333333-3333-4333-a333-333333333333',
    '2026-11-02 19:05:00+07', '2026-11-02 19:30:00+07',
    'b4444444-4444-4444-a444-444444444444',
    'momo', 230000.00, 'refunded',
    'MOMO_REFUND_20261102_007', '{"resultCode":0,"message":"Refunded by customer request"}', '2026-11-02 19:05:00+07'
);

COMMIT;

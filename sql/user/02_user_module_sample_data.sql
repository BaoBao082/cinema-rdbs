-- =============================================================================
-- BTL2 - DATABASE SYSTEMS
-- MODULE 1: USERS & MEMBERSHIP (MODULE MẪU)
-- FILE: 02_user_module_sample_data.sql
-- YÊU CẦU: Mục 1.2 (Tạo ít nhất 5 dòng dữ liệu mẫu có ý nghĩa cho mỗi bảng)
-- =============================================================================

-- 1. Insert dữ liệu mẫu cho USERS (khách hàng, nhân viên và quản trị viên với thông tin thực tế)
INSERT INTO "users" ("id", "code", "name", "email", "phone", "dob", "province", "password", "salt", "role", "is_active")
VALUES
    ('d3898472-1438-4ab2-abb4-3e18d2e50c43', 'USR001', 'Nguyễn Văn An', 'nguyenvanan@gmail.com', '0912345678', '1995-05-15', 'Hồ Chí Minh', 'hash_pw_1', 'salt1', 'customer', true),
    ('5659de6b-2141-456f-b04d-cf99b7195927', 'USR002', 'Trần Thị Bình', 'tranbinh98@yahoo.com', '0987654321', '1998-10-20', 'Hà Nội', 'hash_pw_2', 'salt2', 'customer', true),
    ('e77285e8-dc07-4667-a3d8-2b832e7b757d', 'USR003', 'Lê Hoàng Cường', 'cuong.le@outlook.com', '0903112233', '2001-02-08', 'Đà Nẵng', 'hash_pw_3', 'salt3', 'customer', true),
    ('b19aa084-b81c-4a52-b98d-4a77170ba2a3', 'USR004', 'Phạm Minh Đức', 'ducpham_cgv@gmail.com', '0934556677', '1992-12-30', 'Hồ Chí Minh', 'hash_pw_4', 'salt4', 'staff', true),
    ('696845eb-cd86-4a5b-95f0-ecb63ec39e79', 'USR005', 'Võ Thảo Hạnh', 'thaohanh_vo@gmail.com', '0945998877', '2004-07-25', 'Cần Thơ', 'hash_pw_5', 'salt5', 'customer', true),
    ('e7f56bc8-e704-4097-ba21-03be509ac5b8', 'USR006', 'Hoàng Gia Khánh', 'khanh.hoang@cgv.vn', '0918223344', '1996-04-12', 'Hồ Chí Minh', 'hash_pw_6', 'salt6', 'staff', true),
    ('27a5534c-9bdd-4787-9bfa-d8bf0f4657d8', 'USR007', 'Trương Quốc Tuấn', 'admin.tuan@cgv.vn', '0909888999', '1990-01-18', 'Hồ Chí Minh', 'hash_pw_7', 'salt7', 'admin', true)
ON CONFLICT ("id") DO NOTHING;

-- 2. Insert dữ liệu mẫu cho MEMBERSHIP (5 thẻ hội viên tương ứng)
INSERT INTO "membership" ("id", "user_id", "member_code", "tier", "cgv_points", "total_points_earned", "tier_expiry_date", "is_active")
VALUES
    ('e160df42-0761-43ec-b95f-5aa88c4fa33d', 'd3898472-1438-4ab2-abb4-3e18d2e50c43', 'CGV-MB-001', 'standard', 120, 120, '2027-12-31', true),
    ('c8392c8d-d46c-45ca-99be-fb7abaa18437', '5659de6b-2141-456f-b04d-cf99b7195927', 'CGV-MB-002', 'vip', 850, 1450, '2027-12-31', true),
    ('bf4027e7-3d3a-476b-831c-5a9fcb003682', 'e77285e8-dc07-4667-a3d8-2b832e7b757d', 'CGV-MB-003', 'vvip', 2400, 3600, '2027-12-31', true),
    ('94cd2f44-ce6f-4b75-aeea-ee764f8ea02e', 'b19aa084-b81c-4a52-b98d-4a77170ba2a3', 'CGV-MB-004', 'standard', 0, 0, '2027-12-31', true),
    ('ca35cb21-2566-4313-a75c-bae80c719a61', '696845eb-cd86-4a5b-95f0-ecb63ec39e79', 'CGV-MB-005', 'standard', 50, 50, '2027-12-31', true)
ON CONFLICT ("id") DO NOTHING;

import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsNumber,
  IsOptional,
  IsString,
} from 'class-validator';

const EERD_ROOM_TYPES = ['standard', 'imax', '4dx'] as const;

const toOptionalBoolean = ({ value }: { value: unknown }) => {
  if (value === undefined || value === null || value === '') return undefined;
  if (value === true || value === 'true') return true;
  if (value === false || value === 'false') return false;
  return value;
};

const toOptionalNumber = ({ value }: { value: unknown }) => {
  if (value === undefined || value === null || value === '') return undefined;
  return Number(value);
};

const toOptionalLowerString = ({ value }: { value: unknown }) => {
  if (value === undefined || value === null) return undefined;
  if (typeof value === 'string') {
    const trimmed = value.trim().toLowerCase();
    return trimmed === '' ? undefined : trimmed;
  }
  return value;
};

// Mục 2.1.1: DTO cho sp_insert_cinema (13 input + 1 INOUT UUID)
export class CreateCinemaProcedureDto {
  @ApiProperty({ example: 'CGV Lý Thường Kiệt' })
  @IsString()
  name: string;

  @ApiProperty({ example: '1900 1530' })
  @IsString()
  phone: string;

  @ApiProperty({ example: '268 Lý Thường Kiệt, Phường Diên Hồng, TP.HCM' })
  @IsString()
  address: string;

  @ApiPropertyOptional({ example: 'Phường Diên Hồng' })
  @IsOptional()
  @IsString()
  ward?: string;

  @ApiPropertyOptional({ example: 'TP.HCM' })
  @IsOptional()
  @IsString()
  city?: string;

  @ApiPropertyOptional({ example: '02838647256' })
  @IsOptional()
  @IsString()
  fax?: string;

  @ApiPropertyOptional({ example: '19006017' })
  @IsOptional()
  @IsString()
  hotline?: string;

  @ApiPropertyOptional({
    type: [String],
    example: ['https://cdn.cgv.vn/cinemas/ly-thuong-kiet.jpg'],
  })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  image_urls?: string[];

  @ApiPropertyOptional({ example: 'Cụm rạp tiêu chuẩn quốc tế' })
  @IsOptional()
  @IsString()
  description?: string;

  @ApiPropertyOptional({ example: 10.7721 })
  @IsOptional()
  @Transform(toOptionalNumber)
  @IsNumber()
  lat?: number;

  @ApiPropertyOptional({ example: 106.6579 })
  @IsOptional()
  @Transform(toOptionalNumber)
  @IsNumber()
  long?: number;

  @ApiPropertyOptional({ example: 'https://maps.google.com/?q=10.7721,106.6579' })
  @IsOptional()
  @IsString()
  link_ggmap?: string;

  @ApiPropertyOptional({ example: true, default: true })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  is_active?: boolean;
}

// Mục 2.1.2: DTO cho sp_update_cinema (Partial Update)
export class UpdateCinemaProcedureDto {
  @ApiPropertyOptional({ example: 'CGV Lý Thường Kiệt (Updated)' })
  @IsOptional()
  @IsString()
  name?: string;

  @ApiPropertyOptional({ example: '028 3864 7256' })
  @IsOptional()
  @IsString()
  phone?: string;

  @ApiPropertyOptional({ example: '268 Lý Thường Kiệt, Phường Diên Hồng, TP.HCM' })
  @IsOptional()
  @IsString()
  address?: string;

  @ApiPropertyOptional({ example: 'Phường Diên Hồng' })
  @IsOptional()
  @IsString()
  ward?: string;

  @ApiPropertyOptional({ example: 'TP.HCM' })
  @IsOptional()
  @IsString()
  city?: string;

  @ApiPropertyOptional({ example: '02838647256' })
  @IsOptional()
  @IsString()
  fax?: string;

  @ApiPropertyOptional({ example: '19006017' })
  @IsOptional()
  @IsString()
  hotline?: string;

  @ApiPropertyOptional({
    type: [String],
    example: ['https://cdn.cgv.vn/cinemas/ly-thuong-kiet-new.jpg'],
  })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  image_urls?: string[];

  @ApiPropertyOptional({ example: 'Đã cập nhật mô tả cụm rạp' })
  @IsOptional()
  @IsString()
  description?: string;

  @ApiPropertyOptional({ example: 10.7721 })
  @IsOptional()
  @Transform(toOptionalNumber)
  @IsNumber()
  lat?: number;

  @ApiPropertyOptional({ example: 106.6579 })
  @IsOptional()
  @Transform(toOptionalNumber)
  @IsNumber()
  long?: number;

  @ApiPropertyOptional({ example: 'https://maps.google.com/?q=10.7721,106.6579' })
  @IsOptional()
  @IsString()
  link_ggmap?: string;

  @ApiPropertyOptional({ example: false })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  is_active?: boolean;
}

// Mục 2.1.3: Query cho sp_delete_cinema
export class DeleteCinemaQueryDto {
  @ApiPropertyOptional({
    description: 'true = xóa cứng, false = xóa mềm (soft delete)',
    example: true,
    default: true,
  })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  hard_delete?: boolean;
}

// Mục 2.3.1: Query cho sp_search_cinema_rooms (REFCURSOR)
export class SearchCinemaRoomsQueryDto {
  @ApiPropertyOptional({ example: 'TP.HCM' })
  @IsOptional()
  @IsString()
  city?: string;

  @ApiPropertyOptional({ example: 'Phường Thạnh Mỹ Tây' })
  @IsOptional()
  @IsString()
  ward?: string;

  @ApiPropertyOptional({
    description: 'Đúng 3 loại phòng theo EERD: standard, imax, 4dx',
    enum: EERD_ROOM_TYPES,
    example: 'imax',
  })
  @IsOptional()
  @Transform(toOptionalLowerString)
  @IsIn(EERD_ROOM_TYPES, {
    message: 'room_type phải thuộc đúng 3 loại EERD: standard, imax, 4dx',
  })
  room_type?: string;

  @ApiPropertyOptional({ example: true })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  is_active?: boolean;

  @ApiPropertyOptional({ example: 'Landmark' })
  @IsOptional()
  @IsString()
  search?: string;

  @ApiPropertyOptional({
    enum: ['cinema_name', 'room_name', 'total_seats'],
    default: 'cinema_name',
  })
  @IsOptional()
  @IsIn(['cinema_name', 'room_name', 'total_seats'])
  sort_by?: string;

  @ApiPropertyOptional({ enum: ['ASC', 'DESC'], default: 'ASC' })
  @IsOptional()
  @IsIn(['ASC', 'DESC', 'asc', 'desc'])
  sort_dir?: string;
}

// Mục 2.3.2: Query cho sp_report_cinema_capacity (REFCURSOR)
export class ReportCinemaCapacityQueryDto {
  @ApiPropertyOptional({ example: 'TP.HCM' })
  @IsOptional()
  @IsString()
  city?: string;

  @ApiPropertyOptional({
    description: 'Đúng 3 loại phòng theo EERD: standard, imax, 4dx',
    enum: EERD_ROOM_TYPES,
  })
  @IsOptional()
  @Transform(toOptionalLowerString)
  @IsIn(EERD_ROOM_TYPES, {
    message: 'room_type phải thuộc đúng 3 loại EERD: standard, imax, 4dx',
  })
  room_type?: string;

  @ApiPropertyOptional({ example: 400, default: 0 })
  @IsOptional()
  @Transform(toOptionalNumber)
  @IsInt()
  min_seats?: number;
}

// Mục 2.4.1: Query cho fn_calc_room_max_revenue
export class CalcRoomMaxRevenueQueryDto {
  @ApiProperty({ example: 90000, description: 'Giá vé cơ bản (VNĐ)' })
  @Type(() => Number)
  @IsNumber()
  base_price: number;
}
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  IsBoolean,
  IsIn,
  IsInt,
  IsNumber,
  IsOptional,
  IsString,
  Max,
  Min,
} from 'class-validator';

const toOptionalBoolean = ({ value }: { value: unknown }) => {
  if (value === undefined || value === null || value === '') return undefined;
  if (value === true || value === 'true') return true;
  if (value === false || value === 'false') return false;
  return value;
};

// Mục 2.1.1: DTO cho sp_insert_cinema
export class CreateCinemaProcedureDto {
  @ApiProperty({ example: 'CGV Lý Thường Kiệt' })
  @IsString()
  name: string;

  @ApiProperty({ example: '268' })
  @IsString()
  house_number: string;

  @ApiProperty({ example: 'Lý Thường Kiệt' })
  @IsString()
  street: string;

  @ApiProperty({ example: 'Phường Diên Hồng' })
  @IsString()
  district: string;

  @ApiProperty({ example: 'TP.HCM' })
  @IsString()
  city: string;

  @ApiProperty({ example: '19001530' })
  @IsString()
  phone: string;

  @ApiPropertyOptional({ example: 'Cụm rạp tiêu chuẩn quốc tế' })
  @IsOptional()
  @IsString()
  description?: string;

  @ApiPropertyOptional({ example: 10.7721 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(-90)
  @Max(90)
  lat?: number;

  @ApiPropertyOptional({ example: 106.6579 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(-180)
  @Max(180)
  long?: number;

  @ApiPropertyOptional({ example: true, default: true })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  is_active?: boolean;

  @ApiPropertyOptional({ example: 'https://maps.google.com/?q=10.7721,106.6579' })
  @IsOptional()
  @IsString()
  link_ggmap?: string;
}

// Mục 2.1.2: DTO cho sp_update_cinema (Partial Update)
export class UpdateCinemaProcedureDto {
  @ApiPropertyOptional({ example: 'CGV Lý Thường Kiệt (Updated)' })
  @IsOptional()
  @IsString()
  name?: string;

  @ApiPropertyOptional({ example: '268' })
  @IsOptional()
  @IsString()
  house_number?: string;

  @ApiPropertyOptional({ example: 'Lý Thường Kiệt' })
  @IsOptional()
  @IsString()
  street?: string;

  @ApiPropertyOptional({ example: 'Phường Diên Hồng' })
  @IsOptional()
  @IsString()
  district?: string;

  @ApiPropertyOptional({ example: 'TP.HCM' })
  @IsOptional()
  @IsString()
  city?: string;

  @ApiPropertyOptional({ example: '02838647256' })
  @IsOptional()
  @IsString()
  phone?: string;

  @ApiPropertyOptional({ example: 'Đã cập nhật mô tả cụm rạp' })
  @IsOptional()
  @IsString()
  description?: string;

  @ApiPropertyOptional({ example: 10.7721 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(-90)
  @Max(90)
  lat?: number;

  @ApiPropertyOptional({ example: 106.6579 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(-180)
  @Max(180)
  long?: number;

  @ApiPropertyOptional({ example: false })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  is_active?: boolean;

  @ApiPropertyOptional({ example: 'https://maps.google.com/?q=10.7721,106.6579' })
  @IsOptional()
  @IsString()
  link_ggmap?: string;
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
  district?: string;

  @ApiPropertyOptional({ enum: ['standard', 'imax', '4dx'], example: 'imax' })
  @IsOptional()
  @IsString()
  room_type?: string;

  @ApiPropertyOptional({ enum: ['active', 'maintenance', 'inactive'], example: 'active' })
  @IsOptional()
  @IsString()
  status?: string;

  @ApiPropertyOptional({ example: true })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  is_active?: boolean;

  @ApiPropertyOptional({ example: 'Thạnh Mỹ Tây' })
  @IsOptional()
  @IsString()
  search?: string;

  @ApiPropertyOptional({
    enum: ['cinema_name', 'room_no', 'total_seats'],
    default: 'cinema_name',
  })
  @IsOptional()
  @IsIn(['cinema_name', 'room_no', 'total_seats'])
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

  @ApiPropertyOptional({ enum: ['standard', 'imax', '4dx'] })
  @IsOptional()
  @IsString()
  room_type?: string;

  @ApiPropertyOptional({ example: 400, default: 0 })
  @IsOptional()
  @Type(() => Number)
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
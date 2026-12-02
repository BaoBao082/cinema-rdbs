import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import {
  IsBoolean,
  IsDateString,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  Min,
} from 'class-validator';
import { Type } from 'class-transformer';

export class CreateShowtimeProcedureDto {
  @ApiProperty({ example: '11111111-1111-1111-1111-111111111111', description: 'ID phim' })
  @IsUUID()
  movie_id: string;

  @ApiProperty({ example: '22222222-2222-2222-2222-222222222222', description: 'ID phòng chiếu' })
  @IsUUID()
  room_id: string;

  @ApiProperty({ example: '2027-01-20T10:00:00+07:00' })
  @IsDateString()
  start_time: string;

  @ApiPropertyOptional({ example: '2027-01-20T12:00:00+07:00', description: 'Bỏ trống = giờ bắt đầu + thời lượng phim' })
  @IsOptional()
  @IsDateString()
  end_time?: string;

  @ApiPropertyOptional({ example: 'vi' })
  @IsOptional()
  @IsString()
  language?: string;

  @ApiPropertyOptional({ example: 'subtitled', enum: ['subtitled', 'dubbed', 'original'] })
  @IsOptional()
  @IsString()
  subtitle_type?: string;

  @ApiPropertyOptional({ example: 95000 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  base_price?: number;

  @ApiPropertyOptional({ example: 'upcoming', enum: ['upcoming', 'open'] })
  @IsOptional()
  @IsString()
  status?: string;
}

export class UpdateShowtimeProcedureDto {
  @ApiProperty({ example: '11111111-1111-1111-1111-111111111111' })
  @IsUUID()
  movie_id: string;

  @ApiProperty({ example: '22222222-2222-2222-2222-222222222222' })
  @IsUUID()
  room_id: string;

  @ApiProperty({ example: '2027-01-20T10:00:00+07:00' })
  @IsDateString()
  start_time: string;

  @ApiProperty({ example: '2027-01-20T12:00:00+07:00' })
  @IsDateString()
  end_time: string;

  @ApiProperty({ example: 'vi' })
  @IsString()
  @IsNotEmpty()
  language: string;

  @ApiPropertyOptional({ example: 'subtitled', enum: ['subtitled', 'dubbed', 'original'] })
  @IsOptional()
  @IsString()
  subtitle_type?: string;

  @ApiProperty({ example: 110000 })
  @Type(() => Number)
  @IsNumber()
  base_price: number;

  @ApiProperty({ example: 'open', enum: ['upcoming', 'open', 'ended', 'cancelled'] })
  @IsString()
  status: string;

  @ApiPropertyOptional({ example: true })
  @IsOptional()
  @IsBoolean()
  is_active?: boolean;
}

export const SHOWTIME_SORT_FIELDS = [
  'start_time',
  'movie_name',
  'cinema_name',
  'base_price',
  'available_seats',
  'status',
] as const;

export class SearchShowtimeDto {
  @ApiPropertyOptional({ example: 'Starfall', description: 'Tên phim hoặc tên rạp' })
  @IsOptional()
  @IsString()
  keyword?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  cinema_id?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  room_id?: string;

  @ApiPropertyOptional({ example: '2026-12-01T00:00:00+07:00' })
  @IsOptional()
  @IsDateString()
  from?: string;

  @ApiPropertyOptional({ example: '2026-12-31T00:00:00+07:00' })
  @IsOptional()
  @IsDateString()
  to?: string;

  @ApiPropertyOptional({ example: 'open', enum: ['upcoming', 'open', 'full', 'ended', 'cancelled'] })
  @IsOptional()
  @IsString()
  status?: string;

  @ApiPropertyOptional({ example: 100000 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  max_price?: number;

  @ApiPropertyOptional({ enum: SHOWTIME_SORT_FIELDS, example: 'start_time' })
  @IsOptional()
  @IsIn(SHOWTIME_SORT_FIELDS as unknown as string[])
  sort_by?: string;

  @ApiPropertyOptional({ enum: ['ASC', 'DESC'], example: 'ASC' })
  @IsOptional()
  @IsIn(['ASC', 'DESC'])
  sort_dir?: 'ASC' | 'DESC';
}

export class StatByMovieDto {
  @ApiPropertyOptional({ example: '2026-12-01T00:00:00+07:00' })
  @IsOptional()
  @IsDateString()
  from?: string;

  @ApiPropertyOptional({ example: '2027-01-01T00:00:00+07:00' })
  @IsOptional()
  @IsDateString()
  to?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  cinema_id?: string;

  @ApiPropertyOptional({ example: 1, description: 'HAVING: số suất chiếu tối thiểu' })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  min_showtimes?: number;

  @ApiPropertyOptional({ example: 200000, description: 'HAVING: doanh thu tối thiểu' })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  min_revenue?: number;
}

export class RevenueQueryDto {
  @ApiPropertyOptional({ example: false, description: 'Tính cả đơn đang giữ chỗ (pending)' })
  @IsOptional()
  @Type(() => Boolean)
  @IsBoolean()
  include_pending?: boolean;
}

export class FreeSlotQueryDto {
  @ApiProperty({ example: '22222222-2222-2222-2222-222222222222' })
  @IsUUID()
  room_id: string;

  @ApiProperty({ example: '2026-12-01' })
  @IsDateString()
  date: string;

  @ApiPropertyOptional({ example: 120 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  duration_minutes?: number;
}

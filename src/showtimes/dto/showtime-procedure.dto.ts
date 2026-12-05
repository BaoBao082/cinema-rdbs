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
  Matches,
  Max,
  Min,
} from 'class-validator';
import { Transform, Type } from 'class-transformer';

const SUBTITLE_TYPES = ['subtitled', 'dubbed', 'original'];
const SHOWTIME_STATUSES = ['upcoming', 'open', 'full', 'ended', 'cancelled'];
const LANGUAGE_REGEX = /^[a-z]{2,3}$/;

/** Ô nhập để trống trên form gửi lên "" -> coi như không lọc (undefined), không báo lỗi định dạng. */
const EmptyToUndefined = () =>
  Transform(({ value, obj, key }) => (obj?.[key] === '' ? undefined : value));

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
  @EmptyToUndefined()
  @IsOptional()
  @IsDateString()
  end_time?: string;

  @ApiPropertyOptional({ example: 'vi' })
  @IsOptional()
  @Matches(LANGUAGE_REGEX, { message: 'language phải là mã 2-3 chữ cái thường (vi, en, ko...)' })
  language?: string;

  @ApiPropertyOptional({ example: 'subtitled', enum: SUBTITLE_TYPES })
  @EmptyToUndefined()
  @IsOptional()
  @IsIn(SUBTITLE_TYPES, { message: 'subtitle_type phải là subtitled / dubbed / original' })
  subtitle_type?: string;

  @ApiPropertyOptional({ example: 95000 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(1, { message: 'base_price phải lớn hơn 0' })
  @Max(1000000, { message: 'base_price không được vượt quá 1.000.000' })
  base_price?: number;

  @ApiPropertyOptional({ example: 'upcoming', enum: ['upcoming', 'open'] })
  @IsOptional()
  @IsIn(['upcoming', 'open'], { message: 'status khi tạo mới chỉ được là upcoming hoặc open' })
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
  @Matches(LANGUAGE_REGEX, { message: 'language phải là mã 2-3 chữ cái thường (vi, en, ko...)' })
  language: string;

  @ApiPropertyOptional({ example: 'subtitled', enum: SUBTITLE_TYPES })
  @EmptyToUndefined()
  @IsOptional()
  @IsIn(SUBTITLE_TYPES, { message: 'subtitle_type phải là subtitled / dubbed / original' })
  subtitle_type?: string;

  @ApiProperty({ example: 110000 })
  @Type(() => Number)
  @IsNumber()
  @Min(1, { message: 'base_price phải lớn hơn 0' })
  @Max(1000000, { message: 'base_price không được vượt quá 1.000.000' })
  base_price: number;

  @ApiProperty({ example: 'open', enum: ['upcoming', 'open', 'ended', 'cancelled'] })
  @IsIn(['upcoming', 'open', 'ended', 'cancelled'], {
    message: 'status phải là upcoming / open / ended / cancelled (full do hệ thống tự tính)',
  })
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
  @EmptyToUndefined()
  @IsOptional()
  @IsString()
  keyword?: string;

  @ApiPropertyOptional()
  @EmptyToUndefined()
  @IsOptional()
  @IsUUID()
  cinema_id?: string;

  @ApiPropertyOptional()
  @EmptyToUndefined()
  @IsOptional()
  @IsUUID()
  room_id?: string;

  @ApiPropertyOptional({ example: '2026-12-01T00:00:00+07:00' })
  @EmptyToUndefined()
  @IsOptional()
  @IsDateString()
  from?: string;

  @ApiPropertyOptional({ example: '2026-12-31T00:00:00+07:00' })
  @EmptyToUndefined()
  @IsOptional()
  @IsDateString()
  to?: string;

  @ApiPropertyOptional({ example: 'open', enum: SHOWTIME_STATUSES })
  @EmptyToUndefined()
  @IsOptional()
  @IsIn(SHOWTIME_STATUSES, { message: 'status phải là upcoming / open / full / ended / cancelled' })
  status?: string;

  @ApiPropertyOptional({ example: 100000 })
  @Transform(({ value, obj, key }) => (obj?.[key] === '' ? undefined : Number(value)))
  @IsOptional()
  @IsNumber({}, { message: 'max_price phải là số' })
  @Min(0, { message: 'max_price không được âm' })
  max_price?: number;

  @ApiPropertyOptional({ enum: SHOWTIME_SORT_FIELDS, example: 'start_time' })
  @EmptyToUndefined()
  @IsOptional()
  @IsIn(SHOWTIME_SORT_FIELDS as unknown as string[])
  sort_by?: string;

  @ApiPropertyOptional({ enum: ['ASC', 'DESC'], example: 'ASC' })
  @EmptyToUndefined()
  @IsOptional()
  @IsIn(['ASC', 'DESC'])
  sort_dir?: 'ASC' | 'DESC';
}

export class StatByMovieDto {
  @ApiPropertyOptional({ example: '2026-12-01T00:00:00+07:00' })
  @EmptyToUndefined()
  @IsOptional()
  @IsDateString()
  from?: string;

  @ApiPropertyOptional({ example: '2027-01-01T00:00:00+07:00' })
  @EmptyToUndefined()
  @IsOptional()
  @IsDateString()
  to?: string;

  @ApiPropertyOptional()
  @EmptyToUndefined()
  @IsOptional()
  @IsUUID()
  cinema_id?: string;

  @ApiPropertyOptional({ example: 1, description: 'HAVING: số suất chiếu tối thiểu' })
  @EmptyToUndefined()
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  min_showtimes?: number;

  @ApiPropertyOptional({ example: 200000, description: 'HAVING: doanh thu tối thiểu' })
  @EmptyToUndefined()
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  min_revenue?: number;
}

export class RevenueQueryDto {
  @ApiPropertyOptional({ example: false, description: 'Tính cả đơn đang giữ chỗ (pending)' })
  // KHÔNG dùng @Type(() => Boolean): Boolean('false') === true nên ?include_pending=false bị hiểu thành true
  @Transform(({ obj, key }) => {
    const v = obj?.[key];
    if (v === true || v === 'true') return true;
    if (v === false || v === 'false') return false;
    return v;
  })
  @IsOptional()
  @IsBoolean({ message: 'include_pending phải là true hoặc false' })
  include_pending?: boolean;
}

export class FreeSlotQueryDto {
  @ApiProperty({ example: '22222222-2222-2222-2222-222222222222' })
  @IsUUID()
  room_id: string;

  @ApiProperty({ example: '2026-12-01' })
  @IsDateString()
  date: string;

  @ApiPropertyOptional({ example: 120, description: 'Từ 1 đến 360 phút' })
  @EmptyToUndefined()
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1, { message: 'duration_minutes phải từ 1 phút trở lên' })
  @Max(360, { message: 'duration_minutes không được vượt quá 360 phút (6 tiếng)' })
  duration_minutes?: number;
}

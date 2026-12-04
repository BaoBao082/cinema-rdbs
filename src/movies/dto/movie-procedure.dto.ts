import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  IsArray,
  IsBoolean,
  IsDateString,
  IsIn,
  IsInt,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  Min,
  MinLength,
} from 'class-validator';

const AGE_RATINGS = ['P', 'K', 'C13', 'C16', 'C18', 'T13', 'T16', 'T18'] as const;
const MOVIE_STATUSES = ['coming_soon', 'now_showing', 'ended', 'inactive'] as const;
const SORT_OPTIONS = ['release_desc', 'duration_desc', 'surcharge_desc', 'title_asc'] as const;

export class CreateMovieProcedureDto {
  @ApiProperty({ example: 'Dune: Hành Tinh Cát - Phần 3' })
  @IsString()
  @IsNotEmpty()
  @MinLength(2)
  title: string;

  @ApiProperty({ example: 'Phần tiếp theo của thiên sử thi khoa học viễn tưởng trên hành tinh Arrakis.' })
  @IsString()
  @IsNotEmpty()
  @MinLength(10)
  description: string;

  @ApiProperty({ example: 155, minimum: 15, maximum: 480 })
  @Type(() => Number)
  @IsInt()
  @Min(15)
  @Max(480)
  duration_minutes: number;

  @ApiProperty({ example: 'T16', enum: AGE_RATINGS })
  @IsString()
  @IsIn(AGE_RATINGS)
  age_rating: string;

  @ApiProperty({ example: '2026-12-18' })
  @IsDateString()
  release_date: string;

  @ApiPropertyOptional({ example: '2027-02-28' })
  @IsOptional()
  @IsDateString()
  end_date?: string;

  @ApiPropertyOptional({ example: 'coming_soon', enum: MOVIE_STATUSES })
  @IsOptional()
  @IsIn(MOVIE_STATUSES)
  status?: string;

  @ApiPropertyOptional({ example: 'en', default: 'vi' })
  @IsOptional()
  @IsString()
  @MinLength(2)
  original_language?: string;

  @ApiPropertyOptional({ example: 'Denis Villeneuve' })
  @IsOptional()
  @IsString()
  director?: string;

  @ApiPropertyOptional({ example: 'https://www.cgv.vn/media/dune3.jpg' })
  @IsOptional()
  @IsString()
  poster_url?: string;

  @ApiPropertyOptional({ example: 'https://www.youtube.com/watch?v=example' })
  @IsOptional()
  @IsString()
  trailer_url?: string;

  @ApiPropertyOptional({ type: [String], example: ['Khoa học viễn tưởng', 'Hành động'] })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  genres?: string[];

  @ApiPropertyOptional({ type: [String], example: ['Timothee Chalamet', 'Zendaya'] })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  actors?: string[];

  @ApiPropertyOptional({
    type: [String],
    example: ['21111111-1111-4111-8111-111111111101'],
  })
  @IsOptional()
  @IsArray()
  @IsUUID('4', { each: true })
  format_ids?: string[];
}

export class UpdateMovieProcedureDto {
  @ApiPropertyOptional({ example: 'Dune: Hành Tinh Cát (IMAX)' })
  @IsOptional()
  @IsString()
  @MinLength(2)
  title?: string;

  @ApiPropertyOptional({ example: 'Phiên bản đặc biệt chiếu màn hình IMAX.' })
  @IsOptional()
  @IsString()
  @MinLength(10)
  description?: string;

  @ApiPropertyOptional({ example: 168, minimum: 15, maximum: 480 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(15)
  @Max(480)
  duration_minutes?: number;

  @ApiPropertyOptional({ example: 'T16', enum: AGE_RATINGS })
  @IsOptional()
  @IsIn(AGE_RATINGS)
  age_rating?: string;

  @ApiPropertyOptional({ example: '2026-12-20' })
  @IsOptional()
  @IsDateString()
  release_date?: string;

  @ApiPropertyOptional({ example: '2027-03-01' })
  @IsOptional()
  @IsDateString()
  end_date?: string;

  @ApiPropertyOptional({ example: false, description: 'Đặt true để xóa end_date về NULL' })
  @IsOptional()
  @Transform(({ value }) => value === true || value === 'true')
  @IsBoolean()
  clear_end_date?: boolean;

  @ApiPropertyOptional({ example: 'now_showing', enum: MOVIE_STATUSES })
  @IsOptional()
  @IsIn(MOVIE_STATUSES)
  status?: string;

  @ApiPropertyOptional({ example: 'en' })
  @IsOptional()
  @IsString()
  @MinLength(2)
  original_language?: string;

  @ApiPropertyOptional({ example: 'Denis Villeneuve (truyền "" để xóa về NULL)' })
  @IsOptional()
  @IsString()
  director?: string;

  @ApiPropertyOptional({ example: 'https://www.cgv.vn/media/updated.jpg' })
  @IsOptional()
  @IsString()
  poster_url?: string;

  @ApiPropertyOptional({ example: 'https://www.youtube.com/watch?v=updated' })
  @IsOptional()
  @IsString()
  trailer_url?: string;
}

export class QueryMovieWithFormatsDto {
  @ApiPropertyOptional({ example: 'Dune' })
  @IsOptional()
  @IsString()
  keyword?: string;

  @ApiPropertyOptional({ example: 'T16', enum: AGE_RATINGS })
  @IsOptional()
  @IsIn(AGE_RATINGS)
  age_rating?: string;

  @ApiPropertyOptional({ example: 'IMAX' })
  @IsOptional()
  @IsString()
  format_name?: string;

  @ApiPropertyOptional({ example: 'now_showing', enum: MOVIE_STATUSES })
  @IsOptional()
  @IsIn(MOVIE_STATUSES)
  status?: string;

  @ApiPropertyOptional({ example: 'release_desc', enum: SORT_OPTIONS })
  @IsOptional()
  @IsIn(SORT_OPTIONS)
  sort_by?: string;
}

export class QueryMoviePerformanceDto {
  @ApiPropertyOptional({ example: 'T16', enum: AGE_RATINGS })
  @IsOptional()
  @IsIn(AGE_RATINGS)
  age_rating?: string;

  @ApiPropertyOptional({ example: 'IMAX' })
  @IsOptional()
  @IsString()
  format_name?: string;

  @ApiPropertyOptional({ example: '2026-01-01T00:00:00+07:00' })
  @IsOptional()
  @IsDateString()
  from_date?: string;

  @ApiPropertyOptional({ example: '2026-12-31T23:59:59+07:00' })
  @IsOptional()
  @IsDateString()
  to_date?: string;

  @ApiPropertyOptional({ example: 1, minimum: 0 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  min_formats?: number;

  @ApiPropertyOptional({ example: 0, minimum: 0 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  min_revenue?: number;
}

export class QueryPriceRangeDto {
  @ApiPropertyOptional({ example: 20000, default: 0, minimum: 0 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  seat_surcharge?: number;
}

export class QueryFormatPerformanceDto {
  @ApiProperty({ example: 2026, minimum: 2000, maximum: 2100 })
  @Type(() => Number)
  @IsInt()
  @Min(2000)
  @Max(2100)
  year: number;
}

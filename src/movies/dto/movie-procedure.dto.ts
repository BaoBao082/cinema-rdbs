import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  IsArray,
  IsBoolean,
  IsDateString,
  IsInt,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsString,
} from 'class-validator';

export class CreateMovieProcedureDto {
  @ApiProperty({ example: 'Dune: Hành Tinh Cát - Phần 3' })
  @IsString()
  @IsNotEmpty()
  name: string;

  @ApiProperty({ example: 'Phần tiếp theo của thiên sử thi khoa học viễn tưởng trên hành tinh Arrakis.' })
  @IsString()
  @IsNotEmpty()
  description: string;

  @ApiProperty({ example: 155 })
  @Type(() => Number)
  @IsInt()
  duration: number;

  @ApiProperty({ example: 'T16', enum: ['P', 'K', 'C13', 'C16', 'C18', 'T13', 'T16', 'T18'] })
  @IsString()
  @IsNotEmpty()
  rated: string;

  @ApiProperty({ example: '2026-12-18T00:00:00+07:00' })
  @IsDateString()
  release_date: string;

  @ApiPropertyOptional({ example: true, default: true })
  @IsOptional()
  @IsBoolean()
  is_active?: boolean;

  @ApiPropertyOptional({ example: 1, default: 0 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  display_order?: number;

  @ApiPropertyOptional({ example: 'en,vi' })
  @IsOptional()
  @IsString()
  languages?: string;

  @ApiPropertyOptional({ example: 'US' })
  @IsOptional()
  @IsString()
  countries?: string;

  @ApiPropertyOptional({ example: 'Khoa học viễn tưởng,Hành động' })
  @IsOptional()
  @IsString()
  genres?: string;

  @ApiPropertyOptional({ example: 'Denis Villeneuve' })
  @IsOptional()
  @IsString()
  directors?: string;

  @ApiPropertyOptional({ example: 'Timothee Chalamet,Zendaya' })
  @IsOptional()
  @IsString()
  actors?: string;

  @ApiPropertyOptional({ example: 'https://www.youtube.com/watch?v=example' })
  @IsOptional()
  @IsString()
  trailer_url?: string;

  @ApiPropertyOptional({ example: 'https://www.cgv.vn/media/dune3.jpg' })
  @IsOptional()
  @IsString()
  poster_url?: string;

  @ApiPropertyOptional({
    type: [String],
    example: ['21111111-1111-4111-8111-111111111101'],
  })
  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  format_ids?: string[];
}

export class UpdateMovieProcedureDto {
  @ApiPropertyOptional({ example: 'Dune: Hành Tinh Cát (IMAX)' })
  @IsOptional()
  @IsString()
  name?: string;

  @ApiPropertyOptional({ example: 'Phiên bản đặc biệt chiếu màn hình IMAX.' })
  @IsOptional()
  @IsString()
  description?: string;

  @ApiPropertyOptional({ example: 168 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  duration?: number;

  @ApiPropertyOptional({ example: 'T16', enum: ['P', 'K', 'C13', 'C16', 'C18', 'T13', 'T16', 'T18'] })
  @IsOptional()
  @IsString()
  rated?: string;

  @ApiPropertyOptional({ example: '2026-12-20T00:00:00+07:00' })
  @IsOptional()
  @IsDateString()
  release_date?: string;

  @ApiPropertyOptional({ example: true })
  @IsOptional()
  @IsBoolean()
  is_active?: boolean;

  @ApiPropertyOptional({ example: 2 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  display_order?: number;

  @ApiPropertyOptional({ example: 'en,vi' })
  @IsOptional()
  @IsString()
  languages?: string;

  @ApiPropertyOptional({ example: 'US' })
  @IsOptional()
  @IsString()
  countries?: string;

  @ApiPropertyOptional({ example: 'Hành động,Phiêu lưu' })
  @IsOptional()
  @IsString()
  genres?: string;

  @ApiPropertyOptional({ example: 'Denis Villeneuve' })
  @IsOptional()
  @IsString()
  directors?: string;

  @ApiPropertyOptional({ example: 'Timothee Chalamet,Zendaya' })
  @IsOptional()
  @IsString()
  actors?: string;

  @ApiPropertyOptional({ example: 'https://www.youtube.com/watch?v=updated' })
  @IsOptional()
  @IsString()
  trailer_url?: string;

  @ApiPropertyOptional({ example: 'https://www.cgv.vn/media/updated.jpg' })
  @IsOptional()
  @IsString()
  poster_url?: string;
}

export class QueryMovieWithFormatsDto {
  @ApiPropertyOptional({ example: 'Dune' })
  @IsOptional()
  @IsString()
  keyword?: string;

  @ApiPropertyOptional({ example: 'T16' })
  @IsOptional()
  @IsString()
  rated?: string;

  @ApiPropertyOptional({ example: 'IMAX' })
  @IsOptional()
  @IsString()
  format_name?: string;

  @ApiPropertyOptional({ example: true })
  @IsOptional()
  @Transform(({ value }) =>
    value === 'true' ? true : value === 'false' ? false : value,
  )
  @IsBoolean()
  is_active?: boolean;

  @ApiPropertyOptional({
    example: 'release_desc',
    enum: ['release_desc', 'duration_desc', 'price_desc', 'name_asc'],
  })
  @IsOptional()
  @IsString()
  sort_by?: string;
}

export class QueryMoviePerformanceDto {
  @ApiPropertyOptional({ example: 'T16' })
  @IsOptional()
  @IsString()
  rated?: string;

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

  @ApiPropertyOptional({ example: 1 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  min_formats?: number;

  @ApiPropertyOptional({ example: 0 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  min_revenue?: number;
}

export class QueryPriceRangeDto {
  @ApiPropertyOptional({ example: 20000, default: 0 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  seat_surcharge?: number;
}

export class QueryFormatPerformanceDto {
  @ApiProperty({ example: 2026 })
  @Type(() => Number)
  @IsInt()
  year: number;
}

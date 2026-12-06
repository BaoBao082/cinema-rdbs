import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  ArrayNotEmpty,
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
  Matches,
  Min,
  ValidateNested,
} from 'class-validator';

const emptyToUndefined = ({ value }: { value: unknown }) =>
  value === '' || value === null ? undefined : value;

export class CreateBookingProcedureDto {
  @ApiProperty({ example: 'BK2026000099' })
  @IsString()
  @IsNotEmpty()
  booking_code: string;

  @ApiProperty({ example: '11111111-1111-1111-1111-111111111101' })
  @IsUUID()
  user_id: string;

  @ApiProperty({ example: 'a0000000-0000-0000-0000-000000000001' })
  @IsUUID()
  showtime_id: string;

  @ApiPropertyOptional({ example: 0, default: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  ticket_total?: number;

  @ApiPropertyOptional({ example: 0, default: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  combo_total?: number;

  @ApiPropertyOptional({ example: 0, default: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  discount_amount?: number;

  @ApiPropertyOptional({ example: '52211111-1111-4111-8111-111111111101' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsUUID()
  promotion_id?: string;

  @ApiPropertyOptional({ example: 0, default: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  points_used?: number;

  @ApiPropertyOptional({ example: null })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsUUID()
  invoice_receiver_id?: string;
}

export class UpdateBookingProcedureDto {
  @ApiPropertyOptional({
    example: 'confirmed',
    enum: ['pending', 'confirmed', 'cancelled', 'expired', 'refunded'],
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsIn(['pending', 'confirmed', 'cancelled', 'expired', 'refunded'])
  status?: string;

  @ApiPropertyOptional({ example: '52111111-1111-4111-8111-111111111101' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsUUID()
  promotion_id?: string;

  @ApiPropertyOptional({ example: false, default: false })
  @IsOptional()
  @Transform(({ value }) => {
    if (value === undefined || value === null || value === '') return undefined;
    if (value === true || value === 'true') return true;
    if (value === false || value === 'false') return false;
    return value;
  })
  @IsBoolean()
  clear_promotion?: boolean;

  @ApiPropertyOptional({ example: 50000 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  discount_amount?: number;

  @ApiPropertyOptional({ example: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  points_used?: number;

  @ApiPropertyOptional({ example: '2026-12-31T23:59:59+07:00' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsDateString()
  expire_at?: string;
}

export class QueryBookingListProcedureDto {
  @ApiPropertyOptional({ example: '11111111-1111-1111-1111-111111111101' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsUUID()
  user_id?: string;

  @ApiPropertyOptional({
    example: 'confirmed',
    enum: ['pending', 'confirmed', 'cancelled', 'expired', 'refunded'],
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  status?: string;

  @ApiPropertyOptional({ example: 'BK2026' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  search?: string;

  @ApiPropertyOptional({
    example: 'booking_time',
    enum: ['created_at', 'booking_time', 'final_amount', 'booking_code', 'show_time'],
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsIn(['created_at', 'booking_time', 'final_amount', 'booking_code', 'show_time'])
  sort_by?: string;

  @ApiPropertyOptional({ example: 'DESC', enum: ['ASC', 'DESC'] })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsIn(['ASC', 'DESC', 'asc', 'desc'])
  sort_dir?: string;
}

export class QueryShowtimeRevenueDto {
  @ApiPropertyOptional({ example: '2026-01-01T00:00:00+07:00' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsDateString()
  from_date?: string;

  @ApiPropertyOptional({ example: '2026-12-31T23:59:59+07:00' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsDateString()
  to_date?: string;

  @ApiPropertyOptional({ example: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  min_revenue?: number;

  @ApiPropertyOptional({ example: 'Mai' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  movie_name?: string;
}

export class AuditPromotionQueryDto {
  @ApiPropertyOptional({ example: 0, default: 0 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  min_booking_amount?: number;
}

export class ReconcileDailyPaymentsQueryDto {
  @ApiProperty({ example: '2026-11-02' })
  @IsDateString()
  check_date: string;

  @ApiPropertyOptional({ example: 0.01, default: 0.01 })
  @Transform(emptyToUndefined)
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  tolerance?: number;
}

export class AddBookingSeatDto {
  @ApiProperty({ example: '11111111-1111-4111-a111-111111111101' })
  @IsUUID()
  cinema_id: string;

  @ApiProperty({ example: 1 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  room_no: number;

  @ApiProperty({ example: 'C' })
  @IsString()
  @Matches(/^[A-Za-z]{1,2}$/, {
    message: 'Hàng ghế (row) chỉ gồm 1-2 chữ cái A-Z',
  })
  row: string;

  @ApiProperty({ example: 1 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  col: number;
}

export class AddBookingSeatsDto {
  @ApiProperty({ type: [AddBookingSeatDto] })
  @IsArray()
  @ArrayNotEmpty()
  @ValidateNested({ each: true })
  @Type(() => AddBookingSeatDto)
  seats: AddBookingSeatDto[];
}

export class AddBookingComboDto {
  @ApiProperty({ example: '51111111-1111-4111-8111-111111111101' })
  @IsUUID()
  combo_id: string;

  @ApiProperty({ example: 1, default: 1 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  quantity: number;
}

export class CreateBookingPaymentDto {
  @ApiProperty({
    example: 'momo',
    enum: [
      'credit_card',
      'momo',
      'zalopay',
      'vnpay',
      'banking',
      'cgv_giftcard',
      'cgv_point',
      'cash',
      'shopeepay',
    ],
  })
  @IsIn([
    'credit_card',
    'momo',
    'zalopay',
    'vnpay',
    'banking',
    'cgv_giftcard',
    'cgv_point',
    'cash',
    'shopeepay',
  ])
  method: string;

  @ApiProperty({ example: 180000 })
  @Type(() => Number)
  @IsNumber()
  @Min(1)
  amount: number;

  @ApiPropertyOptional({
    example: 'success',
    enum: ['pending', 'success', 'failed'],
  })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsIn(['pending', 'success', 'failed'])
  status?: string;

  @ApiPropertyOptional({ example: 'MOMO' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  provider?: string;

  @ApiPropertyOptional({ example: 'MOMO_TXN_DEMO_001' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  transaction_id?: string;

  @ApiPropertyOptional({ example: 'POS-SVH-20261203-001' })
  @Transform(emptyToUndefined)
  @IsOptional()
  @IsString()
  receipt_no?: string;
}

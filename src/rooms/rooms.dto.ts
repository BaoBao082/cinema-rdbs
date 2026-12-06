import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import {
  IsBoolean,
  IsIn,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
} from 'class-validator';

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

const toOptionalString = ({ value }: { value: unknown }) => {
  if (value === undefined || value === null) return undefined;
  if (typeof value === 'string') {
    const trimmed = value.trim();
    return trimmed === '' ? undefined : trimmed;
  }
  return value;
};

const toOptionalLowerString = ({ value }: { value: unknown }) => {
  if (value === undefined || value === null) return undefined;
  if (typeof value === 'string') {
    const trimmed = value.trim().toLowerCase();
    return trimmed === '' ? undefined : trimmed;
  }
  return value;
};

export const EERD_ROOM_TYPES = ['standard', 'imax', '4dx'] as const;
export const EERD_SEAT_TYPE_CODES = [
  'standard',
  'vip',
  'sweetbox',
  'deluxe',
] as const;

// ==================== ROOM DTOs ====================

export class ListRoomsQueryDto {
  @ApiPropertyOptional({ description: 'Lọc theo UUID cụm rạp' })
  @IsOptional()
  @Transform(toOptionalString)
  @IsUUID()
  cinema_id?: string;

  @ApiPropertyOptional({
    description: 'Lọc theo đúng 3 loại phòng EERD: standard, imax, 4dx',
    enum: EERD_ROOM_TYPES,
  })
  @IsOptional()
  @Transform(toOptionalLowerString)
  @IsIn(EERD_ROOM_TYPES, {
    message: 'room_type phải thuộc đúng 3 loại EERD: standard, imax, 4dx',
  })
  room_type?: string;
}

export class CreateRoomDto {
  @ApiProperty({ example: 'Cinema 06' })
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  name: string;

  @ApiProperty({ description: 'UUID cụm rạp cha (cinema.id)' })
  @IsUUID()
  cinema_id: string;

  @ApiProperty({
    description: 'Đúng 3 loại phòng theo EERD: standard, imax, 4dx',
    enum: EERD_ROOM_TYPES,
    example: 'standard',
  })
  @Transform(({ value }) =>
    typeof value === 'string' ? value.trim().toLowerCase() : value,
  )
  @IsIn(EERD_ROOM_TYPES, {
    message: 'room_type phải thuộc đúng 3 loại EERD: standard, imax, 4dx',
  })
  room_type: string;
}

export class UpdateRoomDto {
  @ApiPropertyOptional({ example: 'Cinema 06 (Updated)' })
  @IsOptional()
  @Transform(toOptionalString)
  @IsString()
  name?: string;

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
}

export class DeleteModeQueryDto {
  @ApiPropertyOptional({
    description: 'false = xóa mềm (mặc định), true = xóa cứng',
    example: false,
    default: false,
  })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  hard_delete?: boolean;
}

// ==================== SEAT DTOs ====================

export class CreateSeatDto {
  @ApiProperty({
    description: 'Tên hàng ghế (1-2 chữ cái in hoa, vd: A, B, AA)',
    example: 'Z',
  })
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @Matches(/^[A-Z]{1,2}$/, {
    message: 'row phải gồm 1-2 chữ cái in hoa (VD: A, B, AA)',
  })
  row: string;

  @ApiProperty({
    description: 'Số cột ghế (số nguyên dương dạng chuỗi, vd: "1", "12")',
    example: '15',
  })
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @Matches(/^0*[1-9][0-9]*$/, {
    message: 'col phải là số nguyên dương dạng chuỗi (VD: "1", "12")',
  })
  col: string;

  @ApiProperty({ description: 'UUID loại ghế (seat_type.id)' })
  @IsUUID()
  seat_type_id: string;
}

export class UpdateSeatDto {
  @ApiPropertyOptional({ example: 'Z' })
  @IsOptional()
  @Transform(toOptionalString)
  @IsString()
  @Matches(/^[A-Z]{1,2}$/, {
    message: 'row phải gồm 1-2 chữ cái in hoa (VD: A, B, AA)',
  })
  row?: string;

  @ApiPropertyOptional({ example: '16' })
  @IsOptional()
  @Transform(toOptionalString)
  @IsString()
  @Matches(/^0*[1-9][0-9]*$/, {
    message: 'col phải là số nguyên dương dạng chuỗi (VD: "1", "12")',
  })
  col?: string;

  @ApiPropertyOptional({ description: 'UUID loại ghế mới (seat_type.id)' })
  @IsOptional()
  @Transform(toOptionalString)
  @IsUUID()
  seat_type_id?: string;
}

// ==================== SEAT TYPE DTOs ====================

export class UpdateSeatTypeDto {
  @ApiPropertyOptional({ example: 'Ghế VIP' })
  @IsOptional()
  @Transform(toOptionalString)
  @IsString()
  name?: string;

  @ApiPropertyOptional({ example: 25000 })
  @IsOptional()
  @Transform(toOptionalNumber)
  @IsNumber()
  surcharge?: number;

  @ApiPropertyOptional({
    description: 'Mã màu HEX 6 ký tự (#RRGGBB)',
    example: '#FF9800',
  })
  @IsOptional()
  @Transform(toOptionalString)
  @IsString()
  color?: string;

  @ApiPropertyOptional({ example: 'Ghế VIP vị trí trung tâm' })
  @IsOptional()
  @IsString()
  description?: string;

  @ApiPropertyOptional({ example: true })
  @IsOptional()
  @Transform(toOptionalBoolean)
  @IsBoolean()
  is_active?: boolean;
}
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  IsBoolean,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
} from 'class-validator';

const toOptionalBoolean = ({ value }: { value: unknown }) => {
  if (value === undefined || value === null || value === '') return undefined;
  if (value === true || value === 'true') return true;
  if (value === false || value === 'false') return false;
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
  @IsUUID()
  cinema_id?: string;

  @ApiPropertyOptional({
    description: 'Lọc theo đúng 3 loại phòng EERD: standard, imax, 4dx',
    enum: EERD_ROOM_TYPES,
  })
  @IsOptional()
  @IsString()
  room_type?: string;
}

export class CreateRoomDto {
  @ApiProperty({ example: 'Cinema 06' })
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
  @IsString()
  room_type: string;
}

export class UpdateRoomDto {
  @ApiPropertyOptional({ example: 'Cinema 06 (Updated)' })
  @IsOptional()
  @IsString()
  name?: string;

  @ApiPropertyOptional({
    description: 'Đúng 3 loại phòng theo EERD: standard, imax, 4dx',
    enum: EERD_ROOM_TYPES,
    example: 'imax',
  })
  @IsOptional()
  @IsString()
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
  @IsString()
  row: string;

  @ApiProperty({
    description: 'Số cột ghế (số nguyên dương dạng chuỗi, vd: "1", "12")',
    example: '15',
  })
  @IsString()
  col: string;

  @ApiProperty({ description: 'UUID loại ghế (seat_type.id)' })
  @IsUUID()
  seat_type_id: string;
}

export class UpdateSeatDto {
  @ApiPropertyOptional({ example: 'Z' })
  @IsOptional()
  @IsString()
  row?: string;

  @ApiPropertyOptional({ example: '16' })
  @IsOptional()
  @IsString()
  col?: string;

  @ApiPropertyOptional({ description: 'UUID loại ghế mới (seat_type.id)' })
  @IsOptional()
  @IsUUID()
  seat_type_id?: string;
}

// ==================== SEAT TYPE DTOs ====================

export class UpdateSeatTypeDto {
  @ApiPropertyOptional({ example: 'Ghế VIP' })
  @IsOptional()
  @IsString()
  name?: string;

  @ApiPropertyOptional({ example: 25000 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  surcharge?: number;

  @ApiPropertyOptional({
    description: 'Mã màu HEX 6 ký tự (#RRGGBB)',
    example: '#FF9800',
  })
  @IsOptional()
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
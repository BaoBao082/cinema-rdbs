import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { RoomsService } from './rooms.service';
import {
  CreateRoomDto,
  CreateSeatDto,
  DeleteModeQueryDto,
  ListRoomsQueryDto,
  UpdateRoomDto,
  UpdateSeatDto,
  UpdateSeatTypeDto,
} from './rooms.dto';

@ApiTags('Rooms, Seats & Seat Types (Module 2)')
@Controller('rooms')
export class RoomsController {
  constructor(private readonly roomsService: RoomsService) {}

  // ==================== SEAT TYPES ====================

  @Get('seat-types')
  @ApiOperation({
    summary: 'Lấy danh sách 5 hạng ghế (4 mã code EERD: standard, vip, sweetbox, deluxe)',
  })
  listSeatTypes() {
    return this.roomsService.listSeatTypes();
  }

  @Patch('seat-types/:seatTypeId')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @ApiBearerAuth()
  @ApiParam({ name: 'seatTypeId', description: 'UUID loại ghế (seat_type.id)' })
  @ApiOperation({
    summary: 'Cập nhật loại ghế (test CHECK surcharge/color & Trigger chặn tắt loại ghế đang dùng)',
  })
  updateSeatType(
    @Param('seatTypeId', ParseUUIDPipe) seatTypeId: string,
    @Body() dto: UpdateSeatTypeDto,
  ) {
    return this.roomsService.updateSeatType(seatTypeId, dto);
  }

  // ==================== ROOMS ====================

  @Get()
  @ApiOperation({ summary: 'Lấy danh sách phòng chiếu (lọc theo cinema_id, room_type)' })
  listRooms(@Query() query: ListRoomsQueryDto) {
    return this.roomsService.listRooms(query);
  }

  @Post()
  @HttpCode(201)
  @UseGuards(JwtAuthGuard, RolesGuard)
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Tạo phòng chiếu mới (3 loại EERD: standard, imax, 4dx — Trigger tự cập nhật cinema.total_rooms)',
  })
  createRoom(@Body() dto: CreateRoomDto) {
    return this.roomsService.createRoom(dto);
  }

  @Get(':id')
  @ApiParam({ name: 'id', description: 'UUID phòng chiếu (room.id)' })
  @ApiOperation({ summary: 'Xem chi tiết phòng chiếu và cơ cấu ghế theo hạng ghế' })
  getRoomById(@Param('id', ParseUUIDPipe) id: string) {
    return this.roomsService.getRoomById(id);
  }

  @Patch(':id')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @ApiBearerAuth()
  @ApiParam({ name: 'id', description: 'UUID phòng chiếu (room.id)' })
  @ApiOperation({
    summary: 'Cập nhật phòng chiếu (demo Trigger chặn đổi IMAX -> standard khi đang có ghế deluxe)',
  })
  updateRoom(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateRoomDto,
  ) {
    return this.roomsService.updateRoom(id, dto);
  }

  @Delete(':id')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @ApiBearerAuth()
  @ApiParam({ name: 'id', description: 'UUID phòng chiếu (room.id)' })
  @ApiOperation({ summary: 'Xóa mềm hoặc xóa cứng phòng chiếu' })
  deleteRoom(
    @Param('id', ParseUUIDPipe) id: string,
    @Query() query: DeleteModeQueryDto,
  ) {
    return this.roomsService.deleteRoom(id, query.hard_delete ?? false);
  }

  // ==================== SEATS ====================

  @Get(':id/seats')
  @ApiParam({ name: 'id', description: 'UUID phòng chiếu (room.id)' })
  @ApiOperation({ summary: 'Lấy toàn bộ sơ đồ ghế của phòng kèm hạng ghế & phụ thu' })
  listRoomSeats(@Param('id', ParseUUIDPipe) id: string) {
    return this.roomsService.listRoomSeats(id);
  }

  @Post(':id/seats')
  @HttpCode(201)
  @UseGuards(JwtAuthGuard, RolesGuard)
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Thêm ghế mới vào phòng (demo Trigger 2.2.1 luật lắp ghế & 2.2.2 tự tăng total_seats/total_capacity)',
  })
  @ApiParam({ name: 'id', description: 'UUID phòng chiếu (room.id)' })
  createSeat(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: CreateSeatDto,
  ) {
    return this.roomsService.createSeat(id, dto);
  }

  @Patch(':id/seats/:seatId')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @ApiBearerAuth()
  @ApiParam({ name: 'id', description: 'UUID phòng chiếu (room.id)' })
  @ApiParam({ name: 'seatId', description: 'UUID ghế (seat.id)' })
  @ApiOperation({ summary: 'Cập nhật vị trí hoặc loại ghế (demo Trigger kiểm tra tương thích)' })
  updateSeat(
    @Param('id', ParseUUIDPipe) id: string,
    @Param('seatId', ParseUUIDPipe) seatId: string,
    @Body() dto: UpdateSeatDto,
  ) {
    return this.roomsService.updateSeat(id, seatId, dto);
  }

  @Delete(':id/seats/:seatId')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @ApiBearerAuth()
  @ApiParam({ name: 'id', description: 'UUID phòng chiếu (room.id)' })
  @ApiParam({ name: 'seatId', description: 'UUID ghế (seat.id)' })
  @ApiOperation({ summary: 'Xóa mềm/cứng ghế (demo Trigger tự giảm total_seats & total_capacity)' })
  deleteSeat(
    @Param('id', ParseUUIDPipe) id: string,
    @Param('seatId', ParseUUIDPipe) seatId: string,
    @Query() query: DeleteModeQueryDto,
  ) {
    return this.roomsService.deleteSeat(id, seatId, query.hard_delete ?? false);
  }

  @Patch(':id/seats/:seatId/restore')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @ApiBearerAuth()
  @ApiParam({ name: 'id', description: 'UUID phòng chiếu (room.id)' })
  @ApiParam({ name: 'seatId', description: 'UUID ghế (seat.id)' })
  @ApiOperation({ summary: 'Khôi phục ghế đã xóa mềm (demo Trigger tự cộng lại total_seats & total_capacity)' })
  restoreSeat(
    @Param('id', ParseUUIDPipe) id: string,
    @Param('seatId', ParseUUIDPipe) seatId: string,
  ) {
    return this.roomsService.restoreSeat(id, seatId);
  }
}
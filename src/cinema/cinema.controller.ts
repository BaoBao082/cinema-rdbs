import {
  Body,
  Controller,
  Delete,
  Get,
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
import { CinemaService } from './cinema.service';
import {
  CalcRoomMaxRevenueQueryDto,
  CreateCinemaProcedureDto,
  DeleteCinemaQueryDto,
  ReportCinemaCapacityQueryDto,
  SearchCinemaRoomsQueryDto,
  UpdateCinemaProcedureDto,
} from './dto/cinema-procedure.dto';

@ApiTags('Cinema (Module 2 - Procedures & Functions)')
@Controller('cinema')
export class CinemaController {
  constructor(private readonly cinemaService: CinemaService) {}

  @Get()
  @ApiOperation({ summary: 'Lấy danh sách cụm rạp đang hoạt động' })
  findAll() {
    return this.cinemaService.findAll();
  }

  // --- MỤC 2.1: CRUD STORED PROCEDURES ---

  @Post('procedure/create')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '[Mục 2.1.1] Thêm mới cụm rạp (sp_insert_cinema)' })
  insertCinema(@Body() dto: CreateCinemaProcedureDto) {
    return this.cinemaService.insertCinema(dto);
  }

  @Patch('procedure/:id')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @ApiBearerAuth()
  @ApiParam({ name: 'id', description: 'UUID cụm rạp' })
  @ApiOperation({ summary: '[Mục 2.1.2] Cập nhật cụm rạp (sp_update_cinema)' })
  updateCinema(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateCinemaProcedureDto,
  ) {
    return this.cinemaService.updateCinema(id, dto);
  }

  @Delete('procedure/:id')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @ApiBearerAuth()
  @ApiParam({ name: 'id', description: 'UUID cụm rạp' })
  @ApiOperation({ summary: '[Mục 2.1.3] Xóa cụm rạp (sp_delete_cinema)' })
  deleteCinema(
    @Param('id', ParseUUIDPipe) id: string,
    @Query() query: DeleteCinemaQueryDto,
  ) {
    return this.cinemaService.deleteCinema(id, query.hard_delete ?? true);
  }

  // --- MỤC 2.3: QUERY STORED PROCEDURES (REFCURSOR) ---

  @Get('procedure/search-rooms')
  @ApiOperation({ summary: '[Mục 2.3.1] Tra cứu danh sách phòng chiếu theo cụm rạp (sp_search_cinema_rooms)' })
  searchCinemaRooms(@Query() query: SearchCinemaRoomsQueryDto) {
    return this.cinemaService.searchCinemaRooms(query);
  }

  @Get('procedure/capacity-report')
  @ApiOperation({ summary: '[Mục 2.3.2] Báo cáo quy mô & phụ thu ghế theo cụm rạp (sp_report_cinema_capacity)' })
  reportCinemaCapacity(@Query() query: ReportCinemaCapacityQueryDto) {
    return this.cinemaService.reportCinemaCapacity(query);
  }

  // --- MỤC 2.4: FUNCTIONS (CURSOR + LOOP + IF) ---

  @Get('function/rooms/:roomId/max-revenue')
  @ApiParam({ name: 'roomId', description: 'UUID phòng chiếu (room.id)' })
  @ApiOperation({ summary: '[Mục 2.4.1] Tính doanh thu tối đa 1 phòng chiếu (fn_calc_room_max_revenue)' })
  calcRoomMaxRevenue(
    @Param('roomId', ParseUUIDPipe) roomId: string,
    @Query() query: CalcRoomMaxRevenueQueryDto,
  ) {
    return this.cinemaService.calcRoomMaxRevenue(roomId, query.base_price);
  }

  @Get('function/:id/tier')
  @ApiParam({ name: 'id', description: 'UUID cụm rạp' })
  @ApiOperation({ summary: '[Mục 2.4.2] Phân hạng cụm rạp (fn_classify_cinema_tier)' })
  classifyCinemaTier(@Param('id', ParseUUIDPipe) id: string) {
    return this.cinemaService.classifyCinemaTier(id);
  }
}
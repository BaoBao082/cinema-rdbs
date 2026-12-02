import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  ParseIntPipe,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
} from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { CinemaService } from './cinema.service';
import {
  CalcRoomMaxRevenueQueryDto,
  CreateCinemaProcedureDto,
  DeleteCinemaQueryDto,
  ReportCinemaCapacityQueryDto,
  SearchCinemaRoomsQueryDto,
  UpdateCinemaProcedureDto,
} from './dto/cinema-procedure.dto';
// Nếu AppModule bật JWT Guard toàn cục, bỏ comment dòng dưới và gắn @Public() theo chuẩn nhóm:
// import { Public } from '../auth/decorators/public.decorator';

@ApiTags('Cinema (Module 2 - Stored Procedures & Functions)')
@Controller('cinema')
export class CinemaController {
  constructor(private readonly cinemaService: CinemaService) {}

  @Get()
  @ApiOperation({ summary: 'Lấy danh sách cụm rạp đang hoạt động (Raw SQL)' })
  findAll() {
    return this.cinemaService.findAll();
  }

  // --- MỤC 2.3: QUERY STORED PROCEDURES (REFCURSOR) ---
  // (Đặt trước các route có :id để tránh xung đột routing)

  @Get('rooms/search')
  @ApiOperation({ summary: '[Mục 2.3.1] Tra cứu danh sách phòng chiếu theo cụm rạp (sp_search_cinema_rooms)' })
  searchCinemaRooms(@Query() query: SearchCinemaRoomsQueryDto) {
    return this.cinemaService.searchCinemaRooms(query);
  }

  @Get('reports/capacity')
  @ApiOperation({ summary: '[Mục 2.3.2] Báo cáo quy mô & phụ thu ghế theo cụm rạp (sp_report_cinema_capacity)' })
  reportCinemaCapacity(@Query() query: ReportCinemaCapacityQueryDto) {
    return this.cinemaService.reportCinemaCapacity(query);
  }

  // --- MỤC 2.1: CRUD STORED PROCEDURES ---

  @Post()
  @ApiOperation({ summary: '[Mục 2.1.1] Thêm mới cụm rạp qua Stored Procedure (sp_insert_cinema)' })
  insertCinema(@Body() dto: CreateCinemaProcedureDto) {
    return this.cinemaService.insertCinema(dto);
  }

  @Patch(':id')
  @ApiParam({ name: 'id', description: 'UUID cụm rạp' })
  @ApiOperation({ summary: '[Mục 2.1.2] Cập nhật cụm rạp qua Stored Procedure (sp_update_cinema)' })
  updateCinema(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateCinemaProcedureDto,
  ) {
    return this.cinemaService.updateCinema(id, dto);
  }

  @Delete(':id')
  @ApiParam({ name: 'id', description: 'UUID cụm rạp' })
  @ApiOperation({ summary: '[Mục 2.1.3] Xóa cụm rạp qua Stored Procedure (sp_delete_cinema)' })
  deleteCinema(
    @Param('id', ParseUUIDPipe) id: string,
    @Query() query: DeleteCinemaQueryDto,
  ) {
    return this.cinemaService.deleteCinema(id, query.hard_delete ?? true);
  }

  // --- MỤC 2.4: FUNCTIONS (CURSOR + LOOP + IF) ---

  @Get(':id/tier')
  @ApiParam({ name: 'id', description: 'UUID cụm rạp' })
  @ApiOperation({ summary: '[Mục 2.4.2] Phân hạng cụm rạp qua Function (fn_classify_cinema_tier)' })
  classifyCinemaTier(@Param('id', ParseUUIDPipe) id: string) {
    return this.cinemaService.classifyCinemaTier(id);
  }

  @Get(':cinemaId/rooms/:roomNo/max-revenue')
  @ApiParam({ name: 'cinemaId', description: 'UUID cụm rạp' })
  @ApiParam({ name: 'roomNo', description: 'Số thứ tự phòng chiếu (room_no)' })
  @ApiOperation({ summary: '[Mục 2.4.1] Tính doanh thu tối đa 1 phòng chiếu (fn_calc_room_max_revenue)' })
  calcRoomMaxRevenue(
    @Param('cinemaId', ParseUUIDPipe) cinemaId: string,
    @Param('roomNo', ParseIntPipe) roomNo: number,
    @Query() query: CalcRoomMaxRevenueQueryDto,
  ) {
    return this.cinemaService.calcRoomMaxRevenue(cinemaId, roomNo, query.base_price);
  }
}
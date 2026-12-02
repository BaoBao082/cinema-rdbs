import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
} from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { Public } from '../auth/decorators/public.decorator';
import { ShowtimesService } from './showtimes.service';
import {
  CreateShowtimeProcedureDto,
  FreeSlotQueryDto,
  RevenueQueryDto,
  SearchShowtimeDto,
  StatByMovieDto,
  UpdateShowtimeProcedureDto,
} from './dto/showtime-procedure.dto';

@ApiTags('Showtimes (BTL2 - Module 4: Showtime & Scheduling)')
@Controller('showtimes')
export class ShowtimesController {
  constructor(private readonly showtimesService: ShowtimesService) {}

  // ===========================================================================
  // BTL2 MỤC 3.1: INSERT / UPDATE / DELETE gọi Stored Procedure (mục 2.1)
  // ===========================================================================

  @Public()
  @Post('procedure/create')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({
    summary: '[BTL2 Mục 2.1 & 3.1] Tạo suất chiếu qua Stored Procedure sp_insert_showtime',
    description: 'Kiểm tra phim/phòng, giờ chiếu, giá vé, ngôn ngữ; trigger chặn trùng lịch phòng.',
  })
  create(@Body() dto: CreateShowtimeProcedureDto) {
    return this.showtimesService.createViaProcedure(dto);
  }

  @Public()
  @Patch('procedure/:id')
  @ApiOperation({ summary: '[BTL2 Mục 2.1 & 3.1] Cập nhật suất chiếu qua Stored Procedure sp_update_showtime' })
  update(@Param('id', ParseUUIDPipe) id: string, @Body() dto: UpdateShowtimeProcedureDto) {
    return this.showtimesService.updateViaProcedure(id, dto);
  }

  @Public()
  @Delete('procedure/:id')
  @ApiOperation({
    summary: '[BTL2 Mục 2.1 & 3.1] Xóa suất chiếu qua Stored Procedure sp_delete_showtime',
    description: 'Chặn xóa nếu suất đã kết thúc, đã bắt đầu hoặc còn vé còn hiệu lực. Xóa mềm.',
  })
  remove(@Param('id', ParseUUIDPipe) id: string) {
    return this.showtimesService.deleteViaProcedure(id);
  }

  // ===========================================================================
  // BTL2 MỤC 3.2 & 3.3: DANH SÁCH / THỐNG KÊ / FUNCTION
  // ===========================================================================

  @Public()
  @Get('procedure/search')
  @ApiOperation({
    summary: '[BTL2 Mục 2.3 & 3.2] Danh sách suất chiếu qua sp_search_showtimes (Join, WHERE, ORDER BY) - có tìm kiếm & sắp xếp',
  })
  search(@Query() query: SearchShowtimeDto) {
    return this.showtimesService.searchViaProcedure(query);
  }

  @Public()
  @Get('procedure/stat-by-movie')
  @ApiOperation({
    summary: '[BTL2 Mục 2.3 & 3.3] Thống kê theo phim qua sp_stat_showtimes_by_movie (COUNT/SUM, GROUP BY, HAVING)',
  })
  statByMovie(@Query() query: StatByMovieDto) {
    return this.showtimesService.statByMovieViaProcedure(query);
  }

  @Public()
  @Get('function/free-slot')
  @ApiOperation({
    summary: '[BTL2 Mục 2.4 & 3.3] Gợi ý giờ chiếu trống qua fn_find_next_free_slot (CURSOR + LOOP + IF)',
  })
  freeSlot(@Query() query: FreeSlotQueryDto) {
    return this.showtimesService.freeSlotViaFunction(query);
  }

  @Public()
  @Get('function/:id/revenue')
  @ApiOperation({
    summary: '[BTL2 Mục 2.4 & 3.3] Doanh thu suất chiếu qua fn_showtime_revenue (CURSOR + LOOP + IF)',
  })
  revenue(@Param('id', ParseUUIDPipe) id: string, @Query() query: RevenueQueryDto) {
    return this.showtimesService.revenueViaFunction(id, query.include_pending ?? false);
  }
}

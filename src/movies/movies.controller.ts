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
import { MoviesService } from './movies.service';
import { CreateMovieDto, ListMoviesDto } from './dto/movies.dto';
import {
  CreateMovieProcedureDto,
  QueryFormatPerformanceDto,
  QueryMoviePerformanceDto,
  QueryMovieWithFormatsDto,
  QueryPriceRangeDto,
  UpdateMovieProcedureDto,
} from './dto/movie-procedure.dto';

@ApiTags('Movies & Formats')
@Controller('movies')
export class MoviesController {
  constructor(private readonly moviesService: MoviesService) {}

  @Post()
  createMovie(@Body() dto: CreateMovieDto) {
    return this.moviesService.createMovie(dto);
  }

  @Get()
  findAll(@Query() dto: ListMoviesDto) {
    return this.moviesService.listMovies(dto);
  }

  // BTL2 Muc 3: Cac endpoint goi Stored Procedure & Function
  @Public()
  @Post('procedure/create')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({
    summary: '[BTL2 2.1 & 3.1] Tạo phim qua Stored Procedure sp_insert_movie',
  })
  createViaProcedure(@Body() dto: CreateMovieProcedureDto) {
    return this.moviesService.createMovieViaProcedure(dto);
  }

  @Public()
  @Patch('procedure/:id')
  @ApiOperation({
    summary: '[BTL2 2.1 & 3.1] Cập nhật phim qua Stored Procedure sp_update_movie',
  })
  updateViaProcedure(
    @Param('id', new ParseUUIDPipe()) id: string,
    @Body() dto: UpdateMovieProcedureDto,
  ) {
    return this.moviesService.updateMovieViaProcedure(id, dto);
  }

  @Public()
  @Delete('procedure/:id')
  @ApiOperation({
    summary: '[BTL2 2.1 & 3.1] Xóa phim qua Stored Procedure sp_delete_movie',
  })
  deleteViaProcedure(@Param('id', new ParseUUIDPipe()) id: string) {
    return this.moviesService.deleteMovieViaProcedure(id);
  }

  @Public()
  @Get('procedure/list-with-formats')
  @ApiOperation({
    summary: '[BTL2 2.3 & 3.2] Danh sách phim kèm định dạng chiếu (JOIN nhiều bảng, WHERE, ORDER BY)',
  })
  getMoviesWithFormats(@Query() query: QueryMovieWithFormatsDto) {
    return this.moviesService.getMoviesWithFormatsViaProcedure(query);
  }

  @Public()
  @Get('procedure/performance-report')
  @ApiOperation({
    summary: '[BTL2 2.3 & 3.2] Báo cáo doanh thu & suất chiếu theo phim (GROUP BY, HAVING, ORDER BY)',
  })
  getMoviePerformanceReport(@Query() query: QueryMoviePerformanceDto) {
    return this.moviesService.getMoviePerformanceReportViaProcedure(query);
  }

  @Public()
  @Get('function/:id/price-range')
  @ApiOperation({
    summary: '[BTL2 2.4 & 3.3] Ước tính khoảng giá vé của phim (CURSOR + LOOP + IF)',
  })
  estimatePriceRange(
    @Param('id', new ParseUUIDPipe()) id: string,
    @Query() query: QueryPriceRangeDto,
  ) {
    return this.moviesService.estimateMoviePriceRangeViaFunction(
      id,
      query.seat_surcharge ?? 0,
    );
  }

  @Public()
  @Get('function/format/:formatId/performance')
  @ApiOperation({
    summary: '[BTL2 2.4 & 3.3] Đánh giá hiệu quả khai thác định dạng chiếu theo năm (CURSOR + LOOP + IF)',
  })
  evaluateFormatPerformance(
    @Param('formatId', new ParseUUIDPipe()) formatId: string,
    @Query() query: QueryFormatPerformanceDto,
  ) {
    return this.moviesService.evaluateFormatPerformanceViaFunction(
      formatId,
      query.year,
    );
  }

  @Get(':id')
  findOne(@Param('id', new ParseUUIDPipe()) id: string) {
    return this.moviesService.findOne(id);
  }
}

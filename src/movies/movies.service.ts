import {
  BadRequestException,
  ConflictException,
  Injectable,
  InternalServerErrorException,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { CreateMovieDto, ListMoviesDto } from './dto/movies.dto';
import {
  CreateMovieProcedureDto,
  QueryMoviePerformanceDto,
  QueryMovieWithFormatsDto,
  UpdateMovieProcedureDto,
} from './dto/movie-procedure.dto';
import { Repository } from 'typeorm';
import { pagination } from '@/utils/common/handle';
import { EMovieStatus, MovieEntity } from '@/entities/movie.entity';
import { FormatEntity } from '@/entities/format.entity';
import { InjectRepository } from '@nestjs/typeorm';

@Injectable()
export class MoviesService {
  private readonly logger = new Logger(MoviesService.name);

  constructor(
    @InjectRepository(MovieEntity)
    private readonly movieRepository: Repository<MovieEntity>,
    @InjectRepository(FormatEntity)
    private readonly formatRepository: Repository<FormatEntity>,
  ) {}

  private handleDbError(context: string, error: any): never {
    const msg: string = error?.driverError?.message || error?.message || 'Lỗi cơ sở dữ liệu';
    const pgCode: string | undefined = error?.driverError?.code || error?.code;
    this.logger.error(`[${context}] (${pgCode ?? 'N/A'}): ${msg}`);

    if (msg.includes('Không tìm thấy')) {
      throw new NotFoundException(msg);
    }
    if (pgCode === '23505' || msg.includes('đã tồn tại')) {
      throw new ConflictException(msg);
    }
    if (
      pgCode === 'P0001' ||
      pgCode === '22P02' ||
      pgCode === '23503' ||
      pgCode === '23514'
    ) {
      throw new BadRequestException(msg);
    }
    throw new InternalServerErrorException(`Lỗi hệ thống khi thực thi ${context}: ${msg}`);
  }

  async listMovies(dto: ListMoviesDto) {
    const qb = this.movieRepository.createQueryBuilder('m');
    return pagination<MovieEntity>(qb, dto);
  }

  async findOne(id: string) {
    return this.movieRepository.findOne({
      where: { id },
      relations: { formats: true },
    });
  }

  async createMovie(dto: CreateMovieDto) {
    const formats = await this.formatRepository
      .createQueryBuilder('mf')
      .where('mf.id IN (:...ids)', { ids: dto.format_ids })
      .getMany();
    if (formats.length !== dto.format_ids.length) {
      throw new BadRequestException('Invalid format');
    }
    const movie = this.movieRepository.create({
      title: dto.name,
      description: dto.description ?? '',
      duration_minutes: dto.duration_minutes,
      age_rating: dto.rated,
      original_language: dto.languages?.[0] ?? 'vi',
      director: dto.directors?.join(', '),
      poster_url: dto.poster_url,
      trailer_url: dto.trailer_url,
      status: dto.is_active ? EMovieStatus.NOW_SHOWING : EMovieStatus.INACTIVE,
      release_date: dto.release_date,
      formats,
    });
    return await this.movieRepository.save(movie);
  }

  // BTL2 Muc 2.1 & 3.1: CRUD movie qua Stored Procedures
  async createMovieViaProcedure(dto: CreateMovieProcedureDto) {
    try {
      const result = await this.movieRepository.query(
        `CALL public.sp_insert_movie(
          $1, $2, $3, $4, $5::DATE, $6::DATE, $7, $8, $9, $10, $11,
          $12::TEXT[], $13::TEXT[], $14::UUID[], NULL
        )`,
        [
          dto.title,
          dto.description,
          dto.duration_minutes,
          dto.age_rating,
          dto.release_date,
          dto.end_date ?? null,
          dto.status ?? 'coming_soon',
          dto.original_language ?? 'vi',
          dto.director ?? null,
          dto.poster_url ?? null,
          dto.trailer_url ?? null,
          dto.genres ?? null,
          dto.actors ?? null,
          dto.format_ids ?? null,
        ],
      );
      return {
        message: 'Tạo phim thành công qua Stored Procedure',
        id: result?.[0]?.p_new_id ?? null,
      };
    } catch (error) {
      this.handleDbError('sp_insert_movie', error);
    }
  }

  async updateMovieViaProcedure(id: string, dto: UpdateMovieProcedureDto) {
    try {
      await this.movieRepository.query(
        `CALL public.sp_update_movie(
          $1::UUID, $2, $3, $4, $5, $6::DATE, $7::DATE, $8::BOOLEAN,
          $9, $10, $11, $12, $13
        )`,
        [
          id,
          dto.title ?? null,
          dto.description ?? null,
          dto.duration_minutes ?? null,
          dto.age_rating ?? null,
          dto.release_date ?? null,
          dto.end_date ?? null,
          dto.clear_end_date ?? false,
          dto.status ?? null,
          dto.original_language ?? null,
          dto.director ?? null,
          dto.poster_url ?? null,
          dto.trailer_url ?? null,
        ],
      );
      return { message: `Cập nhật phim ${id} thành công qua Stored Procedure` };
    } catch (error) {
      this.handleDbError('sp_update_movie', error);
    }
  }

  async deleteMovieViaProcedure(id: string) {
    try {
      await this.movieRepository.query(`CALL public.sp_delete_movie($1::UUID)`, [id]);
      return { message: `Xóa phim ${id} thành công qua Stored Procedure` };
    } catch (error) {
      this.handleDbError('sp_delete_movie', error);
    }
  }

  // BTL2 Muc 2.3 & 3.2: Truy van hien thi qua Stored Procedures
  async getMoviesWithFormatsViaProcedure(query: QueryMovieWithFormatsDto) {
    try {
      return await this.movieRepository.manager.transaction(async (manager) => {
        await manager.query(
          `CALL public.sp_get_movies_with_formats($1, $2, $3, $4, $5, 'cur_movies_formats')`,
          [
            query.keyword?.trim() || null,
            query.age_rating?.trim() || null,
            query.format_name?.trim() || null,
            query.status?.trim() || null,
            query.sort_by ?? 'release_desc',
          ],
        );
        return await manager.query(`FETCH ALL FROM "cur_movies_formats"`);
      });
    } catch (error) {
      this.handleDbError('sp_get_movies_with_formats', error);
    }
  }

  async getMoviePerformanceReportViaProcedure(query: QueryMoviePerformanceDto) {
    try {
      return await this.movieRepository.manager.transaction(async (manager) => {
        await manager.query(
          `CALL public.sp_report_movie_performance($1, $2, $3::TIMESTAMPTZ, $4::TIMESTAMPTZ, $5, $6, 'cur_movie_report')`,
          [
            query.age_rating?.trim() || null,
            query.format_name?.trim() || null,
            query.from_date ?? null,
            query.to_date ?? null,
            query.min_formats ?? 0,
            query.min_revenue ?? 0,
          ],
        );
        return await manager.query(`FETCH ALL FROM "cur_movie_report"`);
      });
    } catch (error) {
      this.handleDbError('sp_report_movie_performance', error);
    }
  }

  // BTL2 Muc 2.4 & 3.3: Goi 2 Functions (CURSOR + LOOP + IF)
  async estimateMoviePriceRangeViaFunction(movieId: string, seatSurcharge = 0) {
    try {
      const result = await this.movieRepository.query(
        `SELECT * FROM public.fn_estimate_movie_ticket_price_range($1::UUID, $2::NUMERIC)`,
        [movieId, seatSurcharge],
      );
      return result[0] ?? null;
    } catch (error) {
      this.handleDbError('fn_estimate_movie_ticket_price_range', error);
    }
  }

  async evaluateFormatPerformanceViaFunction(formatId: string, year: number) {
    try {
      const result = await this.movieRepository.query(
        `SELECT * FROM public.fn_evaluate_format_performance($1::UUID, $2::INT)`,
        [formatId, year],
      );
      return result[0] ?? null;
    } catch (error) {
      this.handleDbError('fn_evaluate_format_performance', error);
    }
  }
}

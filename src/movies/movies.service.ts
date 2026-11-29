import { BadRequestException, Injectable, Logger } from '@nestjs/common';
import { CreateMovieDto, ListMoviesDto } from './dto/movies.dto';
import {
  CreateMovieProcedureDto,
  QueryMoviePerformanceDto,
  QueryMovieWithFormatsDto,
  UpdateMovieProcedureDto,
} from './dto/movie-procedure.dto';
import { Repository } from 'typeorm';
import { pagination } from '@/utils/common/handle';
import { MovieEntity } from '@/entities/movie.entity';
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

  async listMovies(dto: ListMoviesDto) {
    const qb = this.movieRepository.createQueryBuilder('m');

    return pagination<MovieEntity>(qb, dto);
  }

  async findOne(id: string) {
    const movie = await this.movieRepository.findOne({
      where: { id },
      relations: {
        formats: true,
      },
    });
    return movie;
  }

  async createMovie(dto: CreateMovieDto) {
    const formats = await this.formatRepository
      .createQueryBuilder('mf')
      .where('mf.id IN (:...ids)', { ids: dto.format_ids })
      .getMany();
    if (formats.length != dto.format_ids.length) {
      throw new BadRequestException('Invalid format');
    }
    const movie = this.movieRepository.create({
      actors: dto.actors,
      duration: dto.duration_minutes,
      genres: dto.genres,
      rated: dto.rated,
      release_date: dto.release_date,
      countries: dto.countries,
      description: dto.description,
      display_order: dto.display_order,
      name: dto.name,
      poster_url: dto.poster_url,
      formats: formats,
      directors: dto.directors,
      is_active: true,
      trailer_url: dto.trailer_url,
    });
    return await this.movieRepository.save(movie);
  }

  // BTL2 Muc 2.1 & 3.1: CRUD movie qua Stored Procedures
  async createMovieViaProcedure(dto: CreateMovieProcedureDto) {
    try {
      const result = await this.movieRepository.query(
        `CALL sp_insert_movie($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, NULL)`,
        [
          dto.name,
          dto.description,
          dto.duration,
          dto.rated,
          dto.release_date,
          dto.is_active ?? true,
          dto.display_order ?? 0,
          dto.languages ?? 'vi',
          dto.countries ?? null,
          dto.genres ?? null,
          dto.directors ?? null,
          dto.actors ?? null,
          dto.trailer_url ?? null,
          dto.poster_url ?? null,
          dto.format_ids ?? null,
        ],
      );
      return {
        message: 'Tạo phim thành công qua Stored Procedure',
        id: result?.[0]?.p_new_id ?? null,
      };
    } catch (error) {
      this.logger.error(`Lỗi sp_insert_movie: ${error.message}`);
      throw new BadRequestException(error.message);
    }
  }

  async updateMovieViaProcedure(id: string, dto: UpdateMovieProcedureDto) {
    try {
      await this.movieRepository.query(
        `CALL sp_update_movie($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)`,
        [
          id,
          dto.name ?? null,
          dto.description ?? null,
          dto.duration ?? null,
          dto.rated ?? null,
          dto.release_date ?? null,
          dto.is_active ?? null,
          dto.display_order ?? null,
          dto.languages ?? null,
          dto.countries ?? null,
          dto.genres ?? null,
          dto.directors ?? null,
          dto.actors ?? null,
          dto.trailer_url ?? null,
          dto.poster_url ?? null,
        ],
      );
      return { message: `Cập nhật phim ${id} thành công qua Stored Procedure` };
    } catch (error) {
      this.logger.error(`Lỗi sp_update_movie: ${error.message}`);
      throw new BadRequestException(error.message);
    }
  }

  async deleteMovieViaProcedure(id: string) {
    try {
      await this.movieRepository.query(`CALL sp_delete_movie($1)`, [id]);
      return { message: `Xóa phim ${id} thành công qua Stored Procedure` };
    } catch (error) {
      this.logger.error(`Lỗi sp_delete_movie: ${error.message}`);
      throw new BadRequestException(error.message);
    }
  }

  // BTL2 Muc 2.3 & 3.2: Truy van hien thi qua Stored Procedures
  async getMoviesWithFormatsViaProcedure(query: QueryMovieWithFormatsDto) {
    try {
      return await this.movieRepository.manager.transaction(async (manager) => {
        await manager.query(
          `CALL sp_get_movies_with_formats($1, $2, $3, $4, $5, 'cur_movies_formats')`,
          [
            query.keyword ?? null,
            query.rated ?? null,
            query.format_name ?? null,
            query.is_active ?? null,
            query.sort_by ?? 'release_desc',
          ],
        );
        return await manager.query(`FETCH ALL FROM "cur_movies_formats"`);
      });
    } catch (error) {
      this.logger.error(`Lỗi sp_get_movies_with_formats: ${error.message}`);
      throw new BadRequestException(error.message);
    }
  }

  async getMoviePerformanceReportViaProcedure(query: QueryMoviePerformanceDto) {
    try {
      return await this.movieRepository.manager.transaction(async (manager) => {
        await manager.query(
          `CALL sp_report_movie_performance($1, $2, $3, $4, $5, $6, 'cur_movie_report')`,
          [
            query.rated ?? null,
            query.format_name ?? null,
            query.from_date ?? null,
            query.to_date ?? null,
            query.min_formats ?? 0,
            query.min_revenue ?? 0,
          ],
        );
        return await manager.query(`FETCH ALL FROM "cur_movie_report"`);
      });
    } catch (error) {
      this.logger.error(`Lỗi sp_report_movie_performance: ${error.message}`);
      throw new BadRequestException(error.message);
    }
  }

  // BTL2 Muc 2.4 & 3.3: Goi 2 Functions (CURSOR + LOOP + IF)
  async estimateMoviePriceRangeViaFunction(
    movieId: string,
    seatSurcharge = 0,
  ) {
    try {
      const result = await this.movieRepository.query(
        `SELECT * FROM fn_estimate_movie_ticket_price_range($1, $2)`,
        [movieId, seatSurcharge],
      );
      return result[0] ?? null;
    } catch (error) {
      this.logger.error(`Lỗi fn_estimate_movie_ticket_price_range: ${error.message}`);
      throw new BadRequestException(error.message);
    }
  }

  async evaluateFormatPerformanceViaFunction(formatId: string, year: number) {
    try {
      const result = await this.movieRepository.query(
        `SELECT * FROM fn_evaluate_format_performance($1, $2)`,
        [formatId, year],
      );
      return result[0] ?? null;
    } catch (error) {
      this.logger.error(`Lỗi fn_evaluate_format_performance: ${error.message}`);
      throw new BadRequestException(error.message);
    }
  }
}

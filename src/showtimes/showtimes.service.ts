import {
  BadRequestException,
  ConflictException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { ShowtimeEntity } from '../entities/showtime.entity';
import {
  CreateShowtimeProcedureDto,
  FreeSlotQueryDto,
  SearchShowtimeDto,
  SHOWTIME_SORT_FIELDS,
  StatByMovieDto,
  UpdateShowtimeProcedureDto,
} from './dto/showtime-procedure.dto';

@Injectable()
export class ShowtimesService {
  private readonly logger = new Logger(ShowtimesService.name);

  constructor(
    @InjectRepository(ShowtimeEntity)
    private readonly showtimeRepository: Repository<ShowtimeEntity>,
  ) {}

  /**
   * Lỗi RAISE EXCEPTION trong DB được trả nguyên văn cho client (thông báo cụ thể),
   * kèm mã HTTP phù hợp:
   *   400 - dữ liệu nhập sai (lỗi nhập liệu, sai kiểu dữ liệu, vi phạm CHECK / NOT NULL)
   *   404 - không tìm thấy bản ghi (suất chiếu không tồn tại / đã bị xóa)
   *   409 - xung đột nghiệp vụ (trùng lịch phòng, suất đã có vé, không được xóa...)
   * @param missingRefAsBadRequest true khi thêm/sửa: id phim/phòng không tồn tại là lỗi nhập liệu (400), không phải 404.
   */
  private fail(proc: string, error: any, missingRefAsBadRequest = false): never {
    const message: string = error?.message ?? `Lỗi khi gọi ${proc}`;
    const code: string | undefined = error?.code ?? error?.driverError?.code;
    this.logger.error(`Lỗi ${proc}: ${message}`);

    // Mã lỗi chuẩn của PostgreSQL
    if (code && ['22P02', '22007', '22003', '23502', '23514'].includes(code)) {
      throw new BadRequestException(message);
    }
    if (code && ['23503', '23505'].includes(code)) {
      throw new ConflictException(message);
    }
    // Lỗi do RAISE EXCEPTION (mã P0001): phân loại theo nội dung thông báo
    if (/^Lỗi nhập liệu/i.test(message)) {
      throw new BadRequestException(message);
    }
    if (/không tồn tại|đã bị xóa/i.test(message)) {
      if (missingRefAsBadRequest) throw new BadRequestException(message);
      throw new NotFoundException(message);
    }
    throw new ConflictException(message);
  }

  // ===========================================================================
  // BTL2 MỤC 2.1 & 3.1: GỌI STORED PROCEDURES INSERT / UPDATE / DELETE
  // ===========================================================================

  async createViaProcedure(dto: CreateShowtimeProcedureDto): Promise<{ message: string; id: string }> {
    try {
      const rows = await this.showtimeRepository.query(
        `CALL sp_insert_showtime($1::uuid, $2::uuid, $3::timestamptz, $4::timestamptz,
                                 $5::text, $6::text, $7::numeric, $8::text, NULL::uuid)`,
        [
          dto.movie_id,
          dto.room_id,
          dto.start_time,
          dto.end_time ?? null,
          dto.language ?? 'vi',
          dto.subtitle_type ?? null,
          dto.base_price ?? 90000,
          dto.status ?? 'upcoming',
        ],
      );
      const id = rows?.[0]?.p_new_id ?? rows?.p_new_id ?? null;
      return { message: 'Tạo suất chiếu thành công qua Stored Procedure', id };
    } catch (error) {
      this.fail('sp_insert_showtime', error, true);
    }
  }

  async updateViaProcedure(id: string, dto: UpdateShowtimeProcedureDto): Promise<{ message: string }> {
    try {
      await this.showtimeRepository.query(
        `CALL sp_update_showtime($1::uuid, $2::uuid, $3::uuid, $4::timestamptz, $5::timestamptz,
                                 $6::text, $7::text, $8::numeric, $9::text, $10::boolean)`,
        [
          id,
          dto.movie_id,
          dto.room_id,
          dto.start_time,
          dto.end_time,
          dto.language,
          dto.subtitle_type ?? null,
          dto.base_price,
          dto.status,
          dto.is_active ?? true,
        ],
      );
      return { message: `Cập nhật suất chiếu ${id} thành công qua Stored Procedure` };
    } catch (error) {
      this.fail('sp_update_showtime', error, true);
    }
  }

  async deleteViaProcedure(id: string): Promise<{ message: string }> {
    try {
      await this.showtimeRepository.query(`CALL sp_delete_showtime($1::uuid)`, [id]);
      return { message: `Xóa suất chiếu ${id} thành công qua Stored Procedure` };
    } catch (error) {
      this.fail('sp_delete_showtime', error);
    }
  }

  // ===========================================================================
  // BTL2 MỤC 2.3 & 3.2: GỌI STORED PROCEDURES TRUY VẤN DỮ LIỆU
  // ===========================================================================

  async searchViaProcedure(q: SearchShowtimeDto): Promise<any[]> {
    // Chỉ cho phép sắp xếp theo cột nằm trong danh sách trắng (tránh SQL injection)
    const sortBy = SHOWTIME_SORT_FIELDS.includes(q.sort_by as any) ? q.sort_by : 'start_time';
    const sortDir = q.sort_dir === 'DESC' ? 'DESC' : 'ASC';
    // Ô tìm kiếm để trống ("" hoặc chỉ có khoảng trắng) -> NULL = không lọc theo điều kiện đó
    const blank = (v?: string | null) => (v === undefined || v === null || v.trim() === '' ? null : v.trim());
    try {
      return await this.showtimeRepository.query(
        `SELECT * FROM sp_search_showtimes($1::text, $2::uuid, $3::uuid, $4::timestamptz,
                                           $5::timestamptz, $6::text, $7::numeric)
         ORDER BY ${sortBy} ${sortDir}`,
        [
          blank(q.keyword),
          blank(q.cinema_id),
          blank(q.room_id),
          blank(q.from),
          blank(q.to),
          blank(q.status),
          q.max_price ?? null,
        ],
      );
    } catch (error) {
      this.fail('sp_search_showtimes', error);
    }
  }

  async statByMovieViaProcedure(q: StatByMovieDto): Promise<any[]> {
    try {
      const rows = await this.showtimeRepository.query(
        `SELECT * FROM sp_stat_showtimes_by_movie($1::timestamptz, $2::timestamptz, $3::uuid, $4::int, $5::numeric)`,
        [q.from ?? null, q.to ?? null, q.cinema_id ?? null, q.min_showtimes ?? 1, q.min_revenue ?? 0],
      );
      // COUNT/SUM trả về chuỗi (bigint/numeric) -> đổi sang số cho client
      return rows.map((r: any) => ({
        ...r,
        total_showtimes: Number(r.total_showtimes),
        tickets_sold: Number(r.tickets_sold),
        revenue: Number(r.revenue),
      }));
    } catch (error) {
      this.fail('sp_stat_showtimes_by_movie', error);
    }
  }

  // ===========================================================================
  // BTL2 MỤC 2.4 & 3.3: GỌI FUNCTIONS (CURSOR + LOOP + IF)
  // ===========================================================================

  async revenueViaFunction(id: string, includePending = false): Promise<{ showtime_id: string; revenue: number }> {
    try {
      const rows = await this.showtimeRepository.query(
        `SELECT fn_showtime_revenue($1::uuid, $2::boolean) AS revenue`,
        [id, includePending],
      );
      return { showtime_id: id, revenue: Number(rows[0]?.revenue ?? 0) };
    } catch (error) {
      this.fail('fn_showtime_revenue', error);
    }
  }

  async freeSlotViaFunction(q: FreeSlotQueryDto): Promise<{ room_id: string; date: string; free_slot: string | null }> {
    try {
      const rows = await this.showtimeRepository.query(
        `SELECT fn_find_next_free_slot($1::uuid, $2::date, $3::int) AS free_slot`,
        [q.room_id, q.date, q.duration_minutes ?? 120],
      );
      return { room_id: q.room_id, date: q.date, free_slot: rows[0]?.free_slot ?? null };
    } catch (error) {
      this.fail('fn_find_next_free_slot', error);
    }
  }
}

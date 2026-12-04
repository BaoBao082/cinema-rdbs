import {
  BadRequestException,
  ConflictException,
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { DataSource } from 'typeorm';
import {
  CreateCinemaProcedureDto,
  ReportCinemaCapacityQueryDto,
  SearchCinemaRoomsQueryDto,
  UpdateCinemaProcedureDto,
} from './dto/cinema-procedure.dto';

@Injectable()
export class CinemaService {
  constructor(private readonly dataSource: DataSource) {}

  private handlePgError(error: any): never {
    const pgError = error?.driverError ?? error;
    const message: string = pgError?.message || 'Lỗi xử lý cơ sở dữ liệu.';
    const detail: string = pgError?.detail || '';
    const code: string | undefined = pgError?.code;

    if (code === '23505' || message.includes('Lỗi trùng lặp')) {
      throw new ConflictException(message);
    }
    if (
      code === '23503' &&
      (message.includes('still referenced') || detail.includes('still referenced'))
    ) {
      throw new ConflictException(
        `Không thể xóa vì bản ghi đang được tham chiếu: ${detail || message}`,
      );
    }
    if (message.includes('Không tìm thấy') || message.includes('không tồn tại')) {
      throw new NotFoundException(message);
    }
    if (
      code === 'P0001' ||
      code === '23514' ||
      code === '22P02' ||
      code === '23503'
    ) {
      throw new BadRequestException(message);
    }

    throw new InternalServerErrorException(message);
  }

  private async executeRefCursorProcedure<T = Record<string, any>>(
    callSql: string,
    params: any[],
    cursorName: string,
  ): Promise<T[]> {
    const queryRunner = this.dataSource.createQueryRunner();
    await queryRunner.connect();
    await queryRunner.startTransaction();

    try {
      await queryRunner.query(callSql, params);
      const rows: T[] = await queryRunner.query(`FETCH ALL FROM "${cursorName}"`);
      await queryRunner.query(`CLOSE "${cursorName}"`);
      await queryRunner.commitTransaction();
      return rows;
    } catch (error) {
      await queryRunner.rollbackTransaction();
      this.handlePgError(error);
    } finally {
      await queryRunner.release();
    }
  }

  async findAll() {
    try {
      return await this.dataSource.query(`
        SELECT
          id, name, phone, address, ward, city, fax, hotline,
          image_urls, description, lat, long, link_ggmap, is_active,
          total_rooms, total_capacity, created_at, updated_at
        FROM public.cinema
        WHERE deleted_at IS NULL
        ORDER BY total_capacity DESC, name ASC
      `);
    } catch (error) {
      this.handlePgError(error);
    }
  }

  // Mục 2.1.1: sp_insert_cinema
  async insertCinema(dto: CreateCinemaProcedureDto) {
    try {
      const result = await this.dataSource.query(
        `CALL public.sp_insert_cinema(
          $1::varchar, $2::varchar, $3::varchar, $4::varchar, $5::varchar,
          $6::varchar, $7::varchar, $8::varchar[], $9::text,
          $10::double precision, $11::double precision, $12::varchar,
          $13::boolean, NULL::uuid
        )`,
        [
          dto.name,
          dto.phone,
          dto.address,
          dto.ward ?? null,
          dto.city ?? null,
          dto.fax ?? null,
          dto.hotline ?? null,
          dto.image_urls ?? null,
          dto.description ?? null,
          dto.lat ?? null,
          dto.long ?? null,
          dto.link_ggmap ?? null,
          dto.is_active ?? true,
        ],
      );

      const newId = result?.[0]?.p_new_cinema_id;
      const [created] = await this.dataSource.query(
        `SELECT * FROM public.cinema WHERE id = $1::uuid`,
        [newId],
      );

      return {
        message: 'Thêm mới cụm rạp thành công.',
        cinema_id: newId,
        data: created ?? null,
      };
    } catch (error) {
      this.handlePgError(error);
    }
  }

  // Mục 2.1.2: sp_update_cinema
  async updateCinema(cinemaId: string, dto: UpdateCinemaProcedureDto) {
    try {
      await this.dataSource.query(
        `CALL public.sp_update_cinema(
          $1::uuid, $2::varchar, $3::varchar, $4::varchar, $5::varchar,
          $6::varchar, $7::varchar, $8::varchar, $9::varchar[], $10::text,
          $11::double precision, $12::double precision, $13::varchar,
          $14::boolean
        )`,
        [
          cinemaId,
          dto.name ?? null,
          dto.phone ?? null,
          dto.address ?? null,
          dto.ward ?? null,
          dto.city ?? null,
          dto.fax ?? null,
          dto.hotline ?? null,
          dto.image_urls ?? null,
          dto.description ?? null,
          dto.lat ?? null,
          dto.long ?? null,
          dto.link_ggmap ?? null,
          dto.is_active ?? null,
        ],
      );

      const [updated] = await this.dataSource.query(
        `SELECT * FROM public.cinema WHERE id = $1::uuid AND deleted_at IS NULL`,
        [cinemaId],
      );

      return {
        message: 'Cập nhật cụm rạp thành công.',
        data: updated ?? null,
      };
    } catch (error) {
      this.handlePgError(error);
    }
  }

  // Mục 2.1.3: sp_delete_cinema
  async deleteCinema(cinemaId: string, hardDelete = true) {
    try {
      await this.dataSource.query(
        `CALL public.sp_delete_cinema($1::uuid, $2::boolean)`,
        [cinemaId, hardDelete],
      );

      return {
        message: hardDelete
          ? 'Đã xóa cứng cụm rạp thành công.'
          : 'Đã xóa mềm (soft delete) cụm rạp thành công.',
        cinema_id: cinemaId,
        hard_delete: hardDelete,
      };
    } catch (error) {
      this.handlePgError(error);
    }
  }

  // Mục 2.3.1: sp_search_cinema_rooms (REFCURSOR)
  async searchCinemaRooms(query: SearchCinemaRoomsQueryDto) {
    const cursorName = 'cur_cinema_rooms';
    const data = await this.executeRefCursorProcedure(
      `CALL public.sp_search_cinema_rooms(
        $1::varchar, $2::varchar, $3::varchar, $4::boolean,
        $5::varchar, $6::varchar, $7::varchar,
        '${cursorName}'::refcursor
      )`,
      [
        query.city ?? null,
        query.ward ?? null,
        query.room_type ?? null,
        query.is_active ?? null,
        query.search ?? null,
        query.sort_by ?? 'cinema_name',
        query.sort_dir ?? 'ASC',
      ],
      cursorName,
    );

    return {
      total: data.length,
      data,
    };
  }

  // Mục 2.3.2: sp_report_cinema_capacity (REFCURSOR)
  async reportCinemaCapacity(query: ReportCinemaCapacityQueryDto) {
    const cursorName = 'cur_cinema_capacity';
    const data = await this.executeRefCursorProcedure(
      `CALL public.sp_report_cinema_capacity(
        $1::varchar, $2::varchar, $3::int,
        '${cursorName}'::refcursor
      )`,
      [
        query.city ?? null,
        query.room_type ?? null,
        query.min_seats ?? 0,
      ],
      cursorName,
    );

    return {
      total: data.length,
      data,
    };
  }

  // Mục 2.4.1: fn_calc_room_max_revenue
  async calcRoomMaxRevenue(roomId: string, basePrice: number) {
    try {
      const rows = await this.dataSource.query(
        `SELECT * FROM public.fn_calc_room_max_revenue($1::uuid, $2::numeric)`,
        [roomId, basePrice],
      );
      return rows[0] ?? null;
    } catch (error) {
      this.handlePgError(error);
    }
  }

  // Mục 2.4.2: fn_classify_cinema_tier
  async classifyCinemaTier(cinemaId: string) {
    try {
      const rows = await this.dataSource.query(
        `SELECT * FROM public.fn_classify_cinema_tier($1::uuid)`,
        [cinemaId],
      );
      return rows[0] ?? null;
    } catch (error) {
      this.handlePgError(error);
    }
  }
}
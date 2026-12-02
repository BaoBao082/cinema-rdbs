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

    // HELPER: Chuyển lỗi RAISE EXCEPTION từ PostgreSQL sang HTTP Exception

    private handlePgError(error: any): never {
      const pgError = error?.driverError ?? error;
      const message: string = pgError?.message || 'Lỗi xử lý cơ sở dữ liệu.';
      const code: string | undefined = pgError?.code;
  
      // 23505 = unique_violation, P0001 = RAISE EXCEPTION do người dùng ném ra
      if (code === '23505' || message.includes('Lỗi trùng lặp')) {
        throw new ConflictException(message);
      }
      if (message.includes('Không tìm thấy')) {
        throw new NotFoundException(message);
      }
      if (
        code === 'P0001' ||
        code === '23514' || // check_violation
        code === '22P02' || // invalid_text_representation (sai UUID / enum)
        code === '23503'    // foreign_key_violation
      ) {
        throw new BadRequestException(message);
      }
  
      throw new InternalServerErrorException(message);
    }
  

    // HELPER: Thực thi Stored Procedure trả về REFCURSOR bên trong Transaction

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
  
    // DANH SÁCH CỤM RẠP (Raw SQL thuần phục vụ UI / dropdown)

    async findAll() {
      try {
        return await this.dataSource.query(`
          SELECT
            id, name, house_number, street, district, city,
            phone, description, lat, long, is_active, link_ggmap,
            total_rooms, total_capacity, created_at, updated_at
          FROM public.cinema
          WHERE deleted_at IS NULL
          ORDER BY total_capacity DESC, name ASC
        `);
      } catch (error) {
        this.handlePgError(error);
      }
    }
  

    // MỤC 2.1: CRUD STORED PROCEDURES (INSERT / UPDATE / DELETE)

    async insertCinema(dto: CreateCinemaProcedureDto) {
      try {
        const result = await this.dataSource.query(
          `CALL public.sp_insert_cinema($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, NULL)`,
          [
            dto.name,
            dto.house_number,
            dto.street,
            dto.district,
            dto.city,
            dto.phone,
            dto.description ?? null,
            dto.lat ?? null,
            dto.long ?? null,
            dto.is_active ?? true,
            dto.link_ggmap ?? null,
          ],
        );
  
        const newId = result?.[0]?.p_new_cinema_id;
        const [created] = await this.dataSource.query(
          `SELECT * FROM public.cinema WHERE id = $1`,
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
  
    async updateCinema(cinemaId: string, dto: UpdateCinemaProcedureDto) {
      try {
        await this.dataSource.query(
          `CALL public.sp_update_cinema($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)`,
          [
            cinemaId,
            dto.name ?? null,
            dto.house_number ?? null,
            dto.street ?? null,
            dto.district ?? null,
            dto.city ?? null,
            dto.phone ?? null,
            dto.description ?? null,
            dto.lat ?? null,
            dto.long ?? null,
            dto.is_active ?? null,
            dto.link_ggmap ?? null,
          ],
        );
  
        const [updated] = await this.dataSource.query(
          `SELECT * FROM public.cinema WHERE id = $1 AND deleted_at IS NULL`,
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
  
    async deleteCinema(cinemaId: string, hardDelete = true) {
      try {
        await this.dataSource.query(
          `CALL public.sp_delete_cinema($1, $2)`,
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
  

    // MỤC 2.3: QUERY STORED PROCEDURES (REFCURSOR)

    async searchCinemaRooms(query: SearchCinemaRoomsQueryDto) {
      const cursorName = 'cur_cinema_rooms';
      const data = await this.executeRefCursorProcedure(
        `CALL public.sp_search_cinema_rooms($1, $2, $3, $4, $5, $6, $7, $8, '${cursorName}')`,
        [
          query.city ?? null,
          query.district ?? null,
          query.room_type ?? null,
          query.status ?? null,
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
  
    async reportCinemaCapacity(query: ReportCinemaCapacityQueryDto) {
      const cursorName = 'cur_cinema_capacity';
      const data = await this.executeRefCursorProcedure(
        `CALL public.sp_report_cinema_capacity($1, $2, $3, '${cursorName}')`,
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

    // MỤC 2.4: FUNCTIONS (CURSOR + LOOP + IF)

    async calcRoomMaxRevenue(cinemaId: string, roomNo: number, basePrice: number) {
      try {
        const rows = await this.dataSource.query(
          `SELECT * FROM public.fn_calc_room_max_revenue($1, $2, $3)`,
          [cinemaId, roomNo, basePrice],
        );
        return rows[0] ?? null;
      } catch (error) {
        this.handlePgError(error);
      }
    }
  
    async classifyCinemaTier(cinemaId: string) {
      try {
        const rows = await this.dataSource.query(
          `SELECT * FROM public.fn_classify_cinema_tier($1)`,
          [cinemaId],
        );
        return rows[0] ?? null;
      } catch (error) {
        this.handlePgError(error);
      }
    }
  }
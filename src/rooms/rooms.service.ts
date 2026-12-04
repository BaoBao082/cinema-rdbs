import {
  BadRequestException,
  ConflictException,
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { DataSource } from 'typeorm';
import {
  CreateRoomDto,
  CreateSeatDto,
  ListRoomsQueryDto,
  UpdateRoomDto,
  UpdateSeatDto,
  UpdateSeatTypeDto,
} from './rooms.dto';

@Injectable()
export class RoomsService {
  constructor(private readonly dataSource: DataSource) {}

  private handlePgError(error: any): never {
    const pgError = error?.driverError ?? error;
    const message: string = pgError?.message || 'Lỗi xử lý cơ sở dữ liệu.';
    const detail: string = pgError?.detail || '';
    const code: string | undefined = pgError?.code;

    if (code === '23505') {
      throw new ConflictException(`Lỗi trùng lặp dữ liệu: ${message}`);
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

  private async getRoomAndCinemaStats(roomId: string) {
    const [stats] = await this.dataSource.query(
      `
      SELECT
        r.id              AS room_id,
        r.name            AS room_name,
        r.room_type::TEXT AS room_type,
        r.total_seats     AS room_total_seats,
        c.id              AS cinema_id,
        c.name            AS cinema_name,
        c.total_rooms     AS cinema_total_rooms,
        c.total_capacity  AS cinema_total_capacity
      FROM public.room r
      INNER JOIN public.cinema c ON c.id = r.cinema_id
      WHERE r.id         = $1::uuid
        AND r.deleted_at IS NULL
        AND c.deleted_at IS NULL
      `,
      [roomId],
    );
    return stats ?? null;
  }

  // ==================== SEAT TYPES (5 HẠNG GHẾ, 4 MÃ CODE EERD) ====================

  async listSeatTypes() {
    try {
      return await this.dataSource.query(`
        SELECT
          id, name, code::TEXT AS code, surcharge, color,
          description, is_active, created_at, updated_at
        FROM public.seat_type
        WHERE deleted_at IS NULL
        ORDER BY surcharge ASC, name ASC
      `);
    } catch (error) {
      this.handlePgError(error);
    }
  }

  async updateSeatType(seatTypeId: string, dto: UpdateSeatTypeDto) {
    try {
      const [existing] = await this.dataSource.query(
        `SELECT * FROM public.seat_type WHERE id = $1::uuid AND deleted_at IS NULL`,
        [seatTypeId],
      );
      if (!existing) {
        throw new NotFoundException(
          `Không tìm thấy loại ghế ID "${seatTypeId}".`,
        );
      }

      const [updated] = await this.dataSource.query(
        `
        UPDATE public.seat_type
        SET name        = COALESCE($2::varchar, name),
            surcharge   = COALESCE($3::numeric, surcharge),
            color       = COALESCE($4::varchar, color),
            description = COALESCE($5::text, description),
            is_active   = COALESCE($6::boolean, is_active)
        WHERE id = $1::uuid
        RETURNING id, name, code::TEXT AS code, surcharge, color, description, is_active, updated_at
        `,
        [
          seatTypeId,
          dto.name ?? null,
          dto.surcharge ?? null,
          dto.color ?? null,
          dto.description ?? null,
          dto.is_active ?? null,
        ],
      );

      return {
        message: 'Cập nhật loại ghế thành công.',
        data: updated,
      };
    } catch (error) {
      if (error instanceof NotFoundException) throw error;
      this.handlePgError(error);
    }
  }

  // ==================== ROOMS (3 LOẠI PHÒNG EERD) ====================

  async listRooms(query: ListRoomsQueryDto) {
    try {
      const cinemaId = query.cinema_id?.trim() || null;
      const roomType = query.room_type?.trim().toLowerCase() || null;

      const rows = await this.dataSource.query(
        `
        SELECT
          r.id,
          r.name,
          r.room_type::TEXT AS room_type,
          r.total_seats,
          r.cinema_id,
          c.name            AS cinema_name,
          c.city,
          r.created_at,
          r.updated_at
        FROM public.room r
        INNER JOIN public.cinema c ON c.id = r.cinema_id
        WHERE r.deleted_at IS NULL
          AND c.deleted_at IS NULL
          AND ($1::uuid IS NULL OR r.cinema_id = $1::uuid)
          AND (NULLIF(trim($2::varchar), '') IS NULL OR r.room_type::TEXT = lower(trim($2::varchar)))
        ORDER BY c.name ASC, r.name ASC
        `,
        [cinemaId, roomType],
      );

      return {
        total: rows.length,
        data: rows,
      };
    } catch (error) {
      this.handlePgError(error);
    }
  }

  async getRoomById(roomId: string) {
    try {
      const [room] = await this.dataSource.query(
        `
        SELECT
          r.id,
          r.name,
          r.room_type::TEXT AS room_type,
          r.total_seats,
          r.cinema_id,
          c.name            AS cinema_name,
          c.address         AS cinema_address,
          r.created_at,
          r.updated_at
        FROM public.room r
        INNER JOIN public.cinema c ON c.id = r.cinema_id
        WHERE r.id         = $1::uuid
          AND r.deleted_at IS NULL
          AND c.deleted_at IS NULL
        `,
        [roomId],
      );

      if (!room) {
        throw new NotFoundException(`Không tìm thấy phòng chiếu ID "${roomId}".`);
      }

      const seatSummary = await this.dataSource.query(
        `
        SELECT
          st.id            AS seat_type_id,
          st.code::TEXT    AS seat_type_code,
          st.name          AS seat_type_name,
          st.surcharge,
          COUNT(s.id)::INT AS seat_count
        FROM public.seat s
        INNER JOIN public.seat_type st ON st.id = s.seat_type_id
        WHERE s.room_id    = $1::uuid
          AND s.deleted_at IS NULL
        GROUP BY st.id, st.code, st.name, st.surcharge
        ORDER BY st.surcharge ASC
        `,
        [roomId],
      );

      return {
        ...room,
        seat_breakdown: seatSummary,
      };
    } catch (error) {
      if (error instanceof NotFoundException) throw error;
      this.handlePgError(error);
    }
  }

  async createRoom(dto: CreateRoomDto) {
    try {
      const [cinema] = await this.dataSource.query(
        `SELECT id, name FROM public.cinema WHERE id = $1::uuid AND deleted_at IS NULL`,
        [dto.cinema_id],
      );
      if (!cinema) {
        throw new NotFoundException(
          `Không tìm thấy cụm rạp ID "${dto.cinema_id}".`,
        );
      }

      const [created] = await this.dataSource.query(
        `
        INSERT INTO public.room (name, cinema_id, room_type)
        VALUES ($1::varchar, $2::uuid, lower(trim($3::varchar))::public.room_room_type_enum)
        RETURNING id, name, cinema_id, room_type::TEXT AS room_type, total_seats, created_at
        `,
        [dto.name.trim(), dto.cinema_id, dto.room_type],
      );

      const stats = await this.getRoomAndCinemaStats(created.id);

      return {
        message: 'Tạo phòng chiếu mới thành công.',
        data: created,
        derived_stats: stats,
      };
    } catch (error) {
      if (error instanceof NotFoundException) throw error;
      this.handlePgError(error);
    }
  }

  async updateRoom(roomId: string, dto: UpdateRoomDto) {
    try {
      const [existing] = await this.dataSource.query(
        `SELECT id FROM public.room WHERE id = $1::uuid AND deleted_at IS NULL`,
        [roomId],
      );
      if (!existing) {
        throw new NotFoundException(`Không tìm thấy phòng chiếu ID "${roomId}".`);
      }

      const [updated] = await this.dataSource.query(
        `
        UPDATE public.room
        SET name      = COALESCE($2::varchar, name),
            room_type = COALESCE(lower(trim($3::varchar))::public.room_room_type_enum, room_type)
        WHERE id = $1::uuid
        RETURNING id, name, cinema_id, room_type::TEXT AS room_type, total_seats, updated_at
        `,
        [roomId, dto.name?.trim() ?? null, dto.room_type ?? null],
      );

      return {
        message: 'Cập nhật phòng chiếu thành công.',
        data: updated,
      };
    } catch (error) {
      if (error instanceof NotFoundException) throw error;
      this.handlePgError(error);
    }
  }

  // Bọc trong QueryRunner transaction để rollback ghế nếu xóa phòng vướng FK (vd: showtime)
  async deleteRoom(roomId: string, hardDelete = false) {
    const queryRunner = this.dataSource.createQueryRunner();
    await queryRunner.connect();
    await queryRunner.startTransaction();

    try {
      const [existing] = await queryRunner.query(
        `SELECT id, name, cinema_id FROM public.room WHERE id = $1::uuid AND deleted_at IS NULL`,
        [roomId],
      );
      if (!existing) {
        throw new NotFoundException(`Không tìm thấy phòng chiếu ID "${roomId}".`);
      }

      if (hardDelete) {
        await queryRunner.query(
          `DELETE FROM public.seat WHERE room_id = $1::uuid`,
          [roomId],
        );
        await queryRunner.query(
          `DELETE FROM public.room WHERE id = $1::uuid`,
          [roomId],
        );
      } else {
        await queryRunner.query(
          `UPDATE public.seat SET deleted_at = now() WHERE room_id = $1::uuid AND deleted_at IS NULL`,
          [roomId],
        );
        await queryRunner.query(
          `UPDATE public.room SET deleted_at = now() WHERE id = $1::uuid`,
          [roomId],
        );
      }

      const [cinemaStats] = await queryRunner.query(
        `SELECT id, name, total_rooms, total_capacity FROM public.cinema WHERE id = $1::uuid`,
        [existing.cinema_id],
      );

      await queryRunner.commitTransaction();

      return {
        message: hardDelete
          ? `Đã xóa cứng phòng "${existing.name}" thành công.`
          : `Đã xóa mềm phòng "${existing.name}" thành công.`,
        room_id: roomId,
        hard_delete: hardDelete,
        cinema_derived_stats: cinemaStats ?? null,
      };
    } catch (error) {
      await queryRunner.rollbackTransaction();
      if (error instanceof NotFoundException) throw error;
      this.handlePgError(error);
    } finally {
      await queryRunner.release();
    }
  }

  // ==================== SEATS (SƠ ĐỒ GHẾ & DEMO TRIGGER) ====================

  async listRoomSeats(roomId: string) {
    try {
      const stats = await this.getRoomAndCinemaStats(roomId);
      if (!stats) {
        throw new NotFoundException(`Không tìm thấy phòng chiếu ID "${roomId}".`);
      }

      const seats = await this.dataSource.query(
        `
        SELECT
          s.id,
          s."row",
          s.col,
          s."row" || s.col   AS seat_label,
          s.seat_type_id,
          st.code::TEXT      AS seat_type_code,
          st.name            AS seat_type_name,
          st.surcharge,
          st.color
        FROM public.seat s
        INNER JOIN public.seat_type st ON st.id = s.seat_type_id
        WHERE s.room_id    = $1::uuid
          AND s.deleted_at IS NULL
        ORDER BY s."row" ASC, s.col::int ASC
        `,
        [roomId],
      );

      return {
        room: stats,
        total_seats: seats.length,
        seats,
      };
    } catch (error) {
      if (error instanceof NotFoundException) throw error;
      this.handlePgError(error);
    }
  }

  async createSeat(roomId: string, dto: CreateSeatDto) {
    try {
      const [created] = await this.dataSource.query(
        `
        INSERT INTO public.seat (room_id, seat_type_id, "row", col)
        VALUES ($1::uuid, $2::uuid, $3::varchar, $4::varchar)
        RETURNING id, room_id, seat_type_id, "row", col, created_at
        `,
        [roomId, dto.seat_type_id, dto.row.trim(), dto.col.trim()],
      );

      const stats = await this.getRoomAndCinemaStats(roomId);

      return {
        message: 'Thêm ghế mới thành công (Trigger đã tự động cộng dồn sức chứa).',
        data: created,
        derived_stats: stats,
      };
    } catch (error) {
      this.handlePgError(error);
    }
  }

  async updateSeat(roomId: string, seatId: string, dto: UpdateSeatDto) {
    try {
      const [existing] = await this.dataSource.query(
        `SELECT id FROM public.seat WHERE id = $1::uuid AND room_id = $2::uuid AND deleted_at IS NULL`,
        [seatId, roomId],
      );
      if (!existing) {
        throw new NotFoundException(
          `Không tìm thấy ghế ID "${seatId}" trong phòng "${roomId}".`,
        );
      }

      const [updated] = await this.dataSource.query(
        `
        UPDATE public.seat
        SET "row"        = COALESCE($3::varchar, "row"),
            col          = COALESCE($4::varchar, col),
            seat_type_id = COALESCE($5::uuid, seat_type_id)
        WHERE id = $1::uuid AND room_id = $2::uuid
        RETURNING id, room_id, seat_type_id, "row", col, updated_at
        `,
        [
          seatId,
          roomId,
          dto.row?.trim() ?? null,
          dto.col?.trim() ?? null,
          dto.seat_type_id ?? null,
        ],
      );

      return {
        message: 'Cập nhật thông tin ghế thành công.',
        data: updated,
      };
    } catch (error) {
      if (error instanceof NotFoundException) throw error;
      this.handlePgError(error);
    }
  }

  async deleteSeat(roomId: string, seatId: string, hardDelete = false) {
    try {
      const [existing] = await this.dataSource.query(
        `SELECT id, "row", col, deleted_at FROM public.seat WHERE id = $1::uuid AND room_id = $2::uuid`,
        [seatId, roomId],
      );
      if (!existing) {
        throw new NotFoundException(
          `Không tìm thấy ghế ID "${seatId}" trong phòng "${roomId}".`,
        );
      }

      if (!hardDelete && existing.deleted_at) {
        throw new NotFoundException(
          `Ghế ${existing.row}${existing.col} (ID "${seatId}") đã bị xóa mềm trước đó.`,
        );
      }

      if (hardDelete) {
        await this.dataSource.query(
          `DELETE FROM public.seat WHERE id = $1::uuid AND room_id = $2::uuid`,
          [seatId, roomId],
        );
      } else {
        await this.dataSource.query(
          `UPDATE public.seat SET deleted_at = now() WHERE id = $1::uuid AND room_id = $2::uuid AND deleted_at IS NULL`,
          [seatId, roomId],
        );
      }

      const stats = await this.getRoomAndCinemaStats(roomId);

      return {
        message: hardDelete
          ? `Đã xóa cứng ghế ${existing.row}${existing.col} (Trigger đã trừ sức chứa).`
          : `Đã xóa mềm ghế ${existing.row}${existing.col} (Trigger đã trừ sức chứa).`,
        seat_id: seatId,
        hard_delete: hardDelete,
        derived_stats: stats,
      };
    } catch (error) {
      if (error instanceof NotFoundException) throw error;
      this.handlePgError(error);
    }
  }

  async restoreSeat(roomId: string, seatId: string) {
    try {
      const [existing] = await this.dataSource.query(
        `SELECT id, "row", col, deleted_at FROM public.seat WHERE id = $1::uuid AND room_id = $2::uuid`,
        [seatId, roomId],
      );
      if (!existing) {
        throw new NotFoundException(
          `Không tìm thấy ghế ID "${seatId}" trong phòng "${roomId}".`,
        );
      }
      if (!existing.deleted_at) {
        throw new BadRequestException(
          `Ghế ${existing.row}${existing.col} hiện đang hoạt động, không cần khôi phục.`,
        );
      }

      const [restored] = await this.dataSource.query(
        `
        UPDATE public.seat
        SET deleted_at = NULL
        WHERE id = $1::uuid AND room_id = $2::uuid
        RETURNING id, room_id, seat_type_id, "row", col, updated_at
        `,
        [seatId, roomId],
      );

      const stats = await this.getRoomAndCinemaStats(roomId);

      return {
        message: `Đã khôi phục ghế ${existing.row}${existing.col} (Trigger đã cộng lại sức chứa).`,
        data: restored,
        derived_stats: stats,
      };
    } catch (error) {
      if (
        error instanceof NotFoundException ||
        error instanceof BadRequestException
      ) {
        throw error;
      }
      this.handlePgError(error);
    }
  }
}
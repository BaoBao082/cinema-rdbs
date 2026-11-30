import {
  BadRequestException,
  ConflictException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { BookingEntity } from '../entities/booking.entity';
import {
  CreateBookingProcedureDto,
  QueryBookingListProcedureDto,
  QueryShowtimeRevenueDto,
  UpdateBookingProcedureDto,
} from './dto/booking-procedure.dto';

@Injectable()
export class BookingsService {
  private readonly logger = new Logger(BookingsService.name);

  constructor(
    @InjectRepository(BookingEntity)
    private readonly bookingRepository: Repository<BookingEntity>,
  ) {}

  private handleDatabaseError(context: string, error: any): never {
    const rawMessage: string =
      error?.driverError?.message ||
      error?.message ||
      'Lỗi cơ sở dữ liệu không xác định';
    this.logger.error(`${context}: ${rawMessage}`);

    if (rawMessage.startsWith('Không tìm thấy')) {
      throw new NotFoundException(rawMessage);
    }
    if (
      rawMessage.startsWith('Lỗi nhập liệu:') ||
      rawMessage.startsWith('Lỗi số tiền:') ||
      rawMessage.startsWith('Lỗi điểm thưởng:') ||
      rawMessage.startsWith('Lỗi tham số:') ||
      rawMessage.startsWith('Lỗi khoảng ngày:') ||
      rawMessage.startsWith('Tham số lọc không hợp lệ:')
    ) {
      throw new BadRequestException(rawMessage);
    }
    throw new ConflictException(rawMessage);
  }

  // ===========================================================================
  // BTL2 MỤC 2.1 & 3.1: GỌI STORED PROCEDURES INSERT / UPDATE / SOFT DELETE
  // ===========================================================================

  async createBookingViaProcedure(
    dto: CreateBookingProcedureDto,
  ): Promise<{ message: string; bookingId: string | null }> {
    try {
      const rows = await this.bookingRepository.query(
        `CALL public.sp_insert_booking($1, $2, $3, $4, $5, $6, $7, $8, NULL)`,
        [
          dto.booking_code,
          dto.user_id,
          dto.showtime_id,
          dto.ticket_total,
          dto.combo_total ?? 0,
          dto.discount_amount ?? 0,
          dto.promotion_id || null,
          dto.points_used ?? 0,
        ],
      );
      return {
        message: `Tạo đơn đặt vé "${dto.booking_code}" thành công qua Stored Procedure`,
        bookingId: rows?.[0]?.p_new_booking_id ?? null,
      };
    } catch (error) {
      this.handleDatabaseError('sp_insert_booking', error);
    }
  }

  async updateBookingViaProcedure(
    id: string,
    dto: UpdateBookingProcedureDto,
  ): Promise<{ message: string }> {
    try {
      await this.bookingRepository.query(
        `CALL public.sp_update_booking($1, $2, $3, $4, $5, $6, $7)`,
        [
          id,
          dto.status || null,
          dto.promotion_id || null,
          dto.clear_promotion ?? false,
          dto.discount_amount ?? null,
          dto.points_used ?? null,
          dto.expired_at || null,
        ],
      );
      return {
        message: `Cập nhật đơn đặt vé ${id} thành công qua Stored Procedure`,
      };
    } catch (error) {
      this.handleDatabaseError('sp_update_booking', error);
    }
  }

  async deleteBookingViaProcedure(id: string): Promise<{ message: string }> {
    try {
      await this.bookingRepository.query(`CALL public.sp_delete_booking($1)`, [
        id,
      ]);
      return {
        message: `Xóa mềm đơn đặt vé ${id} thành công qua Stored Procedure (deleted_at = now())`,
      };
    } catch (error) {
      this.handleDatabaseError('sp_delete_booking', error);
    }
  }

  // ===========================================================================
  // BTL2 MỤC 2.3 & 3.2: GỌI STORED PROCEDURES TRUY VẤN DỮ LIỆU (REFCURSOR)
  // ===========================================================================

  async getBookingListViaProcedure(
    query: QueryBookingListProcedureDto,
  ): Promise<any[]> {
    try {
      return await this.bookingRepository.manager.transaction(
        async (manager) => {
          await manager.query(
            `CALL public.sp_get_user_booking_history($1, $2, $3, $4, $5, 'cur_booking_history')`,
            [
              query.user_id || null,
              query.status || null,
              query.search || null,
              query.sort_by || 'created_at',
              (query.sort_dir || 'DESC').toUpperCase(),
            ],
          );
          return await manager.query(`FETCH ALL FROM "cur_booking_history"`);
        },
      );
    } catch (error) {
      this.handleDatabaseError('sp_get_user_booking_history', error);
    }
  }

  async getShowtimeRevenueReportViaProcedure(
    query: QueryShowtimeRevenueDto,
  ): Promise<any[]> {
    try {
      return await this.bookingRepository.manager.transaction(
        async (manager) => {
          await manager.query(
            `CALL public.sp_report_showtime_revenue($1, $2, $3, $4, 'cur_showtime_revenue')`,
            [
              query.from_date || null,
              query.to_date || null,
              query.min_revenue ?? 0,
              query.movie_name || null,
            ],
          );
          return await manager.query(`FETCH ALL FROM "cur_showtime_revenue"`);
        },
      );
    } catch (error) {
      this.handleDatabaseError('sp_report_showtime_revenue', error);
    }
  }

  // ===========================================================================
  // BTL2 MỤC 2.4 & 3.3: GỌI FUNCTIONS TÍNH TOÁN (CURSOR & LOOP)
  // ===========================================================================

  async auditPromotionViaFunction(
    promotionId: string,
    minBookingAmount = 0,
  ): Promise<any> {
    try {
      const result = await this.bookingRepository.query(
        `SELECT * FROM public.fn_audit_promotion_discount_impact($1, $2)`,
        [promotionId, minBookingAmount],
      );
      return result[0] ?? null;
    } catch (error) {
      this.handleDatabaseError('fn_audit_promotion_discount_impact', error);
    }
  }

  async reconcileDailyPaymentsViaFunction(
    checkDate: string,
    tolerance = 0.01,
  ): Promise<any> {
    try {
      const result = await this.bookingRepository.query(
        `SELECT * FROM public.fn_reconcile_daily_booking_payments($1::DATE, $2)`,
        [checkDate, tolerance],
      );
      return result[0] ?? null;
    } catch (error) {
      this.handleDatabaseError('fn_reconcile_daily_booking_payments', error);
    }
  }
}

import {
  BadRequestException,
  ConflictException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { EntityManager, Repository } from 'typeorm';
import { BookingEntity } from '../entities/booking.entity';
import {
  AddBookingComboDto,
  AddBookingSeatDto,
  CreateBookingPaymentDto,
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

    const badRequestPrefixes = [
      'Lỗi nhập liệu:',
      'Lỗi số tiền:',
      'Lỗi điểm thưởng:',
      'Lỗi tham số:',
      'Lỗi khoảng ngày:',
      'Tham số lọc không hợp lệ:',
      'Lỗi chiết khấu:',
      'Giảm giá vượt trần:',
      'Chưa đạt đơn tối thiểu:',
      'Chuyển trạng thái không hợp lệ:',
      'Chính sách không hoàn hủy:',
      'VI PHẠM ĐỘ TUỔI:',
      'VI PHẠM QUY TẮC',
      'Quá hạn giữ chỗ:',
      'Lỗi thanh toán:',
      'Lỗi thời gian:',
      'Không thể thêm/kích hoạt',
      'SAI PHÒNG CHIẾU:',
      'Khuyến mãi không hợp lệ:',
      'Hết hiệu lực:',
      'Suất chiếu không khả dụng:',
      'Lỗi hội viên:',
    ];

    if (badRequestPrefixes.some((prefix) => rawMessage.startsWith(prefix))) {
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
        `CALL public.sp_insert_booking($1, $2, $3, $4, $5, $6, $7, $8, $9, NULL)`,
        [
          dto.booking_code,
          dto.user_id,
          dto.showtime_id,
          dto.ticket_total ?? 0,
          dto.combo_total ?? 0,
          dto.discount_amount ?? 0,
          dto.promotion_id || null,
          dto.points_used ?? 0,
          dto.invoice_receiver_id || null,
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
          dto.expire_at || null,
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
  // KÍCH HOẠT NGHIỆP VỤ CHỌN GHẾ (EERD), CHỌN COMBO & THANH TOÁN (TEAM_REMINDER)
  // ===========================================================================

  async addSeatToBooking(bookingId: string, dto: AddBookingSeatDto) {
    const [seat] = await this.addSeatsToBooking(bookingId, [dto]);
    return seat;
  }

  async addSeatsToBooking(
    bookingId: string,
    seats: AddBookingSeatDto[],
  ): Promise<Array<{ message: string; ticketNo: number; price: number }>> {
    try {
      return await this.withPendingBooking(bookingId, async (manager) => {
        const [booking] = await manager.query(
          `SELECT b.booking_code, st.base_price
           FROM public.booking b
           JOIN public.showtime st ON st.id = b.showtime_id
           WHERE b.id = $1 AND st.deleted_at IS NULL`,
          [bookingId],
        );
        if (!booking) {
          throw new NotFoundException(`Không tìm thấy suất chiếu của đơn đặt vé ${bookingId}`);
        }

        const [{ next_no: nextTicketNo }] = await manager.query(
          `SELECT COALESCE(MAX(ticket_no), 0) + 1 AS next_no
           FROM public.booking_detail
           WHERE booking_id = $1`,
          [bookingId],
        );
        const addedSeats = [];

        for (const [index, seat] of seats.entries()) {
          const row = seat.row.trim().toUpperCase();
          const [seatType] = await manager.query(
            `SELECT t.surcharge
             FROM public.seat s
             JOIN public.type t ON t.id = s.type_id
             WHERE s.cinema_id = $1 AND s.room_no = $2 AND s."row" = $3
               AND s.col = $4 AND s.deleted_at IS NULL`,
            [seat.cinema_id, seat.room_no, row, seat.col],
          );
          const price = Number(booking.base_price) + Number(seatType?.surcharge ?? 0);
          const ticketNo = Number(nextTicketNo) + index;
          const qrcode = `QR-${booking.booking_code}-${ticketNo}`;

          await manager.query(
            `INSERT INTO public.booking_detail (
               booking_id, ticket_no, price, status, qrcode, cinema_id, room_no, "row", col
             ) VALUES ($1, $2, $3, 'active', $4, $5, $6, $7, $8)`,
            [bookingId, ticketNo, price, qrcode, seat.cinema_id, seat.room_no, row, seat.col],
          );
          addedSeats.push({
            message: `Đã thêm ghế ${row}-${seat.col} (vé #${ticketNo}) và Trigger đã tính lại tổng tiền đơn`,
            ticketNo,
            price,
          });
        }

        return addedSeats;
      });
    } catch (error) {
      if (error instanceof NotFoundException || error instanceof BadRequestException) {
        throw error;
      }
      this.handleDatabaseError('addSeatsToBooking', error);
    }
  }

  private async withPendingBooking<T>(
    bookingId: string,
    action: (manager: EntityManager) => Promise<T>,
  ): Promise<T> {
    return this.bookingRepository.manager.transaction(async (manager) => {
      const [booking] = await manager.query(
        `SELECT status, booking_code
         FROM public.booking
         WHERE id = $1 AND deleted_at IS NULL
         FOR UPDATE`,
        [bookingId],
      );
      if (!booking) {
        throw new NotFoundException(`Không tìm thấy đơn đặt vé ${bookingId}`);
      }
      if (booking.status !== 'pending') {
        throw new BadRequestException(
          `Đơn "${booking.booking_code}" đang ở trạng thái "${booking.status}", chỉ được thay đổi ghế hoặc combo khi đang "pending"!`,
        );
      }
      return action(manager);
    });
  }

  async removeSeatFromBooking(
    bookingId: string,
    ticketNo: number,
  ): Promise<{ message: string }> {
    try {
      return await this.withPendingBooking(bookingId, async (manager) => {
        const [rows] = await manager.query(
          `UPDATE public.booking_detail
           SET status = 'cancelled', deleted_at = now(), updated_at = now()
           WHERE booking_id = $1 AND ticket_no = $2 AND deleted_at IS NULL
           RETURNING "row", col`,
          [bookingId, ticketNo],
        );
        const [seat] = rows;
        if (!seat) {
          throw new NotFoundException(`Không tìm thấy vé #${ticketNo} trong đơn ${bookingId}`);
        }

        return {
          message: `Đã xóa mềm vé #${ticketNo} (ghế ${seat.row}-${seat.col}) và Trigger đã tính lại tổng tiền đơn`,
        };
      });
    } catch (error) {
      if (error instanceof NotFoundException || error instanceof BadRequestException) {
        throw error;
      }
      this.handleDatabaseError('removeSeatFromBooking', error);
    }
  }

  async addComboToBooking(
    bookingId: string,
    dto: AddBookingComboDto,
  ): Promise<{ message: string }> {
    try {
      return await this.withPendingBooking(bookingId, async (manager) => {
        const [combo] = await manager.query(
          `SELECT name, unit_price, status
           FROM public.combo
           WHERE id = $1 AND deleted_at IS NULL`,
          [dto.combo_id],
        );
        if (!combo) {
          throw new NotFoundException(`Không tìm thấy combo ${dto.combo_id}`);
        }
        if (combo.status !== 'active') {
          throw new BadRequestException(`Combo "${combo.name}" hiện đang tạm ngưng bán!`);
        }

        const unitPrice = Number(combo.unit_price);
        await manager.query(
          `INSERT INTO public.booking_combo (booking_id, combo_id, quantity, unit_price, subtotal)
           VALUES ($1, $2, $3, $4, $5)
           ON CONFLICT (booking_id, combo_id) DO UPDATE
           SET quantity = CASE
                            WHEN public.booking_combo.deleted_at IS NULL
                              THEN public.booking_combo.quantity + EXCLUDED.quantity
                            ELSE EXCLUDED.quantity
                          END,
               unit_price = EXCLUDED.unit_price,
               subtotal = (CASE
                             WHEN public.booking_combo.deleted_at IS NULL
                               THEN public.booking_combo.quantity + EXCLUDED.quantity
                             ELSE EXCLUDED.quantity
                           END) * EXCLUDED.unit_price,
               deleted_at = NULL,
               updated_at = now()`,
          [bookingId, dto.combo_id, dto.quantity, unitPrice, dto.quantity * unitPrice],
        );

        return {
          message: `Đã thêm ${dto.quantity}x "${combo.name}" vào đơn; Trigger dẫn xuất đã cập nhật combo_total & final_amount`,
        };
      });
    } catch (error) {
      if (error instanceof NotFoundException || error instanceof BadRequestException) {
        throw error;
      }
      this.handleDatabaseError('addComboToBooking', error);
    }
  }

  async removeComboFromBooking(
    bookingId: string,
    comboId: string,
  ): Promise<{ message: string }> {
    try {
      return await this.withPendingBooking(bookingId, async (manager) => {
        const [, affected] = await manager.query(
          `UPDATE public.booking_combo
           SET deleted_at = now(), updated_at = now()
           WHERE booking_id = $1 AND combo_id = $2 AND deleted_at IS NULL`,
          [bookingId, comboId],
        );
        if (!affected) {
          throw new NotFoundException('Không tìm thấy combo này trong đơn!');
        }

        return {
          message: 'Đã xóa mềm combo khỏi đơn và Trigger đã tính lại tổng tiền đơn',
        };
      });
    } catch (error) {
      if (error instanceof NotFoundException || error instanceof BadRequestException) {
        throw error;
      }
      this.handleDatabaseError('removeComboFromBooking', error);
    }
  }

  async createPaymentForBooking(
    bookingId: string,
    dto: CreateBookingPaymentDto,
  ): Promise<{ message: string; paymentId: string }> {
    try {
      return await this.bookingRepository.manager.transaction(
        async (manager) => {
          const rows = await manager.query(
            `SELECT id, booking_code, status, final_amount FROM public.booking WHERE id = $1 AND deleted_at IS NULL FOR UPDATE`,
            [bookingId],
          );
          if (!rows.length) {
            throw new NotFoundException(`Không tìm thấy đơn đặt vé ${bookingId}`);
          }
          const booking = rows[0];
          if (booking.status !== 'pending') {
            throw new BadRequestException(
              `Đơn "${booking.booking_code}" đang ở trạng thái "${booking.status}", chỉ thanh toán được đơn "pending"!`,
            );
          }

          const payStatus = dto.status || 'success';
          const paidAt = payStatus === 'success' ? new Date() : null;

          const paymentRows = await manager.query(
            `INSERT INTO public.payment (booking_id, method, amount, status, paid_at)
             VALUES ($1, $2, $3, $4, $5)
             RETURNING id`,
            [bookingId, dto.method, dto.amount, payStatus, paidAt],
          );
          const paymentId: string = paymentRows[0].id;

          if (dto.method === 'cash') {
            const receiptNo =
              dto.receipt_no || `POS-${Date.now()}`;
            await manager.query(
              `INSERT INTO public.offline_payment (payment_id, receipt_no) VALUES ($1, $2)`,
              [paymentId, receiptNo],
            );
          } else {
            const provider = dto.provider || dto.method.toUpperCase();
            const txnId =
              dto.transaction_id || `${provider}_${Date.now()}`;
            await manager.query(
              `INSERT INTO public.online_payment (payment_id, provider, transaction_id, gateway_response)
               VALUES ($1, $2, $3, $4)`,
              [
                paymentId,
                provider,
                txnId,
                JSON.stringify({ status: payStatus, method: dto.method }),
              ],
            );
          }

          if (payStatus === 'success') {
            await manager.query(
              `CALL public.sp_update_booking($1, 'confirmed', NULL, false, NULL, NULL, NULL)`,
              [bookingId],
            );
          }

          return {
            paymentId,
            message:
              payStatus === 'success'
                ? `Thanh toán thành công qua ${dto.method}; đơn "${booking.booking_code}" đã chuyển sang confirmed!`
                : `Đã ghi nhận giao dịch thanh toán (${payStatus}) qua ${dto.method}`,
          };
        },
      );
    } catch (error) {
      if (
        error instanceof NotFoundException ||
        error instanceof BadRequestException
      ) {
        throw error;
      }
      this.handleDatabaseError('createPaymentForBooking', error);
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

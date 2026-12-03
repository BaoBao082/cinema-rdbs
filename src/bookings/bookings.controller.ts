import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  ParseIntPipe,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Public } from '../auth/decorators/public.decorator';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { BookingsService } from './bookings.service';
import {
  AddBookingComboDto,
  AddBookingSeatDto,
  AddBookingSeatsDto,
  AuditPromotionQueryDto,
  CreateBookingPaymentDto,
  CreateBookingProcedureDto,
  QueryBookingListProcedureDto,
  QueryShowtimeRevenueDto,
  ReconcileDailyPaymentsQueryDto,
  UpdateBookingProcedureDto,
} from './dto/booking-procedure.dto';

@ApiTags('Bookings Management (/bookings)')
@ApiBearerAuth('Authorization')
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('bookings')
export class BookingsController {
  constructor(private readonly bookingsService: BookingsService) {}

  // ===========================================================================
  // BTL2 MỤC 3.1: INSERT / UPDATE / DELETE QUA STORED PROCEDURES (MỤC 2.1)
  // ===========================================================================

  @Public()
  @Post('procedure/create')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({
    summary:
      '[BTL2 Mục 2.1 & 3.1] Tạo đơn đặt vé qua Stored Procedure sp_insert_booking',
    description:
      'Kiểm tra mã đơn, user, độ tuổi xem phim, suất chiếu, số dư điểm, khuyến mãi và tự tính final_amount.',
  })
  async createViaProcedure(@Body() dto: CreateBookingProcedureDto) {
    return this.bookingsService.createBookingViaProcedure(dto);
  }

  @Public()
  @Patch('procedure/:id')
  @ApiOperation({
    summary:
      '[BTL2 Mục 2.1 & 3.1] Cập nhật đơn đặt vé qua Stored Procedure sp_update_booking',
    description:
      'Kiểm soát State Machine, hạn giữ chỗ expire_at, thanh toán đủ trước khi confirmed, và chỉnh sửa khuyến mãi/điểm.',
  })
  async updateViaProcedure(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateBookingProcedureDto,
  ) {
    return this.bookingsService.updateBookingViaProcedure(id, dto);
  }

  @Public()
  @Delete('procedure/:id')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary:
      '[BTL2 Mục 2.1 & 3.1] Xóa mềm đơn đặt vé qua Stored Procedure sp_delete_booking (Soft Delete)',
    description:
      'Chỉ cho phép xóa mềm đơn pending/cancelled/expired chưa có payment thành công; chặn xóa đơn confirmed/refunded.',
  })
  async deleteViaProcedure(@Param('id', ParseUUIDPipe) id: string) {
    return this.bookingsService.deleteBookingViaProcedure(id);
  }

  // ===========================================================================
  // BTL2 MỤC 3.2: DANH SÁCH ĐƠN ĐẶT VÉ TỪ STORED PROCEDURE (MỤC 2.3)
  // ===========================================================================

  @Public()
  @Get('procedure/list')
  @ApiOperation({
    summary:
      '[BTL2 Mục 2.3 & 3.2] Lấy danh sách đơn đặt vé (REFCURSOR, tìm kiếm, lọc, sắp xếp)',
  })
  async getBookingListViaProcedure(
    @Query() query: QueryBookingListProcedureDto,
  ) {
    return this.bookingsService.getBookingListViaProcedure(query);
  }

  // ===========================================================================
  // CHI TIẾT ĐƠN: CHỌN GHẾ (EERD), CHỌN COMBO & THANH TOÁN (ONLINE/OFFLINE)
  // Kích hoạt trực tiếp trigger chống trùng ghế, không hở 1 ghế lẻ & dẫn xuất
  // ===========================================================================

  @Public()
  @Post('procedure/:id/seats')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({
    summary:
      '[Trigger 2.2.1 & 2.2.2] Thêm ghế (cinema_id, room_no, row, col) vào đơn đặt vé',
  })
  async addSeatToBooking(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: AddBookingSeatDto,
  ) {
    return this.bookingsService.addSeatToBooking(id, dto);
  }

  @Public()
  @Post('procedure/:id/seats/batch')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({
    summary: '[Trigger 2.2.1] Thêm nhiều ghế trong cùng một giao dịch',
  })
  async addSeatsToBooking(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: AddBookingSeatsDto,
  ) {
    return this.bookingsService.addSeatsToBooking(id, dto.seats);
  }

  @Public()
  @Delete('procedure/:id/seats/:ticketNo')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary:
      '[Trigger 2.2.2] Xóa mềm vé ghế theo ticket_no và tự động tính lại tổng tiền đơn',
  })
  async removeSeatFromBooking(
    @Param('id', ParseUUIDPipe) id: string,
    @Param('ticketNo', ParseIntPipe) ticketNo: number,
  ) {
    return this.bookingsService.removeSeatFromBooking(id, ticketNo);
  }

  @Public()
  @Post('procedure/:id/combos')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({
    summary:
      '[Trigger 2.2.2] Thêm combo bắp nước vào đơn đặt vé và tính lại combo_total/final_amount',
  })
  async addComboToBooking(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: AddBookingComboDto,
  ) {
    return this.bookingsService.addComboToBooking(id, dto);
  }

  @Public()
  @Delete('procedure/:id/combos/:comboId')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary:
      '[Trigger 2.2.2] Xóa mềm combo khỏi đơn đặt vé và tính lại tổng tiền đơn',
  })
  async removeComboFromBooking(
    @Param('id', ParseUUIDPipe) id: string,
    @Param('comboId', ParseUUIDPipe) comboId: string,
  ) {
    return this.bookingsService.removeComboFromBooking(id, comboId);
  }

  @Public()
  @Post('procedure/:id/payments')
  @HttpCode(HttpStatus.CREATED)
  @ApiOperation({
    summary:
      '[EERD Payment] Tạo giao dịch thanh toán (online_payment / offline_payment) & xác nhận confirmed qua sp_update_booking',
  })
  async createPaymentForBooking(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: CreateBookingPaymentDto,
  ) {
    return this.bookingsService.createPaymentForBooking(id, dto);
  }

  // ===========================================================================
  // BTL2 MỤC 3.3: MINH HỌA STORED PROCEDURE 2.3 CÒN LẠI & FUNCTIONS 2.4
  // ===========================================================================

  @Public()
  @Get('procedure/showtime-revenue')
  @ApiOperation({
    summary:
      '[BTL2 Mục 2.3 & 3.3] Báo cáo doanh thu theo suất chiếu (Aggregate + LEFT JOIN + GROUP BY + HAVING + ORDER BY)',
  })
  async getShowtimeRevenueViaProcedure(
    @Query() query: QueryShowtimeRevenueDto,
  ) {
    return this.bookingsService.getShowtimeRevenueReportViaProcedure(query);
  }

  @Public()
  @Get('function/audit-promotion/:promotionId')
  @ApiOperation({
    summary:
      '[BTL2 Mục 2.4 & 3.3] Kiểm toán hiệu quả chiết khấu khuyến mãi qua fn_audit_promotion_discount_impact',
  })
  async auditPromotionViaFunction(
    @Param('promotionId', ParseUUIDPipe) promotionId: string,
    @Query() query: AuditPromotionQueryDto,
  ) {
    return this.bookingsService.auditPromotionViaFunction(
      promotionId,
      query.min_booking_amount ?? 0,
    );
  }

  @Public()
  @Get('function/reconcile-daily')
  @ApiOperation({
    summary:
      '[BTL2 Mục 2.4 & 3.3] Đối soát tài chính booking vs payment theo ngày qua fn_reconcile_daily_booking_payments',
  })
  async reconcileDailyPaymentsViaFunction(
    @Query() query: ReconcileDailyPaymentsQueryDto,
  ) {
    return this.bookingsService.reconcileDailyPaymentsViaFunction(
      query.check_date,
      query.tolerance ?? 0.01,
    );
  }
}

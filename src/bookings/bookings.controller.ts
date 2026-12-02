import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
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
  AuditPromotionQueryDto,
  CreateBookingProcedureDto,
  QueryBookingListProcedureDto,
  QueryShowtimeRevenueDto,
  ReconcileDailyPaymentsQueryDto,
  UpdateBookingProcedureDto,
} from './dto/booking-procedure.dto';

@ApiTags('Bookings Management (BTL2 - Member 5)')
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
      'Kiểm soát State Machine chuyển trạng thái và chỉnh sửa khuyến mãi/điểm khi đơn pending.',
  })
  async updateViaProcedure(
    @Param('id') id: string,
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
  async deleteViaProcedure(@Param('id') id: string) {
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
  // BTL2 MỤC 3.3: MINH HỌA STORED PROCEDURE 2.3 CÒN LẠI & FUNCTIONS 2.4
  // ===========================================================================

  @Public()
  @Get('procedure/showtime-revenue')
  @ApiOperation({
    summary:
      '[BTL2 Mục 2.3 & 3.3] Báo cáo doanh thu theo suất chiếu (Aggregate + GROUP BY + HAVING + ORDER BY)',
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
    @Param('promotionId') promotionId: string,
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

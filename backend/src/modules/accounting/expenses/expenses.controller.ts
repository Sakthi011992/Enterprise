import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  UploadedFile,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBearerAuth, ApiConsumes, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { MAX_STOCK_UPLOAD_BYTES } from '../../inventory/stock-uploads.service';
import { CreateExpenseDto, ExpenseQueryDto, UpdateExpenseDto } from './dto/expenses.dto';
import { ExpensesService } from './expenses.service';

/**
 * Expenses. Writes are `LIMITED` at the route and narrowed in the service (cashier: own, today, cash drawer only).
 * The literal `receipt` path is declared before the `:id` routes.
 */
@ApiTags('accounting')
@ApiBearerAuth()
@Controller('accounting/expenses')
export class ExpensesController {
  constructor(private readonly expenses: ExpensesService) {}

  @Can('accounting.expenses', 'VIEW')
  @Get()
  list(@Query() q: ExpenseQueryDto, @CurrentUser() auth: AuthUser) {
    return this.expenses.list(q, auth);
  }

  @Can('accounting.expenses', 'LIMITED')
  @Post('receipt')
  @HttpCode(200)
  @ApiConsumes('multipart/form-data')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: MAX_STOCK_UPLOAD_BYTES } }))
  @ApiOperation({ summary: 'Upload a receipt photo or PDF; use the returned url as receiptUrl' })
  receipt(@UploadedFile() file: Express.Multer.File) {
    return this.expenses.uploadReceipt(file);
  }

  @Can('accounting.expenses', 'LIMITED')
  @Post()
  create(@Body() dto: CreateExpenseDto, @CurrentUser() auth: AuthUser) {
    return this.expenses.create(dto, auth);
  }

  @Can('accounting.expenses', 'LIMITED')
  @Patch(':id')
  update(@Param('id', ParseUUIDPipe) id: string, @Body() dto: UpdateExpenseDto, @CurrentUser() auth: AuthUser) {
    return this.expenses.update(id, dto, auth);
  }

  @Can('accounting.expenses', 'LIMITED')
  @Delete(':id')
  remove(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() auth: AuthUser) {
    return this.expenses.remove(id, auth);
  }
}

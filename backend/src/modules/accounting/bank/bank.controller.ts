import {
  Body,
  Controller,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Post,
  Query,
  UploadedFile,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBearerAuth, ApiConsumes, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { BankService, MAX_BANK_CSV_BYTES } from './bank.service';
import { BankImportQueryDto, BankLinesQueryDto, CreateExpenseFromLineDto, MatchBankLineDto } from './dto/bank.dto';

/** Bank reconciliation (Phase 7 A-D). Literal paths under /accounting/bank, never `/accounting/:id`. */
@ApiTags('accounting')
@ApiBearerAuth()
@Controller('accounting/bank')
export class BankController {
  constructor(private readonly bank: BankService) {}

  @Can('accounting.ledger', 'EDIT')
  @Post('import')
  @HttpCode(200)
  @ApiConsumes('multipart/form-data')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: MAX_BANK_CSV_BYTES } }))
  @ApiOperation({ summary: 'Import a bank statement CSV (max 2 MB), then auto-match' })
  import(@UploadedFile() file: Express.Multer.File, @Query() q: BankImportQueryDto, @CurrentUser() auth: AuthUser) {
    return this.bank.importCsv(auth, file, q.accountKey || 'BANK');
  }

  @Can('accounting.ledger', 'VIEW')
  @Get('lines')
  @ApiOperation({ summary: 'Statement lines with the best ledger suggestions' })
  lines(@Query() q: BankLinesQueryDto, @CurrentUser() auth: AuthUser) {
    return this.bank.list(auth, q);
  }

  @Can('accounting.ledger', 'EDIT')
  @Post('lines/:id/match')
  @HttpCode(200)
  @ApiOperation({ summary: 'Match a statement line to ledger lines (or to clearing lines for a card/UPI settlement)' })
  match(@Param('id', ParseUUIDPipe) id: string, @Body() dto: MatchBankLineDto, @CurrentUser() auth: AuthUser) {
    return this.bank.match(auth, id, dto);
  }

  @Can('accounting.ledger', 'EDIT')
  @Post('lines/:id/unmatch')
  @HttpCode(200)
  @ApiOperation({ summary: 'Undo a match or an ignore' })
  unmatch(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() auth: AuthUser) {
    return this.bank.unmatch(auth, id);
  }

  @Can('accounting.ledger', 'EDIT')
  @Post('lines/:id/ignore')
  @HttpCode(200)
  @ApiOperation({ summary: 'Ignore a statement line' })
  ignore(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() auth: AuthUser) {
    return this.bank.ignore(auth, id);
  }

  @Can('accounting.ledger', 'EDIT')
  @Post('lines/:id/create-expense')
  @HttpCode(200)
  @ApiOperation({ summary: 'Turn a money-out line into an expense paid from the bank, matched' })
  createExpense(@Param('id', ParseUUIDPipe) id: string, @Body() dto: CreateExpenseFromLineDto, @CurrentUser() auth: AuthUser) {
    return this.bank.createExpense(auth, id, dto);
  }
}

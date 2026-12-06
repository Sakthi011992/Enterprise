import { Body, Controller, Get, Param, ParseUUIDPipe, Post, Query, Res } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Response } from 'express';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { CompanyScope } from '../../common/guards/franchise-scope.guard';
import { AccountQuery, CreateReceiptDto, ListReceiptsQuery, ListStatementsQuery, StatementTargetDto, VoidStatementDto } from './dto/franchise.dto';
import { FranchiseService } from './franchise.service';

/**
 * Franchise royalty statements, receipts and the statement of account (PLAN 2.6). Reads are open to a franchise
 * session for its own outlet only; every write is company-scope.
 */
@ApiTags('franchise')
@ApiBearerAuth()
@Can('franchise.manage', 'VIEW')
@Controller('franchise')
export class FranchiseController {
  constructor(private readonly franchise: FranchiseService) {}

  @Post('statements/preview')
  @CompanyScope()
  @Can('franchise.manage', 'EDIT')
  @ApiOperation({ summary: 'Royalty figures for a month from locked day closes, with the unlocked days' })
  preview(@Body() dto: StatementTargetDto, @CurrentUser() auth: AuthUser) {
    return this.franchise.preview(auth, dto);
  }

  @Post('statements')
  @CompanyScope()
  @Can('franchise.manage', 'EDIT')
  @ApiOperation({ summary: 'Create a DRAFT statement (recomputed). 409 STATEMENT_EXISTS when the month has one' })
  create(@Body() dto: StatementTargetDto, @CurrentUser() auth: AuthUser) {
    return this.franchise.create(auth, dto);
  }

  @Get('outlets')
  @ApiOperation({ summary: 'Franchise outlets the caller may work on' })
  outlets(@CurrentUser() auth: AuthUser) {
    return this.franchise.outlets(auth);
  }

  @Get('statements')
  @ApiOperation({ summary: 'Statements, optionally by outlet and status' })
  list(@Query() q: ListStatementsQuery, @CurrentUser() auth: AuthUser) {
    return this.franchise.list(auth, q);
  }

  @Get('statements/:id')
  @ApiOperation({ summary: 'One statement with its receipts' })
  get(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() auth: AuthUser) {
    return this.franchise.get(auth, id);
  }

  @Post('statements/:id/issue')
  @CompanyScope()
  @Can('franchise.manage', 'EDIT')
  @ApiOperation({ summary: 'Issue a draft: DAYS_NOT_CLOSED until every day is locked; posts the franchisor and franchisee journals' })
  issue(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() auth: AuthUser) {
    return this.franchise.issue(auth, id);
  }

  @Post('statements/:id/void')
  @CompanyScope()
  @Can('franchise.manage', 'EDIT')
  @ApiOperation({ summary: 'Void an issued statement with no receipts (reverses both journals)' })
  voidStatement(@Param('id', ParseUUIDPipe) id: string, @Body() dto: VoidStatementDto, @CurrentUser() auth: AuthUser) {
    return this.franchise.voidStatement(auth, id, dto.reason);
  }

  @Get('statements/:id/pdf')
  @ApiOperation({ summary: 'Statement as a PDF (attachment)' })
  async pdf(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() auth: AuthUser, @Res() res: Response) {
    const file = await this.franchise.statementPdf(auth, id);
    res.setHeader('Content-Type', file.contentType);
    res.setHeader('Content-Disposition', `attachment; filename="${file.filename}"`);
    res.send(file.body);
  }

  @Post('receipts')
  @CompanyScope()
  @Can('franchise.manage', 'EDIT')
  @ApiOperation({ summary: 'Record money received; AMOUNT_OVER_DUE when it exceeds what is due' })
  createReceipt(@Body() dto: CreateReceiptDto, @CurrentUser() auth: AuthUser) {
    return this.franchise.createReceipt(auth, dto);
  }

  @Get('receipts')
  @ApiOperation({ summary: 'Receipts of an outlet (or one statement)' })
  receipts(@Query() q: ListReceiptsQuery, @CurrentUser() auth: AuthUser) {
    return this.franchise.listReceipts(auth, q);
  }

  @Get('account')
  @ApiOperation({ summary: 'Statement of account: supply invoices, statements and receipts with a running balance' })
  account(@Query() q: AccountQuery, @CurrentUser() auth: AuthUser) {
    return this.franchise.account(auth, q.outletId);
  }
}

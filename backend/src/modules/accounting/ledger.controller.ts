import { Body, Controller, Get, Param, ParseUUIDPipe, Patch, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { AccountingBookService } from './book.service';
import { ChartService } from './chart.service';
import {
  AccountsQueryDto,
  CreateAccountDto,
  CreateJournalDto,
  JournalsQueryDto,
  LedgerQueryDto,
  OpeningBalancesDto,
  PlQueryDto,
  ReverseJournalDto,
  TrialBalanceQueryDto,
  UpdateAccountDto,
} from './dto/ledger.dto';
import { JournalsService } from './journals.service';
import { AccountingReportsService } from './reports.service';

/**
 * Ledger API (PLAN 2.5). Every path is a literal or sits under a literal prefix; there is deliberately no
 * `GET /accounting/:id`, so `GET /accounting/config` (AccountingConfigModule, registered first) is never shadowed.
 */
@ApiTags('accounting')
@ApiBearerAuth()
@Controller('accounting')
export class LedgerController {
  constructor(
    private readonly chart: ChartService,
    private readonly journals: JournalsService,
    private readonly reports: AccountingReportsService,
    private readonly books: AccountingBookService,
  ) {}

  @Get('accounts')
  @Can('accounting.view', 'VIEW')
  @ApiOperation({ summary: 'Chart of accounts as a tree with balances' })
  async accounts(@Query() q: AccountsQueryDto, @CurrentUser() auth: AuthUser) {
    return this.chart.tree(auth, q, await this.books.resolve(auth, q.book));
  }

  @Post('accounts')
  @Can('accounting.ledger', 'EDIT')
  createAccount(@Body() dto: CreateAccountDto, @CurrentUser() auth: AuthUser) {
    return this.chart.create(dto, auth);
  }

  @Patch('accounts/:id')
  @Can('accounting.ledger', 'EDIT')
  updateAccount(@Param('id', ParseUUIDPipe) id: string, @Body() dto: UpdateAccountDto, @CurrentUser() auth: AuthUser) {
    return this.chart.update(id, dto, auth);
  }

  @Get('ledger')
  @Can('accounting.view', 'VIEW')
  @ApiOperation({ summary: 'Lines of one account with a running balance' })
  async ledger(@Query() q: LedgerQueryDto, @CurrentUser() auth: AuthUser) {
    return this.reports.ledger(q, auth, await this.books.resolve(auth, q.book));
  }

  @Get('journals')
  @Can('accounting.view', 'VIEW')
  async listJournals(@Query() q: JournalsQueryDto, @CurrentUser() auth: AuthUser) {
    return this.journals.list(q, auth, await this.books.resolve(auth, q.book));
  }

  @Get('journals/:id')
  @Can('accounting.view', 'VIEW')
  getJournal(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() auth: AuthUser) {
    return this.journals.get(id, auth);
  }

  @Post('journals')
  @Can('accounting.ledger', 'EDIT')
  createJournal(@Body() dto: CreateJournalDto, @CurrentUser() auth: AuthUser) {
    return this.journals.create(dto, auth);
  }

  @Post('journals/:id/reverse')
  @Can('accounting.ledger', 'EDIT')
  reverseJournal(@Param('id', ParseUUIDPipe) id: string, @Body() dto: ReverseJournalDto, @CurrentUser() auth: AuthUser) {
    return this.journals.reverse(id, dto, auth);
  }

  @Get('reports/pl')
  @Can('accounting.view', 'VIEW')
  async pl(@Query() q: PlQueryDto, @CurrentUser() auth: AuthUser) {
    return this.reports.pl(q, auth, await this.books.resolve(auth, q.book));
  }

  @Get('reports/trial-balance')
  @Can('accounting.view', 'VIEW')
  async trialBalance(@Query() q: TrialBalanceQueryDto, @CurrentUser() auth: AuthUser) {
    return this.reports.trialBalance(q, auth, await this.books.resolve(auth, q.book));
  }

  @Post('opening-balances')
  @Can('accounting.ledger', 'EDIT')
  openingBalances(@Body() dto: OpeningBalancesDto, @CurrentUser() auth: AuthUser) {
    return this.journals.openingBalances(dto, auth);
  }
}

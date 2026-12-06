import { Controller, Get, Query, Res } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Response } from 'express';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { AccountingBookService } from '../book.service';
import { ExportRangeDto } from './dto/export.dto';
import { ExportFile, ExportService } from './export.service';

function send(res: Response, file: ExportFile) {
  res.setHeader('Content-Type', file.contentType);
  res.setHeader('Content-Disposition', `attachment; filename="${file.filename}"`);
  res.send(file.body);
}

/** Exports for the accountant. Literal paths under /accounting/export. */
@ApiTags('accounting')
@ApiBearerAuth()
@Controller('accounting/export')
export class ExportController {
  constructor(
    private readonly exporter: ExportService,
    private readonly books: AccountingBookService,
  ) {}

  @Can('accounting.ledger', 'EDIT')
  @Get('tally')
  @ApiOperation({ summary: 'Tally XML of all journals in the range (attachment)' })
  async tally(@Query() q: ExportRangeDto, @CurrentUser() auth: AuthUser, @Res() res: Response) {
    send(res, await this.exporter.tally(auth, q.from, q.to, await this.books.resolve(auth, q.book)));
  }

  @Can('accounting.ledger', 'EDIT')
  @Get('journals.csv')
  @ApiOperation({ summary: 'CSV journal export (attachment)' })
  async journals(@Query() q: ExportRangeDto, @CurrentUser() auth: AuthUser, @Res() res: Response) {
    send(res, await this.exporter.journalsCsv(auth, q.from, q.to, await this.books.resolve(auth, q.book)));
  }
}

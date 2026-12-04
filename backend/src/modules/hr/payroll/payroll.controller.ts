import { Controller, Get, Query, Res } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Response } from 'express';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { PayrollExportQueryDto, PayrollQueryDto } from './payroll.dto';
import { PayrollService } from './payroll.service';

@ApiTags('hr')
@ApiBearerAuth()
@Controller('hr/payroll')
export class PayrollController {
  constructor(private readonly payroll: PayrollService) {}

  @Get('preview')
  @Can('hr.payroll', 'VIEW')
  @ApiOperation({ summary: 'Payroll inputs for a period: rows, totals and blockers (missing clock-outs)' })
  preview(@Query() q: PayrollQueryDto, @CurrentUser() auth: AuthUser) {
    return this.payroll.preview(auth, q);
  }

  @Get('export')
  @Can('hr.payroll', 'EDIT')
  @ApiOperation({ summary: 'Payroll export as an attachment: xlsx, tally (CSV) or zoho (CSV)' })
  async export(@Query() q: PayrollExportQueryDto, @CurrentUser() auth: AuthUser, @Res() res: Response) {
    const file = await this.payroll.export(auth, q);
    res.setHeader('Content-Type', file.contentType);
    res.setHeader('Content-Disposition', `attachment; filename="${file.filename}"`);
    res.send(file.body);
  }
}

import { Body, Controller, Get, Param, Post, Put, Query, Res } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Response } from 'express';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { DataExportService } from './data-export.service';
import { OutletFeatureDto, PlanRequestDto } from './dto/subscription.dto';
import { SubscriptionService } from './subscription.service';

/**
 * Settings -> Subscription & features. `subscription` is a SKIP route of the entitlement guard, so every endpoint
 * here stays reachable when the subscription is read-only or suspended (which is when it is needed most).
 */
@ApiTags('subscription')
@ApiBearerAuth()
@Controller('subscription')
export class SubscriptionController {
  constructor(
    private readonly svc: SubscriptionService,
    private readonly exporter: DataExportService,
  ) {}

  @Get()
  @Can('subscription.view', 'VIEW')
  @ApiOperation({ summary: 'Plan, plans on offer, features with outlet state, usage, add-ons, pending requests' })
  overview(@CurrentUser() auth: AuthUser, @Query('outletId') outletId?: string) {
    return this.svc.overview(auth, outletId);
  }

  @Put('outlet-features')
  @Can('subscription.view', 'EDIT')
  @ApiOperation({ summary: 'Turn a plan feature on or off at one outlet (409 FEATURE_DEPENDENCY with needs/dependents)' })
  setOutletFeature(@Body() dto: OutletFeatureDto, @CurrentUser() auth: AuthUser) {
    return this.svc.setOutletFeature(dto, auth);
  }

  @Post('requests')
  @Can('subscription.view', 'EDIT')
  @ApiOperation({ summary: 'Ask for an upgrade, downgrade, add-on or billing-cycle change (the platform approves)' })
  request(@Body() dto: PlanRequestDto, @CurrentUser() auth: AuthUser) {
    return this.svc.request(dto, auth);
  }

  @Get('invoices')
  @Can('subscription.view', 'VIEW')
  invoices(@CurrentUser() auth: AuthUser) {
    return this.svc.invoices(auth);
  }

  @Get('invoices/:id/pdf')
  @Can('subscription.view', 'VIEW')
  @ApiOperation({ summary: 'SaaS invoice as PDF (501 when the platform module is not installed)' })
  async invoicePdf(@Param('id') id: string, @CurrentUser() auth: AuthUser, @Res() res: Response) {
    const file = await this.svc.invoicePdfFor(id, auth);
    res.setHeader('Content-Type', 'application/pdf');
    res.setHeader('Content-Disposition', `attachment; filename="${file.filename}"`);
    res.send(file.body);
  }

  @Get('export')
  @Can('subscription.view', 'EDIT')
  @ApiOperation({ summary: 'Zip of CSVs of the main tables. Allowed when suspended' })
  async export(@CurrentUser() auth: AuthUser, @Res() res: Response) {
    const file = await this.exporter.build(auth.tenantId);
    res.setHeader('Content-Type', 'application/zip');
    res.setHeader('Content-Disposition', `attachment; filename="${file.filename}"`);
    res.send(file.body);
  }
}

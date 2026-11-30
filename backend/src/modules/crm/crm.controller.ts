import {
  Body,
  Controller,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Put,
  Query,
  UploadedFile,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBearerAuth, ApiConsumes, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { CrmImportService, MAX_IMPORT_BYTES } from './crm-import.service';
import { CrmService } from './crm.service';
import {
  AdjustPointsDto,
  CreateCustomerDto,
  CustomerQueryDto,
  EraseDto,
  LookupQueryDto,
  SetOrderCustomerDto,
  UpdateCustomerDto,
} from './dto/crm.dto';

/**
 * Customers API. Fixed paths (`lookup`, `import`) are declared before the `:id` routes. There is deliberately no
 * `GET /crm/:id`, so CrmConfigController's `GET /crm/config` is never shadowed.
 */
@ApiTags('crm')
@ApiBearerAuth()
@Controller('crm/customers')
export class CrmController {
  constructor(
    private readonly crm: CrmService,
    private readonly importer: CrmImportService,
  ) {}

  @Can('crm.customers', 'VIEW')
  @Get()
  @ApiOperation({ summary: 'Customers: search, tier and segment filters' })
  list(@Query() q: CustomerQueryDto, @CurrentUser() auth: AuthUser) {
    return this.crm.list(q, auth);
  }

  @Can('crm.customers', 'VIEW')
  @Get('lookup')
  @ApiOperation({ summary: 'Find a customer by full phone number' })
  lookup(@Query() q: LookupQueryDto, @CurrentUser() auth: AuthUser) {
    return this.crm.lookup(q.phone, auth);
  }

  @Can('crm.customers', 'EDIT')
  @Post()
  @ApiOperation({ summary: 'Create a customer' })
  create(@Body() dto: CreateCustomerDto, @CurrentUser() auth: AuthUser) {
    return this.crm.create(dto, auth);
  }

  @Can('crm.customers', 'EDIT')
  @Post('import')
  @HttpCode(200)
  @ApiConsumes('multipart/form-data')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: MAX_IMPORT_BYTES } }))
  @ApiOperation({ summary: 'Import customers from a CSV file' })
  import(@UploadedFile() file: Express.Multer.File, @CurrentUser() auth: AuthUser) {
    return this.importer.import(file, auth);
  }

  @Can('crm.customers', 'VIEW')
  @Get(':id')
  @ApiOperation({ summary: 'Customer with recent visits and upcoming bookings' })
  detail(@Param('id', ParseUUIDPipe) id: string, @CurrentUser() auth: AuthUser) {
    return this.crm.detail(id, auth);
  }

  @Can('crm.customers', 'EDIT')
  @Patch(':id')
  update(@Param('id', ParseUUIDPipe) id: string, @Body() dto: UpdateCustomerDto, @CurrentUser() auth: AuthUser) {
    return this.crm.update(id, dto, auth);
  }

  @Can('crm.customers', 'VIEW')
  @Get(':id/ledger')
  ledger(@Param('id', ParseUUIDPipe) id: string) {
    return this.crm.ledger(id);
  }

  @Can('crm.loyalty', 'EDIT')
  @Post(':id/points')
  @HttpCode(200)
  @ApiOperation({ summary: 'Adjust points (reason required; the balance cannot go below zero)' })
  points(@Param('id', ParseUUIDPipe) id: string, @Body() dto: AdjustPointsDto, @CurrentUser() auth: AuthUser) {
    return this.crm.adjustPoints(id, dto.points, dto.reason, auth);
  }

  @Can('crm.loyalty', 'EDIT')
  @Post(':id/erase')
  @HttpCode(200)
  @ApiOperation({ summary: 'Erase a customer (DPDP): anonymise, keep the financial history' })
  erase(@Param('id', ParseUUIDPipe) id: string, @Body() dto: EraseDto, @CurrentUser() auth: AuthUser) {
    return this.crm.erase(id, dto.confirm, auth);
  }
}

/**
 * The two order-side routes live here (not in OrdersController) so OrdersModule never imports CrmModule.
 * Nest merges controllers on the same prefix; `:id/customer` and `:id/loyalty` do not clash with OrdersController.
 */
@ApiTags('crm')
@ApiBearerAuth()
@Controller('orders')
export class CrmOrdersController {
  constructor(private readonly crm: CrmService) {}

  @Can('sales.orders.take', 'EDIT')
  @Put(':id/customer')
  @ApiOperation({ summary: 'Attach a customer to an open order, or remove it with customerId null' })
  setCustomer(@Param('id') id: string, @Body() dto: SetOrderCustomerDto, @CurrentUser() auth: AuthUser) {
    return this.crm.setOrderCustomer(id, dto.customerId ?? null, auth);
  }

  @Can('sales.payments.take', 'VIEW')
  @Get(':id/loyalty')
  @ApiOperation({ summary: 'Points the order\'s customer can redeem on this bill' })
  loyalty(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.crm.orderLoyalty(id, auth);
  }
}

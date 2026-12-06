import { Body, Controller, Get, Post, Put, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { BulkOutletPricesDto, OutletPricesQueryDto, PutOutletPricesDto } from './dto/menu-outlets.dto';
import { MenuOutletsService } from './menu-outlets.service';

@ApiTags('menu')
@ApiBearerAuth()
@Controller('menu/outlet-prices')
export class MenuOutletsController {
  constructor(private readonly service: MenuOutletsService) {}

  @Get()
  @Can('menu.edit', 'VIEW')
  @ApiOperation({ summary: 'Outlet price matrix: products (with sizes) and combos by outlet' })
  matrix(@Query() q: OutletPricesQueryDto, @CurrentUser() auth: AuthUser) {
    return this.service.matrix(auth, q);
  }

  @Put()
  @Can('menu.edit', 'EDIT')
  @ApiOperation({ summary: 'Set outlet prices and listing (price null clears the override)' })
  apply(@Body() dto: PutOutletPricesDto, @CurrentUser() auth: AuthUser) {
    return this.service.apply(auth, dto);
  }

  @Post('bulk')
  @Can('menu.edit', 'EDIT')
  @ApiOperation({ summary: 'Adjust an outlet\'s prices by a percent (preview with dryRun) or clear its overrides' })
  bulk(@Body() dto: BulkOutletPricesDto, @CurrentUser() auth: AuthUser) {
    return this.service.bulk(auth, dto);
  }
}

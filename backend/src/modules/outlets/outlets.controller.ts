import { Body, Controller, Get, Param, Patch, Post, Put } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { OutletsService } from './outlets.service';
import { CreateOutletDto, FranchiseTermsDto, UpdateOutletDto } from './dto/outlet.dto';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { CompanyScope } from '../../common/guards/franchise-scope.guard';

@ApiTags('outlets')
@ApiBearerAuth()
@Controller('outlets')
export class OutletsController {
  constructor(private readonly outlets: OutletsService) {}

  @Get()
  @ApiOperation({ summary: 'Outlets: all for admin.settings VIEW, otherwise only the caller\'s outlets' })
  list(@CurrentUser() auth: AuthUser) {
    return this.outlets.list(auth);
  }

  @Post()
  @Can('outlets.manage', 'EDIT')
  @CompanyScope()
  @ApiOperation({ summary: 'Create an outlet, optionally copying setup from another outlet (one transaction)' })
  create(@Body() dto: CreateOutletDto, @CurrentUser() auth: AuthUser) {
    return this.outlets.create(dto, auth);
  }

  @Patch(':id')
  @Can('outlets.manage', 'EDIT')
  @CompanyScope()
  update(@Param('id') id: string, @Body() dto: UpdateOutletDto, @CurrentUser() auth: AuthUser) {
    return this.outlets.update(id, dto, auth);
  }

  @Put(':id/franchise')
  @Can('outlets.manage', 'EDIT')
  @CompanyScope()
  @ApiOperation({ summary: 'Create or replace the franchise agreement of a franchise outlet' })
  putFranchise(@Param('id') id: string, @Body() dto: FranchiseTermsDto, @CurrentUser() auth: AuthUser) {
    return this.outlets.putFranchise(id, dto, auth);
  }
}

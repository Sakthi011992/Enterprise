import { Body, Controller, Get, Param, Patch, Post } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { CatalogService } from './catalog.service';
import { CreateStaffDto, CreateStationDto, CreateTemplateDto, UpdateStaffDto, UpdateStationDto, UpdateTemplateDto } from './staff.dto';
import { StaffService } from './staff.service';

/** Staff profiles, stations and shift templates. No `GET :id` anywhere in the HR controllers. */
@ApiTags('hr')
@ApiBearerAuth()
@Controller('hr')
export class StaffController {
  constructor(
    private readonly staff: StaffService,
    private readonly catalog: CatalogService,
  ) {}

  @Get('staff')
  @Can('hr.roster', 'VIEW')
  list(@CurrentUser() auth: AuthUser) {
    return this.staff.list(auth);
  }

  @Post('staff')
  @Can('hr.roster', 'EDIT')
  create(@Body() dto: CreateStaffDto, @CurrentUser() auth: AuthUser) {
    return this.staff.create(dto, auth);
  }

  @Patch('staff/:id')
  @Can('hr.roster', 'EDIT')
  update(@Param('id') id: string, @Body() dto: UpdateStaffDto, @CurrentUser() auth: AuthUser) {
    return this.staff.update(id, dto, auth);
  }

  @Get('stations')
  @Can('hr.roster', 'VIEW')
  stations(@CurrentUser() auth: AuthUser) {
    return this.catalog.listStations(auth);
  }

  @Post('stations')
  @Can('hr.roster', 'EDIT')
  createStation(@Body() dto: CreateStationDto, @CurrentUser() auth: AuthUser) {
    return this.catalog.createStation(dto, auth);
  }

  @Patch('stations/:id')
  @Can('hr.roster', 'EDIT')
  updateStation(@Param('id') id: string, @Body() dto: UpdateStationDto, @CurrentUser() auth: AuthUser) {
    return this.catalog.updateStation(id, dto, auth);
  }

  @Get('shift-templates')
  @Can('hr.roster', 'VIEW')
  templates(@CurrentUser() auth: AuthUser) {
    return this.catalog.listTemplates(auth);
  }

  @Post('shift-templates')
  @Can('hr.roster', 'EDIT')
  createTemplate(@Body() dto: CreateTemplateDto, @CurrentUser() auth: AuthUser) {
    return this.catalog.createTemplate(dto, auth);
  }

  @Patch('shift-templates/:id')
  @Can('hr.roster', 'EDIT')
  updateTemplate(@Param('id') id: string, @Body() dto: UpdateTemplateDto, @CurrentUser() auth: AuthUser) {
    return this.catalog.updateTemplate(id, dto, auth);
  }
}

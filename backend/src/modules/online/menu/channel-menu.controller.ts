import { Body, Controller, Get, HttpCode, Param, Post, Put } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Can } from '../../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../../common/decorators/current-user.decorator';
import { ChannelMenuService } from './channel-menu.service';
import { PublishMenuDto, PutChannelMenuDto } from './dto/menu.dto';

@ApiTags('online-menu')
@ApiBearerAuth()
@Controller('online/channels')
export class ChannelMenuController {
  constructor(private readonly menu: ChannelMenuService) {}

  @Can('online.manage', 'EDIT')
  @Get(':id/menu')
  @ApiOperation({ summary: 'Channel menu: outlet and channel prices, flags and problems' })
  get(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.menu.getMenu(id, auth);
  }

  @Can('online.manage', 'EDIT')
  @Put(':id/menu')
  put(@Param('id') id: string, @Body() dto: PutChannelMenuDto, @CurrentUser() auth: AuthUser) {
    return this.menu.putMenu(id, dto, auth);
  }

  @Can('online.manage', 'EDIT')
  @Post(':id/publish')
  @HttpCode(200)
  @ApiOperation({ summary: 'Publish the menu to the platform (409 MENU_HAS_PROBLEMS unless force)' })
  publish(@Param('id') id: string, @Body() dto: PublishMenuDto, @CurrentUser() auth: AuthUser) {
    return this.menu.publish(id, dto, auth);
  }
}

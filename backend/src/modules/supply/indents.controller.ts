import { Body, Controller, Get, Param, Post, Put, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import {
  AcceptIndentDto,
  BoardQueryDto,
  CreateIndentDto,
  DispatchIndentDto,
  IndentListQueryDto,
  ReceiveIndentDto,
  RejectIndentDto,
  SuggestQueryDto,
  UpdateIndentDto,
} from './dto/supply.dto';
import { IndentsService } from './indents.service';

/**
 * Indents and the dispatch board (PLAN 2.5). The list and detail check `supply.indent` or `supply.dispatch` inside the
 * service (the side depends on the direction), the writes are guarded here. `suggest` is declared before `:id`.
 */
@ApiTags('supply')
@ApiBearerAuth()
@Controller('supply')
export class IndentsController {
  constructor(private readonly indents: IndentsService) {}

  @Get('indents')
  list(@Query() q: IndentListQueryDto, @CurrentUser() auth: AuthUser) {
    return this.indents.list(q, auth);
  }

  @Get('suppliers')
  @Can('supply.indent', 'VIEW')
  suppliers(@CurrentUser() auth: AuthUser) {
    return this.indents.suppliers(auth);
  }

  @Get('indents/suggest')
  @Can('supply.indent', 'VIEW')
  suggest(@Query() q: SuggestQueryDto, @CurrentUser() auth: AuthUser) {
    return this.indents.suggest(q, auth);
  }

  @Get('indents/:id')
  get(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.indents.get(id, auth);
  }

  @Post('indents')
  @Can('supply.indent', 'EDIT')
  create(@Body() dto: CreateIndentDto, @CurrentUser() auth: AuthUser) {
    return this.indents.create(dto, auth);
  }

  @Put('indents/:id')
  @Can('supply.indent', 'EDIT')
  update(@Param('id') id: string, @Body() dto: UpdateIndentDto, @CurrentUser() auth: AuthUser) {
    return this.indents.update(id, dto, auth);
  }

  @Post('indents/:id/submit')
  @Can('supply.indent', 'EDIT')
  submit(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.indents.submit(id, auth);
  }

  @Post('indents/:id/cancel')
  @Can('supply.indent', 'EDIT')
  cancel(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.indents.cancel(id, auth);
  }

  @Post('indents/:id/accept')
  @Can('supply.dispatch', 'EDIT')
  accept(@Param('id') id: string, @Body() dto: AcceptIndentDto, @CurrentUser() auth: AuthUser) {
    return this.indents.accept(id, dto, auth);
  }

  @Post('indents/:id/reject')
  @Can('supply.dispatch', 'EDIT')
  reject(@Param('id') id: string, @Body() dto: RejectIndentDto, @CurrentUser() auth: AuthUser) {
    return this.indents.reject(id, dto, auth);
  }

  @Post('indents/:id/dispatch')
  @Can('supply.dispatch', 'EDIT')
  dispatch(@Param('id') id: string, @Body() dto: DispatchIndentDto, @CurrentUser() auth: AuthUser) {
    return this.indents.dispatch(id, dto, auth);
  }

  @Post('indents/:id/receive')
  @Can('supply.indent', 'EDIT')
  receive(@Param('id') id: string, @Body() dto: ReceiveIndentDto, @CurrentUser() auth: AuthUser) {
    return this.indents.receive(id, dto, auth);
  }

  @Get('board')
  @Can('supply.dispatch', 'VIEW')
  board(@Query() q: BoardQueryDto, @CurrentUser() auth: AuthUser) {
    return this.indents.board(q, auth);
  }
}

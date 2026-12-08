import { BadRequestException, Body, Controller, Get, Param, Patch, Post, Query, UploadedFile, UseInterceptors } from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBearerAuth, ApiConsumes, ApiTags } from '@nestjs/swagger';
import { Can } from '../../common/decorators/can.decorator';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { AiChecklistService } from './ai-checklist.service';
import { AiCreditsService } from './ai-credits.service';
import { AiFilesService, MAX_FILE_BYTES } from './ai-files.service';
import { AiInsightsService } from './ai-insights.service';
import { AiMappingService } from './ai-mapping.service';
import { AiSessionsService } from './ai-sessions.service';
import { ChangeSetApplyService } from './change-set-apply.service';
import { ChangeSetsService } from './change-sets.service';
import {
  ApplyDto,
  BuildChangeSetDto,
  ChangeSetGetQuery,
  ChangeSetListQuery,
  CreateSessionDto,
  DailyInsightQuery,
  ForecastQuery,
  PatchItemDto,
  PostMessageDto,
  SaveProfileDto,
  SuggestMappingDto,
} from './dto/ai.dto';

/** AI assistant (PLAN 2.7). `ai.use` EDIT on every route except the two insights GETs, which follow the dashboard (`reports.view`). */
@ApiTags('ai')
@ApiBearerAuth()
@Can('ai.use', 'EDIT')
@Controller('ai')
export class AiController {
  constructor(
    private sessions: AiSessionsService,
    private files: AiFilesService,
    private mappings: AiMappingService,
    private sets: ChangeSetsService,
    private apply: ChangeSetApplyService,
    private checklist: AiChecklistService,
    private insights: AiInsightsService,
    private credits: AiCreditsService,
  ) {}

  @Get('credits')
  creditsUsage(@CurrentUser() auth: AuthUser) {
    return this.credits.usage(auth.tenantId);
  }

  @Get('sessions')
  listSessions(@CurrentUser() auth: AuthUser) {
    return this.sessions.list(auth);
  }

  @Post('sessions')
  createSession(@Body() dto: CreateSessionDto, @CurrentUser() auth: AuthUser) {
    return this.sessions.create(auth, dto.title);
  }

  @Get('sessions/:id')
  getSession(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.sessions.get(id, auth);
  }

  @Post('sessions/:id/messages')
  postMessage(@Param('id') id: string, @Body() dto: PostMessageDto, @CurrentUser() auth: AuthUser) {
    return this.sessions.postMessage(id, dto, auth);
  }

  @Post('files')
  @ApiConsumes('multipart/form-data')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: MAX_FILE_BYTES } }))
  upload(@UploadedFile() file: Express.Multer.File, @CurrentUser() auth: AuthUser) {
    if (!file) throw new BadRequestException('File required');
    return this.files.upload(file, auth);
  }

  @Post('mappings/suggest')
  suggest(@Body() dto: SuggestMappingDto, @CurrentUser() auth: AuthUser) {
    return this.mappings.suggest(dto, auth);
  }

  @Post('mappings/profiles')
  saveProfile(@Body() dto: SaveProfileDto, @CurrentUser() auth: AuthUser) {
    return this.mappings.saveProfile(dto, auth);
  }

  @Post('change-sets/build')
  build(@Body() dto: BuildChangeSetDto, @CurrentUser() auth: AuthUser) {
    return this.sets.build({ ...dto, rule: dto.rule as never }, auth);
  }

  @Get('change-sets')
  listSets(@Query() q: ChangeSetListQuery) {
    return this.sets.list(q.kind);
  }

  @Get('change-sets/:id')
  getSet(@Param('id') id: string, @Query() q: ChangeSetGetQuery) {
    return this.sets.get(id, q.filter ?? 'all', q.page ?? 1);
  }

  @Patch('change-sets/:id/items/:itemId')
  patchItem(@Param('id') id: string, @Param('itemId') itemId: string, @Body() dto: PatchItemDto, @CurrentUser() auth: AuthUser) {
    return this.sets.patchItem(id, itemId, dto, auth);
  }

  @Post('change-sets/:id/apply')
  applySet(@Param('id') id: string, @Body() dto: ApplyDto, @CurrentUser() auth: AuthUser) {
    return this.apply.apply(id, dto, auth);
  }

  @Post('change-sets/:id/undo')
  undoSet(@Param('id') id: string, @CurrentUser() auth: AuthUser) {
    return this.apply.undo(id, auth);
  }

  @Get('checklist')
  getChecklist(@CurrentUser() auth: AuthUser) {
    return this.checklist.get(auth);
  }

  @Get('insights/daily')
  @Can('reports.view', 'LIMITED')
  daily(@Query() q: DailyInsightQuery, @CurrentUser() auth: AuthUser) {
    return this.insights.daily(q, auth);
  }

  @Get('insights/forecast')
  @Can('reports.view', 'LIMITED')
  forecast(@Query() q: ForecastQuery, @CurrentUser() auth: AuthUser) {
    return this.insights.forecast(q, auth);
  }
}

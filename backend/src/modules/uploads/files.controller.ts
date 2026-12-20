import { Controller, Get, Inject, Param, Res } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Response } from 'express';
import { AuthUser, CurrentUser } from '../../common/decorators/current-user.decorator';
import { STORAGE_SERVICE } from './storage.interface';
import { UploadStorageService } from './upload-storage.service';

/**
 * Private uploads (expense receipts, stock and GRN photos): only signed-in
 * staff of the tenant that uploaded the file may fetch it. Anyone else gets a
 * 404, so a link that leaks does not reveal whether the file exists.
 * Security hardening before selling (Dec 2026).
 */
@ApiTags('files')
@ApiBearerAuth()
@Controller('files')
export class FilesController {
  constructor(@Inject(STORAGE_SERVICE) private readonly storage: UploadStorageService) {}

  @Get(':folder/:tenantId/:name')
  async get(
    @CurrentUser() auth: AuthUser,
    @Param('folder') folder: string,
    @Param('tenantId') tenantId: string,
    @Param('name') name: string,
    @Res() res: Response,
  ) {
    const { body, contentType } = await this.storage.readPrivate(folder, tenantId, name, auth.tenantId);
    res.setHeader('Content-Type', contentType);
    res.setHeader('Cache-Control', 'private, max-age=300');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Content-Security-Policy', "default-src 'none'; sandbox");
    res.send(body);
  }
}

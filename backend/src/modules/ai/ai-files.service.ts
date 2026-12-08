import { Injectable, Logger, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { BlobStorageService } from '../../common/storage/blob-storage.service';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { AiRepository } from './ai.repository';
import { ParsedSheet, SheetPreview, parseCsv, parseXlsx, previewOf } from './sheet-parser';

export const MAX_FILE_BYTES = 10 * 1024 * 1024;
export const FILE_TTL_DAYS = 7;
const CLEANUP_INTERVAL_MS = 60 * 60_000;

export type AiFileKind = 'SHEET' | 'PDF' | 'IMAGE';

const EXT: Record<string, { kind: AiFileKind; mime: string }> = {
  xlsx: { kind: 'SHEET', mime: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' },
  csv: { kind: 'SHEET', mime: 'text/csv' },
  pdf: { kind: 'PDF', mime: 'application/pdf' },
  png: { kind: 'IMAGE', mime: 'image/png' },
  jpg: { kind: 'IMAGE', mime: 'image/jpeg' },
  jpeg: { kind: 'IMAGE', mime: 'image/jpeg' },
  webp: { kind: 'IMAGE', mime: 'image/webp' },
};

/** The extension decides (browsers send odd mime types for csv); the mime is only a sanity check for images and PDFs. */
export function classifyFile(name: string, mime: string): { kind: AiFileKind; mime: string; ext: string } | null {
  const ext = (name.split('.').pop() ?? '').toLowerCase();
  const hit = EXT[ext];
  if (!hit) return null;
  if (hit.kind === 'IMAGE' && !mime.startsWith('image/')) return null;
  if (hit.kind === 'PDF' && mime !== 'application/pdf' && mime !== 'application/octet-stream') return null;
  return { ...hit, ext };
}

export interface UploadedAiFile {
  id: string;
  name: string;
  kind: AiFileKind;
  size: number;
  sheets: SheetPreview[] | null;
}

@Injectable()
export class AiFilesService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(AiFilesService.name);
  private timer?: NodeJS.Timeout;

  constructor(
    private repo: AiRepository,
    private blobs: BlobStorageService,
  ) {}

  onModuleInit() {
    if (process.env.NODE_ENV === 'test') return;
    this.timer = setInterval(() => void this.runOnce().catch((e) => this.logger.warn(`AI file cleanup failed: ${(e as Error).message}`)), CLEANUP_INTERVAL_MS);
    this.timer.unref?.();
  }

  onModuleDestroy() {
    if (this.timer) clearInterval(this.timer);
  }

  /** Deletes raw files older than 7 days (blob and row). Runs across tenants. */
  async runOnce(now = new Date()): Promise<number> {
    const expired = await TenantContext.runAsSystem(() => this.repo.findExpiredFiles(now));
    for (const f of expired) {
      await this.blobs.delete(f.storageKey);
      await TenantContext.runAsSystem(() => this.repo.deleteFile(f.id));
    }
    return expired.length;
  }

  static kindOf(mime: string): AiFileKind {
    if (mime === 'application/pdf') return 'PDF';
    if (mime.startsWith('image/')) return 'IMAGE';
    return 'SHEET';
  }

  async upload(file: Express.Multer.File | undefined, auth: AuthUser, now = new Date()): Promise<UploadedAiFile> {
    if (!file) throw apiError(400, 'FILE_REQUIRED', 'Attach a file');
    if (file.size > MAX_FILE_BYTES || file.buffer.length > MAX_FILE_BYTES) {
      throw apiError(400, 'FILE_TOO_LARGE', 'Files can be up to 10 MB');
    }
    const cls = classifyFile(file.originalname, file.mimetype);
    if (!cls) throw apiError(400, 'FILE_TYPE_NOT_ALLOWED', 'Use an Excel, CSV, PDF, PNG, JPG or WebP file');

    let sheets: SheetPreview[] | null = null;
    if (cls.kind === 'SHEET') {
      let parsed: ParsedSheet[];
      try {
        parsed = cls.ext === 'csv' ? parseCsv(file.buffer) : await parseXlsx(file.buffer);
      } catch {
        throw apiError(400, 'FILE_UNREADABLE', 'That spreadsheet could not be read');
      }
      if (parsed.length === 0) throw apiError(400, 'FILE_EMPTY', 'The spreadsheet has no rows');
      sheets = parsed.map(previewOf);
    }
    const stored = await this.blobs.store(file.buffer, { mimeType: cls.mime, folder: `ai/${auth.tenantId}` });
    const row = await this.repo.createFile({
      tenantId: auth.tenantId,
      userId: auth.userId,
      name: file.originalname.slice(0, 200),
      mime: cls.mime,
      size: file.size ?? file.buffer.length,
      storageKey: stored.blobPath,
      sheets,
      expiresAt: new Date(now.getTime() + FILE_TTL_DAYS * 86_400_000),
    });
    return { id: row.id, name: row.name, kind: cls.kind, size: row.size, sheets };
  }

  async get(id: string) {
    const file = await this.repo.findFile(id);
    if (!file) throw apiError(404, 'FILE_NOT_FOUND', 'File not found or already deleted');
    return file;
  }

  /** The full parsed sheets of a stored spreadsheet (the stored preview only keeps 50 rows). */
  async fullSheets(file: { mime: string; name: string; storageKey: string }): Promise<ParsedSheet[]> {
    if (AiFilesService.kindOf(file.mime) !== 'SHEET') throw apiError(400, 'NOT_A_SPREADSHEET', 'This file is not a spreadsheet');
    let buffer: Buffer;
    try {
      buffer = await this.blobs.read(file.storageKey);
    } catch {
      throw apiError(404, 'FILE_NOT_FOUND', 'File not found or already deleted');
    }
    return file.name.toLowerCase().endsWith('.csv') ? parseCsv(buffer) : parseXlsx(buffer);
  }

  readBlob(file: { storageKey: string }): Promise<Buffer> {
    return this.blobs.read(file.storageKey);
  }
}

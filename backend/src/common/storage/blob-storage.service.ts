import { Injectable, Logger, NotFoundException } from '@nestjs/common';
import * as path from 'path';
import * as crypto from 'crypto';
import { ObjectStore, objectStoreFromEnv, safeKey } from './object-store';

/**
 * Content-addressed blob store for logos, product images, invoice PDFs and AI
 * uploads. Files go to the server's disk (BLOB_STORAGE_PATH) or, with
 * STORAGE_DRIVER=s3, to a private bucket under "blobs/" (see object-store.ts).
 *
 * Callers put the tenant id in `folder` for tenant files (e.g.
 * `invoices/<tenantId>`), so two tenants with an identical file never share a
 * blob and deleting one can never remove the other's.
 *
 * Nothing here is served as a folder: each kind of file has its own route that
 * checks what may be shown and to whom (Dec 2026).
 */
@Injectable()
export class BlobStorageService {
  private readonly logger = new Logger(BlobStorageService.name);
  /** Replaceable in specs. */
  store_: ObjectStore = objectStoreFromEnv(
    process.env,
    process.env.BLOB_STORAGE_PATH ?? path.join(process.cwd(), 'blob-store'),
    'blobs/',
  );

  async store(
    buffer: Buffer,
    opts: { mimeType: string; folder?: string },
  ): Promise<{ blobPath: string; contentHash: string; sizeBytes: number }> {
    const contentHash = crypto.createHash('sha256').update(buffer).digest('hex');
    const folder = opts.folder ?? 'misc';
    const ext = mimeToExt(opts.mimeType);
    const blobPath = safeKey(`${folder}/${contentHash}${ext}`);
    await this.store_.put(blobPath, buffer, opts.mimeType);
    return { blobPath, contentHash, sizeBytes: buffer.byteLength };
  }

  /** Reads a stored blob. A path outside the store or a missing blob is a 404. */
  async read(blobPath: string): Promise<Buffer> {
    const buffer = await this.store_.get(blobPath);
    if (!buffer) throw new NotFoundException('File not found');
    return buffer;
  }

  async delete(blobPath: string): Promise<void> {
    try {
      await this.store_.delete(blobPath);
    } catch {
      this.logger.warn(`Blob could not be deleted: ${blobPath}`);
    }
  }
}

function mimeToExt(mime: string): string {
  const map: Record<string, string> = {
    'image/webp': '.webp',
    'image/png': '.png',
    'image/jpeg': '.jpg',
    'image/svg+xml': '.svg',
    'application/pdf': '.pdf',
  };
  return map[mime] ?? '';
}

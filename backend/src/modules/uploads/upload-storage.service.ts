import { Injectable, NotFoundException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { randomUUID } from 'crypto';
import { extname, resolve } from 'path';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { ObjectStore, objectStoreFromEnv, safeKey } from '../../common/storage/object-store';
import { StorageService } from './storage.interface';

const SAFE_EXTENSION = /^\.[a-z0-9]{1,10}$/;
const UNSAFE_FOLDER_CHARS = /[^a-z0-9_-]/gi;
const PUBLIC_MARKER = '/uploads/';
const PRIVATE_MARKER = '/files/';

/**
 * Folders anyone may fetch (shown to guests). Every other folder (expense
 * receipts, stock and GRN photos) is private: stored under the tenant id and
 * served only to signed-in staff of that tenant by FilesController.
 */
export const PUBLIC_UPLOAD_FOLDERS = new Set(['products']);

/**
 * Uploaded files (product photos, receipts, stock photos). Stored on the
 * server's disk (UPLOAD_DIR) or, with STORAGE_DRIVER=s3, in a private bucket
 * under "uploads/" so they survive a redeploy (see object-store.ts).
 *
 * URLs returned by save():
 * - public folder:  <PUBLIC_BASE_URL>/uploads/<folder>/<file>          (main.ts)
 * - private folder: <PUBLIC_BASE_URL>/api/v1/files/<folder>/<tenant>/<file> (FilesController)
 *
 * Security hardening before selling (Dec 2026): replaces LocalStorageService,
 * which published every upload as a static folder.
 */
@Injectable()
export class UploadStorageService implements StorageService {
  /** Replaceable in specs. */
  store: ObjectStore;
  private readonly publicBaseUrl: string;
  private readonly apiBase: string;

  constructor(config: ConfigService) {
    this.store = objectStoreFromEnv(process.env, resolve(process.cwd(), config.get<string>('UPLOAD_DIR', './uploads')), 'uploads/');
    this.publicBaseUrl = config.get<string>('PUBLIC_BASE_URL', 'http://localhost:3000').replace(/\/+$/, '');
    this.apiBase = `/${config.get<string>('API_PREFIX', 'api')}/${config.get<string>('API_VERSION', 'v1')}`;
  }

  async save(buffer: Buffer, originalName: string, folder: string): Promise<string> {
    const safeFolder = folder.replace(UNSAFE_FOLDER_CHARS, '') || 'misc';
    const ext = extname(originalName).toLowerCase();
    const fileName = `${randomUUID()}${SAFE_EXTENSION.test(ext) ? ext : ''}`;
    const contentType = contentTypeOf(fileName);

    if (PUBLIC_UPLOAD_FOLDERS.has(safeFolder)) {
      await this.store.put(`${safeFolder}/${fileName}`, buffer, contentType);
      return `${this.publicBaseUrl}${PUBLIC_MARKER}${safeFolder}/${fileName}`;
    }
    const tenantId = TenantContext.get()?.tenantId;
    if (!tenantId) throw new Error(`Private upload to "${safeFolder}" needs a tenant`);
    await this.store.put(`${safeFolder}/${tenantId}/${fileName}`, buffer, contentType);
    return `${this.publicBaseUrl}${this.apiBase}${PRIVATE_MARKER}${safeFolder}/${tenantId}/${fileName}`;
  }

  async remove(url: string): Promise<void> {
    const key = this.keyOfUrl(url);
    if (key) await this.store.delete(key);
  }

  /** A file of a public folder, for GET /uploads/** (404 for private folders). */
  async readPublic(key: string): Promise<{ body: Buffer; contentType: string }> {
    const k = safeKey(key);
    if (!PUBLIC_UPLOAD_FOLDERS.has(k.split('/')[0])) throw new NotFoundException('File not found');
    return this.readKey(k);
  }

  /** A file of a private folder, only for the tenant that owns it. */
  async readPrivate(folder: string, tenantId: string, name: string, callerTenantId: string): Promise<{ body: Buffer; contentType: string }> {
    if (PUBLIC_UPLOAD_FOLDERS.has(folder) || tenantId !== callerTenantId) throw new NotFoundException('File not found');
    return this.readKey(safeKey(`${folder}/${tenantId}/${name}`));
  }

  private async readKey(key: string): Promise<{ body: Buffer; contentType: string }> {
    const body = await this.store.get(key);
    if (!body) throw new NotFoundException('File not found');
    return { body, contentType: contentTypeOf(key) };
  }

  /** The store key behind a URL from save(), or null for anything else. */
  private keyOfUrl(url: string): string | null {
    for (const marker of [`${this.apiBase}${PRIVATE_MARKER}`, PUBLIC_MARKER]) {
      const i = url.indexOf(marker);
      if (i < 0) continue;
      try {
        return safeKey(decodeURIComponent(url.slice(i + marker.length)));
      } catch {
        return null;
      }
    }
    return null;
  }
}

/** Content type from the file extension; unknown types download rather than render. */
export function contentTypeOf(name: string): string {
  const map: Record<string, string> = {
    '.jpg': 'image/jpeg',
    '.jpeg': 'image/jpeg',
    '.png': 'image/png',
    '.webp': 'image/webp',
    '.gif': 'image/gif',
    '.pdf': 'application/pdf',
  };
  return map[extname(name).toLowerCase()] ?? 'application/octet-stream';
}

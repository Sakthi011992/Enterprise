/**
 * Where stored files live: the server's own disk, or an S3-compatible bucket.
 *
 * Purpose: on hosts like Render the server's disk is wiped on every deploy or
 * restart, so logos, product photos, invoices and receipts kept there are
 * lost. With STORAGE_DRIVER=s3 the same files go to a bucket (AWS S3,
 * Cloudflare R2, Backblaze B2, MinIO ...) and survive.
 *
 * Settings (STORAGE_DRIVER=s3): S3_BUCKET, S3_REGION (default "auto"),
 * S3_ENDPOINT (leave empty for AWS), S3_ACCESS_KEY_ID, S3_SECRET_ACCESS_KEY,
 * S3_FORCE_PATH_STYLE=true for MinIO. The bucket stays private: the API reads
 * from it and decides who may see each file.
 *
 * Keys are checked by `safeKey`: no "..", no absolute paths, no NUL, so a key
 * built from user input can never reach outside the store.
 *
 * Security hardening before selling (Dec 2026).
 */
import { NotFoundException } from '@nestjs/common';
import * as fs from 'fs/promises';
import * as path from 'path';

export interface ObjectStore {
  /** "local" or "s3", for logs and warnings. */
  readonly kind: 'local' | 's3';
  put(key: string, body: Buffer, contentType: string): Promise<void>;
  /** The object's bytes, or null when it does not exist. */
  get(key: string): Promise<Buffer | null>;
  /** Missing objects are ignored. */
  delete(key: string): Promise<void>;
}

type Env = Record<string, string | undefined>;

/** Returns the key when it is a plain relative path; otherwise a 404 (never a hint about why). */
export function safeKey(key: string): string {
  const parts = (key ?? '').split('/');
  if (
    !key ||
    key.includes('\0') ||
    key.includes('\\') ||
    key.startsWith('/') ||
    parts.some((p) => p === '' || p === '.' || p === '..')
  ) {
    throw new NotFoundException('File not found');
  }
  return key;
}

export class LocalObjectStore implements ObjectStore {
  readonly kind = 'local' as const;
  private readonly root: string;

  constructor(root: string) {
    this.root = path.resolve(root);
  }

  /** Full path of a key, refusing anything outside the root (belt and braces after safeKey). */
  pathOf(key: string): string {
    const full = path.resolve(this.root, safeKey(key));
    if (!full.startsWith(this.root + path.sep)) throw new NotFoundException('File not found');
    return full;
  }

  async put(key: string, body: Buffer): Promise<void> {
    const full = this.pathOf(key);
    await fs.mkdir(path.dirname(full), { recursive: true });
    await fs.writeFile(full, body);
  }

  async get(key: string): Promise<Buffer | null> {
    try {
      return await fs.readFile(this.pathOf(key));
    } catch (e) {
      if (e instanceof NotFoundException) throw e;
      return null;
    }
  }

  async delete(key: string): Promise<void> {
    try {
      await fs.unlink(this.pathOf(key));
    } catch (e) {
      if ((e as NodeJS.ErrnoException).code !== 'ENOENT') throw e;
    }
  }
}

/** The few S3 client calls used here, so specs can pass a fake. */
export interface S3Like {
  send(command: unknown): Promise<any>;
}

export class S3ObjectStore implements ObjectStore {
  readonly kind = 's3' as const;

  constructor(
    private readonly client: S3Like,
    private readonly bucket: string,
    /** Folder inside the bucket ("blobs/", "uploads/"), so one bucket can hold both stores. */
    private readonly prefix: string,
    private readonly commands: {
      Put: new (input: any) => unknown;
      Get: new (input: any) => unknown;
      Delete: new (input: any) => unknown;
    },
  ) {}

  private keyOf(key: string): string {
    return `${this.prefix}${safeKey(key)}`;
  }

  async put(key: string, body: Buffer, contentType: string): Promise<void> {
    await this.client.send(new this.commands.Put({ Bucket: this.bucket, Key: this.keyOf(key), Body: body, ContentType: contentType }));
  }

  async get(key: string): Promise<Buffer | null> {
    try {
      const out = await this.client.send(new this.commands.Get({ Bucket: this.bucket, Key: this.keyOf(key) }));
      const bytes: Uint8Array = await out.Body.transformToByteArray();
      return Buffer.from(bytes);
    } catch (e) {
      const err = e as { name?: string; $metadata?: { httpStatusCode?: number } };
      if (err.name === 'NoSuchKey' || err.name === 'NotFound' || err.$metadata?.httpStatusCode === 404) return null;
      throw e;
    }
  }

  async delete(key: string): Promise<void> {
    await this.client.send(new this.commands.Delete({ Bucket: this.bucket, Key: this.keyOf(key) }));
  }
}

export function storageDriver(env: Env): 'local' | 's3' {
  return (env.STORAGE_DRIVER ?? 'local').toLowerCase() === 's3' ? 's3' : 'local';
}

/**
 * Builds the store for one kind of file. `localRoot` is used with the local
 * driver; `prefix` ("blobs/" or "uploads/") with S3.
 */
export function objectStoreFromEnv(env: Env, localRoot: string, prefix: string): ObjectStore {
  if (storageDriver(env) === 'local') return new LocalObjectStore(localRoot);
  const missing = ['S3_BUCKET', 'S3_ACCESS_KEY_ID', 'S3_SECRET_ACCESS_KEY'].filter((k) => !env[k]);
  if (missing.length) throw new Error(`STORAGE_DRIVER=s3 needs ${missing.join(', ')}`);
  // Loaded only when used, so local setups do not pay for the SDK at start-up.
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  const sdk = require('@aws-sdk/client-s3');
  const client = new sdk.S3Client({
    region: env.S3_REGION || 'auto',
    endpoint: env.S3_ENDPOINT || undefined,
    forcePathStyle: env.S3_FORCE_PATH_STYLE === 'true',
    credentials: { accessKeyId: env.S3_ACCESS_KEY_ID as string, secretAccessKey: env.S3_SECRET_ACCESS_KEY as string },
  });
  return new S3ObjectStore(client, env.S3_BUCKET as string, prefix, {
    Put: sdk.PutObjectCommand,
    Get: sdk.GetObjectCommand,
    Delete: sdk.DeleteObjectCommand,
  });
}

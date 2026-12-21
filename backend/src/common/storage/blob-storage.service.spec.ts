/** The blob store never reads or writes outside its own folder. Security hardening (Dec 2026). */
import { mkdtempSync, writeFileSync } from 'fs';
import { tmpdir } from 'os';
import { join } from 'path';
import { NotFoundException } from '@nestjs/common';
import { BlobStorageService } from './blob-storage.service';

describe('BlobStorageService', () => {
  const root = mkdtempSync(join(tmpdir(), 'blobs-'));
  const outside = join(root, '..', `outside-${Date.now()}.txt`);
  let svc: BlobStorageService;

  beforeAll(() => {
    process.env.BLOB_STORAGE_PATH = root;
    writeFileSync(outside, 'secret');
    svc = new BlobStorageService();
  });

  afterAll(() => {
    delete process.env.BLOB_STORAGE_PATH;
  });

  it('stores and reads back a blob', async () => {
    const stored = await svc.store(Buffer.from('hello'), { mimeType: 'image/png', folder: 'products' });
    expect(stored.blobPath).toMatch(/^products\/[0-9a-f]{64}\.png$/);
    expect((await svc.read(stored.blobPath)).toString()).toBe('hello');
  });

  it.each(['../' + outside.split('/').pop(), '../../etc/passwd', outside, 'products/../../x', '', 'a\0b'])(
    'refuses %j with 404',
    async (p) => {
      await expect(svc.read(p)).rejects.toBeInstanceOf(NotFoundException);
    },
  );

  it('answers 404 for a missing blob', async () => {
    await expect(svc.read('products/missing.png')).rejects.toBeInstanceOf(NotFoundException);
  });

  it('refuses to store into a folder outside the store', async () => {
    await expect(svc.store(Buffer.from('x'), { mimeType: 'image/png', folder: '../escape' })).rejects.toBeInstanceOf(NotFoundException);
  });
});

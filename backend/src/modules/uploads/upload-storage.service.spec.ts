/** Uploads: public folders by URL, private folders per tenant only. Security hardening (Dec 2026). */
import { mkdtempSync } from 'fs';
import { tmpdir } from 'os';
import { join } from 'path';
import { NotFoundException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { TenantContext } from '../../common/tenancy/tenant-context';
import { UploadStorageService } from './upload-storage.service';

function setup() {
  const dir = mkdtempSync(join(tmpdir(), 'uploads-'));
  return new UploadStorageService(new ConfigService({ UPLOAD_DIR: dir, PUBLIC_BASE_URL: 'https://api.example.in/' }));
}

const asTenant = <T>(tenantId: string, fn: () => Promise<T>) => TenantContext.run({ tenantId }, fn);

describe('UploadStorageService', () => {
  it('product photos get a public /uploads URL and can be read without a tenant', async () => {
    const svc = setup();
    const url = await asTenant('t1', () => svc.save(Buffer.from('img'), 'Photo.JPG', 'products'));
    expect(url).toMatch(/^https:\/\/api\.example\.in\/uploads\/products\/[0-9a-f-]{36}\.jpg$/);
    const key = url.split('/uploads/')[1];
    expect(await svc.readPublic(key)).toEqual({ body: Buffer.from('img'), contentType: 'image/jpeg' });
  });

  it('receipts are stored under the tenant, are not public, and only that tenant can read them', async () => {
    const svc = setup();
    const url = await asTenant('t1', () => svc.save(Buffer.from('pdf'), 'bill.pdf', 'receipts'));
    expect(url).toMatch(/^https:\/\/api\.example\.in\/api\/v1\/files\/receipts\/t1\/[0-9a-f-]{36}\.pdf$/);
    const name = url.split('/').pop() as string;
    await expect(svc.readPublic(`receipts/t1/${name}`)).rejects.toBeInstanceOf(NotFoundException);
    expect((await svc.readPrivate('receipts', 't1', name, 't1')).body.toString()).toBe('pdf');
    await expect(svc.readPrivate('receipts', 't1', name, 't2')).rejects.toBeInstanceOf(NotFoundException);
    await expect(svc.readPrivate('receipts', 't1', '..', 't1')).rejects.toBeInstanceOf(NotFoundException);
  });

  it('refuses a private upload outside a tenant, and removes files by their URL', async () => {
    const svc = setup();
    await expect(svc.save(Buffer.from('x'), 'a.jpg', 'stock')).rejects.toThrow(/needs a tenant/);
    const url = await asTenant('t1', () => svc.save(Buffer.from('x'), 'a.jpg', 'stock'));
    await svc.remove(url);
    await expect(svc.readPrivate('stock', 't1', url.split('/').pop() as string, 't1')).rejects.toBeInstanceOf(NotFoundException);
    await svc.remove('https://elsewhere.example/whatever.jpg');
  });

  it('serves unknown file types as downloads, not pages', async () => {
    const svc = setup();
    const url = await asTenant('t1', () => svc.save(Buffer.from('<svg/>'), 'x.svg', 'receipts'));
    expect((await svc.readPrivate('receipts', 't1', url.split('/').pop() as string, 't1')).contentType).toBe('application/octet-stream');
  });
});

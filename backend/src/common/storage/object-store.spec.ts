/** Object store: safe keys, local disk and S3 behaviour. Security hardening (Dec 2026). */
import { mkdtempSync } from 'fs';
import { tmpdir } from 'os';
import { join } from 'path';
import { NotFoundException } from '@nestjs/common';
import { LocalObjectStore, objectStoreFromEnv, S3ObjectStore, safeKey, storageDriver } from './object-store';

describe('safeKey', () => {
  it('accepts plain relative keys', () => {
    expect(safeKey('invoices/t1/abc.pdf')).toBe('invoices/t1/abc.pdf');
  });

  it.each(['', '../x', 'a/../../x', '/etc/passwd', 'a//b', 'a/./b', 'a\\..\\b', 'a\0b'])('refuses %j', (k) => {
    expect(() => safeKey(k)).toThrow(NotFoundException);
  });
});

describe('LocalObjectStore', () => {
  it('puts, gets, deletes, and answers null for missing keys', async () => {
    const store = new LocalObjectStore(mkdtempSync(join(tmpdir(), 'objs-')));
    await store.put('a/b.txt', Buffer.from('hi'));
    expect((await store.get('a/b.txt'))?.toString()).toBe('hi');
    await store.delete('a/b.txt');
    await store.delete('a/b.txt');
    expect(await store.get('a/b.txt')).toBeNull();
    await expect(store.get('../x')).rejects.toBeInstanceOf(NotFoundException);
  });
});

describe('S3ObjectStore', () => {
  class Put { constructor(public input: any) {} }
  class Get { constructor(public input: any) {} }
  class Delete { constructor(public input: any) {} }

  function fake() {
    const objects = new Map<string, Buffer>();
    const client = {
      send: jest.fn(async (cmd: any) => {
        const key = cmd.input.Key;
        if (cmd instanceof Put) objects.set(key, cmd.input.Body);
        if (cmd instanceof Delete) objects.delete(key);
        if (cmd instanceof Get) {
          const b = objects.get(key);
          if (!b) throw Object.assign(new Error('missing'), { name: 'NoSuchKey' });
          return { Body: { transformToByteArray: async () => new Uint8Array(b) } };
        }
        return {};
      }),
    };
    return { objects, client, store: new S3ObjectStore(client, 'bucket', 'blobs/', { Put, Get, Delete }) };
  }

  it('stores under the prefix in the bucket and reads back', async () => {
    const f = fake();
    await f.store.put('logos/x.png', Buffer.from('png'), 'image/png');
    expect([...f.objects.keys()]).toEqual(['blobs/logos/x.png']);
    expect(f.client.send.mock.calls[0][0].input).toMatchObject({ Bucket: 'bucket', ContentType: 'image/png' });
    expect((await f.store.get('logos/x.png'))?.toString()).toBe('png');
    await f.store.delete('logos/x.png');
    expect(await f.store.get('logos/x.png')).toBeNull();
  });

  it('never sends an unsafe key to the bucket', async () => {
    const f = fake();
    await expect(f.store.get('../uploads/receipts/x.jpg')).rejects.toBeInstanceOf(NotFoundException);
    expect(f.client.send).not.toHaveBeenCalled();
  });
});

describe('objectStoreFromEnv', () => {
  it('uses the disk by default and S3 when asked, refusing S3 without its settings', () => {
    expect(storageDriver({})).toBe('local');
    expect(objectStoreFromEnv({}, tmpdir(), 'blobs/').kind).toBe('local');
    expect(() => objectStoreFromEnv({ STORAGE_DRIVER: 's3' }, tmpdir(), 'blobs/')).toThrow(/S3_BUCKET/);
    const s3 = objectStoreFromEnv(
      { STORAGE_DRIVER: 's3', S3_BUCKET: 'b', S3_ACCESS_KEY_ID: 'k', S3_SECRET_ACCESS_KEY: 's', S3_ENDPOINT: 'https://example.r2.cloudflarestorage.com' },
      tmpdir(),
      'blobs/',
    );
    expect(s3.kind).toBe('s3');
  });
});

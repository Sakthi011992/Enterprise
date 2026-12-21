/** Public image routes serve only images recorded in the database. Security hardening (Dec 2026). */
import { NotFoundException } from '@nestjs/common';
import { ProductImagesService } from './product-images.service';
import { BrandingService } from '../branding/branding.service';

const blobs: any = { read: jest.fn(async () => Buffer.from('img')) };

describe('public image routes', () => {
  beforeEach(() => blobs.read.mockClear());

  it('product images: serves a known image, refuses any other path without reading it', async () => {
    const prisma: any = { productImage: { findFirst: jest.fn(async ({ where }: any) => (where.blobPath === 'products/a.webp' ? { id: 'i1' } : null)) } };
    const svc = new ProductImagesService(prisma, blobs, {} as any);
    expect((await svc.serveImage('products/a.webp')).toString()).toBe('img');
    await expect(svc.serveImage('invoices/b.pdf')).rejects.toBeInstanceOf(NotFoundException);
    await expect(svc.serveImage('../package.json')).rejects.toBeInstanceOf(NotFoundException);
    expect(blobs.read).toHaveBeenCalledTimes(1);
  });

  it('logos: serves a known logo with its type, refuses any other path without reading it', async () => {
    const prisma: any = {
      brandLogo: { findFirst: jest.fn(async ({ where }: any) => (where.blobPath === 'logos/l.svg' ? { mimeType: 'image/svg+xml' } : null)) },
    };
    const svc = new BrandingService(prisma, blobs);
    expect(await svc.serveLogo('logos/l.svg')).toEqual({ buffer: Buffer.from('img'), mimeType: 'image/svg+xml' });
    await expect(svc.serveLogo('../package.json')).rejects.toBeInstanceOf(NotFoundException);
    expect(blobs.read).toHaveBeenCalledTimes(1);
  });
});

import { RetentionService } from './retention.service';

const now = new Date('2026-12-08T10:00:00Z');

function setup(files: { id: string; storageKey: string }[], blobDelete?: jest.Mock) {
  let remaining = [...files];
  const repo: any = {
    deleteEventsBefore: jest.fn(async () => ({ count: 7 })),
    deleteChecksBefore: jest.fn(async () => ({ count: 3 })),
    expiredAiFiles: jest.fn(async () => remaining.slice(0, 200)),
    deleteAiFiles: jest.fn(async (ids: string[]) => {
      remaining = remaining.filter((f) => !ids.includes(f.id));
      return { count: ids.length };
    }),
  };
  const blobs: any = { delete: blobDelete ?? jest.fn(async () => undefined) };
  return { svc: new RetentionService(repo, blobs), repo, blobs };
}

describe('RetentionService', () => {
  it('deletes events older than 30 d, checks older than 14 d and AI files with their stored files', async () => {
    const s = setup([{ id: 'f1', storageKey: 'ai/a.xlsx' }, { id: 'f2', storageKey: 'ai/b.pdf' }]);
    const r = await s.svc.runOnce(now);
    expect(r).toEqual({ events: 7, checks: 3, aiFiles: 2 });
    expect(s.repo.deleteEventsBefore).toHaveBeenCalledWith(new Date('2026-11-08T10:00:00Z'));
    expect(s.repo.deleteChecksBefore).toHaveBeenCalledWith(new Date('2026-11-24T10:00:00Z'));
    expect(s.repo.expiredAiFiles).toHaveBeenCalledWith(now, new Date('2026-12-01T10:00:00Z'), 200);
    expect(s.blobs.delete).toHaveBeenCalledWith('ai/a.xlsx');
    expect(s.blobs.delete).toHaveBeenCalledWith('ai/b.pdf');
  });

  it('keeps the row when its file cannot be deleted, so the next run retries', async () => {
    const del = jest.fn(async (key: string) => {
      if (key === 'ai/a.xlsx') throw new Error('disk busy');
    });
    const s = setup([{ id: 'f1', storageKey: 'ai/a.xlsx' }, { id: 'f2', storageKey: 'ai/b.pdf' }], del);
    const r = await s.svc.runOnce(now);
    expect(r.aiFiles).toBe(1);
    expect(s.repo.deleteAiFiles).toHaveBeenCalledWith(['f2']);
  });

  it('does not loop forever when nothing can be deleted', async () => {
    const s = setup([{ id: 'f1', storageKey: 'k' }], jest.fn(async () => { throw new Error('no'); }));
    expect((await s.svc.runOnce(now)).aiFiles).toBe(0);
    expect(s.repo.expiredAiFiles).toHaveBeenCalledTimes(1);
  });
});

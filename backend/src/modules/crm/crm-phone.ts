import { createHash } from 'crypto';

/** sha256 of the E.164 number: the same digest as `hashPhone` in modules/queue/queue.service.ts. */
export function hashPhone(e164: string): string {
  return createHash('sha256').update(e164).digest('hex');
}

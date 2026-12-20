/**
 * Support "view as" tokens stop working as soon as their support session ends.
 *
 * Purpose: a view-as token (claim `imp`, issued by support/actions.service.ts)
 * is a read-only tenant token for platform support. Before Dec 2026 it stayed
 * valid until it expired (up to 30 minutes), even after the venue ended the
 * support session. Now each token names its session (`sid`), and every request
 * checks that the session is still ACTIVE, still has VIEW_AS, belongs to the
 * same tenant and has not passed `endsAt`. Answers are cached for 30 seconds so
 * a busy screen does not query the database on every request.
 *
 * Security hardening before selling (Dec 2026); closes a Phase 11 known gap.
 */

export interface ViewAsSessionRow {
  tenantId: string;
  status: string;
  scope: string[];
  endsAt: Date | null;
}

export const VIEW_AS_CACHE_MS = 30_000;

export class ViewAsCheck {
  private readonly cache = new Map<string, { row: ViewAsSessionRow | null; at: number }>();

  constructor(
    private readonly load: (sessionId: string) => Promise<ViewAsSessionRow | null>,
    private readonly clock: () => number = () => Date.now(),
    private readonly cacheMs = VIEW_AS_CACHE_MS,
  ) {}

  /** True when a token with `imp` and `sid` may still be used for `tenantId`. */
  async allowed(sessionId: string | undefined, tenantId: string): Promise<boolean> {
    if (!sessionId) return false; // view-as tokens without a session id are from before this check
    const now = this.clock();
    let hit = this.cache.get(sessionId);
    if (!hit || now - hit.at > this.cacheMs) {
      hit = { row: await this.load(sessionId), at: now };
      this.cache.set(sessionId, hit);
      if (this.cache.size > 1000) this.cache.delete(this.cache.keys().next().value as string);
    }
    const s = hit.row;
    return (
      !!s &&
      s.status === 'ACTIVE' &&
      s.tenantId === tenantId &&
      s.scope.includes('VIEW_AS') &&
      !!s.endsAt &&
      s.endsAt.getTime() > now
    );
  }
}

import { Global, Injectable, Logger, Module } from '@nestjs/common';

/**
 * Hook the floor, orders and tabs paths call when a table becomes FREE (PLAN 2.6). It lives in this small
 * file, with no import of the queue module, so those modules can inject it (as `@Optional()`) without a
 * circular import. QueueService binds the real handler on module init; until then every call is a no-op.
 * Fire-and-forget: it never throws into the caller and never delays its response (same as GuestHooks).
 */
@Injectable()
export class QueueHooks {
  private readonly logger = new Logger(QueueHooks.name);
  private handler: ((tableId: string) => Promise<unknown>) | null = null;

  /** Called by QueueService.onModuleInit. */
  bind(handler: (tableId: string) => Promise<unknown>): void {
    this.handler = handler;
  }

  /** A table was set to FREE (call after the transaction has committed). */
  tableFreed(tableId: string | null | undefined): void {
    const h = this.handler;
    if (!tableId || !h) return;
    h(tableId).catch((e) => this.logger.warn(`Queue hook failed: ${(e as Error).message}`));
  }
}

/** Global, no dependencies: safe for any module to rely on. QueueModule imports it so it is always loaded. */
@Global()
@Module({ providers: [QueueHooks], exports: [QueueHooks] })
export class QueueHooksModule {}

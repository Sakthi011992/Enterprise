import { Injectable } from '@nestjs/common';
import { Prisma, QueueEntry, QueueMessageKind } from '@prisma/client';

/**
 * PLANNER STUB (Phase 5 PLAN.md 2.5). Q-C replaces this file with the real outbox implementation;
 * the signature of `enqueue` must not change.
 */
@Injectable()
export class QueueMessagingService {
  /** Called inside the caller's transaction: writes QUEUED outbox rows only (no network). */
  async enqueue(
    _tx: Prisma.TransactionClient,
    _entry: QueueEntry,
    _kind: QueueMessageKind,
    _vars: Record<string, string>,
  ): Promise<void> {
    return;
  }
}

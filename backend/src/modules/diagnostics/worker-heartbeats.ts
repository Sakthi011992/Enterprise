import { Injectable } from '@nestjs/common';

/** Interval of each background worker, used by the "workers alive" check (stale = more than 2 intervals). */
export const WORKER_INTERVALS_MS: Record<string, number> = {
  'queue-sender': 5_000,
  'channel-sync': 5_000,
  'queue-jobs': 30_000,
  kds: 60_000,
  'guest-lifecycle': 60_000,
  reservations: 60_000,
  attendance: 5 * 60_000,
};

const beats = new Map<string, Date>();

/**
 * In-memory registry of the last time each setInterval worker ran. The static methods let a worker report without
 * injection (`WorkerHeartbeats.beat('queue-sender')`, one line in its timer); the instance methods are for DI.
 */
@Injectable()
export class WorkerHeartbeats {
  static beat(name: string, at: Date = new Date()): void {
    beats.set(name, at);
  }
  static lastBeat(name: string): Date | null {
    return beats.get(name) ?? null;
  }
  static names(): string[] {
    return [...beats.keys()];
  }
  static reset(): void {
    beats.clear();
  }

  beat(name: string, at: Date = new Date()): void {
    WorkerHeartbeats.beat(name, at);
  }
  lastBeat(name: string): Date | null {
    return WorkerHeartbeats.lastBeat(name);
  }
}

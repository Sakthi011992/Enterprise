import { Global, Injectable, Module, Optional } from '@nestjs/common';
import { Prisma } from '@prisma/client';

/**
 * Hooks the payments, orders, procurement, day-close and reservation paths call into accounting (PLAN 2.5).
 * Same pattern as `CrmHooks` / `ReservationHooks`: a tiny file with no import of AccountingModule, so every
 * consumer injects it as `@Optional()` without a circular import. `AccountingPostingService` binds the real
 * handlers on module init; until then every call is a no-op (nothing is locked, nothing is posted).
 *
 * Deviation from the plan text: the plan sketches an abstract class; this is a concrete injectable with the same
 * method names and arguments, so callers (and their specs) use it exactly as written in 2.5.
 */

/** A non-blocking problem found while posting a day close (returned to the Z response, never thrown). */
export interface DayCloseWarning {
  code: 'UNBALANCED_TO_SUSPENSE' | 'TOTALS_MISMATCH';
  message: string;
  /** Rupees as "123.45" (the residual posted to SUSPENSE, or the difference between the sources). */
  amount?: string;
}

/** What `onDayLocked` reports back. Callers that ignore the return value are fine (the plan types it `void`). */
export interface DayLockPosting {
  /** The DAY_CLOSE journal (also written to `DayClose.journalId`); null when the day had no activity. */
  journalId: string | null;
  cogsJournalId: string | null;
  wastageJournalId: string | null;
  warnings: DayCloseWarning[];
}

export interface HouseChargeArgs {
  orderId: string;
  paymentId: string;
  customerId: string;
  amount: Prisma.Decimal;
}

/**
 * Implemented by A-C (receivables). Abstract so accounting-hooks.ts needs no import of that module. Because Nest
 * providers are not visible across modules, A-C must register itself with `AccountingHooks.bindHouseAccountPoster`
 * on module init (the `@Optional()` constructor injection below only works if the provider is global).
 */
export abstract class HouseAccountPoster {
  /** Writes the CHARGE row of the customer's house account (journal comes with the day close). */
  abstract onHouseCharge(tx: Prisma.TransactionClient, args: HouseChargeArgs): Promise<void>;
}

/**
 * Implemented by `SupplyPostingService` (supply-posting.ts, Phase 9 M-C) and bound on module init with
 * `AccountingHooks.bindSupplyPoster`, so the supply module needs no import of the posting code.
 */
export abstract class SupplyPoster {
  /** Indent dispatched: Dr inter-outlet clearing / Cr inventory at the supplier (INTER_OUTLET `<id>:out`). */
  abstract onIndentDispatched(tx: Prisma.TransactionClient, indentId: string): Promise<void>;
  /** Indent received: receipt, shortage and (franchise) billing and mirror journals. Idempotent per indent. */
  abstract onIndentReceived(tx: Prisma.TransactionClient, indentId: string): Promise<void>;
}

/** What AccountingPostingService binds on module init. */
export interface AccountingHookHandlers {
  assertOpen(outletId: string, businessDate: Date | string): Promise<void>;
  assertOpenAt(outletId: string, at: Date): Promise<void>;
  onGrnPosted(tx: Prisma.TransactionClient, grnId: string): Promise<void>;
  onDebitNote(tx: Prisma.TransactionClient, debitNoteId: string): Promise<void>;
  onDayLocked(tx: Prisma.TransactionClient, dayCloseId: string): Promise<DayLockPosting>;
}

const EMPTY_POSTING: DayLockPosting = { journalId: null, cogsJournalId: null, wastageJournalId: null, warnings: [] };

@Injectable()
export class AccountingHooks {
  private handlers: AccountingHookHandlers | null = null;
  private houseAccounts: HouseAccountPoster | null;
  private supply: SupplyPoster | null = null;

  constructor(@Optional() houseAccounts?: HouseAccountPoster) {
    this.houseAccounts = houseAccounts ?? null;
  }

  /** Called by AccountingPostingService.onModuleInit. */
  bind(handlers: AccountingHookHandlers): void {
    this.handlers = handlers;
  }

  /** Called by A-C's receivables service on module init. */
  bindHouseAccountPoster(poster: HouseAccountPoster): void {
    this.houseAccounts = poster;
  }

  /** Called by SupplyPostingService on module init (Phase 9). */
  bindSupplyPoster(poster: SupplyPoster): void {
    this.supply = poster;
  }

  get isBound(): boolean {
    return this.handlers !== null;
  }

  /**
   * Throws DAY_LOCKED (409) when `businessDate` ('YYYY-MM-DD' or a date-only Date) is locked for the outlet
   * (a Z DayClose with `lockedAt` set). Call it before any write that changes a locked day.
   */
  async assertOpen(outletId: string, businessDate: Date | string): Promise<void> {
    await this.handlers?.assertOpen(outletId, businessDate);
  }

  /**
   * Same check for an instant (an order's `createdAt`, a payment time): the outlet's business date is derived
   * with the 05:00 cut-off in the outlet timezone, as the Z report does. Payments and order voids use this one.
   */
  async assertOpenAt(outletId: string | null | undefined, at: Date): Promise<void> {
    if (!outletId) return;
    await this.handlers?.assertOpenAt(outletId, at);
  }

  /** GRN posted: creates the VendorBill and the BILL journal (idempotent per GRN). */
  async onGrnPosted(tx: Prisma.TransactionClient, grnId: string): Promise<void> {
    await this.handlers?.onGrnPosted(tx, grnId);
  }

  /** Debit note created: reduces the GRN's bill and posts the DEBIT_NOTE journal (idempotent per note). */
  async onDebitNote(tx: Prisma.TransactionClient, debitNoteId: string): Promise<void> {
    await this.handlers?.onDebitNote(tx, debitNoteId);
  }

  /**
   * Z locked: posts DAY_CLOSE + COGS + WASTAGE for that DayClose (idempotent). Never fails on an unbalanced day:
   * the residual goes to SUSPENSE and a warning comes back in `warnings`.
   */
  async onDayLocked(tx: Prisma.TransactionClient, dayCloseId: string): Promise<DayLockPosting> {
    return (await this.handlers?.onDayLocked(tx, dayCloseId)) ?? EMPTY_POSTING;
  }

  /** Phase 9: an indent was dispatched. No-op until the supply poster is bound. */
  async onIndentDispatched(tx: Prisma.TransactionClient, indentId: string): Promise<void> {
    await this.supply?.onIndentDispatched(tx, indentId);
  }

  /** Phase 9: an indent was received (company: stock at cost; franchise: also the supply bill and mirror). */
  async onIndentReceived(tx: Prisma.TransactionClient, indentId: string): Promise<void> {
    await this.supply?.onIndentReceived(tx, indentId);
  }

  /** A HOUSE_ACCOUNT payment line was written: AR entry via the house-account poster. No-op when absent. */
  async onHouseCharge(tx: Prisma.TransactionClient, args: HouseChargeArgs): Promise<void> {
    await this.houseAccounts?.onHouseCharge(tx, args);
  }
}

/** Global, no dependencies: safe for any module to rely on. AccountingModule imports it so it is always loaded. */
@Global()
@Module({ providers: [AccountingHooks], exports: [AccountingHooks] })
export class AccountingHooksModule {}

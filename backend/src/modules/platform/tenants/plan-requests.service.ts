import { Injectable } from '@nestjs/common';
import { apiError } from '../../../common/filters/api-error';
import { PlatformAuditService } from '../audit/platform-audit.service';
import { ChangeInput, SubscriptionChangeService } from './subscription-change.service';
import { TenantNotifier } from './tenant-notifier.service';
import { TenantsRepository } from './tenants.repository';

interface RequestRow {
  id: string;
  tenantId: string;
  kind: string;
  planKey: string | null;
  addonKey: string | null;
  cycle: string | null;
}

/** Plan change requests raised by tenants: list and decide. Approving applies like the subscription PATCH. */
@Injectable()
export class PlanRequestsService {
  /** Injectable clock for specs. */
  clock: () => Date = () => new Date();

  constructor(
    private repo: TenantsRepository,
    private changes: SubscriptionChangeService,
    private notifier: TenantNotifier,
    private audit: PlatformAuditService,
  ) {}

  async list(status?: string) {
    const rows = await this.repo.listPlanRequests(status || undefined);
    const names = new Map((await this.repo.tenantNames([...new Set(rows.map((r) => r.tenantId))])).map((t) => [t.id, t.name]));
    return rows.map((r) => ({ ...r, tenantName: names.get(r.tenantId) ?? null }));
  }

  async decide(id: string, dto: { approve: boolean; note?: string }, actor: { id: string; ip?: string }) {
    const req = await this.repo.findPlanRequest(id);
    if (!req) throw apiError(404, 'PLAN_REQUEST_NOT_FOUND', 'Plan request not found');
    if (req.status !== 'PENDING') throw apiError(409, 'PLAN_REQUEST_DECIDED', 'This request was already decided');

    const claimed = await this.repo.decidePlanRequest(id, {
      status: dto.approve ? 'APPROVED' : 'REJECTED',
      decidedById: actor.id,
      decisionNote: dto.note?.trim() || null,
      decidedAt: this.clock(),
    });
    if (claimed !== 1) throw apiError(409, 'PLAN_REQUEST_DECIDED', 'This request was already decided');

    let applied: Awaited<ReturnType<SubscriptionChangeService['apply']>> | null = null;
    if (dto.approve) {
      try {
        applied = await this.changes.apply(req.tenantId, await this.toChange(req), { id: actor.id, ip: actor.ip });
      } catch (err) {
        await this.repo.reopenPlanRequest(id); // the change failed: the request stays open
        throw err;
      }
    }

    await this.notifier.notify(
      req.tenantId,
      dto.approve ? 'Your plan request was approved' : 'Your plan request was declined',
      dto.note?.trim() || undefined,
      { requestId: id, kind: req.kind },
    );
    await this.audit.log({
      platformUserId: actor.id,
      tenantId: req.tenantId,
      action: dto.approve ? 'PLAN_REQUEST_APPROVED' : 'PLAN_REQUEST_REJECTED',
      entity: 'PlanChangeRequest',
      entityId: id,
      reason: dto.note ?? null,
      ip: actor.ip,
      metadata: { kind: req.kind, planKey: req.planKey, addonKey: req.addonKey, cycle: req.cycle },
    });
    return { id, status: dto.approve ? 'APPROVED' : 'REJECTED', subscription: applied?.subscription ?? null, invoice: applied?.invoice ?? null };
  }

  /** The subscription change a request stands for. Upgrades apply now; downgrades and cycle changes at renewal. */
  private async toChange(req: RequestRow): Promise<ChangeInput> {
    switch (req.kind) {
      case 'UPGRADE':
        if (!req.planKey) throw apiError(400, 'REQUEST_INVALID', 'The request names no plan');
        return { planKey: req.planKey, cycle: (req.cycle as ChangeInput['cycle']) ?? undefined, effective: 'NOW' };
      case 'DOWNGRADE':
        if (!req.planKey) throw apiError(400, 'REQUEST_INVALID', 'The request names no plan');
        return { planKey: req.planKey, cycle: (req.cycle as ChangeInput['cycle']) ?? undefined, effective: 'RENEWAL' };
      case 'CHANGE_CYCLE':
        if (!req.cycle) throw apiError(400, 'REQUEST_INVALID', 'The request names no cycle');
        return { cycle: req.cycle as ChangeInput['cycle'], effective: 'RENEWAL' };
      case 'ADD_ADDON':
      case 'REMOVE_ADDON': {
        if (!req.addonKey) throw apiError(400, 'REQUEST_INVALID', 'The request names no add-on');
        const sub = await this.repo.subscriptionFor(req.tenantId);
        if (!sub) throw apiError(404, 'SUBSCRIPTION_NOT_FOUND', 'This tenant has no subscription');
        const current = new Map(sub.addons.map((a) => [a.addon.key, a.quantity]));
        const have = current.get(req.addonKey) ?? 0;
        if (req.kind === 'ADD_ADDON') current.set(req.addonKey, have + 1);
        else current.set(req.addonKey, Math.max(0, have - 1));
        return { addons: [...current.entries()].map(([key, quantity]) => ({ key, quantity })), effective: 'NOW' };
      }
      default:
        throw apiError(400, 'REQUEST_INVALID', 'Unknown request kind');
    }
  }
}

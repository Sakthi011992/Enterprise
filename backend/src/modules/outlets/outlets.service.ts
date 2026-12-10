import { Injectable, NotFoundException, Optional } from '@nestjs/common';
import { OutletKind, OutletOwnership, Prisma } from '@prisma/client';
import { randomUUID } from 'crypto';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { clearOutletOwnershipCache } from '../../common/guards/franchise-scope.guard';
import { levelAtLeast } from '../../common/permissions/catalog';
import { AuditTrailService } from '../approvals/audit-trail.service';
import { LimitService } from '../entitlements/limit.service';
import { buildClonePlan, CloneSetupPart, emptyClonePlan } from './clone-setup';
import { CreateOutletDto, FranchiseTermsDto, UpdateOutletDto } from './dto/outlet.dto';
import { normalizeGstin, parseDateOnly, resolveStateCode } from './outlet-rules';
import { FranchiseWriteData, OutletRow, OutletsRepository, OutletWriteData } from './outlets.repository';

export interface FranchiseView {
  id: string;
  franchiseeName: string;
  contactName: string | null;
  phone: string | null;
  email: string | null;
  startDate: string;
  royaltyPercent: string;
  marketingFeePercent: string;
  supplyMarkupPercent: string;
  active: boolean;
}

export interface OutletView {
  id: string;
  name: string;
  code: string;
  address: string | null;
  timezone: string;
  isActive: boolean;
  kind: OutletKind;
  ownership: OutletOwnership;
  legalName: string | null;
  gstin: string | null;
  stateCode: string | null;
  phone: string | null;
  invoicePrefix: string;
  franchise: FranchiseView | null;
  counts: { users: number; tables: number; devices: number };
}

export function toFranchiseView(f: NonNullable<OutletRow['franchise']>): FranchiseView {
  return {
    id: f.id,
    franchiseeName: f.franchiseeName,
    contactName: f.contactName,
    phone: f.phone,
    email: f.email,
    startDate: f.startDate.toISOString().slice(0, 10),
    royaltyPercent: f.royaltyPercent.toFixed(2),
    marketingFeePercent: f.marketingFeePercent.toFixed(2),
    supplyMarkupPercent: f.supplyMarkupPercent.toFixed(2),
    active: f.active,
  };
}

/** `withFranchise` false leaves the royalty terms out (they are money terms: only managers see them). */
export function toOutletView(row: OutletRow, withFranchise: boolean): OutletView {
  return {
    id: row.id,
    name: row.name,
    code: row.code,
    address: row.address,
    timezone: row.timezone,
    isActive: row.isActive,
    kind: row.kind,
    ownership: row.ownership,
    legalName: row.legalName,
    gstin: row.gstin,
    stateCode: row.stateCode,
    phone: row.phone,
    invoicePrefix: row.outletSettings?.invoicePrefix ?? 'INV',
    franchise: withFranchise && row.franchise ? toFranchiseView(row.franchise) : null,
    counts: { users: row._count.userOutlets, tables: row._count.diningTables, devices: row._count.devices },
  };
}

const D = (v: number | string) => new Prisma.Decimal(v);

function franchiseData(dto: FranchiseTermsDto): FranchiseWriteData {
  return {
    franchiseeName: dto.franchiseeName.trim(),
    contactName: dto.contactName ?? null,
    phone: dto.phone ?? null,
    email: dto.email ?? null,
    startDate: parseDateOnly(dto.startDate),
    royaltyPercent: D(dto.royaltyPercent),
    marketingFeePercent: D(dto.marketingFeePercent ?? 0),
    supplyMarkupPercent: D(dto.supplyMarkupPercent ?? 0),
    active: dto.active ?? true,
  };
}

@Injectable()
export class OutletsService {
  constructor(
    private repo: OutletsRepository,
    private audit: AuditTrailService,
    @Optional() private limits?: LimitService, // Phase 11 S-C
  ) {}

  /** admin.settings or admin.users VIEW sees every outlet in the tenant. Others see only their own. */
  async list(auth: AuthUser): Promise<OutletView[]> {
    const settings = auth.permissions['admin.settings']?.level ?? 'NONE';
    const users = auth.permissions['admin.users']?.level ?? 'NONE';
    const withFranchise =
      levelAtLeast(auth.permissions['outlets.manage']?.level ?? 'NONE', 'VIEW') ||
      levelAtLeast(auth.permissions['franchise.manage']?.level ?? 'NONE', 'VIEW');
    // admin.users also needs every outlet, to assign staff to outlets.
    const rows =
      levelAtLeast(settings, 'VIEW') || levelAtLeast(users, 'VIEW')
        ? await this.repo.listForTenant(auth.tenantId)
        : await this.repo.listAssignedTo(auth.userId, auth.tenantId);
    return rows.map((r) => toOutletView(r, withFranchise));
  }

  private async assertCodeFree(code: string, auth: AuthUser, exceptId?: string) {
    if (await this.repo.codeTaken(auth.tenantId, code, exceptId)) {
      throw apiError(409, 'OUTLET_CODE_TAKEN', 'Another outlet already uses this code', { code });
    }
  }

  private async assertPrefixFree(prefix: string, auth: AuthUser, exceptId?: string) {
    if (await this.repo.prefixTaken(auth.tenantId, prefix, exceptId)) {
      throw apiError(409, 'INVOICE_PREFIX_TAKEN', 'Another outlet already uses this invoice prefix', { invoicePrefix: prefix });
    }
  }

  async create(dto: CreateOutletDto, auth: AuthUser): Promise<{ outlet: OutletView; cloned: Record<string, number> }> {
    await this.limits?.assertCanAdd(auth.tenantId, 'outlets'); // Phase 11 S-C: 403 LIMIT_REACHED
    await this.assertCodeFree(dto.code, auth);
    await this.assertPrefixFree(dto.invoicePrefix, auth);
    const gstin = normalizeGstin(dto.gstin);
    const stateCode = resolveStateCode(dto.stateCode, gstin);
    const ownership = dto.ownership ?? OutletOwnership.COMPANY_OWNED;
    if (ownership === OutletOwnership.FRANCHISE && !dto.franchise) {
      throw apiError(400, 'FRANCHISE_TERMS_REQUIRED', 'A franchise outlet needs its agreement terms');
    }
    const franchise = ownership === OutletOwnership.FRANCHISE && dto.franchise ? franchiseData(dto.franchise) : null;

    const parts = new Set<CloneSetupPart>(dto.cloneFrom?.parts ?? []);
    if (dto.cloneFrom && !(await this.repo.findOne(dto.cloneFrom.outletId, auth.tenantId))) {
      throw new NotFoundException('The outlet to copy from was not found');
    }

    const outletId = randomUUID();
    const cloned = await this.repo.transaction(async (tx) => {
      const source = dto.cloneFrom ? await this.repo.readCloneSource(tx, dto.cloneFrom.outletId, parts) : null;
      const plan = source
        ? buildClonePlan(source, { tenantId: auth.tenantId, targetId: outletId, newId: randomUUID }, parts)
        : emptyClonePlan();
      // Copying the settings also brings the source's timezone, unless the request names one.
      const timezone = dto.timezone ?? (source && parts.has('settings') ? source.timezone : undefined);

      await this.repo.createOutlet(tx, {
        id: outletId,
        tenantId: auth.tenantId,
        name: dto.name,
        code: dto.code,
        address: dto.address ?? null,
        ...(timezone ? { timezone } : {}),
        kind: dto.kind ?? OutletKind.OUTLET,
        ownership,
        legalName: dto.legalName ?? null,
        gstin: gstin ?? null,
        stateCode: stateCode ?? null,
        phone: dto.phone ?? null,
      });
      await this.repo.upsertSettings(tx, outletId, { ...plan.settings, invoicePrefix: dto.invoicePrefix });

      // D-12: everyone who holds the admin persona anywhere gets it at the new outlet.
      const admins = await this.repo.adminAssignments(tx, auth.tenantId);
      await this.repo.createUserOutlets(tx, admins.map((a) => ({ ...a, outletId })));

      if (franchise) await this.repo.upsertFranchise(tx, auth.tenantId, outletId, franchise);
      await this.repo.writeClone(tx, plan);
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'outlet.create',
        entity: 'Outlet',
        entityId: outletId,
        metadata: {
          outletId,
          code: dto.code,
          kind: dto.kind ?? OutletKind.OUTLET,
          ownership,
          invoicePrefix: dto.invoicePrefix,
          cloneFrom: dto.cloneFrom ? { outletId: dto.cloneFrom.outletId, parts: [...parts] } : null,
          cloned: plan.cloned,
        },
      });
      return plan.cloned;
    });

    return { outlet: await this.view(outletId, auth), cloned };
  }

  async update(id: string, dto: UpdateOutletDto, auth: AuthUser): Promise<OutletView> {
    const existing = await this.repo.findOne(id, auth.tenantId);
    if (!existing) throw new NotFoundException('Outlet not found');
    if (dto.code) await this.assertCodeFree(dto.code, auth, id);

    const prefixChanged = dto.invoicePrefix !== undefined && dto.invoicePrefix !== (existing.outletSettings?.invoicePrefix ?? 'INV');
    if (prefixChanged) await this.assertPrefixFree(dto.invoicePrefix!, auth, id);

    const gstin = normalizeGstin(dto.gstin);
    const stateCode = resolveStateCode(dto.stateCode, gstin);

    const ownershipChanged = dto.ownership !== undefined && dto.ownership !== existing.ownership;
    if (ownershipChanged) {
      if (await this.repo.hasJournalEntries(id)) {
        throw apiError(409, 'OWNERSHIP_LOCKED', 'Ownership cannot change once the outlet has journal entries', { outletId: id });
      }
      if (dto.ownership === OutletOwnership.FRANCHISE && !dto.franchise && !existing.franchise) {
        throw apiError(400, 'FRANCHISE_TERMS_REQUIRED', 'A franchise outlet needs its agreement terms');
      }
    }
    const finalOwnership = dto.ownership ?? existing.ownership;
    const franchise = finalOwnership === OutletOwnership.FRANCHISE && dto.franchise ? franchiseData(dto.franchise) : null;

    const data: OutletWriteData = {
      ...(dto.name !== undefined ? { name: dto.name } : {}),
      ...(dto.code !== undefined ? { code: dto.code } : {}),
      ...(dto.address !== undefined ? { address: dto.address } : {}),
      ...(dto.timezone !== undefined ? { timezone: dto.timezone } : {}),
      ...(dto.isActive !== undefined ? { isActive: dto.isActive } : {}),
      ...(dto.kind !== undefined ? { kind: dto.kind } : {}),
      ...(dto.ownership !== undefined ? { ownership: dto.ownership } : {}),
      ...(dto.legalName !== undefined ? { legalName: dto.legalName } : {}),
      ...(gstin !== undefined ? { gstin } : {}),
      ...(stateCode !== undefined ? { stateCode } : {}),
      ...(dto.phone !== undefined ? { phone: dto.phone } : {}),
    };

    await this.repo.transaction(async (tx) => {
      await this.repo.updateOutlet(tx, id, data);
      if (prefixChanged) await this.repo.upsertSettings(tx, id, { invoicePrefix: dto.invoicePrefix! });
      if (franchise) await this.repo.upsertFranchise(tx, auth.tenantId, id, franchise);
      else if (ownershipChanged && finalOwnership === OutletOwnership.COMPANY_OWNED) await this.repo.deactivateFranchise(tx, id);
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'outlet.update',
        entity: 'Outlet',
        entityId: id,
        metadata: { outletId: id, changed: Object.keys(data), invoicePrefix: prefixChanged ? dto.invoicePrefix : undefined, franchise: franchise ? true : undefined },
      });
    });
    clearOutletOwnershipCache(id); // the scope guard caches ownership for 60 s

    return this.view(id, auth);
  }

  /** PUT /outlets/:id/franchise: creates or replaces the agreement of a franchise outlet. */
  async putFranchise(id: string, dto: FranchiseTermsDto, auth: AuthUser): Promise<FranchiseView> {
    const existing = await this.repo.findOne(id, auth.tenantId);
    if (!existing) throw new NotFoundException('Outlet not found');
    if (existing.ownership !== OutletOwnership.FRANCHISE) {
      throw apiError(409, 'OUTLET_NOT_FRANCHISE', 'Only a franchise outlet has an agreement', { outletId: id });
    }
    const data = franchiseData(dto);
    await this.repo.transaction(async (tx) => {
      await this.repo.upsertFranchise(tx, auth.tenantId, id, data);
      await this.audit.record(tx, {
        tenantId: auth.tenantId,
        actorId: auth.userId,
        action: 'outlet.franchise',
        entity: 'Outlet',
        entityId: id,
        metadata: {
          outletId: id,
          franchiseeName: data.franchiseeName,
          royaltyPercent: data.royaltyPercent.toFixed(2),
          marketingFeePercent: data.marketingFeePercent.toFixed(2),
          supplyMarkupPercent: data.supplyMarkupPercent.toFixed(2),
          startDate: dto.startDate,
          active: data.active,
        },
      });
    });
    const fresh = await this.repo.findOne(id, auth.tenantId);
    return toFranchiseView(fresh!.franchise!);
  }

  private async view(id: string, auth: AuthUser): Promise<OutletView> {
    const row = await this.repo.findOne(id, auth.tenantId);
    if (!row) throw new NotFoundException('Outlet not found');
    return toOutletView(row, true);
  }
}

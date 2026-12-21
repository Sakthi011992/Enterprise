import { Injectable } from '@nestjs/common';
import { randomBytes } from 'node:crypto';
import { DEFAULT_PERSONAS, PERMISSION_CATALOG } from '../../../common/permissions/catalog';
import { hashToken } from '../../auth/token.util';
import { INVITE_TTL_MS } from '../platform.constants';
import { PlatformConfig } from '../platform-config';
import { BootstrapData } from './tenants.repository';
import { appLink } from '../../../common/helpers/app-links';

export interface NewTenantInput {
  name: string;
  slug: string;
  city: string;
  stateCode: string;
  gstin?: string | null;
  admin: { name: string; username: string; email?: string | null; phone?: string | null };
  outlet: { name: string; code: string; timezone: string };
}

/**
 * What it takes to start a tenant: the default personas with their permission matrix, one outlet and the first admin
 * (no password: an invite link, the existing password-reset mechanism, sets it). This is the minimum of what
 * `prisma/seed.ts` does for a tenant; the seed itself is never imported.
 */
@Injectable()
export class TenantBootstrapService {
  constructor(private config: PlatformConfig) {}

  build(input: NewTenantInput): BootstrapData {
    return {
      tenant: { name: input.name, slug: input.slug },
      outlet: { name: input.outlet.name, code: input.outlet.code, timezone: input.outlet.timezone, stateCode: input.stateCode },
      personas: DEFAULT_PERSONAS.map((p) => ({
        key: p.key,
        name: p.name,
        homeRoute: p.homeRoute,
        loginMethod: p.loginMethod,
        isSystem: p.isSystem,
        permissions: PERMISSION_CATALOG.filter((c) => p.matrix[c.key] !== undefined).map((c) => {
          const grant = p.matrix[c.key]!;
          return { permissionKey: c.key, level: grant.level, limitValue: grant.limit !== undefined ? String(grant.limit) : null };
        }),
      })),
      adminPersonaKey: 'admin',
      admin: {
        username: input.admin.username,
        email: input.admin.email ?? null,
        displayName: input.admin.name,
        phone: input.admin.phone ?? null,
      },
      profile: { city: input.city, stateCode: input.stateCode, gstin: input.gstin ?? null, billingEmail: input.admin.email ?? null, billingPhone: input.admin.phone ?? null },
    };
  }

  /** A fresh 72-hour invite: the raw token goes in the link, only its sha256 is stored (like password reset). */
  newInvite(now: Date): { raw: string; tokenHash: string; expiresAt: Date; url: string } {
    const raw = randomBytes(32).toString('base64url');
    return {
      raw,
      tokenHash: hashToken(raw),
      expiresAt: new Date(now.getTime() + INVITE_TTL_MS),
      url: appLink(this.config.appBaseUrl(), `/reset-password?token=${raw}`),
    };
  }
}

import { Customer } from '@prisma/client';
import type { LoyaltyTier } from '../crm-config/crm-config.types';
import { maskPhone } from '../queue/queue-view';

/** Customer API views (PLAN 2.4). The full phone number is never returned. */

export interface CustomerView {
  id: string;
  name: string;
  phoneMasked: string | null;
  email: string | null;
  birthday: string | null;
  notes: string | null;
  tier: { key: string; name: string };
  pointsBalance: number;
  visits: number;
  lifetimeSpend: string;
  lastVisitAt: string | null;
  consent: { whatsapp: boolean; sms: boolean; email: boolean };
  source: string;
  erased: boolean;
  createdAt: string;
}

export function tierRef(key: string, tiers: LoyaltyTier[]): { key: string; name: string } {
  const t = tiers.find((x) => x.key === key);
  return { key, name: t?.name ?? key };
}

const dateOnly = (d: Date | null) => (d ? d.toISOString().slice(0, 10) : null);

export function toCustomerView(c: Customer, tiers: LoyaltyTier[]): CustomerView {
  return {
    id: c.id,
    name: c.name,
    phoneMasked: maskPhone(c.phoneE164),
    email: c.email,
    birthday: dateOnly(c.birthday),
    notes: c.notes,
    tier: tierRef(c.tierKey, tiers),
    pointsBalance: c.pointsBalance,
    visits: c.visits,
    lifetimeSpend: c.lifetimeSpend.toFixed(2),
    lastVisitAt: c.lastVisitAt ? c.lastVisitAt.toISOString() : null,
    consent: { whatsapp: c.consentWhatsapp, sms: c.consentSms, email: c.consentEmail },
    source: c.source,
    erased: c.erasedAt !== null,
    createdAt: c.createdAt.toISOString(),
  };
}

import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { CrmConfigService } from '../crm-config/crm-config.service';
import { normalisePhone } from '../queue/queue-math';
import { hashPhone } from './crm-phone';
import { headerIndex, looksLikeEmail, parseBirthday, parseCsv, parseFlag, recordOf } from './csv';
import { CrmRepository } from './crm.repository';

export const MAX_IMPORT_BYTES = 2 * 1024 * 1024;
export const MAX_IMPORT_ROWS = 5000;

export interface ImportResult {
  created: number;
  updated: number;
  /** `row` is the line number in the file (the header is line 1). */
  errors: { row: number; code: string }[];
}

/** POST /crm/customers/import: creates new customers; for an existing phone only the empty fields are filled. */
@Injectable()
export class CrmImportService {
  constructor(
    private repo: CrmRepository,
    private config: CrmConfigService,
  ) {}

  async import(file: { buffer: Buffer; size?: number } | undefined, auth: AuthUser): Promise<ImportResult> {
    if (!file?.buffer?.length) throw apiError(400, 'CSV_INVALID', 'Upload a CSV file');
    if (file.buffer.length > MAX_IMPORT_BYTES) throw apiError(400, 'CSV_INVALID', 'The file is larger than 2 MB');

    let rows: string[][];
    try {
      rows = parseCsv(file.buffer.toString('utf8'));
    } catch {
      throw apiError(400, 'CSV_INVALID', 'The file is not valid CSV');
    }
    if (rows.length === 0) throw apiError(400, 'CSV_INVALID', 'The file is empty');
    const idx = headerIndex(rows[0]);
    if (!idx.has('name')) throw apiError(400, 'CSV_INVALID', 'The first row must have a "name" column');
    const data = rows.slice(1);
    if (data.length > MAX_IMPORT_ROWS) throw apiError(400, 'CSV_INVALID', `At most ${MAX_IMPORT_ROWS} rows can be imported at once`);

    const cfg = await this.config.get(auth.tenantId);
    const firstTier = cfg.loyalty.tiers[0].key;
    const out: ImportResult = { created: 0, updated: 0, errors: [] };

    for (let i = 0; i < data.length; i++) {
      const line = i + 2;
      const rec = recordOf(data[i], idx);
      const fail = (code: string) => out.errors.push({ row: line, code });

      const name = (rec.name ?? '').trim();
      if (!name) { fail('NAME_REQUIRED'); continue; }
      let phoneE164: string | null = null;
      if (rec.mobile) {
        phoneE164 = normalisePhone(rec.mobile);
        if (!phoneE164) { fail('PHONE_INVALID'); continue; }
      }
      if (rec.email && !looksLikeEmail(rec.email)) { fail('EMAIL_INVALID'); continue; }
      let birthday: Date | null = null;
      if (rec.birthday) {
        const iso = parseBirthday(rec.birthday);
        if (!iso) { fail('BIRTHDAY_INVALID'); continue; }
        birthday = new Date(`${iso}T00:00:00.000Z`);
      }

      try {
        const phoneHash = phoneE164 ? hashPhone(phoneE164) : null;
        const existing = phoneHash ? await this.repo.findByPhoneHash(phoneHash) : null;
        if (existing) {
          // Existing profile: fill the empty fields only. Names and consent are never overwritten by an import.
          const patch: Record<string, unknown> = {};
          if (!existing.email && rec.email) patch.email = rec.email;
          if (!existing.birthday && birthday) patch.birthday = birthday;
          if (Object.keys(patch).length > 0) {
            await this.repo.updateCustomer(existing.id, patch);
            out.updated += 1;
          }
          continue;
        }
        const consent = parseFlag(rec.whatsapp_consent) || parseFlag(rec.sms_consent) || parseFlag(rec.email_consent);
        await this.repo.createCustomer({
          tenantId: auth.tenantId,
          name: name.slice(0, 80),
          phoneE164,
          phoneHash,
          email: rec.email || null,
          birthday,
          tierKey: firstTier,
          consentWhatsapp: parseFlag(rec.whatsapp_consent),
          consentSms: parseFlag(rec.sms_consent),
          consentEmail: parseFlag(rec.email_consent),
          consentUpdatedAt: consent ? new Date() : null,
          source: 'IMPORT',
          createdById: auth.userId,
        });
        out.created += 1;
      } catch {
        fail('ROW_FAILED');
      }
    }
    return out;
  }
}

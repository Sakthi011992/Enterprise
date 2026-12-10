import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { redact } from '../../common/logging/redact';
import { AiCreditsService } from './ai-credits.service';
import { AiFilesService } from './ai-files.service';
import { AiRepository } from './ai.repository';
import { Confidence, MappingKind, MAPPING_KINDS, TARGETS, headerSignature, isValidTarget, suggestMapping } from './mapping-rules';
import { Cell, SheetPreview } from './sheet-parser';

export interface MappingColumn {
  header: string;
  target: string | null;
  confidence: Confidence;
  sample: string | null;
}

export interface MappingSuggestResult {
  columns: MappingColumn[];
  profileId: string | null;
}

export const MAP_COLUMNS_TOOL = {
  name: 'map_columns',
  description: 'Map each spreadsheet column header to one target field. Use null when no target fits.',
  input_schema: {
    type: 'object',
    properties: {
      columns: {
        type: 'array',
        items: {
          type: 'object',
          properties: {
            header: { type: 'string' },
            target: { type: ['string', 'null'] },
            confidence: { type: 'string', enum: ['HIGH', 'CHECK', 'LOW'] },
          },
          required: ['header', 'target', 'confidence'],
        },
      },
    },
    required: ['columns'],
  },
};

export function assertKind(kind: string): MappingKind {
  if (!MAPPING_KINDS.includes(kind as MappingKind)) {
    throw apiError(400, 'KIND_NOT_SUPPORTED', `Kind must be one of ${MAPPING_KINDS.join(', ')}`);
  }
  return kind as MappingKind;
}

export function pickSheet(sheets: SheetPreview[] | null, name?: string): SheetPreview {
  if (!sheets || sheets.length === 0) throw apiError(400, 'NOT_A_SPREADSHEET', 'This file has no sheets to map');
  const found = name ? sheets.find((s) => s.name === name) : sheets[0];
  if (!found) throw apiError(404, 'SHEET_NOT_FOUND', `Sheet "${name}" was not found`);
  return found;
}

const asText = (c: Cell | undefined): string | null => (c === null || c === undefined ? null : String(c));

@Injectable()
export class AiMappingService {
  constructor(
    private repo: AiRepository,
    private files: AiFilesService,
    private credits: AiCreditsService,
  ) {}

  async suggest(dto: { fileId: string; sheet?: string; kind: string }, auth: AuthUser): Promise<MappingSuggestResult & { credits: number }> {
    const kind = assertKind(dto.kind);
    const file = await this.files.get(dto.fileId);
    const sheet = pickSheet(file.sheets as unknown as SheetPreview[] | null, dto.sheet);
    const sample = (i: number) => {
      for (const r of sheet.rows) if (r[i] !== null && r[i] !== undefined) return asText(r[i]);
      return null;
    };

    const profile = await this.repo.findProfile(kind, headerSignature(sheet.headers));
    if (profile) {
      const saved = profile.mapping as Record<string, string>;
      return {
        columns: sheet.headers.map((header, i) => ({ header, target: saved[header] ?? null, confidence: saved[header] ? ('HIGH' as const) : ('LOW' as const), sample: sample(i) })),
        profileId: profile.id,
        credits: 0,
      };
    }

    const rules = suggestMapping(kind, sheet.headers);
    let chosen = rules;
    let used = 0;
    const samples = sheet.rows.slice(0, 3).map((r) => r.map((c) => (kind === 'STAFF' ? redact(asText(c) ?? '') : asText(c))));
    const res = await this.credits.complete(auth.tenantId, {
      system:
        'You map spreadsheet columns to import fields for a restaurant POS. Call map_columns once with one entry per header. ' +
        `Allowed targets: ${TARGETS[kind].join(', ')}${kind === 'MENU' ? ', variant_price:<label> (for 30 ml, 60 ml, bottle, pitcher or another size/price column)' : ''}. ` +
        'Confidence: HIGH when certain, CHECK when plausible, LOW when guessing.',
      messages: [{ role: 'user', content: JSON.stringify({ kind, headers: sheet.headers, sampleRows: samples }) }],
      tools: [MAP_COLUMNS_TOOL],
      toolChoice: 'map_columns',
      maxTokens: 1024,
      purpose: 'mapping',
    });
    used = res.credits;
    const call = res.toolCalls.find((t) => t.name === 'map_columns');
    const answered = new Map<string, { target: string | null; confidence: Confidence }>();
    for (const c of ((call?.input.columns as unknown[]) ?? []) as { header?: string; target?: string | null; confidence?: string }[]) {
      if (typeof c?.header !== 'string' || !sheet.headers.includes(c.header)) continue;
      const target = typeof c.target === 'string' && isValidTarget(kind, c.target) ? c.target : null;
      const confidence: Confidence = c.confidence === 'HIGH' || c.confidence === 'CHECK' || c.confidence === 'LOW' ? c.confidence : 'CHECK';
      answered.set(c.header, { target, confidence: target ? confidence : 'LOW' });
    }
    // Headers the model skipped or answered badly fall back to the synonym rules.
    chosen = rules.map((r) => {
      const a = answered.get(r.header);
      return a && (a.target || !r.target) ? { header: r.header, target: a.target, confidence: a.confidence } : r;
    });
    return {
      columns: chosen.map((c, i) => ({ header: c.header, target: c.target, confidence: c.confidence, sample: sample(i) })),
      profileId: null,
      credits: used,
    };
  }

  async saveProfile(dto: { kind: string; name: string; headers: string[]; mapping: Record<string, string> }, auth: AuthUser) {
    const kind = assertKind(dto.kind);
    for (const [h, target] of Object.entries(dto.mapping)) {
      if (!isValidTarget(kind, target)) throw apiError(400, 'MAPPING_TARGET_INVALID', `"${target}" is not a field for ${kind}`, { header: h });
    }
    const row = await this.repo.upsertProfile({
      tenantId: auth.tenantId,
      kind,
      name: dto.name.slice(0, 80),
      headerSignature: headerSignature(dto.headers),
      mapping: dto.mapping,
    });
    return { id: row.id, kind: row.kind, name: row.name, headerSignature: row.headerSignature, mapping: row.mapping };
  }
}

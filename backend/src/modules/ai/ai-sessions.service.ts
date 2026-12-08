import { Injectable } from '@nestjs/common';
import { AuthUser } from '../../common/decorators/current-user.decorator';
import { apiError } from '../../common/filters/api-error';
import { AiCreditsService } from './ai-credits.service';
import { AiFilesService } from './ai-files.service';
import { AiRepository } from './ai.repository';
import { ChangeSetSummary, ChangeSetsService } from './change-sets.service';
import { AiBlock, AiMessageIn, AiToolCall, AiToolDef } from './provider/ai-provider';
import { fileBlock } from './provider/anthropic.provider';
import { FILES_MARKER } from './provider/mock.provider';
import { SheetPreview, sheetAsText } from './sheet-parser';

const mappingProp = { type: 'object', additionalProperties: { type: 'string' }, description: 'Column header to target field' };
const importProps = { fileId: { type: 'string' }, sheet: { type: 'string' }, mapping: mappingProp };

export const AI_TOOLS: AiToolDef[] = [
  { name: 'propose_menu_import', description: 'Propose creating/updating menu items from an attached spreadsheet.', input_schema: { type: 'object', properties: importProps, required: ['fileId', 'mapping'] } },
  { name: 'propose_staff_import', description: 'Propose creating staff users (invite links, no passwords) from an attached spreadsheet.', input_schema: { type: 'object', properties: importProps, required: ['fileId', 'mapping'] } },
  { name: 'propose_inventory_items', description: 'Propose stock items from an attached spreadsheet.', input_schema: { type: 'object', properties: importProps, required: ['fileId', 'mapping'] } },
  { name: 'propose_vendors', description: 'Propose vendors from an attached spreadsheet.', input_schema: { type: 'object', properties: importProps, required: ['fileId', 'mapping'] } },
  {
    name: 'propose_price_rule',
    description: 'Propose a happy-hour style percentage discount rule.',
    input_schema: {
      type: 'object',
      properties: {
        name: { type: 'string' },
        percentOff: { type: 'number' },
        categoryNames: { type: 'array', items: { type: 'string' } },
        productNames: { type: 'array', items: { type: 'string' } },
        days: { type: 'array', items: { type: 'integer' }, description: '0 = Sunday' },
        startTime: { type: 'string', description: 'HH:mm' },
        endTime: { type: 'string', description: 'HH:mm' },
        outletScope: { type: 'string', enum: ['CURRENT', 'ALL'] },
      },
      required: ['percentOff', 'startTime', 'endTime'],
    },
  },
];

const TOOL_KIND: Record<string, string> = {
  propose_menu_import: 'MENU',
  propose_staff_import: 'STAFF',
  propose_inventory_items: 'INVENTORY_ITEMS',
  propose_vendors: 'VENDORS',
};

@Injectable()
export class AiSessionsService {
  constructor(
    private repo: AiRepository,
    private files: AiFilesService,
    private credits: AiCreditsService,
    private sets: ChangeSetsService,
  ) {}

  create(auth: AuthUser, title?: string) {
    return this.repo.createSession({ tenantId: auth.tenantId, userId: auth.userId, outletId: auth.outletId ?? null, title: title?.slice(0, 120) ?? null });
  }

  list(auth: AuthUser) {
    return this.repo.listSessions(auth.userId);
  }

  private async owned(id: string, auth: AuthUser) {
    const s = await this.repo.findSession(id, auth.userId);
    if (!s) throw apiError(404, 'SESSION_NOT_FOUND', 'Conversation not found');
    return s;
  }

  async get(id: string, auth: AuthUser) {
    const session = await this.owned(id, auth);
    return { ...session, messages: await this.repo.listMessages(id) };
  }

  private async systemPrompt(auth: AuthUser): Promise<string> {
    const users = await this.credits.remainingFor(auth.tenantId, 'users');
    const perms = Object.entries(auth.permissions ?? {})
      .filter(([k, g]) => ['menu.central', 'menu.edit', 'admin.users', 'stock.purchaseOrders'].includes(k) && g.level !== 'NONE')
      .map(([k, g]) => `${k}=${g.level}`)
      .join(', ');
    return [
      'You are the setup assistant of a restaurant POS. You only PROPOSE changes by calling tools; you never write data and nothing changes until the user applies.',
      `Plan: ${users === null ? 'no user limit' : `${users} more users can be added`}. The user's permissions: ${perms || 'none relevant'}.`,
      'For spreadsheets call propose_menu_import, propose_staff_import, propose_inventory_items or propose_vendors with a header-to-target mapping. For a discount sentence call propose_price_rule.',
      'Keep replies short and plain.',
    ].join('\n');
  }

  async postMessage(sessionId: string, dto: { text: string; fileIds?: string[] }, auth: AuthUser) {
    const session = await this.owned(sessionId, auth);
    const fileIds = [...new Set(dto.fileIds ?? [])];
    const files = fileIds.length > 0 ? await this.repo.findFiles(fileIds) : [];
    if (files.length !== fileIds.length) throw apiError(404, 'FILE_NOT_FOUND', 'An attached file was not found');
    await this.credits.assertCredits(auth.tenantId);

    const attachments = files.map((f) => ({ fileId: f.id, name: f.name, kind: AiFilesService.kindOf(f.mime), size: f.size }));
    const userMsg = await this.repo.createMessage({ sessionId, role: 'USER', content: dto.text, attachments: attachments.length > 0 ? attachments : undefined });

    const blocks: AiBlock[] = [];
    const info = files.map((f) => {
      const sheets = (f.sheets as unknown as SheetPreview[] | null) ?? undefined;
      return { fileId: f.id, name: f.name, kind: AiFilesService.kindOf(f.mime), sheets: sheets?.map((s) => ({ name: s.name, headers: s.headers })) };
    });
    blocks.push({ type: 'text', text: info.length > 0 ? `${dto.text}\n${FILES_MARKER}${JSON.stringify(info)}\n` : dto.text });
    for (const f of files) {
      const kind = AiFilesService.kindOf(f.mime);
      if (kind === 'SHEET') {
        const sheets = (f.sheets as unknown as SheetPreview[] | null) ?? [];
        blocks.push({ type: 'text', text: sheets.map(sheetAsText).join('\n\n') });
      } else {
        const b = fileBlock(f.mime, await this.files.readBlob(f));
        if (b) blocks.push(b);
      }
    }
    const history = (await this.repo.listMessages(sessionId))
      .filter((m) => m.id !== userMsg.id && m.role !== 'TOOL')
      .slice(-8)
      .map((m): AiMessageIn => ({ role: m.role === 'USER' ? 'user' : 'assistant', content: m.content }));

    const res = await this.credits.complete(auth.tenantId, {
      system: await this.systemPrompt(auth),
      messages: [...history, { role: 'user', content: blocks }],
      tools: AI_TOOLS,
      maxTokens: 2048,
      purpose: 'chat',
    });

    const changeSets: ChangeSetSummary[] = [];
    const problems: string[] = [];
    for (const call of res.toolCalls) {
      try {
        changeSets.push(await this.runTool(call, auth, sessionId));
      } catch (e) {
        const msg = (e as { getResponse?: () => { message?: string } }).getResponse?.()?.message ?? (e as Error).message;
        problems.push(`${call.name}: ${msg}`);
      }
    }
    let text = res.content;
    for (const cs of changeSets) text += `${text ? '\n' : ''}${cs.title}: New ${cs.summary.new}, Update ${cs.summary.update}, Needs input ${cs.summary.needsInput}.`;
    for (const p of problems) text += `\nI could not prepare that (${p}).`;
    if (!text) text = 'Done.';
    const assistant = await this.repo.createMessage({ sessionId, role: 'ASSISTANT', content: text, changeSetId: changeSets[0]?.id ?? null, credits: res.credits });
    await this.repo.touchSession(sessionId, session.title ? undefined : dto.text.slice(0, 60));
    return { messages: [userMsg, assistant], changeSets };
  }

  private runTool(call: AiToolCall, auth: AuthUser, sessionId: string): Promise<ChangeSetSummary> {
    const i = call.input as Record<string, unknown>;
    if (call.name === 'propose_price_rule') {
      return this.sets.build({ kind: 'PRICE_RULE', rule: i as never }, auth, sessionId);
    }
    const kind = TOOL_KIND[call.name];
    if (!kind) throw apiError(400, 'TOOL_UNKNOWN', `Unknown tool ${call.name}`);
    return this.sets.build(
      { kind, fileId: String(i.fileId), sheet: i.sheet ? String(i.sheet) : undefined, mapping: (i.mapping as Record<string, string>) ?? {} },
      auth,
      sessionId,
    );
  }
}

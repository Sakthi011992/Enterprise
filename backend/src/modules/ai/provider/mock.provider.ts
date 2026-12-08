import { MAPPING_KINDS, MappingKind, suggestMapping } from '../mapping-rules';
import { AiMessageIn, AiProvider, AiRequest, AiResponse, AiToolCall } from './ai-provider';

/** Marker the session service puts in front of the attached-files JSON in the user message. */
export const FILES_MARKER = 'ATTACHED_FILES:';

const DAY_INDEX: Record<string, number> = { sun: 0, mon: 1, tue: 2, wed: 3, thu: 4, fri: 5, sat: 6 };
const DAY_RE = '(sun|mon|tue|wed|thu|fri|sat)[a-z]*';

function lastUserText(messages: AiMessageIn[]): string {
  for (let i = messages.length - 1; i >= 0; i--) {
    const m = messages[i];
    if (m.role !== 'user') continue;
    if (typeof m.content === 'string') return m.content;
    return m.content.map((b) => (b.type === 'text' ? b.text : '')).join('\n');
  }
  return '';
}

function hhmm(h: number, m: number): string {
  return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
}

/** "Mon–Thu" or "Mon, Wed and Fri" or "daily" to day numbers (0 = Sunday). */
export function parseDays(text: string): number[] {
  const t = text.toLowerCase();
  if (/\b(daily|every ?day|all days|all week)\b/.test(t)) return [0, 1, 2, 3, 4, 5, 6];
  const range = new RegExp(`\\b${DAY_RE}\\s*(?:-|–|—|to|through|thru)\\s*${DAY_RE}\\b`).exec(t);
  if (range) {
    const from = DAY_INDEX[range[1]];
    const to = DAY_INDEX[range[2]];
    const out: number[] = [];
    for (let d = from; ; d = (d + 1) % 7) {
      out.push(d);
      if (d === to || out.length === 7) break;
    }
    return out;
  }
  const found = new Set<number>();
  const re = new RegExp(`\\b${DAY_RE}\\b`, 'g');
  let m: RegExpExecArray | null;
  while ((m = re.exec(t))) found.add(DAY_INDEX[m[1]]);
  return found.size > 0 ? [...found].sort((a, b) => a - b) : [0, 1, 2, 3, 4, 5, 6];
}

/** "5–8 pm", "5pm to 8pm", "17:00-20:00" to HH:mm pair, or null. */
export function parseWindow(text: string): { startTime: string; endTime: string } | null {
  const re = /(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\s*(?:-|–|—|to)\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm)?/i.exec(text);
  if (!re) return null;
  let sh = Number(re[1]);
  const sm = Number(re[2] ?? 0);
  let eh = Number(re[4]);
  const em = Number(re[5] ?? 0);
  const sMer = re[3]?.toLowerCase();
  const eMer = re[6]?.toLowerCase();
  const to24 = (h: number, mer?: string) => (mer === 'pm' && h < 12 ? h + 12 : mer === 'am' && h === 12 ? 0 : h);
  if (sMer || eMer) {
    eh = to24(eh, eMer ?? sMer);
    sh = to24(sh, sMer ?? eMer);
    if (!sMer && sh > eh) sh -= 12; // "11-2 pm"
  }
  if (sh > 23 || eh > 23 || sm > 59 || em > 59) return null;
  return { startTime: hhmm(sh, sm), endTime: hhmm(eh, em) };
}

/** The happy-hour pattern: "Happy hour Mon–Thu 5–8 pm 30 % off beer". Returns the propose_price_rule input or null. */
export function parsePriceRule(text: string): Record<string, unknown> | null {
  const pct = /(\d+(?:\.\d+)?)\s*%\s*off\b\s*(.*)$/i.exec(text);
  if (!pct) return null;
  const win = parseWindow(text);
  if (!win) return null;
  const terms = pct[2]
    .replace(/[.!]+$/, '')
    .replace(/^(on|for|of|all|the)\s+/gi, '')
    .split(/\s*(?:,|&|\band\b)\s*/i)
    .map((s) => s.trim())
    .filter((s) => s.length > 0);
  const beforeOff = text.slice(0, pct.index);
  return {
    name: /happy hour/i.test(text) ? 'Happy hour' : 'Price rule',
    percentOff: Number(pct[1]),
    categoryNames: terms,
    productNames: [],
    days: parseDays(beforeOff),
    ...win,
    outletScope: 'CURRENT',
  };
}

function filesFrom(text: string): { fileId: string; name: string; kind: string; sheets?: { name: string; headers: string[] }[] }[] {
  const i = text.indexOf(FILES_MARKER);
  if (i < 0) return [];
  const rest = text.slice(i + FILES_MARKER.length);
  const end = rest.indexOf('\n');
  try {
    return JSON.parse(end < 0 ? rest : rest.slice(0, end)) as ReturnType<typeof filesFrom>;
  } catch {
    return [];
  }
}

const KIND_TOOL: Record<MappingKind, string> = {
  MENU: 'propose_menu_import',
  STAFF: 'propose_staff_import',
  INVENTORY_ITEMS: 'propose_inventory_items',
  VENDORS: 'propose_vendors',
};

function kindFromText(text: string): MappingKind {
  const t = text.toLowerCase();
  if (/\b(staff|employee|employees|team|waiter|waiters)\b/.test(t)) return 'STAFF';
  if (/\b(vendor|vendors|supplier|suppliers)\b/.test(t)) return 'VENDORS';
  if (/\b(stock|inventory|ingredient|ingredients)\b/.test(t)) return 'INVENTORY_ITEMS';
  return 'MENU';
}

/** Deterministic provider: no network, no randomness. Costs 1 credit per call (AiCreditsService). */
export class MockAiProvider implements AiProvider {
  readonly kind = 'mock' as const;

  async complete(req: AiRequest): Promise<AiResponse> {
    const usage = { input: 1, output: 1 };
    const text = lastUserText(req.messages);

    if (req.purpose === 'mapping') {
      const parsed = safeJson(text) as { kind?: string; headers?: string[] } | null;
      const kind = MAPPING_KINDS.includes(parsed?.kind as MappingKind) ? (parsed!.kind as MappingKind) : 'MENU';
      const columns = suggestMapping(kind, parsed?.headers ?? []);
      return { content: '', toolCalls: [{ id: 'mock-map', name: 'map_columns', input: { columns } }], usage };
    }

    if (req.purpose === 'summary') {
      const facts = safeJson(text) as { template?: string } | null;
      return { content: facts?.template ?? 'Yesterday was a regular day.', toolCalls: [], usage };
    }

    const toolCalls: AiToolCall[] = [];
    const rule = parsePriceRule(text);
    if (rule) {
      toolCalls.push({ id: 'mock-rule', name: 'propose_price_rule', input: rule });
      return { content: `I drafted a price rule: ${rule.percentOff}% off ${(rule.categoryNames as string[]).join(', ')}. Review it and apply when you are ready.`, toolCalls, usage };
    }

    const files = filesFrom(text).filter((f) => f.kind === 'SHEET' || (f.sheets && f.sheets.length > 0));
    if (files.length > 0) {
      const kind = kindFromText(text.slice(0, text.indexOf(FILES_MARKER) >= 0 ? text.indexOf(FILES_MARKER) : undefined));
      const file = files[0];
      const sheet = file.sheets![0];
      const mapping: Record<string, string> = {};
      for (const c of suggestMapping(kind, sheet.headers)) if (c.target) mapping[c.header] = c.target;
      toolCalls.push({ id: 'mock-import', name: KIND_TOOL[kind], input: { fileId: file.fileId, sheet: sheet.name, mapping } });
      return { content: `I read "${file.name}" and mapped ${Object.keys(mapping).length} columns. Check the preview below. Nothing changes until you apply.`, toolCalls, usage };
    }

    return {
      content: 'I can import a menu, staff, stock items or vendors from a spreadsheet, and set up a happy hour from a sentence such as "Happy hour Mon-Thu 5-8 pm 30% off beer". Drop a file or tell me the rule.',
      toolCalls,
      usage,
    };
  }
}

function safeJson(text: string): unknown {
  try {
    return JSON.parse(text);
  } catch {
    return null;
  }
}

import { PrismaClient } from '@prisma/client';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { validateTokenPayload } from '../src/themes/theme-tokens.schema';

/** Themes an admin can pick in Appearance. The first is the default (same values as the app's built-in fallback). */
export const BUILTIN_THEMES = [
  { file: 'pegs-and-bottles.json', name: 'Pegs & Bottles', description: 'Default theme: bottle-green header and sidebar, lacquer-red accent; a green room with brass accents in dark mode.' },
  { file: 'ink-emerald.json', name: 'Ink & Emerald', description: 'Ink navigation, white cards, one emerald accent.' },
  { file: 'copper-bar.json', name: 'Copper Bar', description: 'Latte page, espresso header and sidebar, copper accent.' },
  { file: 'frosted-glass.json', name: 'Frosted Glass', description: 'See-through frosted panels over a soft indigo, violet and teal glow; translucent top bar and sidebar.' },
];

/**
 * Adds any built-in theme that the database does not have yet, matched by name.
 * Existing themes are left as they are, so an admin's edits are kept.
 * Returns the theme ids in BUILTIN_THEMES order and the names that were added.
 */
export async function upsertBuiltinThemes(
  prisma: PrismaClient,
  createdById: string | null,
): Promise<{ ids: string[]; added: string[] }> {
  const ids: string[] = [];
  const added: string[] = [];
  for (const t of BUILTIN_THEMES) {
    const existing = await prisma.theme.findUnique({ where: { name: t.name }, select: { id: true } });
    if (existing) {
      ids.push(existing.id);
      continue;
    }
    const tokens = JSON.parse(readFileSync(join(__dirname, 'themes', t.file), 'utf8'));
    validateTokenPayload(tokens);
    const row = await prisma.theme.create({
      data: { name: t.name, description: t.description, tokens, schemaVersion: tokens.schemaVersion, createdById },
    });
    ids.push(row.id);
    added.push(t.name);
  }
  return { ids, added };
}

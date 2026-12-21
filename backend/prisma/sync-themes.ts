/**
 * Boot step for the hosted demo (prisma/demo-start.sh): the full seed runs only on an
 * empty database, so themes added to prisma/themes later would never reach it. This adds
 * any missing built-in theme on every start and never changes an existing one.
 */
import { PrismaClient } from '@prisma/client';
import { upsertBuiltinThemes } from './builtin-themes';

async function main() {
  const prisma = new PrismaClient();
  try {
    const { added } = await upsertBuiltinThemes(prisma, null);
    console.log(added.length ? `Added built-in themes: ${added.join(', ')}` : 'Built-in themes up to date.');
  } finally {
    await prisma.$disconnect();
  }
}

main().catch((e) => {
  // A theme problem must not stop the API from starting.
  console.error('Theme sync failed:', e);
});

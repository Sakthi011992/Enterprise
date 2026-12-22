#!/bin/sh
# Start command for the hosted demo (render.yaml). Lives in prisma/ because the
# runtime image copies that folder. Applies migrations, seeds the demo data once
# (only when the database has no users yet), secures the platform console
# accounts, then starts the API.
set -e

# Render sets RENDER_EXTERNAL_URL to the service's public https address.
if [ -n "$RENDER_EXTERNAL_URL" ]; then
  export PUBLIC_BASE_URL="${PUBLIC_BASE_URL:-$RENDER_EXTERNAL_URL}"
  export PUBLIC_API_URL="${PUBLIC_API_URL:-$RENDER_EXTERNAL_URL/api/v1}"
fi

# The compiled seed reads its theme files next to itself.
mkdir -p dist/prisma/themes
cp prisma/themes/* dist/prisma/themes/

npx prisma migrate deploy

if node -e "const{PrismaClient}=require('@prisma/client');new PrismaClient().user.count().then(n=>process.exit(n>0?0:1)).catch(()=>process.exit(1))"; then
  echo "Database already has users; skipping seed."
else
  echo "Empty database; seeding demo data."
  node dist/prisma/seed.js
fi

# Every boot: switch off console users that still use an old default password,
# and create the console users named in PLATFORM_ADMIN_* / PLATFORM_SUPPORT_*.
node dist/prisma/secure-platform-accounts.js

# Themes added to prisma/themes after the first seed (for example Frosted Glass).
node dist/prisma/sync-themes.js

# Sales history up to today, running tables, today's queue and reservations (demo only; never fails the start).
node dist/prisma/demo-activity.js || true

exec node dist/src/main

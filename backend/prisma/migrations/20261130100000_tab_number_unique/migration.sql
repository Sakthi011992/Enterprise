-- Tab numbers are unique per outlet per business day. Renumber existing duplicates first so the index can be built:
-- the earliest tab (openedAt, then id) keeps its number, later ones get the next free numbers for that outlet/day.
WITH ranked AS (
    SELECT "id", "outletId", "businessDate", "openedAt",
           ROW_NUMBER() OVER (PARTITION BY "outletId", "businessDate", "number" ORDER BY "openedAt", "id") AS "dupRank"
    FROM "bar_tabs"
),
dups AS (
    SELECT "id",
           "outletId",
           "businessDate",
           ROW_NUMBER() OVER (PARTITION BY "outletId", "businessDate" ORDER BY "openedAt", "id") AS "n"
    FROM ranked
    WHERE "dupRank" > 1
),
maxes AS (
    SELECT "outletId", "businessDate",
           MAX(COALESCE(NULLIF(substring("number" FROM '([0-9]+)$'), '')::int, 0)) AS "m"
    FROM "bar_tabs"
    GROUP BY "outletId", "businessDate"
)
UPDATE "bar_tabs" AS t
SET "number" = 'T-' || lpad((maxes."m" + dups."n")::text, 2, '0')
FROM dups
JOIN maxes ON maxes."outletId" = dups."outletId" AND maxes."businessDate" = dups."businessDate"
WHERE t."id" = dups."id";

-- CreateIndex
CREATE UNIQUE INDEX "bar_tabs_outletId_businessDate_number_key" ON "bar_tabs"("outletId", "businessDate", "number");

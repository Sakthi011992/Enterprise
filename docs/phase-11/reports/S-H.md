# S-H report: AI assistant and insights (frontend)

Branch `phase11/s-h`. No Flutter toolchain was available, so nothing was compiled or run. CI is the first compile.

## Built
- `frontend/lib/features/ai/data/`
  - `ai_models.dart`: tolerant JSON models.
  - `ai_repository.dart`: abstract `AiRepository`, `HttpAiRepository`, `aiRepositoryProvider`, and `aiMockEnabled` (`--dart-define=AI_MOCK=true`).
  - `mock_ai_repository.dart`: reproduces the menu import. The mapping rows are `Item Name -> Item name (High)`, `Rate (30) -> Variant price 30 ml (High)`, `Btl Rate -> Variant price bottle (Check)`, `Grp -> Category (Check)`, `Remarks -> Ignore (Check)`. The preview is 186 rows: New 172 / Update 10 / Needs input 4 (rows 12 price missing, 48 duplicate, 91 unknown category, 132 not a number). "Skip rows with issues" then applies 182, and undo works.
  - The mock also covers a staff import (18 rows: 15 ready, 3 `OVER_LIMIT`, invite links on apply), a happy-hour price rule from chat, 402 on exhausted credits, an injectable `sendError` and `insightsError`, and `calls` for assertions.
  - `ai_providers.dart`: `aiFlowProvider`, an autoDispose `StateNotifier` that runs the whole flow. Also credits, checklist, history and insight providers, `aiClockProvider`, and `aiFilePickerProvider` (the `file_picker` wrapper, overridden in tests).
- `frontend/lib/features/ai/presentation/`
  - `ai_screen.dart`: chat on the left from 1000 px, stacked below.
  - `ai_chat_panel.dart`, `ai_mapping_card.dart`, `ai_preview_card.dart`, `ai_result_card.dart`.
  - `ai_side_panels.dart`: checklist and history as right-edge panels, with Undo.
  - `insights_cards.dart`: `AiInsightsCards`, `AiDailyInsightCard`, `AiForecastCard`.
  - `ai_l10n.dart`: error-code mapping and label helpers.
- Router and nav
  - Route `/ai` in the shell, inside the `// phase 11 S-H` block of `app_router.dart`. It is gated by the nav registry (route guard), so `ai.use` is required.
  - **Nav item id `ai`, route `/ai`, permission `Perm.aiUse`**, group Settings, label "AI Assistant". S-G should map `ai` to feature `ai_assistant`.
- Dashboard: `const AiInsightsCards()` added in `dashboard_screen.dart` (one line plus an import). It renders nothing without `ai.use`, so existing dashboard tests make no AI calls. It also hides on any error (403, 404, 500) and while loading.
- ARB: 149 `ai_*` keys in en, with ta/hi copies marked `x-untranslated`. Generated l10n files were not touched.
- Tests: `frontend/test/ai/ai_test_helpers.dart` (own `tapKey`, `typeKey`, `pressedOf`, `aiSurface` 1600x4000) and `frontend/test/ai/ai_screens_test.dart`. They cover:
  - the full flow: upload, mapping, counts, skip, apply, summary, undo;
  - inline edits, with recount and the "create missing categories" checkbox;
  - the staff plan limit and copyable invite links;
  - the happy-hour proposal;
  - the 402 and 503 messages;
  - the checklist and history panels;
  - a narrow layout;
  - the insight cards, including hide-on-error and not-requested-without-permission.
- **Edited outside my folder:** `test/shell/nav_filter_test.dart`. The test "Admin sees every nav item" needs `Perm.aiUse` in `adminMatrix`, so I added it.

## Header AI button
Skipped. `app_shell.dart` is S-G's and has no actions slot, so the nav item is the entry point. If S-G adds a slot, it only needs to `context.go('/ai')`.

## Uncertain spots CI may flag
1. **Credits endpoint is not in PLAN 2.7.** `HttpAiRepository.credits()` calls `GET /ai/credits` and accepts `{used, limit}` or `{remaining, limit}`. Any failure hides the chip.
2. **"Create missing categories"** is client-side: the preview treats `UNKNOWN_CATEGORY` rows as ready, and `apply` sends `createMissingCategories: true`. The plan has no contract for this, so S-E must accept that field on apply, or tell me the real mechanism. `buildChangeSet` also takes the flag, but the UI does not use it.
3. **Response shapes I guessed:**
   - `POST /ai/sessions` returns `{id}`.
   - Apply returns `{status, summary:{applied,skipped,failed}, inviteLinks:[{name,url}]}`. Flat `applied` and `link` are also accepted.
   - `GET /ai/change-sets/:id` returns `{summary, items, total?, status?, kind?, title?}`.
   - The checklist is `{steps:[{key,label,done}]}` or a bare list.
   - The build answer is a ChangeSet summary with `id`.
   - Item `data` uses `name`, `category`, `price`, `taxClass` and `variants` (a map or `[{label,price}]`).
   - Paging uses `total` or an empty page.
4. Mapping targets for inventory and vendors are guessed names (`name`, `sku`, `unit`, `cost`, ...). The dropdown always adds the server's own suggestion if it is not in the list.
5. `DropdownButtonFormField` and `ActionChip` are used. Widget finders for dropdown values read the `AppSelect.value` instead of text, because the dropdown builds every item.

## Requests
- S-G: map nav id `ai` to feature `ai_assistant`. Optionally add a header actions slot.
- S-E / planner: confirm `GET /ai/credits` (used or remaining, limit), `createMissingCategories` on apply, and the response shapes in item 3. Make `CHANGE_SET_HAS_ISSUES` (409) the error when applying without skip while rows need input; the mock uses that code.

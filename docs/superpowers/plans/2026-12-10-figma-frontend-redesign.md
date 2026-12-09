# MANIS Frontend Figma Redesign — Plan (DRAFT for approval)

**Figma:** https://www.figma.com/design/Xveq2KR7tFduTsXy7FCSPg/MANIS---Hi-fi-Wireframes (page `0:1`)
**Goal:** Restyle and re-lay out the Flutter owner app (`lib/`) to match the hi-fi wireframes, tab by tab, keeping the existing Riverpod/GoRouter/Supabase/Shelf wiring working.
**Out of scope:** frame `273:429` "DOUBLE BOOKING - DO NOT IMPLEMENT" (double-confirm-booking, KIV) and anything inside it. Also ignore `Frame 9` (`275:532`, index/flow diagram), `Rectangle *` backdrops, and the stray `drop-down`/`Component 1`/`Manage slots`/`Add slot` helper frames (used only as component references).

## Global Constraints
- Reuse `ManisColors` / `ManisSpace` / `ManisRadius` and shared widgets (`large_title_page`, `status_label`, `sheet_bar`, `confirm_dialog`, `async_view`); adjust tokens rather than hardcode.
- Do not edit `.env`, `env.json` (denied in `.claude/settings.local.json`).
- Do not use Figma asset URLs in code; download assets locally to `assets/`.
- Gate per section: `flutter analyze` + `flutter test` (+ `cd server; dart test` when backend touched), then a receiving-code-review pass (UI ↔ provider ↔ repository ↔ Shelf/Supabase).

## Design findings (differs from current app)
| Item | Figma | Current app |
|---|---|---|
| Page bg | `#FFF9FA` | `#FAF6F3` |
| Primary / wine | `#71384F` | `#6E1F36` |
| Ink | `#2B2228` | `#2B1A21` |
| Soft chip bg | `#F5EAF0` | `#FBE4EC` |
| Font | Inter (Bold/Semibold) | DM Sans + DM Serif Display |
| Eyebrow labels | `BY.CASHLYN / …` 10px bold, 1.3 tracking, wine | none |

## Frame inventory by tab (in scope)
**Auth** — Welcome/before login `19:185`; Login `4:2`; Create account `3:2`.
**Schedule** — List `160:24`; Calendar `4:14`, `160:329` (Mon 16), `160:186` (Sun 22); Slot edit/delete `279:802`; Manage slots `165:30`; Add slot `165:101`; Slot details `165:144`; Edit slot `165:197`; Delete slot confirm `165:241`; Appointment detail `279:983`/`4:102`; payment TNG `275:260`; payment cash `275:323`; record sale TNG `277:90`; record sale cash `275:383`.
**Requests** — No-deposit request `155:9`; Accept confirm `269:2344`; Booking accepted `155:205`; Reject `269:2453`; Rejected `269:2581`.
**Inventory** — All `4:119`; Low stock `41:56`; Menu `266:172`; Edit item `4:319`; Item updated `273:320`; Add item `53:4`; Delete item `266:309`; Item deleted `150:267`.
**Customers** — Directory `4:163`; Actions open `148:29`; Profiles `24:5`, `24:83`, `24:161`, `24:239`; Edit `27:5/103/174/251`; Delete `273:289`; Receipts `264:146`, `268:1846`.
**More** (`273:194`) — Menu `4:275`; Services `4:207`, `41:172`, add `28:73`/`266:1078`, edit `28:177`, save `266:831`, delete `266:494`/`258:89`, deactivate `266:891`/`266:973`/`267:1264`, activate `267:1337`; Sales & reports `4:224`, `268:1436`, `268:1509`, `268:1582`; Chatbot/FAQ `4:241`, `28:377`, `28:231`, `28:281`, `208:164`; Help `4:258` + `28:451…28:673`; Log out confirm `187:9`.
**Shared** — Feedback states `4:1109`.

## Tasks (one per tab; each = fetch `get_design_context`+screenshot → map to widgets → implement → tests → review)
0. **Foundation:** update tokens/typography in `manis_theme.dart`, bundle Inter, restyle shared widgets, bottom-nav look (`adaptive_shell.dart`). Update `test/manis_theme_test.dart`.
1. **Auth:** `login_screen.dart` (+ Create account UI; sign-up only if `SupabaseAuthRepository` supports it — otherwise visual only, flagged).
2. **Schedule:** `schedule_screen.dart` list/calendar toggle, week picker, free-slot create/edit/delete/manage; `appointment_detail_screen.dart` payment + record sale. Backend check: slots need a persistence path (no slot routes exist in `server/lib/app.dart` today).
3. **Requests:** `requests_screen.dart` accept/reject confirmations and result states (deposit/no-deposit only).
4. **Inventory:** `inventory_screen.dart` filters, add/edit/delete, success states; uses `/api/v1/inventory` + Supabase repos.
5. **Customers:** `customers_screen.dart`, `customer_detail_screen.dart`, edit/delete, receipts view.
6. **More:** `more_screen.dart`, services CRUD/activate, `reports_screen.dart` (month switcher), `chatbot_screen.dart` FAQ CRUD + logs, `help_screen.dart`, logout confirm.
7. **Final whole-branch review** + fixes.

## Open decisions (need your call)
1. **Typography/colour:** adopt Figma's Inter + new palette app-wide (recommended), or keep DM Sans/DM Serif and only match layout?
2. **Features in Figma that the app lacks** (Create-account sign-up, free-slot management, receipts view, customer delete, FAQ delete): implement real behaviour (needs repo/DB/server changes) or UI-only with graceful no-op? Recommended: implement where Supabase tables already exist; flag the rest.
3. **Execution:** inline (`executing-plans`) per your instruction, on a new branch off `feature/104607`?

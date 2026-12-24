# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## About This Application

**Cap City Percussion Management System** - A web application for managing Cap City Percussion, a competitive music performance group based in Columbus, Ohio.

**Organization Structure:**
- Two competitive ensembles (both compete in spring)
- Weekend rehearsals throughout winter and spring
- Seasons run fall → spring (e.g., "2026 season" starts fall 2025, ends spring 2026)
- Similar structure to sports leagues with yearly competitive seasons

**Core Purpose:**
Manage all aspects of ensemble operations including member registration, rehearsal conflict tracking, dues collection, equipment inventory, and fundraising activities.

## Development Commands

**Ruby/Rails Commands:**
- `bundle exec rails server` - Start development server
- `bundle exec rails console` - Open Rails console
- `bundle exec rspec` - Run test suite
- `bundle exec rubocop` - Run Ruby linter
- `bundle exec rubocop -a` - Auto-fix Ruby linting issues
- `bundle exec rails db:migrate` - Run database migrations
- `bundle exec rails db:seed` - Load seed data

**Frontend Commands:**
- `yarn install` - Install JavaScript dependencies
- `yarn dev` or `bin/vite dev` - Start Vite development server
- `yarn build` or `bin/vite build` - Build assets for production
- `yarn storybook` - Storybook for the React components and widgets on :6006, styled with the
  app's own Tailwind 3 stylesheet (`app/javascript/stylesheets/application.css`). Stories sit
  beside their component (`*.stories.tsx`); widgets that fetch get canned responses from MSW
  handlers in `parameters.msw`, with shared fixtures in `app/javascript/stories/`. ERB views
  and the shell aren't in it
- **IMPORTANT:** Do NOT run `yarn build` or `bin/vite build` to verify changes unless explicitly requested. The build process is automatic in development.

**Database Operations:**
- `bundle exec rails db:drop db:create db:migrate` - Reset local database
- See README.md for detailed production database copy instructions

## Application Domain & Business Logic

### Seasons
- Yearly membership periods running fall → spring
- Each user has a role per season (via `seasons_users` join table)
- Users can have different roles in different seasons
- There is no global current season: each user has their own, from
  `ApplicationController#current_season` (a helper method). It picks from the user's active
  seasons, honouring the `cap_season_id` cookie set by the season switcher and
  falling back to their latest season. Anything without a logged-in user (jobs,
  public pages, services) has to be handed a season explicitly

### Conflict Management
- Members submit rehearsal conflicts (date ranges when they cannot attend)
- Conflicts flow: Submit → Pending → Approved/Denied by coordinators
- Tracked via `Conflict` model with status workflow
- Coordinators/admins view conflicts on interactive calendar

### Payment Processing
- Each member has a `PaymentSchedule` with multiple entries (due dates + amounts)
- Two member types: "vet" (returning) and "new" with different payment schedules
- Members can pay via Stripe integration (online card payments)
- Admins can manually enter payments made outside system (cash, Venmo, etc.)
- Payment types: Stripe, Venmo, Cash, Check, Other
- Dashboard shows: expected vs. actual dues, members behind on payments, burndown charts

### Calendar Fundraiser
- Fundraising mechanism where donors sponsor calendar dates for ensemble members
- 100 calendar images available (days 1-100 of the year)
- Public donation page (no authentication required)
- Donors select member, dates, and pay via Stripe
- Members can view their personal fundraiser progress
- Admins see ensemble-wide fundraiser statistics

### Inventory Management
- Track equipment: sticks, mallets, drum heads, uniforms, etc.
- Namespaced under `Inventory::` (models: `Inventory::Item`, `Inventory::Category`)
- Access controlled by `inventory_access` flag on User model (role-independent)
- Users with access are called "Quartermasters"
- Email notification rules for low stock levels
- Inventory transactions tracked with user attribution

### File Management
- Google Drive integration for shared files
- Files organized by season year
- All authenticated users can access files
- Implemented via Google Drive API

### Whistleblower System
- Anonymous reporting mechanism for member concerns
- Submitter selects at least 3 admins to notify
- Optional contact information for follow-up
- Available to all authenticated users

### Auditions System

Processes prospective-member audition sales from Squarespace into Google Sheets that
staff use to organize and follow up with people who register or download an audition packet.

**Seasonality:** This subsystem is only touched for ~6 weeks a year during pre-season prep
(roughly Aug–Nov), then sits unused until the next season. Heavy recent git activity here
reflects that annual cycle, not the app's overall focus.

**Public endpoints** (no auth): `GET /auditions-spreadsheet` (`AuditionsController#index`)
shows the page; `GET /auditions-spreadsheet-generate` (`#update`) triggers a sync. The same
sync also runs via `rake auditions:update_spreadsheet` (used for scheduled runs).

**Pipeline** (`Auditions::SpreadsheetService.update` → `Auditions::Orchestrator`, all under
`app/services/auditions/`). Steps use a `Result` object and short-circuit on failure:
1. `DataFetcher` — pulls orders from the Squarespace Orders API (`lib/external/squarespace_api.rb`), validates them
2. `ProfileBuilder` — converts order line items into `Packet` / `Registration` objects by product name, then merges them into `Profile`s keyed on email
3. `PacketsAndRegistrationsWriter` — rewrites the "Packets" and "Registrations" tabs of the main spreadsheet, grouped by type → instrument, sorted chronologically; clears and unmerges cells first to avoid stale-merge corruption
4. `RecruitmentUpdater` — only if `RECRUITMENT_SPREADSHEET_ID` is set; updates per-section tabs (`MALLETS/SD/TN/BD/CYM/AUX/ELECTRO/VE`) via `TAB_INSTRUMENT_MAPPING` and drops anyone not already on a tab onto `UNSORTED`

**Audition-day check-in** (`/auditions-check-in`, `AuditionCheckInController` →
`AuditionCheckIn::Sync` in `app/services/audition_check_in/`): a separate tool that deliberately
shares nothing with the pipeline above except the `External::` Google clients. It reads a Google
Form's responses (`AUDITION_CHECK_IN_SPREADSHEET_ID`), looks each person up on the Registrations tab
by name or email for pronouns and birthday, and **overwrites** both every instrument tab of the
feedback sheet (`AUDITION_FEEDBACK_SPREADSHEET_ID`) from row 2 and one Google Doc per section in
`AUDITION_FEEDBACK_DOCS_FOLDER_ID` (`FeedbackDocs`, which embeds each selfie via a Drive thumbnail
and converts HTML into the doc) — so it's only for before staff start writing feedback, and the page
makes you confirm. It's **off** (button disabled, POST refused) unless `AUDITION_CHECK_IN_ENABLED=true`;
switch it on for audition day and off again once feedback starts. Never run it locally: `.env` points
at the live sheet and docs. The form-answer → tab mapping is `Sync::INSTRUMENT_TABS`. IDs live in env vars,
not config, because the repo is public and the sheets and docs hold auditionee PII.

**Per-year config:** `config/auditions/{year}.yml`, selected by the `AUDITIONS_YEAR` env var
(defaults to the current calendar year). Holds the date range, Squarespace product names →
display types, and form-field label mappings. To set up a new season, copy the previous
year's file and update it, then **share both Google Sheets with the service account**.
The `PRODUCT_NAMES` constants in the model classes are fallbacks only.

**Env vars:** `AUDITIONS_YEAR`, `AUDITIONS_SPREADSHEET_ID`, `RECRUITMENT_SPREADSHEET_ID`,
`SQUARESPACE_API_KEY`, plus Google service-account credentials
(see `app/services/auditions/GOOGLE_CREDENTIALS_SETUP.md`).

## User Roles & Permissions

### Authorization Pattern
- Roles stored per season in `seasons_users` table
- Check current role via `current_user_role` (controller/view helper), which is
  `current_user.role_for(current_season.id)`; `role_for` takes a season **id**
- Base controllers enforce role: `AdminController`, `CoordinatorsController`, `StaffController`, `MembersController`
- Controllers in `app/controllers/admin/`, `app/controllers/coordinators/`, etc.

### Member Role

**Dashboard:**
- Personal dues status (amount owed vs. paid)
- Next scheduled event
- Recent conflicts and payment history

**Capabilities:**
- Submit/view personal conflict requests (`members/conflicts_controller.rb`)
- View payment schedule and make Stripe payments (`members/payments_controller.rb`)
- View personal calendar fundraiser status (`members/calendars_controller.rb`)
- Download calendar images for personal fundraising
- Submit whistleblower reports (`whistleblowers_controller.rb`)
- Access Google Drive files (`api/files_controller.rb`)
- Update account settings: username, email, password (`settings_controller.rb`)

**Conditional Access:**
- **Inventory**: Only if `inventory_access` flag is true on user record
  - If granted: full CRUD on inventory items and categories
  - Checked in `inventory_controller.rb:7-12`

**Cannot:**
- View other members' data
- Approve/edit conflicts
- Access payment/user administration
- View ensemble-wide statistics

### Staff Role

**Dashboard:**
- Next scheduled event
- Upcoming conflicts (future conflicts within 14 days)

**Capabilities:**
- **View** all submitted conflicts (read-only, cannot edit/approve)
- Access Google Drive files
- Submit whistleblower reports
- Update account settings

**Cannot:**
- Edit or approve conflicts (coordinator-only feature)
- Access inventory (no inventory_access by default)
- Manage payments
- Manage users
- Access administrative features

**Note:** Staff is the most limited role with minimal permissions.

### Coordinator Role

**Dashboard:**
- Next scheduled event
- Coordinator-specific overview

**Capabilities:**
- **Full conflict management** (`coordinators/conflicts_controller.rb`):
  - View all conflicts on interactive calendar
  - Create new conflicts for any member
  - Edit existing conflicts
  - Update conflict status (approve/deny/archive)
  - All modifications logged via `ActivityLogger`
- **Full inventory access** (`inventory_controller.rb:8`):
  - View all inventory categories and items
  - Create/update inventory items and categories
  - Set up email notification rules for low stock (`inventory/email_rules_controller.rb`)
- Access Google Drive files
- Submit whistleblower reports
- Update account settings

**Cannot:**
- Manage users or seasons
- Manage payments or payment schedules
- View payment analytics
- Access admin-only features

**Routes Note:** Coordinator conflicts routes use `except: %i[show destroy]` - no explicit destroy action.

### Admin Role

**Dashboard:**
- Comprehensive overview with analytics
- Total expected dues vs. actual collected
- Alerts for members with blank payment schedules
- Next scheduled event

**User Management** (`admin/users_controller.rb`):
- Full CRUD on users
- Assign seasons to users
- Assign roles per season (admin/coordinator/staff/member)
- Set ensemble and section assignments
- Auto-creates payment schedules for new users

**Conflict Management** (`admin/conflicts_controller.rb`):
- View all conflicts with date range filtering
- Create/edit/update conflicts
- Interactive calendar view
- View ensemble and section data

**Payment Management** (`admin/payments_controller.rb`, `api/admin/payments_controller.rb`):
- View all payments across season
- Create manual payments (for non-Stripe payments)
- Edit/delete/restore payments (soft delete via paranoid gem)
- Select payment type when entering manual payments
- View upcoming payment schedule (next 2 weeks default)
- View recent payments (past week default)
- View members behind on payments
- View payment burndown charts (biweekly scheduled vs. actual)
- View payment by type collected to date

**Payment Schedule Management** (`admin/payment_schedules_controller.rb`):
- View/edit individual payment schedules
- Create default schedules based on member type (vet/new)
- Add/remove/update schedule entries

**Calendar Fundraiser** (`admin/calendars_controller.rb`):
- View ensemble-wide fundraiser overview
- See all members and fundraiser status
- Total donations by member
- Completed vs. in-progress tracking

**Inventory Management:**
- Full access (same as coordinators)
- Create/edit inventory items and categories
- Manage email notification rules

**Season Management:**
- View all seasons (`api/admin/seasons_controller.rb`)

**Other:**
- Access Google Drive files
- Submit whistleblower reports
- Update account settings

**Inherits:** All coordinator and staff capabilities

### AI Agent Access (read-only)

Two ways in, both built on `AgentConflicts` and `AgentRoster` (`app/services/`), which decide what a
model provider gets to see:
- `GET /api/agent/conflicts` and `/api/agent/roster`: bearer token from `AGENT_API_TOKEN`, every season
- `/mcp` (`McpController`, tools in `app/services/mcp_tools/`): Claude's connector. Admins and
  coordinators sign in through OAuth (Doorkeeper), limited to the seasons they hold that role in.
  It also has `list_staff`, on `AgentStaff`, which the token API doesn't offer

`/mcp` also has `list_dues`, built on `AgentDues`, with no token API counterpart. It sends member payment
standing to a model provider, so it is admin-only (`User#admin_season_ids`, not `conflict_season_ids`)
and needs the optional `dues:read` OAuth scope, which the consent screen offers only to admins. Totals
only: never individual payments, payment types, notes or Stripe ids.

Setup for both is in README.md.

The connector's `list_fundraiser_progress` has no token API twin. It's built on `AgentFundraiser` and
limited to `User#admin_season_ids` (`server_context[:admin_season_ids]`): coordinators don't see the
fundraiser in the app either.

### Public/Unauthenticated Access

**Calendar Fundraiser Donations** (`calendars_controller.rb`):
- View member list
- Submit donations via Stripe
- Provide donor name and select dates
- Choose which member to support

**Auditions** (`auditions_controller.rb`):
- View auditions spreadsheet page
- Trigger Google Sheets update

## Architecture Overview

### Tech Stack
- **Backend:** Ruby on Rails 7.2 (API + server-rendered views)
- **Frontend:** Vite + React/TypeScript with Tailwind CSS 3 for styling
- **Database:** SQLite (development) / PostgreSQL (production)
- **Background Jobs:** Sidekiq
- **Authentication:** Devise
- **Payments:** Stripe (checkout sessions + payment intents)
- **Email:** Mailgun
- **Error Tracking:** Rollbar

### Multi-Tenant Architecture
- Multi-season system where users have different roles per season
- Current season context drives most queries
- Role checking: `current_user_role` (see Authorization Pattern)
- Season scoping: Most queries filtered by `current_season` (see Seasons)

### Frontend Architecture
- **React Widgets:** `app/javascript/react/widgets/` organized by user role
  - `admin/`, `coordinators/`, `members/`, `staff/` subdirectories
  - Each widget is a standalone React component mounted on specific pages
- **Entry Points:** `app/javascript/entrypoints/`
  - One entry file per page/widget
  - Vite bundles each entry point separately
- **Styling:** Tailwind CSS 3, with colours as CSS custom properties in `stylesheets/tokens.css`
- **Build Tool:** Vite with hot module reload in development

### Backend Code Organization

**Controllers:**
```
app/controllers/
├── application_controller.rb          # Base controller, authentication
├── admin_controller.rb                # Admin base (inherits from application)
├── coordinators_controller.rb         # Coordinator base
├── staff_controller.rb                # Staff base
├── members_controller.rb              # Member base
├── admin/                             # Admin-only controllers
│   ├── users_controller.rb
│   ├── payments_controller.rb
│   ├── payment_schedules_controller.rb
│   ├── conflicts_controller.rb
│   ├── calendars_controller.rb
│   └── dashboard_controller.rb
├── coordinators/                      # Coordinator-only controllers
│   ├── conflicts_controller.rb
│   └── dashboard_controller.rb
├── staff/                             # Staff-only controllers
│   └── dashboard_controller.rb
├── members/                           # Member-only controllers
│   ├── conflicts_controller.rb
│   ├── payments_controller.rb
│   ├── calendars_controller.rb
│   └── dashboard_controller.rb
├── api/                               # JSON API endpoints
│   ├── admin/
│   ├── coordinators/
│   └── files_controller.rb
└── inventory/                         # Inventory namespace
    └── email_rules_controller.rb
```

**Models:**
```
app/models/
├── user.rb                            # Central user model, has role_for(season)
├── season.rb                          # Yearly periods
├── seasons_user.rb                    # Join table, stores role per season
├── payment.rb                         # Individual payments
├── payment_schedule.rb                # Payment plan for a user
├── payment_schedule_entry.rb          # Individual due dates in schedule
├── conflict.rb                        # Rehearsal conflicts
├── conflict_status.rb                 # Status workflow (pending/approved/denied)
├── calendar_donation.rb               # Fundraiser donations
├── whistleblower.rb                   # Anonymous reports
└── inventory/
    ├── item.rb                        # Inventory items
    ├── category.rb                    # Inventory categories
    └── email_rule.rb                  # Low stock email alerts
```

**Services:**
- `app/services/` contains business logic extracted from controllers/models
- Examples: `payment_service.rb`, `payment_schedule_service.rb`, `event_service.rb`, `email_service.rb`, `inventory_service.rb`
- `app/services/auditions/` — the auditions/recruitment spreadsheet pipeline (see Auditions System above)
- `app/services/calendar/` — calendar fundraiser logic
- `lib/external/` — third-party API clients (`SquarespaceApi`, `GoogleSheetsApi`, `GoogleDriveApi`), under the `External::` namespace

**Background Jobs:**
- `app/jobs/` contains Sidekiq jobs
- Handle async tasks: emails, API calls, scheduled tasks

**Rake Tasks:**
- `lib/tasks/` — notably `auditions:update_spreadsheet` (scheduled auditions sync)

**Routes:**
- `config/routes.rb` defines all endpoints
- Organized with namespace blocks for each role
- API routes under `/api` namespace return JSON

### Key Models & Relationships

**User:**
- Central authentication model (Devise)
- `has_many :seasons, through: :seasons_users`
- `role_for(season)` returns role string for given season
- Boolean flags: `inventory_access`, etc.

**Season:**
- Represents yearly membership period
- `has_many :users, through: :seasons_users`

**SeasonsUser (Join Table):**
- Stores user's role for a specific season
- Roles: 'admin', 'coordinator', 'staff', 'member'
- Also stores: ensemble and section. There is no `member_type` column; the
  ensemble/section/role combination is what distinguishes one kind of member from another

**Payment & PaymentSchedule:**
- `User has_one :payment_schedule`
- `PaymentSchedule has_many :payment_schedule_entries`
- `PaymentScheduleEntry` has due date and amount
- `Payment` records actual payments made
- Payment types: stripe, venmo, cash, check, other

**Conflict:**
- Belongs to user
- Has conflict_status (pending, approved, denied, etc.)
- Date range: start_date, end_date
- Includes reason text

**Inventory:**
- Namespaced models: `Inventory::Item`, `Inventory::Category`
- Items belong to categories
- Email rules trigger notifications at stock thresholds

### External Integrations

**Stripe:**
- Payment processing for member dues and calendar donations
- Uses Checkout Sessions and Payment Intents
- Webhooks handle payment completion events

**Google APIs:**
- Drive API for file sharing/viewing
- Sheets API for auditions data processing
- Requires service account credentials

**Mailgun:**
- Transactional email delivery
- Action Mailer configured to use Mailgun SMTP

**Rollbar:**
- Error tracking and monitoring
- Exceptions automatically reported to Rollbar dashboard

## Testing

**Framework:**
- RSpec for Ruby tests in `spec/` directory
- FactoryBot for test data generation

**Current State:**
- Coverage is uneven: solid in some areas (`app/services/auditions/` has thorough specs, and several other services have coverage), thin-to-absent elsewhere (most controllers, models, and React widgets)
- Integration tests still needed across most of the app before major refactoring (e.g., adding Sorbet)
- When adding a feature, check whether the surrounding code has specs and match that bar

## Code Style

### Comments

One test, applied to every comment before it's committed:

> **Does it explain something the code can't say, or does it just narrate the diff?**

Keep the first kind. Delete the second — it belongs in the commit message, where
it's attached to the change rather than left behind in a file someone reads a
year later, long after "used to" stopped meaning anything.

**Worth keeping** — a reader can't recover these from the code:
- Why a decision went the way it did, especially one that looks wrong:
  `with_deleted on both: User and Item are paranoid, and history has to keep naming a departed quartermaster`
- A constraint enforced somewhere else: `The FK from inventory_items refuses this at the database anyway; the check turns that into a sentence rather than a 500`
- A non-obvious consequence: `asking by calling the notifying version would email everyone on page load`
- A deliberate omission, so nobody "fixes" it back

**Delete** — the diff, the ticket, or the code already says it:
- What the code used to do: `The return value used to be discarded and the method returned true unconditionally`
- Which flow, PR, or ticket added something: `Destroy is new in Flow 8`
- A restatement of the line below it: `# destroy the rule` over `@rule.destroy`
- Numbers that will go stale: `108 of the 132 items carry history`

A comment that survives the first test still has to pass a second:

> **Is this the only copy of what it says?**

A comment that asserts a *relationship* ("the same rule PaymentScheduleService
uses", "matches the Member 360 pill") or restates a *rule* the code enforces
("a removed season doesn't count towards vet status") is a duplicate. Nothing
checks it, so when one copy moves the other quietly starts lying — and it lies
most convincingly right where someone is deciding whether to trust it. Both of
those examples were written and falsified inside one pull request.

Put that knowledge where it fails loudly instead:
- A rule belongs in a spec named for it. `vet_as_of` agreeing with
  `PaymentScheduleService` is a two-line test; as a comment it was wrong within
  the hour.
- A cross-file constraint belongs in a test that exercises both sides.
- A business decision with no code to hold it belongs in the bead, linked from
  the commit.

This is not licence to strip a file bare. Prefer no comment to a duplicate one,
and prefer a comment to a reader guessing — the aim is that everything written
down has exactly one home, and the code is the home whenever it can be.

### Specs

Both tests above apply to specs too — not just to what a spec is named, but to
whether it should exist at all:

> **Does this protect behaviour we wrote, or restate a fact another file already owns?**

The tell is what a failure would mean. If the only way to break the spec is to
deliberately edit the single line that states the fact, the spec isn't holding
anything — it's a second copy, and it costs a suite run forever.

Asserting that a deleted route 404s is the worked example. `resources :payments,
except: %i[show]` already says the route is gone; nothing reintroduces it
quietly. The spec tested Rails, not us. Same family:
- A framework doing what it documents — routing, strong params dropping an
  unpermitted key, a validation firing on a blank column
- Absence asserted right where the config states absence
- A constant equalling its own literal

**Worth writing** — these hold a fact that has no single home, so they fail when
one side moves:
- A rule spread across files: `vet_as_of` agreeing with `PaymentScheduleService`
  (still unwritten, and named above as the comment that was wrong within the hour)
- A conversion at a boundary: dollars in the form, cents in the column
- A decision that looks like a bug until you know why: `#update` refusing to
  reassign a payment rather than absorbing it

Name specs for the behaviour being protected, not the bug that prompted them.

<!-- BEGIN BEADS INTEGRATION v:1 profile:minimal hash:970c3bf2 -->
## Beads Issue Tracker

This project uses **bd (beads)** for issue tracking. Run `bd prime` to see full workflow context and commands.

### Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --claim  # Claim work
bd close <id>         # Complete work
```

### Rules

- Use `bd` for ALL task tracking — do NOT use TodoWrite, TaskCreate, or markdown TODO lists
- Run `bd prime` for detailed command reference and session close protocol
- Use `bd remember` for persistent knowledge — do NOT use MEMORY.md files

**Architecture in one line:** issues live in a local Dolt DB; sync uses `refs/dolt/data` on your git remote; `.beads/issues.jsonl` is a passive export. See https://github.com/gastownhall/beads/blob/main/docs/SYNC_CONCEPTS.md for details and anti-patterns.

## Agent Context Profiles

The managed Beads block is task-tracking guidance, not permission to override repository, user, or orchestrator instructions.

- **Conservative (default)**: Use `bd` for task tracking. Do not run git commits, git pushes, or Dolt remote sync unless explicitly asked. At handoff, report changed files, validation, and suggested next commands.
- **Minimal**: Keep tool instruction files as pointers to `bd prime`; use the same conservative git policy unless active instructions say otherwise.
- **Team-maintainer**: Only when the repository explicitly opts in, agents may close beads, run quality gates, commit, and push as part of session close. A current "do not commit" or "do not push" instruction still wins.

## Session Completion

This protocol applies when ending a Beads implementation workflow. It is subordinate to explicit user, repository, and orchestrator instructions.

1. **File issues for remaining work** - Create beads for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items
4. **Handle git/sync by active profile**:
   ```bash
   # Conservative/minimal/default: report status and proposed commands; wait for approval.
   git status

   # Team-maintainer opt-in only, unless current instructions forbid it:
   git pull --rebase
   bd dolt push
   git push
   git status
   ```
5. **Hand off** - Summarize changes, validation, issue status, and any blocked sync/commit/push step

**Critical rules:**
- Explicit user or orchestrator instructions override this Beads block.
- Do not commit or push without clear authority from the active profile or the current user request.
- If a required sync or push is blocked, stop and report the exact command and error.
<!-- END BEADS INTEGRATION -->

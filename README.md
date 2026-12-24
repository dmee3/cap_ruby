# Cap Ruby

A web application for managing [Cap City Percussion](https://capcitypercussion.com)'s membership.

## Heroku Quick Reference

### Pushing commit to heroku
`git push production <local branch>:<master>`

To push to staging, switch `heroku` to `staging`.

### Copying database to staging
1. Run command `heroku pg:backups:capture --app <app-name>`
2. Note the backup version number from the output
3. Run command `heroku pg:backups:restore cap-production::<version number> DATABASE_URL --app <app-name>`
4. Follow prompts

### Migrating database
`heroku run rake db:migrate --app <app-name>`

### Running rails console
`heroku run rails console --app <app-name>`

### Database CLI
`heroku pg:psql --app <app-name>`

### Copying Prod DB to Local
There are seeds included with the codebase, but sometimes it's better to have real, production-like data. This replaces your development database with a scrubbed copy of production:

```bash
bin/pull_production_data --app <app-name>
```

It needs the Heroku CLI (logged in) and `pg_restore` (`brew install libpq`), but no Postgres server. `pg_restore` must be at least as new as the Postgres that made the dump (Heroku is on 17); set `PG_RESTORE` to its path to choose a particular one. To use a dump you already have, pass `--dump <file>` instead of `--app`.

Names, contact details, logins, notes, conflict reasons and Stripe ids are replaced as the dump is read, so the originals never reach the development database. The downloaded dump is deleted afterwards. IDs, dates, amounts, roles, and event and inventory names are real, so still treat the copy as private.

Everyone's email becomes `first.last@example.com`, from their fake name, with their id added if two people share one (`first.last.<id>@example.com`). User 1 keeps their real email. Everyone's password, user 1's included, becomes `abc12345`.

Each column's treatment is listed in `lib/production_copy/scrubber.rb`. A migration that adds a column needs an entry there; a spec fails until it has one.

## Stripe Quick Reference

### Stripe CLI for Development
Follow instructions [here](https://docs.stripe.com/stripe-cli/overview)

### How the payment flows actually work

There are two, and **both are split in half**. The browser creates and confirms
a PaymentIntent; the database row is written later, by the webhook. Nothing in
the request that took the money writes a payment.

| Flow | Intent created by | Row written by |
|---|---|---|
| Calendar fundraiser donation | `Api::Fundraiser::PaymentIntentsController#create` | `StripeController#process_calendar` → one `Calendar::Donation` per sponsored date, then `CalendarMailer` |
| Member dues payment | `Api::Members::PaymentIntentsController#create` | `StripeController#process_dues_payment` → one `Payment`, then the receipt email |

`StripeController#webhook` only acts on `payment_intent.succeeded`, and routes
on the intent's `metadata.charge_type` (`calendar` or `dues_payment`). Both
writes are idempotent on a `"Stripe: <payment_intent_id>"` note, so a
redelivered event can't double-charge anyone.

The practical consequence: **if the webhook doesn't reach the app, the payment
appears to succeed and then nothing happens.** No donation, no progress
movement, no email. That isn't a bug, it's the write half never running.

### Forwarding webhooks locally (required to test a payment end to end)

Stripe can't reach `localhost`, so you have to forward events yourself:

```bash
stripe login
stripe listen --forward-to localhost:3000/stripe/webhook
```

Leave `stripe listen` running in its own terminal while you test. It logs every
forwarded event and the app's response, which is the fastest way to tell
"the webhook never fired" from "it fired and the app 400'd or raised".

`stripe listen` prints a webhook signing secret (it starts with `whsec_`). If
it's not already in your local `.env`, add it as `STRIPE_WEBHOOK_SECRET`
and restart the server. `#webhook` verifies every event against that secret via
`Stripe::Webhook.construct_event` and returns **400** if it doesn't match, so a
missing or stale secret fails exactly as silently as no forwarder at all.

#### Testing a fundraiser donation

1. `stripe listen --forward-to localhost:3000/stripe/webhook` in one terminal.
2. `bundle exec rails s` in another.
3. Open `/fundraiser`, pick a performer, pick some dates, pay with Stripe's
   test card `4242 4242 4242 4242` (any future expiry, any CVC, any ZIP).
4. Expect all four of these:
   - the confirmation page shows a receipt listing the dates you picked;
   - `stripe listen` logs `payment_intent.succeeded` with a `200`;
   - the performer's progress has moved on `/fundraiser`;
   - Letter Opener pops the notification email to the performer.

If the page looks right but the last three don't happen, the forwarder or the
signing secret is the thing to check — not the donation code. Note the
confirmation page deliberately reads the PaymentIntent rather than the
database, so **it renders correctly even when the webhook failed**; trust
`stripe listen` and the picker, not the receipt, for whether the row was
written.

### Keys and test mode

Locally and in test you are always on Stripe **test** keys, and this is
enforced in code rather than by convention:
`ApplicationController#set_stripe_secret_key` and `#set_stripe_public_key` fall
back to the `*_TEST_KEY` variables unless `DeployEnv.real_production?`. A request
spec pins that the public fundraiser renders the test publishable key and never
the live one.

The variable names the app reads:

| Variable | Used for |
|---|---|
| `STRIPE_PUBLIC_TEST_KEY` / `STRIPE_SECRET_TEST_KEY` | everywhere except the real production deploy |
| `STRIPE_PUBLIC_KEY` / `STRIPE_SECRET_KEY` | the production deploy only |
| `STRIPE_WEBHOOK_SECRET` | verifying webhook signatures |

### Staging is not production

`DeployEnv` (`lib/deploy_env.rb`) is the single source of truth for "is this the
real production deploy?". It exists because staging runs with
`RAILS_ENV=production` **and** `STAGING` set, so `Rails.env.production?` is true
there and cannot gate anything that must only happen for real members.

Everything that could reach a real member's inbox or a live Stripe key goes
through `DeployEnv.real_production?`:

| Guard | Behaviour off real production |
|---|---|
| `MailerInterceptor` | installed, redirects every recipient to `EMAIL_DAN` and tags the subject `[NOT PROD] … TO <original>` |
| `PostOffice#client` | Mailgun **test mode stays on**, so nothing is delivered |
| `PostOffice.send_email` | subject prefixed `[STAGING - ignore]` when `STAGING` is set |
| Stripe keys | `*_TEST_KEY` |

If `EMAIL_DAN` is unset on staging there is nowhere safe to redirect to, so the
delivery is **suppressed** rather than allowed through to the real recipient —
unconfigured must never mean "send for real". Development differs deliberately:
it delivers via `:letter_opener`, so the recipient is left untouched and mail is
simply opened in the browser.

There is currently no staging deploy, so these paths are latent rather than
live; they matter the moment one exists. Note also that `PostOffice` talks to
Mailgun directly and so never passes through `MailerInterceptor` — test mode is
the only safeguard on that path, which includes whistleblower reports.

Values live in `.env`, which is gitignored and **must stay that way** — a local
`.env` may hold real production credentials, so never commit it, paste it into
an issue or PR, or copy it into a worktree or scratch directory. Get your own
test keys from your Stripe dashboard in test mode; you do not need production
keys to develop any of this.

## Agent access to conflicts and rosters

`GET /api/agent/conflicts?from=YYYY-MM-DD&to=YYYY-MM-DD` gives an AI agent the conflicts and
events it needs to help build a rehearsal schedule. It is read-only, covers at most 14 days
(both ends included, Eastern time), and returns anything that overlaps the range.

Each conflict has a name, ensemble, section, start, end and status. Check the status: denied and
resolved conflicts are included. Reasons, contact details and dues are never returned, because
whatever this returns is sent to a model provider.

`GET /api/agent/roster?season=2027` gives the name, ensemble and section of every member in a
season, named for the year it ends. Staff and anyone removed from the season are left out.

### Setup

1. Generate a token with `openssl rand -hex 32`.
2. Set it as `AGENT_API_TOKEN` in the Heroku dashboard. While it is unset, every request gets a
   401.
3. On the machine where the agent runs, export these from a shell profile or another file outside
   the repo. The client doesn't read `.env`.

  ```bash
  export AGENT_API_URL=https://members.capcitypercussion.com
  export AGENT_API_TOKEN=<token>
  ```

### Usage

```bash
bin/weekend_conflicts 2027-01-16 2027-01-17
```

The JSON goes to stdout. Errors go to stderr with a non-zero exit status.

### Rotating the token

Repeat the setup steps with a new token. The old one stops working as soon as Heroku restarts the
app. To cut off access altogether, delete `AGENT_API_TOKEN` in the dashboard.

## Claude connector

The app is also an [MCP](https://modelcontextprotocol.io) server, so Claude can look things up in a
chat. Nothing it offers can change anything. Each tool can be narrowed to one ensemble, and the first two
return the same fields as the agent API above:

- `list_absences`: conflicts and events in a date range (at most 14 days per call), plus the seasons
  the results cover
- `list_roster`: the members of one season
- `list_dues`: where each member of one season stands on dues today (due so far, paid, balance, season
  total and next payment, in cents), optionally only those behind. Admins only, and only for the seasons
  they're an admin of. It has no agent API counterpart, and never returns individual payments
- `list_staff`: the staff, coordinators and admins of one season, with their role. Staff usually have
  no ensemble or section on the site, so those fields are mostly blank and the ensemble filter mostly
  returns nobody. Only the connector has this one; the agent API doesn't
- `list_fundraiser_progress`: each member's calendar fundraiser progress for one season (dates
  sponsored out of 31, dollars raised, finished or not) and whether the fundraiser is switched on.
  Never who donated. Only for seasons the person is an admin of

It doesn't use `AGENT_API_TOKEN`. People sign in with their own Cap City account instead, over OAuth.
Only admins and coordinators can connect, and Claude sees only the seasons they hold that role in, or
only those they're an admin of for the fundraiser. The role is checked on every call, so removing it, or
deleting the account, cuts Claude off immediately.

Dues need a second OAuth scope, `dues:read`, which the consent screen offers only to admins. A connection
approved without it, including every one made before `list_dues` existed, can't read dues; the tool
says to reconnect. Removing the connector and adding it again asks afresh.

### Connecting

1. In Claude, open [Connectors](https://claude.ai/customize/connectors), then **Add** and **Add custom
   connector**. On a Team or Enterprise plan an owner adds it once in the
   [admin settings](https://claude.ai/admin-settings/connectors) first.
2. Enter `https://members.capcitypercussion.com/mcp`, with the path. If it asks how to sign in, choose
   OAuth with automatic registration (DCR). There is no client ID or secret to enter.
3. Click **Connect**, log in to the members site, and click **Allow**.

### Disconnecting

Removing the connector in Claude stops it being used. Changing your password also revokes its access.
Either way, a connection lasts at most 90 days before Claude has to ask you to sign in again.

To cut off everyone's Claude at once, run this in a production console. It also cancels sign-ins that are
halfway through. Admins and coordinators can still connect again afterwards.

```ruby
[Doorkeeper::AccessGrant, Doorkeeper::AccessToken].each do |model|
  model.where(revoked_at: nil).update_all(revoked_at: Time.current)
end
```

## Storybook

Storybook shows the React components and role widgets on their own, with mock
data, so no Rails server or database is needed.

```bash
yarn install
yarn storybook          # http://localhost:6006
yarn build-storybook    # static build into storybook-static/ (gitignored)
```

- **Stories** sit next to the component they cover as `*.stories.tsx`. Shared
  fixtures are in `app/javascript/stories/`.
- **Requests** go to [MSW](https://mswjs.io) handlers that each story sets in
  `parameters.msw`. A request no handler answers shows a warning in the browser
  console.
- **Form posts** to Rails are caught and logged to the Actions panel, so the
  preview doesn't navigate away.
- **Vite config:** Storybook uses `.storybook/vite.config.ts`, not the app's
  `vite.config.ts`, because `vite-plugin-ruby` rewrites the root and base paths
  for Rails.

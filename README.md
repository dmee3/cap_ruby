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
There are seeds included with the codebase, but sometimes it's better to have real, production-like data. This will allow you to do so.

1. Capture a backup of the database and download it

  ```
  heroku pg:backups:capture --app <app-name>
  heroku pg:backups:download --app <app-name>
  ```

2. The downloaded file will be called `latest.dump`. Use `pg_restore` to load it into a local temp database.

  ```
  createdb -h localhost -U postgres tempdb
  pg_restore --clean --if-exists --no-acl --no-owner -h localhost -U postgres -d tempdb latest.dump
  ```

  *Note: you will need postgres running to do this.* `pg_restore` must be at least as new as
  the Postgres that made the dump (Heroku is on 17); an older one fails with `unsupported
  version (1.16) in file header`. Use `/opt/homebrew/opt/postgresql@17/bin/pg_restore` (and the
  matching `pg_dump` in step 3) if your default is older. Restoring into an older local server
  prints an error about `transaction_timeout`; that one is harmless.

3. Dump the local temp database into a file called `data.sql` that has insert statements (which can be used by SQLite3).

  ```
  pg_dump -h localhost -U postgres --inserts -a -b tempdb > data.sql
  ```

4. Drop the existing local database and create a new, empty version, then run migrations.

  ```
  bundle exec rails db:drop db:create db:migrate
  ```

5. Strip the Postgres-only lines from the dump: the `public.` schema prefix, the `SET` and
   `set_config` statements, the `ar_internal_metadata` and `schema_migrations` inserts (the
   migrations already wrote those), the trailing `setval` calls, and the `\restrict` lines.

  ```
  sed -i '' -e 's/^INSERT INTO public\./INSERT INTO /' data.sql
  grep -vE '^(SET |SELECT pg_catalog\.set_config|SELECT pg_catalog\.setval|INSERT INTO (ar_internal_metadata|schema_migrations) |\\restrict|\\unrestrict)' data.sql > data_clean.sql
  ```

6. Clear rows that migrations seed, or their ids collide with prod's (currently only
   `seasons`), then read in the data.

  ```
  sqlite3 db/development.sqlite3 "DELETE FROM seasons;"
  sqlite3 db/development.sqlite3 ".read data_clean.sql"
  ```

  This should print nothing. Fix any errors it does throw.

7. Optionally, give every user the same password so you can log in as anyone.

  ```
  bundle exec rails runner 'User.unscoped.update_all(encrypted_password: User.new(password: "abc12345").encrypted_password)'
  ```

8. Clean up.

  ```
  dropdb -h localhost -U postgres tempdb
  rm latest.dump data.sql data_clean.sql
  ```

9. Obfuscate user data.

  ```
  bundle exec rails c
  User.all.each do |u|
    next if u.id == 1
    u.email = Faker::Internet.email
    u.first_name = Faker::Name.first_name
    u.last_name = Faker::Name.last_name

    # Anything else that it makes sense to change for local development

    u.save
  end
  ```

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

## Agent access to conflicts

`GET /api/agent/conflicts?from=YYYY-MM-DD&to=YYYY-MM-DD` gives an AI agent the conflicts and
events it needs to help build a rehearsal schedule. It is read-only, covers at most 14 days
(both ends included, Eastern time), and returns anything that overlaps the range.

Each conflict has a name, ensemble, section, start, end and status. Check the status: denied and
resolved conflicts are included. Reasons, contact details and dues are never returned, because
whatever this returns is sent to a model provider.

### Setup

1. Generate a token with `openssl rand -hex 32`.
2. Set it on the server: `heroku config:set AGENT_API_TOKEN=<token> --app <app-name>`. While it is
   unset, every request gets a 401.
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
app. To cut off access altogether, run `heroku config:unset AGENT_API_TOKEN --app <app-name>`.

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

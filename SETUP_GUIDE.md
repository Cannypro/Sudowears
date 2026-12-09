# THRIFT LINK — Setup guide

This guide assumes you will use the Supabase project already present in `config.js`:

`https://jxolfmpbevjkgwgnnpqf.supabase.co`

Confirm that this is the correct official Thrift Link project before applying SQL. A fresh Supabase project is cleaner if the existing project is also used by an old demo.

## A. Configure Supabase in this order

### 1. Back up and use staging first

1. Sign in to the Supabase Dashboard using the authorised project owner's account.
2. Confirm the project URL matches the project you intend to use.
3. Back up the database and, preferably, create/use a separate staging project.
4. Do not run the migrations repeatedly on production.

### 2. Add the public browser key

1. In Supabase, open **Project Settings → API Keys** (dashboard wording may change).
2. Copy the **publishable** key, or the legacy `anon` key if that is what your project provides.
3. In this project, open `config.js`.
4. Replace `PASTE_SUPABASE_PUBLISHABLE_KEY_HERE` with the publishable/anon key.
5. Leave `checkoutEnabled: false`.

The browser key is public by design and relies on correct RLS. Never paste the `service_role` key, Supabase secret key, Flutterwave secret key or SMTP password into `config.js`.

### 3. Apply the two SQL files

Open **Supabase → SQL Editor**. Run these in this exact order, once each, against staging first:

1. `supabase/migrations/20261101_thrift_link_marketplace.sql` — base marketplace schema.
2. `supabase/migrations/20261204_thrift_link_platform_upgrade.sql` — additive custom-design, messaging, dispute, review, membership, payment-ledger and administrator-invitation schema.

Do not skip the base migration. The upgrade migration depends on its existing `tl_` tables, roles, policies and RPC functions. Confirm both queries complete without SQL errors. Then verify the expected `tl_` tables and the private `tl-private-files` Storage bucket exist.

### 4. Create the first administrator identity

The initial owner identity configured in the code is:

- Display name: **Fadipe Adenike**
- Email: **cannycatalyst16@gmail.com**
- Role: **super_admin**

Do this only after the SQL migrations have succeeded:

1. Open the Thrift Link site and create a normal account using `cannycatalyst16@gmail.com`.
2. Open that Gmail inbox and complete Supabase's email confirmation.
3. Return to Supabase → SQL Editor.
4. Run `SETUP_SUPER_ADMIN.sql` once.
5. Sign out of Thrift Link and sign in again.
6. Visit `https://YOUR_SITE_DOMAIN/#/admin` after deployment, or `http://localhost:4173/#/admin` locally.

The bootstrap SQL refuses to grant the role unless it finds the exact verified Supabase Auth user. The email address alone does not give anyone admin access. Keep the bootstrap SQL private and do not share the account password.

### 5. Configure Supabase Auth email and redirects

1. Verify a sender domain with Resend.
2. In Supabase, open Authentication → SMTP/email provider settings and enable custom SMTP.
3. Use the SMTP details currently supplied by Resend for the verified sender domain. Common Resend SMTP host is `smtp.resend.com`; check the current Resend dashboard for the correct port and credentials.
4. Store the Resend API key as the SMTP password in Supabase only.
5. Set the Supabase Site URL to the official site origin.
6. Add the official domain and local development URL to the allowed redirect URL list, including the hash-based auth return routes used by this app.
7. Test signup verification, sign-in, password reset and password update.

Do not add the Resend API key to frontend source or send it in chat.

## B. Configure Flutterwave safely

### 1. Begin in test mode only

In Flutterwave, use test credentials on a properly authorised merchant account. Do not turn on live payments during setup.

In Supabase Dashboard → **Edge Functions → Secrets**, set:

| Secret | What to enter |
|---|---|
| `FLW_SECRET_KEY` | Flutterwave test secret key |
| `FLW_WEBHOOK_SECRET_HASH` | Private webhook secret/hash configured in Flutterwave |
| `APP_BASE_URL` | Exact website origin, e.g. `https://your-domain.com`, without trailing slash |
| `FLW_MODE` | `test` |
| `ALLOW_LIVE_CHECKOUT` | `false` |
| `CRON_SECRET` | A long random secret generated privately |

Supabase injects the project URL and standard server keys into Edge Function runtime. The source functions use `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` server-side. Do not copy them to browser configuration.

### 2. Deploy the Edge Functions

Install/use the official Supabase CLI on the development computer, then run these from the project folder:

```bash
supabase login
supabase link --project-ref YOUR_SUPABASE_PROJECT_REF
supabase functions deploy create-marketplace-checkout
supabase functions deploy verify-marketplace-payment
supabase functions deploy create-sponsored-checkout
supabase functions deploy flutterwave-webhook
supabase functions deploy invite-admin
supabase functions deploy accept-admin-invitation
supabase functions deploy auto-complete-orders
supabase functions deploy expire-sponsored-campaigns
```

`YOUR_SUPABASE_PROJECT_REF` is the project reference from Supabase Dashboard, not the full URL.

### 3. Configure Flutterwave webhook

In the Flutterwave merchant dashboard, set the webhook URL to:

`https://YOUR_SUPABASE_PROJECT_REF.supabase.co/functions/v1/flutterwave-webhook`

Configure the webhook secret hash in Flutterwave, then set the identical value as `FLW_WEBHOOK_SECRET_HASH` in Supabase Edge Function Secrets. The webhook code checks this signature and independently verifies the transaction through Flutterwave before updating a payment record.

### 4. Seller subaccounts and split model

Marketplace checkout expects an approved seller to have a ready Flutterwave subaccount. The account holder must create/onboard that subaccount through Flutterwave's approved process. In Thrift Link admin, save only the resulting provider subaccount ID; the application does not collect the seller's bank details.

The checkout code requests the current 90/10 allocation using Flutterwave split settlement. The provider fee, VAT, stamp duty, split charge semantics and actual settlement schedule must be verified with successful test transactions for this merchant account. A split payment is not escrow and is not proof of bank settlement.

### 5. Run test transactions in staging

The UI checkout switch is deliberately `false`. Only in a separate staging copy, after the test keys, seller subaccount and webhook have been configured, temporarily set `checkoutEnabled: true` in that staging `config.js` so the test checkout UI is available. Keep `FLW_MODE=test` and `ALLOW_LIVE_CHECKOUT=false`. Test successful payment, failure, cancellation, duplicate webhook, wrong amount, wrong transaction ID and reconciliation. Set the switch back to `false` after tests.

Do not switch the production site to live mode unless the authorised merchant account holder has completed provider onboarding, legal review, settlement testing and all release checks. This work requires a legally eligible adult or authorised business representative.

## C. Deploy the website

The project is static HTML/CSS/JavaScript with no frontend build step:

1. Create a new repository for the official source, not the legacy demo repository unless you deliberately choose that.
2. Import the repository into Vercel.
3. Set Framework Preset to **Other**.
4. Leave build command and install command empty.
5. Set Output Directory to `.`.
6. Deploy; `vercel.json` already rewrites website routes to `index.html`.
7. Set `APP_BASE_URL` in Supabase Edge Function Secrets to the deployed origin.
8. Add that domain to Supabase Auth allowed redirect URLs.
9. Retest verification and password-reset emails on the deployed origin.

For local preview on Windows, open PowerShell in the project folder and run:

```powershell
py -m http.server 4173
```

Open `http://localhost:4173` in the browser.

## D. Background jobs

Two functions need a trusted scheduler. Invoke each by POST every 15 minutes with the header `x-cron-secret` matching `CRON_SECRET`:

- `https://YOUR_SUPABASE_PROJECT_REF.supabase.co/functions/v1/auto-complete-orders`
- `https://YOUR_SUPABASE_PROJECT_REF.supabase.co/functions/v1/expire-sponsored-campaigns`

Use Supabase Cron/Scheduled Functions or another trusted scheduler. Never expose the cron secret in frontend JavaScript or a public URL.

## E. Current functionality boundaries

- Marketplace order checkout supports one seller per order and remains disabled until staging tests pass.
- Fashion Studio request, quote and messaging flows work at the database/UI layer, but a custom-design payment flow is not included.
- Membership plans can be configured and displayed; recurring subscriptions are not active.
- Admin dispute decisions are recorded, but refund execution is not automated.
- The payment ledger is not escrow, a wallet or proof of seller bank settlement.
- Stripe/Stripe Connect, legally compliant fund safeguarding, identity/age verification and event-driven email notifications are not implemented in this package.

Use `IMPLEMENTATION_REPORT.md` for the full list of what was changed and what still needs work. Use `RELEASE_CHECKLIST.md` before any production release.

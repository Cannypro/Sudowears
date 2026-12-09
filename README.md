# Thrift Link — Official Website Source

A separate official Thrift Link website source package. It does **not** connect to or modify the old demo GitHub repository. It is a static React-free JavaScript frontend (HTML/CSS/ES modules) backed by Supabase and Flutterwave Edge Functions. This keeps the website deployable without a frontend build step or paid build tooling.

> **Read this before deploying:** the package is source code, not a live deployed website. Supabase migration, keys, email SMTP, seller subaccounts, webhook configuration, cron scheduling, payment testing and a domain are owner setup steps. Live checkout is deliberately disabled by default.

## 1. Included functionality

- Editorial, responsive Thrift Link storefront design for desktop and mobile.
- Home page, product discovery, search/filter, product details and seller storefronts.
- Saved products and shopping bag.
- Email/password signup, sign-in, verification redirect, password reset and profile management through Supabase Auth.
- Seller application and approval flow.
- Seller dashboard, product creation/editing, image upload and moderation status.
- Admin-controlled manual product approval and optional auto-approval for verified sellers.
- Fashion Studio free business directory, application and approval flow.
- Custom design requests with private reference-image uploads, designer quotations, customer acceptance/revision/decline, request status, private conversations and attachments.
- Custom-order status progression and customer completion confirmation (payment remains disabled until a supported custom-order payment flow is approved and implemented).
- Sponsored goods and sponsored business applications, database-priced by admin, payment verification and admin activation/rejection.
- Buyer and seller order views, completion actions, dispute submission with private evidence, administrator dispute review, and verified-purchase reviews with moderation.
- A provider-neutral payment ledger for Flutterwave marketplace and sponsored transactions, with server-side verification reconciliation.
- Membership plan catalogue and admin plan setup; recurring subscription checkout is not yet enabled.
- Super-admin-only administrator invitations; roles are granted after the invited user accepts with the verified invited email.
- Secure Flutterwave hosted card-checkout functions, server-side transaction verification and webhook handling.
- Scheduled three-day order auto-completion and sponsored campaign expiry functions.
- Supabase RLS policies and `tl_`-prefixed database tables to avoid collisions with old demo tables.

## 2. Important limitations and release gates

This is a substantial initial implementation, but it has **not** been connected to the owner's live Supabase or Flutterwave account and has not undergone an actual provider transaction. Do not call it production-ready until the checklist in `RELEASE_CHECKLIST.md` is complete.

The following items need actual owner/provider setup or additional operational implementation:

1. **Flutterwave seller subaccounts:** create/verify each seller subaccount using the authorised Flutterwave process, then an admin enters the provider subaccount ID in the Thrift Link admin screen. This website does not collect or store seller bank account numbers.
2. **90/10 split:** code uses Flutterwave `flat_subaccount` with a fixed seller amount equal to 90% of eligible merchandise subtotal. Flutterwave's actual fee, VAT, stamp-duty and split settlement behaviour must be tested for this merchant account. The seller's actual bank credit is controlled by Flutterwave settlement timing.
3. **Visa/Mastercard-only:** `payment_options: 'card'` restricts checkout to cards; it does not by itself guarantee a Visa/Mastercard-only card-brand restriction. Confirm brand restriction with Flutterwave before claiming or enabling that requirement. No raw card details are collected by Thrift Link.
4. **Multi-seller carts:** launch checkout is deliberately one seller per order. Buyers with items from multiple sellers must pay each seller separately.
5. **Refunds/disputes:** dispute submission, private evidence, case review and decision logging are implemented in the database/UI. A decision labelled “refund required” only records the administrative requirement; it does not execute a Flutterwave refund, stop a prior provider settlement, or hold funds. A separate authorised provider refund/reconciliation operation is still required.
6. **Email:** Resend is intended to deliver Supabase Auth emails using custom SMTP. Configure and test SMTP in Supabase; this package does not call the Resend API directly.
7. **Legal:** Terms, privacy, returns and delivery content is draft copy. Have it reviewed by a qualified Nigerian legal professional before launch.
8. **Seller identity verification:** admin controls verification status, but identity checks and secure evidence collection are an operational process. Do not upload sensitive ID documents to the public media bucket.
9. **Custom design workflow:** request creation, private reference files, quotation, quote response and request-scoped messaging are implemented. Custom-order payment collection, automatic membership billing, complete email notification templates, coupons, multiple saved addresses and advanced analytics remain unimplemented or require separate provider integration.

## 2.1 Browser dependency note

The current frontend loads the Supabase JavaScript client from the `esm.sh` CDN at runtime. A network connection is therefore required when the site loads. The local source checks do not prove that the CDN package resolves in every environment. If you prefer a fully bundled/offline build later, migrate this static ESM frontend to a package-managed Vite build and pin the Supabase client dependency.

## 3. Project structure

```text
ThriftLink_Official_Website/
├── index.html
├── config.js
├── app.js
├── assets/
│   ├── styles.css
│   └── favicon.svg
├── supabase/
│   ├── config.toml
│   ├── migrations/
│   │   ├── 20261101_thrift_link_marketplace.sql
│   │   └── 20261204_thrift_link_platform_upgrade.sql
│   └── functions/
│       ├── create-marketplace-checkout/
│       ├── verify-marketplace-payment/
│       ├── create-sponsored-checkout/
│       ├── flutterwave-webhook/
│       ├── invite-admin/
│       ├── accept-admin-invitation/
│       ├── auto-complete-orders/
│       └── expire-sponsored-campaigns/
├── scripts/
│   ├── sanity-check.mjs
│   └── check-platform-upgrade.mjs
├── .env.example
├── .gitignore
├── vercel.json
├── SETUP_SUPER_ADMIN.sql
├── SETUP_SUPER_ADMIN.template.sql
├── IMPLEMENTATION_REPORT.md
├── SETUP_GUIDE.md
└── RELEASE_CHECKLIST.md
```

## 4. Configure Supabase

### 4.1 Choose the right project

The previously supplied project URL was:

`https://jxolfmpbevjkgwgnnpqf.supabase.co`

It is prefilled in `config.js` as the project the owner previously provided. Use it only if it is the correct Thrift Link backend. The migration creates a namespaced set of `tl_` tables, functions and policies. Its auth trigger only processes signups whose metadata includes `tl_app = thrift_link`, so other app signups in the same Supabase project are ignored. Nevertheless, a separate official Supabase project is the cleanest isolation from the demo.

### 4.2 Add the public browser key

1. Open Supabase Dashboard and select the intended Thrift Link project.
2. Open **Project Settings → API Keys** (the label may vary slightly).
3. Copy the **publishable key** or legacy **anon key**.
4. Open `config.js` and replace `PASTE_SUPABASE_PUBLISHABLE_KEY_HERE` with that public key.
5. Keep `checkoutEnabled: false` for now.

The Supabase URL and publishable/anon key are browser configuration. RLS must still be enabled and correctly tested. Do not place the service-role/secret key in `config.js`.

### 4.3 Apply the database migrations

1. Open **Supabase → SQL Editor**.
2. Apply `supabase/migrations/20261101_thrift_link_marketplace.sql` first. This is the base marketplace schema.
3. Apply `supabase/migrations/20261204_thrift_link_platform_upgrade.sql` second. This additive upgrade adds custom design requests/quotes, private conversations and uploads, reviews, disputes/evidence, membership-plan records, the provider-neutral payment ledger and invitation records.
4. Run both against staging first, and back up any existing database before production changes.
5. Confirm the `tl_` tables, RLS policies, `tl-public-media` and private `tl-private-files` buckets exist.
6. Do not paste a migration repeatedly into production. Each migration should be applied once and its result checked before continuing.

The base migration creates the marketplace tables, public views, RLS, admin RPCs, order/payment RPCs, stock reservation logic, seller settlement allocation records, sponsorship controls and auth metadata trigger. The additive upgrade extends the existing schema without dropping the original `tl_` tables.

### 4.4 Configure the initial super administrator

1. Create the account with `cannycatalyst16@gmail.com` through the website Sign Up page.
2. Verify that email using the Supabase Auth confirmation email.
3. In Supabase SQL Editor, run `SETUP_SUPER_ADMIN.sql` once. The script looks up the verified Auth account by email and sets the display name to **Fadipe Adenike**. It fails closed if the verified account does not exist.
4. Sign out and sign back in, then open `/#/admin`.
5. Keep `SETUP_SUPER_ADMIN.sql` private. Do not enable administrator status from a signup form and do not share a common password.

`SETUP_SUPER_ADMIN.template.sql` is a UUID-based alternative for a different explicitly chosen owner account. Do not run both scripts for different accounts by accident.

## 5. Configure email with Resend

This website uses Supabase Auth for verification and password reset. Configure Resend as Supabase's custom SMTP provider:

- SMTP host: `smtp.resend.com`
- Port: `465` with SSL, or `587` with STARTTLS
- Username: `resend`
- Password: your Resend API key, entered only into the Supabase SMTP settings
- Sender: an address on a domain you have verified with Resend

Steps:

1. Verify your sending domain in Resend and publish the DNS records Resend provides.
2. In Supabase, open **Authentication → SMTP Settings** (or the current SMTP/email provider settings page).
3. Enable custom SMTP and enter the settings above.
4. Set the sender name to `Thrift Link` and use your verified sender email.
5. Set Supabase **Authentication → URL Configuration** with your website root URL and allow the required redirect URLs, including `https://YOUR_DOMAIN/**` and the local development origin.
6. Test signup verification and password reset from the website.

The Resend API key is a secret. Do not add it to `config.js`, `app.js`, GitHub or the AI chat.

## 6. Configure Flutterwave and Edge Function secrets

### 6.1 Test mode first

Use Flutterwave test credentials only. In Supabase Dashboard, open **Edge Functions → Secrets** and configure:

| Secret | Value source |
|---|---|
| `FLW_SECRET_KEY` | Flutterwave test secret key |
| `FLW_WEBHOOK_SECRET_HASH` | The private webhook secret configured in Flutterwave |
| `APP_BASE_URL` | Full official site origin, e.g. `https://your-domain.com` (no trailing slash) |
| `FLW_MODE` | `test` |
| `ALLOW_LIVE_CHECKOUT` | `false` |
| `CRON_SECRET` | A long random secret generated privately |

Supabase provides its standard project URL and keys to Edge Functions at runtime. Do not add a service-role key to browser code. Only add a separate secret if the runtime does not already supply the required value and the function needs it.

### 6.2 Deploy functions

Use the Supabase CLI from this project folder (or the current official Supabase deployment method):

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

`supabase/config.toml` disables JWT verification for the Flutterwave webhook and the two cron-protected functions. Those functions validate their own webhook hash or `x-cron-secret` header. Buyer checkout and verification functions require the signed-in user's JWT.

### 6.3 Flutterwave webhook

Configure a Flutterwave webhook URL:

`https://YOUR_SUPABASE_PROJECT_REF.supabase.co/functions/v1/flutterwave-webhook`

Set the same private webhook secret hash in Flutterwave and Supabase Edge Function Secrets. Send payment events to this endpoint. The function independently verifies the transaction with Flutterwave before updating the order or sponsorship campaign.

### 6.4 Seller subaccounts

For each approved seller:

1. Complete the provider's business/vendor eligibility and onboarding checks.
2. Create or enable the seller subaccount using Flutterwave's supported process.
3. Confirm the subaccount belongs to the correct seller and can receive the intended settlement.
4. In Thrift Link **Admin → Approved sellers & payout setup**, paste only the provider subaccount ID and save it.
5. Never paste the seller's bank account number or bank credentials into the public admin form.

Checkout remains unavailable for a seller unless their private `tl_seller_payment_accounts` record is set to `ready` with a verified subaccount ID.

### 6.5 90/10 split implementation

The checkout Edge Function calculates order amount from database prices and sends Flutterwave a seller subaccount with:

- `transaction_charge_type: flat_subaccount`
- `transaction_charge: seller's 90% allocation` (in NGN, with two decimal places)

The intent is that the subaccount receives the fixed seller amount and Thrift Link receives the residual 10% less its processing costs. This must be reconciled with real test-mode provider responses. Flutterwave documents that split fees, VAT and statutory stamp duty can affect the net split; the code must not imply that the merchant fee treatment has been proven for this account. The settlement record says `pending_provider_settlement` until the provider's settlement is separately confirmed.

The current checkout intentionally supports one seller per order. Multiple-seller split checkout must not be enabled until tested end-to-end.

### 6.6 Visa and Mastercard restriction

The payment request uses `payment_options: 'card'`, which selects card payment. It does not prove Visa/Mastercard brand-level restriction. Ask Flutterwave to confirm whether the hosted checkout for this merchant can reject all other card brands, then test it. Keep checkout disabled until this requirement is resolved. Do not collect card numbers or CVV directly in Thrift Link.

## 7. Schedule background functions

Two functions must run regularly:

- `auto-complete-orders`: checks eligible paid orders whose three-day completion time has passed.
- `expire-sponsored-campaigns`: marks sponsored campaigns completed after their end time.

Configure a trusted scheduler (Supabase Scheduled Functions/Cron or another secure cron provider) to invoke each function every 15 minutes using POST and the header:

`x-cron-secret: THE_VALUE_OF_CRON_SECRET`

Do not expose the cron secret in browser JavaScript or in a public URL. Test both jobs with staging data before launch. If a schedule is not configured, automatic order completion and campaign expiry will not run.

## 8. Run the website locally

The frontend has no npm build step. From this folder, double-click `START_LOCAL.bat`, or run the following:

**Windows PowerShell:**

```powershell
py -m http.server 4173
```

If `py` is not available, try:

```powershell
python -m http.server 4173
```

Open `http://localhost:4173` in your browser. You can also use the VS Code Live Server extension. Do not open `index.html` as a `file://` URL because module imports and browser authentication redirects need an HTTP origin.

Without a Supabase publishable key, the website displays a setup notice and public preview shell. With a valid key and the migration applied, real auth/database-backed sections activate.

## 9. Deploy to Vercel without touching the old demo repo

Create a **new** GitHub repository for the official site (for example `thrift-link-official`) or use Vercel CLI to deploy this folder directly. Do not connect this package to the old demo repository unless you later explicitly decide to.

Vercel settings for this static project:

- Framework preset: Other
- Root directory: project root
- Build command: leave empty
- Output directory: `.`
- Install command: leave empty

`vercel.json` already provides SPA rewrites. Set the Supabase redirect URL and `APP_BASE_URL` to the final deployed domain. Add the domain in Vercel and set its DNS records at your domain provider.

## 10. Test commands

From the package root:

```bash
node --check app.js
node scripts/sanity-check.mjs
node scripts/check-platform-upgrade.mjs
```

The sanity check confirms core source files and feature markers exist. It does not replace an actual browser test, SQL migration test or Flutterwave transaction test.

## 11. Existing provider details

- Previously supplied Supabase project URL: `https://jxolfmpbevjkgwgnnpqf.supabase.co`
- Previously supplied Flutterwave payment link: `https://flutterwave.com/pay/1dzgvflctay7`

The existing hosted payment link is retained for reference only. Marketplace checkout uses the dynamic Edge Function flow and seller subaccounts instead of relying on the old payment link.

## 12. Security reminders

- Public key: only the Supabase publishable/anon key in `config.js`.
- Private: Flutterwave secret, webhook secret hash, Resend SMTP password/API key, cron secret and any Supabase service-role key.
- Never expose private keys in frontend code, GitHub, chat or screenshots.
- Keep `checkoutEnabled: false` until test transactions and all payment release gates pass.
- The code is not a substitute for payment-provider approval, legal review or a security audit.


## 13. Upgrade notes for this source package

The additive migration is intentionally separate from the original marketplace migration. The new screens use the existing visual system and original typography; `assets/styles.css` is preserved. New interaction routes include `#/design-requests`, `#/design-request/<id>`, `#/order-review/<id>`, `#/order-dispute/<id>`, `#/admin/disputes` and `#/memberships`.

Deploy these additional Edge Functions as well as the existing payment functions:

```bash
supabase functions deploy invite-admin
supabase functions deploy accept-admin-invitation
```

The invitation functions rely on Supabase's built-in Edge Function JWT verification and the Supabase service-role key available only in server-side function secrets. Only the initial super administrator can create invitations; invitees receive their role after signing in with the verified invited email.

`tl_unified_payments` is a reconciliation ledger, not a wallet, trust account or escrow account. Successful marketplace and sponsored transactions are matched using the provider reference and verified provider transaction. Existing historical transactions are not automatically backfilled.

**Not completed by this code package:** actual Stripe Connect, Flutterwave membership-plan renewal webhooks, custom-order payment checkout, provider refund execution, regulated escrow/safeguarding, live provider onboarding, real user notifications/email templates, identity verification and legally reviewed policy documents. These stay disabled/unclaimed until separately implemented and verified. The database includes a membership catalogue and subscription records but not a complete renewal billing engine.

The owner must perform account onboarding and any binding payment/provider agreements through an eligible adult or legally authorised business representative. Do not send passwords, private API keys or identity documents in chat.

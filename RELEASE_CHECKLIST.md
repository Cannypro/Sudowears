# Thrift Link release checklist

## Before database setup
- [ ] Confirm the Supabase project is the intended official backend.
- [ ] Back up any existing project before applying migrations.
- [ ] Review both migrations and run them in order on staging.
- [ ] Apply `20261101_thrift_link_marketplace.sql` before `20261204_thrift_link_platform_upgrade.sql`.
- [ ] Confirm RLS is enabled and test anonymous, buyer, seller, designer, moderator, support, finance and super-admin roles.
- [ ] Create and email-verify the initial owner account, then run `SETUP_SUPER_ADMIN.sql`.
- [ ] Confirm no user can assign themselves an administrator role.

## Authentication and email
- [ ] Add Supabase project URL and publishable key to `config.js`.
- [ ] Configure Supabase Site URL and redirect allowlist for local and production origins.
- [ ] Verify Resend sending domain.
- [ ] Configure Resend SMTP in Supabase Auth.
- [ ] Test signup, verification, sign-in, reset and password update.
- [ ] Deploy `invite-admin` and `accept-admin-invitation`; test that only the super administrator can invite.

## Seller and Fashion Studio
- [ ] Submit seller application and approve it from admin.
- [ ] Complete seller eligibility/identity checks through a secure, appropriate process.
- [ ] Create/verify seller Flutterwave subaccount through the authorised account holder.
- [ ] Store only the provider subaccount ID in the private admin control.
- [ ] Submit free Fashion Studio application and approve it; verify the designer role is added.
- [ ] Test private reference-image uploads and participant-only signed access.
- [ ] Test custom request, quotation, customer response, message and attachment workflow.
- [ ] Test custom-order status transitions and customer completion confirmation.

## Payments (test mode only; remain disabled in production)
- [ ] Set `APP_BASE_URL` to the exact production origin in Supabase Edge Function Secrets.
- [ ] Add Flutterwave test secret and webhook secret hash in Supabase Function Secrets.
- [ ] Deploy checkout, verify, webhook and admin-invitation Edge Functions.
- [ ] Configure Flutterwave webhook URL and matching secret hash.
- [ ] Confirm supported payment methods, seller subaccount capability and settlement schedule for this merchant.
- [ ] Test successful payment and server-side verification with an eligible account holder.
- [ ] Test failure, cancellation, wrong amount, wrong transaction ID, duplicate webhook and retry.
- [ ] Reconcile the 10% platform allocation and fixed 90% seller allocation, including provider fee, VAT and other charges.
- [ ] Confirm provider settlement timing and who is responsible for refunds/chargebacks.
- [ ] Confirm card-brand restrictions directly with the provider if required.
- [ ] Keep `checkoutEnabled: false` and `ALLOW_LIVE_CHECKOUT=false` until every gate passes.
- [ ] Do not label split settlement as escrow; obtain the appropriate regulated safeguarding arrangement before promising fund holds/releases.

## Orders, disputes, reviews and memberships
- [ ] Test buyer manual completion and the three-day completion job in staging.
- [ ] Test dispute creation, private evidence, support-admin access and audit history.
- [ ] Confirm refund decisions remain pending until the provider actually processes them.
- [ ] Test review creation only for completed orders, duplicate prevention and moderation.
- [ ] Configure membership plans, but keep recurring checkout disabled until payment-plan/webhook/renewal/cancellation logic is implemented and tested.

## Operations
- [ ] Schedule `auto-complete-orders` and `expire-sponsored-campaigns` every 15 minutes using the private cron secret.
- [ ] Test sponsored campaign payment verification, review, activation, expiry and Sponsored labels.
- [ ] Confirm no service-role or provider secret appears in `config.js`, `app.js`, GitHub or browser storage.
- [ ] Audit all new tables and Storage policies with actual JWTs for each role.
- [ ] Test mobile and desktop in real browsers, including upload, auth redirects and navigation.

## Production
- [ ] Nigerian legal professional reviews Terms, Privacy, Seller, Buyer, Returns, Delivery, Dispute and payment policy text.
- [ ] Complete security review and independent RLS/payment review.
- [ ] Run `node --check app.js`, `node scripts/sanity-check.mjs` and `node scripts/check-platform-upgrade.mjs`.
- [ ] Complete end-to-end staging tests and keep written evidence.
- [ ] Configure backups, recovery and incident response.
- [ ] Confirm provider approval and account eligibility before any live payments.
- [ ] Keep payment features disabled until the authorised account holder approves launch.

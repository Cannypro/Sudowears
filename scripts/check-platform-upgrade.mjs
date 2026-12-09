import fs from 'node:fs';
import path from 'node:path';

const root = process.cwd();
const required = [
  'index.html', 'config.js', 'app.js', 'assets/styles.css',
  'supabase/migrations/20261101_thrift_link_marketplace.sql',
  'supabase/migrations/20261204_thrift_link_platform_upgrade.sql',
  'supabase/functions/create-marketplace-checkout/index.ts',
  'supabase/functions/verify-marketplace-payment/index.ts',
  'supabase/functions/create-sponsored-checkout/index.ts',
  'supabase/functions/flutterwave-webhook/index.ts',
  'supabase/functions/invite-admin/index.ts',
  'supabase/functions/accept-admin-invitation/index.ts',
  'SETUP_SUPER_ADMIN.sql', '.env.example', '.gitignore'
];
const missing = required.filter((file) => !fs.existsSync(path.join(root, file)));
const migration = fs.readFileSync(path.join(root, 'supabase/migrations/20261204_thrift_link_platform_upgrade.sql'), 'utf8');
const app = fs.readFileSync(path.join(root, 'app.js'), 'utf8');
const webhook = fs.readFileSync(path.join(root, 'supabase/functions/flutterwave-webhook/index.ts'), 'utf8');
const setup = fs.readFileSync(path.join(root, 'SETUP_SUPER_ADMIN.sql'), 'utf8');
const checks = [
  ['Additive migration only', !/drop\s+table\s+public\.tl_/i.test(migration)],
  ['Custom design requests and quotes', migration.includes('tl_custom_design_requests') && migration.includes('tl_custom_design_quotes')],
  ['Private messaging with participant RLS', migration.includes('tl_messages_sender_insert') && migration.includes('tl_conversations_participant_read')],
  ['Private reference and evidence file bucket', migration.includes("'tl-private-files'") && migration.includes('tl_private_files_participant_read')],
  ['Disputes block auto-completion and have an admin workflow', migration.includes("set status='dispute_open'") && migration.includes('tl_admin_resolve_dispute')],
  ['Dispute evidence available to support admins', migration.includes('tl_orders_support_read') && migration.includes('tl_can_manage_support() and exists')],
  ['Verified-purchase review gate', migration.includes("o.status<>'completed'") && migration.includes('tl_submit_order_review')],
  ['Membership plans and subscription records', migration.includes('tl_membership_plans') && migration.includes('tl_subscriptions')],
  ['Provider-neutral payment ledger', migration.includes('tl_unified_payments')],
  ['Designer role issued when Fashion Studio is approved', migration.includes("values(a.user_id,'designer',auth.uid())")],
  ['Custom design completion requires customer confirmation', migration.includes('tl_customer_confirm_design_order')],
  ['Initial super-admin requires verified email', setup.includes('cannycatalyst16@gmail.com') && setup.includes('email_confirmed_at is not null')],
  ['No auto-promote-by-email trigger', !/create\s+trigger[^;]+on\s+auth\.users[^;]+cannycatalyst16/i.test(migration)],
  ['Custom request, quote, messaging and support pages wired in frontend', ['/design-requests','/design-request/','submitDesignRequest','sendDesignMessage','adminDisputesPage'].every(x => app.includes(x))],
  ['Review and dispute routes wired in frontend', ['/order-review/','/order-dispute/','tl_submit_order_review','tl_open_order_dispute'].every(x => app.includes(x))],
  ['Webhook uses constant-time secret comparison and verifies provider transaction ID', webhook.includes('constantTimeEqual') && webhook.includes('String(d.id)!==String(txId)')],
  ['Admin invitation functions exist', fs.existsSync(path.join(root,'supabase/functions/invite-admin/index.ts')) && fs.existsSync(path.join(root,'supabase/functions/accept-admin-invitation/index.ts'))],
  ['Checkout defaults stay disabled', fs.readFileSync(path.join(root,'config.js'),'utf8').includes('checkoutEnabled: false')],
  ['Finance ledger screen is role-gated', app.includes('async function adminFinancePage') && app.includes("#/admin/finance") && app.includes('finance_admin')],
  ['Admin review moderation is wired', app.includes('tl_admin_review_review') && app.includes('review-approve') && app.includes('review-hide')],
  ['Private attachments are constrained to uploader folders', migration.includes('storage.foldername(attachment_path)') && migration.includes('storage.foldername(file_path)')],
];
if (missing.length) console.error('Missing:', missing.join(', '));
for (const [name, pass] of checks) console.log(`${pass ? 'PASS' : 'FAIL'}  ${name}`);
if (missing.length || checks.some(([, pass]) => !pass)) process.exitCode = 1;
else console.log('\nStatic upgrade checks passed. They do not execute SQL, invoke provider APIs or replace staging RLS/browser tests.');

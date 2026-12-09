import fs from 'node:fs';
import path from 'node:path';

const root = process.cwd();
const requiredFiles = [
  'index.html', 'config.js', 'app.js', 'assets/styles.css',
  'supabase/migrations/20261101_thrift_link_marketplace.sql',
  'supabase/functions/create-marketplace-checkout/index.ts',
  'supabase/functions/verify-marketplace-payment/index.ts',
  'supabase/functions/create-sponsored-checkout/index.ts',
  'supabase/functions/flutterwave-webhook/index.ts',
  'supabase/functions/auto-complete-orders/index.ts',
  'supabase/functions/expire-sponsored-campaigns/index.ts',
  'README.md', 'RELEASE_CHECKLIST.md'
];
const missing = requiredFiles.filter((f) => !fs.existsSync(path.join(root, f)));
const app = fs.readFileSync(path.join(root, 'app.js'), 'utf8');
const migration = fs.readFileSync(path.join(root, 'supabase/migrations/20261101_thrift_link_marketplace.sql'), 'utf8');
const checkoutFunction = fs.readFileSync(path.join(root, 'supabase/functions/create-marketplace-checkout/index.ts'), 'utf8');
const checks = [
  ['Product discovery', app.includes('tl_public_products')],
  ['Free Fashion Studio', app.includes('List your business — free')],
  ['Seller application', app.includes('tl_seller_applications')],
  ['Sponsored goods/business', app.includes('create-sponsored-checkout') && app.includes("campaign_type:type")],
  ['Admin verified-seller switch', app.includes('tl_admin_set_verified_seller_auto_approval')],
  ['Admin campaign moderation', app.includes('tl_admin_moderate_sponsored_campaign')],
  ['Server-side checkout', app.includes('create-marketplace-checkout')],
  ['Server-side order verification', app.includes('verify-marketplace-payment')],
  ['90/10 fixed seller allocation', migration.includes('seller_allocation_kobo') && checkoutFunction.includes("transaction_charge_type: 'flat_subaccount'")],
  ['Three-day auto completion', migration.includes("interval '3 days'") && migration.includes('tl_auto_complete_orders')],
  ['RLS enabled', migration.includes('enable row level security')],
  ['Campaign price server-side RPC', migration.includes('tl_create_sponsored_campaign')],
  ['Seller payout account admin control', migration.includes('tl_admin_set_seller_subaccount')],
];
if (missing.length) {
  console.error('Missing required files:', missing.join(', '));
  process.exitCode = 1;
}
for (const [name, pass] of checks) console.log(`${pass ? 'PASS' : 'FAIL'}  ${name}`);
if (checks.some(([, pass]) => !pass)) process.exitCode = 1;
if (!missing.length && checks.every(([, pass]) => pass)) console.log('\nSource sanity checks passed. Provider/database integration tests are still required.');

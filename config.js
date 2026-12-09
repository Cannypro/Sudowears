/* Public browser configuration only. Never put secret keys in this file. */
window.THRIFT_LINK_CONFIG = {
  // Existing Supabase project URL previously supplied by the owner.
  // Keep it only if this is the intended project for Thrift Link.
  supabaseUrl: 'https://jxolfmpbevjkgwgnnpqf.supabase.co',
  // Supabase publishable key (or legacy anon key). This is browser-safe only with RLS.
  supabasePublishableKey: 'sb_publishable_ENihH81HjYj9hiANGtqTcA_9a05wzH8',
  siteName: 'Thrift Link',
  currency: 'NGN',
  // Stay false until test checkout, splits, webhooks and fee reconciliation pass.
  checkoutEnabled: false,
  mode: 'setup'
};

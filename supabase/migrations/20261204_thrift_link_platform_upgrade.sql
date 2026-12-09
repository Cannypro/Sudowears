-- Thrift Link additive platform upgrade.
-- Apply AFTER 20261101_thrift_link_marketplace.sql.
-- This migration adds secure workflow tables; it does not implement or claim regulated escrow.

create extension if not exists pgcrypto;

-- Expand role checks through the existing tl_user_roles table only. The base role set
-- already includes super_admin, admin, finance_admin, moderator and support_admin.

create or replace function public.tl_can_manage_finance()
returns boolean language sql stable security definer set search_path=public,pg_temp as $$
  select exists (
    select 1 from public.tl_user_roles
    where user_id = auth.uid() and role in ('super_admin','admin','finance_admin')
  );
$$;

create or replace function public.tl_can_manage_support()
returns boolean language sql stable security definer set search_path=public,pg_temp as $$
  select exists (
    select 1 from public.tl_user_roles
    where user_id = auth.uid() and role in ('super_admin','admin','support_admin')
  );
$$;

create or replace function public.tl_is_super_admin()
returns boolean language sql stable security definer set search_path=public,pg_temp as $$
  select exists (
    select 1 from public.tl_user_roles
    where user_id = auth.uid() and role = 'super_admin'
  );
$$;

-- Membership plans are editable by administrators and readable by everyone while active.
create table if not exists public.tl_membership_plans (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 100),
  audience text not null check (audience in ('seller','fashion_studio')),
  description text not null default '',
  monthly_price_kobo bigint not null default 0 check (monthly_price_kobo >= 0),
  yearly_price_kobo bigint not null default 0 check (yearly_price_kobo >= 0),
  benefits jsonb not null default '[]'::jsonb check (jsonb_typeof(benefits) = 'array'),
  active boolean not null default false,
  flutterwave_monthly_plan_id bigint,
  flutterwave_yearly_plan_id bigint,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.tl_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete restrict,
  plan_id uuid not null references public.tl_membership_plans(id) on delete restrict,
  provider text not null check (provider in ('flutterwave','stripe','paystack','manual')),
  provider_subscription_id text,
  provider_customer_email text not null,
  billing_interval text not null check (billing_interval in ('monthly','yearly')),
  status text not null default 'pending' check (status in ('pending','active','past_due','cancelled','expired','incomplete')),
  current_period_start timestamptz,
  current_period_end timestamptz,
  cancel_at_period_end boolean not null default false,
  last_payment_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists tl_subscriptions_user_status_idx
  on public.tl_subscriptions(user_id,status,current_period_end desc);

-- Provider-neutral ledger. All mutations are service-side only; clients may read their own rows.
create table if not exists public.tl_unified_payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete restrict,
  purpose text not null check (purpose in ('marketplace_order','membership','sponsorship','refund','adjustment')),
  order_id uuid references public.tl_orders(id) on delete restrict,
  subscription_id uuid references public.tl_subscriptions(id) on delete restrict,
  campaign_id uuid references public.tl_sponsored_campaigns(id) on delete restrict,
  provider text not null check (provider in ('flutterwave','stripe','paystack','manual')),
  provider_reference text not null,
  provider_transaction_id text,
  currency text not null default 'NGN' check (currency = 'NGN'),
  gross_amount_kobo bigint not null check (gross_amount_kobo >= 0),
  platform_fee_kobo bigint not null default 0 check (platform_fee_kobo >= 0),
  seller_allocation_kobo bigint not null default 0 check (seller_allocation_kobo >= 0),
  provider_fee_kobo bigint check (provider_fee_kobo is null or provider_fee_kobo >= 0),
  payment_status text not null default 'pending' check (payment_status in ('pending','successful','failed','cancelled','partially_refunded','refunded','chargeback','needs_review')),
  refund_status text not null default 'none' check (refund_status in ('none','requested','processing','partial','refunded','failed')),
  environment text not null default 'test' check (environment in ('test','live')),
  metadata jsonb not null default '{}'::jsonb,
  confirmed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(provider,provider_reference)
);
create index if not exists tl_unified_payments_user_idx
  on public.tl_unified_payments(user_id,created_at desc);
create index if not exists tl_unified_payments_status_idx
  on public.tl_unified_payments(payment_status,created_at desc);

-- Custom fashion request and quote workflow.
create table if not exists public.tl_custom_design_requests (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references auth.users(id) on delete restrict,
  studio_profile_id uuid not null references public.tl_fashion_studio_profiles(id) on delete restrict,
  designer_id uuid not null references auth.users(id) on delete restrict,
  service_name text,
  title text not null check (char_length(title) between 3 and 160),
  description text not null check (char_length(description) between 10 and 5000),
  size_measurements text,
  fabric_preferences text,
  colour_preferences text,
  requested_due_date date,
  reference_paths text[] not null default '{}',
  status text not null default 'request_submitted' check (status in ('request_submitted','discussion','quote_submitted','awaiting_customer_approval','awaiting_payment','paid','in_production','ready_for_delivery','completed','disputed','cancelled','refunded')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (customer_id <> designer_id)
);
create index if not exists tl_custom_design_requests_customer_idx
  on public.tl_custom_design_requests(customer_id,created_at desc);
create index if not exists tl_custom_design_requests_designer_idx
  on public.tl_custom_design_requests(designer_id,status,created_at desc);

create table if not exists public.tl_custom_design_quotes (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.tl_custom_design_requests(id) on delete restrict,
  designer_id uuid not null references auth.users(id) on delete restrict,
  amount_kobo bigint not null check (amount_kobo > 0),
  timeline_days integer not null check (timeline_days between 1 and 365),
  details text not null check (char_length(details) between 10 and 5000),
  status text not null default 'pending' check (status in ('pending','accepted','rejected','changes_requested','superseded','expired')),
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists tl_custom_design_quotes_request_idx
  on public.tl_custom_design_quotes(request_id,created_at desc);

create table if not exists public.tl_custom_design_orders (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.tl_custom_design_requests(id) on delete restrict,
  quote_id uuid not null unique references public.tl_custom_design_quotes(id) on delete restrict,
  customer_id uuid not null references auth.users(id) on delete restrict,
  designer_id uuid not null references auth.users(id) on delete restrict,
  agreed_amount_kobo bigint not null check (agreed_amount_kobo > 0),
  agreed_timeline_days integer not null check (agreed_timeline_days between 1 and 365),
  status text not null default 'awaiting_payment' check (status in ('awaiting_payment','paid','in_production','ready_for_delivery','completed','disputed','cancelled','refunded')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (customer_id <> designer_id)
);

-- Private messaging. Conversation membership is immutable after creation.
create table if not exists public.tl_conversations (
  id uuid primary key default gen_random_uuid(),
  participant_one uuid not null references auth.users(id) on delete restrict,
  participant_two uuid not null references auth.users(id) on delete restrict,
  design_request_id uuid references public.tl_custom_design_requests(id) on delete restrict,
  design_order_id uuid references public.tl_custom_design_orders(id) on delete restrict,
  subject text not null default 'Thrift Link conversation',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (participant_one <> participant_two)
);
create unique index if not exists tl_conversations_request_unique
  on public.tl_conversations(design_request_id) where design_request_id is not null;
create unique index if not exists tl_conversations_order_unique
  on public.tl_conversations(design_order_id) where design_order_id is not null;
create index if not exists tl_conversations_participants_idx
  on public.tl_conversations(participant_one,participant_two,updated_at desc);

create table if not exists public.tl_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.tl_conversations(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete restrict,
  body text not null default '' check (char_length(body) <= 5000),
  attachment_path text,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  check (char_length(body) > 0 or attachment_path is not null)
);
create index if not exists tl_messages_conversation_idx
  on public.tl_messages(conversation_id,created_at desc);

-- Disputes and evidence records. A dispute blocks the existing auto-complete job because
-- tl_orders.status becomes dispute_open. This does not reverse a provider settlement.
create table if not exists public.tl_disputes (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.tl_orders(id) on delete restrict,
  opened_by uuid not null references auth.users(id) on delete restrict,
  reason text not null check (reason in ('item_not_received','not_as_described','damaged_item','wrong_item','seller_non_fulfilment','custom_design_disagreement','other')),
  description text not null check (char_length(description) between 10 and 5000),
  status text not null default 'open' check (status in ('open','in_review','awaiting_response','resolved','closed')),
  resolution text check (resolution is null or resolution in ('release','full_refund','partial_refund','return_and_refund','further_investigation')),
  resolution_note text,
  resolved_by uuid references auth.users(id) on delete set null,
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists tl_disputes_status_idx on public.tl_disputes(status,created_at desc);

create table if not exists public.tl_dispute_evidence (
  id uuid primary key default gen_random_uuid(),
  dispute_id uuid not null references public.tl_disputes(id) on delete cascade,
  submitted_by uuid not null references auth.users(id) on delete restrict,
  file_path text not null,
  description text,
  created_at timestamptz not null default now()
);

-- Reviews may only be submitted for a completed order by its buyer.
create table if not exists public.tl_reviews (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.tl_orders(id) on delete restrict,
  product_id uuid references public.tl_products(id) on delete set null,
  buyer_id uuid not null references auth.users(id) on delete restrict,
  seller_id uuid not null references auth.users(id) on delete restrict,
  rating integer not null check (rating between 1 and 5),
  body text not null default '' check (char_length(body) <= 2000),
  status text not null default 'pending_review' check (status in ('pending_review','approved','hidden')),
  created_at timestamptz not null default now(),
  unique(order_id,buyer_id),
  check (buyer_id <> seller_id)
);
create index if not exists tl_reviews_seller_idx on public.tl_reviews(seller_id,status,created_at desc);

create table if not exists public.tl_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  notification_type text not null,
  title text not null check (char_length(title) between 1 and 160),
  body text not null default '' check (char_length(body) <= 2000),
  target_path text,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists tl_notifications_user_idx on public.tl_notifications(user_id,created_at desc);

create table if not exists public.tl_admin_invitations (
  id uuid primary key default gen_random_uuid(),
  email text not null,
  role text not null check (role in ('admin','finance_admin','moderator','support_admin')),
  invited_by uuid not null references auth.users(id) on delete restrict,
  status text not null default 'pending' check (status in ('pending','accepted','revoked','expired')),
  expires_at timestamptz not null default now() + interval '7 days',
  accepted_by uuid references auth.users(id) on delete set null,
  accepted_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index if not exists tl_admin_invitations_pending_email_idx
  on public.tl_admin_invitations(lower(email)) where status='pending';

-- updated_at helper for newly added mutable tables.
create or replace function public.tl_touch_updated_at()
returns trigger language plpgsql set search_path=public,pg_temp as $$
begin new.updated_at := now(); return new; end; $$;

do $$
declare t text;
begin
  foreach t in array array[
    'tl_membership_plans','tl_subscriptions','tl_unified_payments',
    'tl_custom_design_requests','tl_custom_design_quotes','tl_custom_design_orders',
    'tl_conversations','tl_disputes'
  ] loop
    execute format('drop trigger if exists %I on public.%I', t || '_touch_updated_at', t);
    execute format('create trigger %I before update on public.%I for each row execute function public.tl_touch_updated_at()', t || '_touch_updated_at', t);
  end loop;
end $$;

-- Quote acceptance creates a custom order using the server as the authority.
create or replace function public.tl_customer_respond_to_design_quote(p_quote_id uuid,p_decision text)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare q public.tl_custom_design_quotes%rowtype; r public.tl_custom_design_requests%rowtype; new_order uuid;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  if p_decision not in ('accept','reject','changes_requested') then raise exception 'Invalid quote decision'; end if;
  select * into q from public.tl_custom_design_quotes where id=p_quote_id for update;
  if not found then raise exception 'Quote not found'; end if;
  select * into r from public.tl_custom_design_requests where id=q.request_id for update;
  if not found or r.customer_id<>auth.uid() then raise exception 'Not authorised'; end if;
  if q.status not in ('pending','changes_requested') then raise exception 'Quote is no longer actionable'; end if;
  if q.expires_at is not null and q.expires_at < now() then
    update public.tl_custom_design_quotes set status='expired' where id=q.id;
    raise exception 'Quote has expired';
  end if;
  if p_decision='reject' then
    update public.tl_custom_design_quotes set status='rejected' where id=q.id;
    update public.tl_custom_design_requests set status='discussion' where id=r.id;
    return null;
  elsif p_decision='changes_requested' then
    update public.tl_custom_design_quotes set status='changes_requested' where id=q.id;
    update public.tl_custom_design_requests set status='discussion' where id=r.id;
    return null;
  end if;
  update public.tl_custom_design_quotes set status='accepted' where id=q.id;
  insert into public.tl_custom_design_orders(request_id,quote_id,customer_id,designer_id,agreed_amount_kobo,agreed_timeline_days,status)
  values(r.id,q.id,r.customer_id,r.designer_id,q.amount_kobo,q.timeline_days,'awaiting_payment')
  returning id into new_order;
  update public.tl_custom_design_requests set status='awaiting_payment' where id=r.id;
  return new_order;
end; $$;
revoke all on function public.tl_customer_respond_to_design_quote(uuid,text) from public,anon;
grant execute on function public.tl_customer_respond_to_design_quote(uuid,text) to authenticated;

create or replace function public.tl_designer_submit_design_quote(
  p_request_id uuid,p_amount_kobo bigint,p_timeline_days integer,p_details text,p_expires_at timestamptz default null
) returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare r public.tl_custom_design_requests%rowtype; qid uuid;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  if p_amount_kobo<=0 or p_timeline_days not between 1 and 365 or char_length(coalesce(p_details,'')) not between 10 and 5000 then
    raise exception 'Invalid quotation details';
  end if;
  select * into r from public.tl_custom_design_requests where id=p_request_id for update;
  if not found or r.designer_id<>auth.uid() then raise exception 'Not authorised'; end if;
  if r.status not in ('request_submitted','discussion','quote_submitted') then raise exception 'Request cannot be quoted in its current state'; end if;
  update public.tl_custom_design_quotes set status='superseded' where request_id=r.id and status in ('pending','changes_requested');
  insert into public.tl_custom_design_quotes(request_id,designer_id,amount_kobo,timeline_days,details,expires_at)
  values(r.id,auth.uid(),p_amount_kobo,p_timeline_days,p_details,p_expires_at) returning id into qid;
  update public.tl_custom_design_requests set status='quote_submitted' where id=r.id;
  return qid;
end; $$;
revoke all on function public.tl_designer_submit_design_quote(uuid,bigint,integer,text,timestamptz) from public,anon;
grant execute on function public.tl_designer_submit_design_quote(uuid,bigint,integer,text,timestamptz) to authenticated;

create or replace function public.tl_get_or_create_design_conversation(p_request_id uuid)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare r public.tl_custom_design_requests%rowtype; cid uuid; p_one uuid; p_two uuid;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  select * into r from public.tl_custom_design_requests where id=p_request_id;
  if not found or auth.uid() not in (r.customer_id,r.designer_id) then raise exception 'Not authorised'; end if;
  p_one := least(r.customer_id,r.designer_id);
  p_two := greatest(r.customer_id,r.designer_id);
  insert into public.tl_conversations(participant_one,participant_two,design_request_id,subject)
  values(p_one,p_two,r.id,'Custom design: '||r.title)
  on conflict (design_request_id) where design_request_id is not null do update set updated_at=now()
  returning id into cid;
  return cid;
end; $$;
revoke all on function public.tl_get_or_create_design_conversation(uuid) from public,anon;
grant execute on function public.tl_get_or_create_design_conversation(uuid) to authenticated;

create or replace function public.tl_designer_update_design_order(p_order_id uuid,p_status text,p_note text default null)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare o public.tl_custom_design_orders%rowtype;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  if p_status not in ('in_production','ready_for_delivery') then raise exception 'Invalid designer status'; end if;
  select * into o from public.tl_custom_design_orders where id=p_order_id and designer_id=auth.uid() for update;
  if not found then raise exception 'Custom order not found'; end if;
  if p_status='in_production' and o.status<>'paid' then raise exception 'Order must be paid before production'; end if;
  if p_status='ready_for_delivery' and o.status<>'in_production' then raise exception 'Order must be in production first'; end if;
  update public.tl_custom_design_orders set status=p_status where id=o.id;
  update public.tl_custom_design_requests set status=p_status where id=o.request_id;
  insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason)
  values(auth.uid(),'custom_order_'||p_status,'custom_design_order',o.id::text,left(coalesce(p_note,''),500));
end; $$;
revoke all on function public.tl_designer_update_design_order(uuid,text,text) from public,anon;
grant execute on function public.tl_designer_update_design_order(uuid,text,text) to authenticated;

create or replace function public.tl_open_order_dispute(p_order_id uuid,p_reason text,p_description text)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare o public.tl_orders%rowtype; did uuid;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  if p_reason not in ('item_not_received','not_as_described','damaged_item','wrong_item','seller_non_fulfilment','custom_design_disagreement','other')
     or char_length(coalesce(p_description,'')) not between 10 and 5000 then raise exception 'Invalid dispute details'; end if;
  select * into o from public.tl_orders where id=p_order_id for update;
  if not found or auth.uid() not in (o.buyer_id,o.seller_id) then raise exception 'Order not found or not authorised'; end if;
  if o.payment_status not in ('successful','partially_refunded') or o.status in ('cancelled','refunded','completed') then raise exception 'Order is not eligible for a dispute'; end if;
  if exists(select 1 from public.tl_disputes where order_id=o.id and status not in ('resolved','closed')) then raise exception 'An open dispute already exists'; end if;
  insert into public.tl_disputes(order_id,opened_by,reason,description) values(o.id,auth.uid(),p_reason,p_description) returning id into did;
  update public.tl_orders set status='dispute_open',updated_at=now() where id=o.id;
  insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason)
  values(auth.uid(),'order_dispute_opened','order',o.id::text,p_reason);
  return did;
end; $$;
revoke all on function public.tl_open_order_dispute(uuid,text,text) from public,anon;
grant execute on function public.tl_open_order_dispute(uuid,text,text) to authenticated;

create or replace function public.tl_admin_resolve_dispute(p_dispute_id uuid,p_resolution text,p_note text)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare d public.tl_disputes%rowtype;
begin
  if not public.tl_can_manage_support() then raise exception 'Forbidden'; end if;
  if p_resolution not in ('close_no_refund','full_refund','partial_refund','return_and_refund','further_investigation') then raise exception 'Invalid resolution'; end if;
  select * into d from public.tl_disputes where id=p_dispute_id for update;
  if not found or d.status in ('resolved','closed') then raise exception 'Dispute not found or already closed'; end if;
  update public.tl_disputes set status=case when p_resolution='further_investigation' then 'in_review' else 'resolved' end,
    resolution=p_resolution,resolution_note=left(coalesce(p_note,''),2000),resolved_by=auth.uid(),resolved_at=case when p_resolution='further_investigation' then null else now() end
  where id=d.id;
  if p_resolution='close_no_refund' then
    update public.tl_orders set status='delivered_or_received',completion_due_at=now()+interval '3 days',updated_at=now() where id=d.order_id and status='dispute_open';
  elsif p_resolution in ('full_refund','partial_refund','return_and_refund') then
    update public.tl_orders set status='refund_pending',updated_at=now() where id=d.order_id and status='dispute_open';
  end if;
  insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason,details)
  values(auth.uid(),'dispute_resolved','dispute',d.id::text,p_resolution,jsonb_build_object('resolution_note',left(coalesce(p_note,''),2000)));
end; $$;
revoke all on function public.tl_admin_resolve_dispute(uuid,text,text) from public,anon;
grant execute on function public.tl_admin_resolve_dispute(uuid,text,text) to authenticated;

create or replace function public.tl_admin_review_review(p_review_id uuid,p_status text,p_reason text default null)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if not public.tl_can_moderate() then raise exception 'Forbidden'; end if;
  if p_status not in ('approved','hidden') then raise exception 'Invalid review status'; end if;
  update public.tl_reviews set status=p_status where id=p_review_id and status='pending_review';
  if not found then raise exception 'Review not found or already reviewed'; end if;
  insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason)
  values(auth.uid(),'review_'||p_status,'review',p_review_id::text,left(coalesce(p_reason,''),500));
end; $$;
revoke all on function public.tl_admin_review_review(uuid,text,text) from public,anon;
grant execute on function public.tl_admin_review_review(uuid,text,text) to authenticated;

-- Create review from an eligible completed purchase; seller_id is derived from the order.
create or replace function public.tl_submit_order_review(p_order_id uuid,p_product_id uuid,p_rating integer,p_body text)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare o public.tl_orders%rowtype; rid uuid;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  if p_rating not between 1 and 5 or char_length(coalesce(p_body,''))>2000 then raise exception 'Invalid review'; end if;
  select * into o from public.tl_orders where id=p_order_id and buyer_id=auth.uid() for update;
  if not found or o.status<>'completed' or o.payment_status not in ('successful','partially_refunded') then raise exception 'Only completed purchases can be reviewed'; end if;
  if p_product_id is not null and not exists(select 1 from public.tl_order_items where order_id=o.id and product_id=p_product_id) then raise exception 'Product is not part of this order'; end if;
  insert into public.tl_reviews(order_id,product_id,buyer_id,seller_id,rating,body,status)
  values(o.id,p_product_id,o.buyer_id,o.seller_id,p_rating,left(coalesce(p_body,''),2000),'pending_review') returning id into rid;
  return rid;
exception when unique_violation then raise exception 'You have already reviewed this order';
end; $$;
revoke all on function public.tl_submit_order_review(uuid,uuid,integer,text) from public,anon;
grant execute on function public.tl_submit_order_review(uuid,uuid,integer,text) to authenticated;

-- Role invitation rows are visible only to full administrators. Role grants occur via Edge Function.

-- A message participant may mark a message as read, but cannot edit its content or sender.
create or replace function public.tl_guard_message_update()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if auth.uid() is null or auth.uid() not in (
    select c.participant_one from public.tl_conversations c where c.id=old.conversation_id
    union all
    select c.participant_two from public.tl_conversations c where c.id=old.conversation_id
  ) then raise exception 'Forbidden'; end if;
  if new.id<>old.id or new.conversation_id<>old.conversation_id or new.sender_id<>old.sender_id
     or new.body<>old.body or new.attachment_path is distinct from old.attachment_path
     or new.created_at<>old.created_at then raise exception 'Message content is immutable'; end if;
  if new.read_at is null then raise exception 'Read marker cannot be cleared'; end if;
  return new;
end; $$;
drop trigger if exists tl_messages_guard_update on public.tl_messages;
create trigger tl_messages_guard_update before update on public.tl_messages
for each row execute function public.tl_guard_message_update();

create or replace function public.tl_guard_notification_update()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if auth.uid() is null or new.user_id<>auth.uid() or new.id<>old.id
     or new.notification_type<>old.notification_type or new.title<>old.title
     or new.body<>old.body or new.target_path is distinct from old.target_path
     or new.created_at<>old.created_at then raise exception 'Only the read marker may be updated'; end if;
  if new.read_at is null then raise exception 'Read marker cannot be cleared'; end if;
  return new;
end; $$;
drop trigger if exists tl_notifications_guard_update on public.tl_notifications;
create trigger tl_notifications_guard_update before update on public.tl_notifications
for each row execute function public.tl_guard_notification_update();

-- RLS for all newly exposed business tables.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'tl_membership_plans','tl_subscriptions','tl_unified_payments','tl_custom_design_requests',
    'tl_custom_design_quotes','tl_custom_design_orders','tl_conversations','tl_messages',
    'tl_disputes','tl_dispute_evidence','tl_reviews','tl_notifications','tl_admin_invitations'
  ] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  END LOOP;
END $$;

-- Explicit grants: RLS remains the row-level boundary.
grant select on public.tl_membership_plans to anon,authenticated;
grant insert,update,delete on public.tl_membership_plans to authenticated;
grant select on public.tl_subscriptions,public.tl_unified_payments to authenticated;
grant select,insert on public.tl_custom_design_requests to authenticated;
grant select on public.tl_custom_design_quotes to authenticated;
grant select on public.tl_custom_design_orders to authenticated;
grant select,insert on public.tl_conversations,public.tl_messages to authenticated;
grant update on public.tl_messages to authenticated;
grant select on public.tl_disputes to authenticated;
grant select,insert on public.tl_dispute_evidence to authenticated;
grant select on public.tl_reviews to anon,authenticated;
grant select,update on public.tl_notifications to authenticated;
grant select on public.tl_admin_invitations to authenticated;

create policy tl_membership_plans_active_read on public.tl_membership_plans
  for select to anon,authenticated using(active=true or public.tl_is_admin());
create policy tl_membership_plans_admin_write on public.tl_membership_plans
  for all to authenticated using(public.tl_is_admin()) with check(public.tl_is_admin());
create policy tl_subscriptions_owner_read on public.tl_subscriptions
  for select to authenticated using(user_id=auth.uid() or public.tl_can_manage_finance());
create policy tl_unified_payments_owner_read on public.tl_unified_payments
  for select to authenticated using(user_id=auth.uid() or public.tl_can_manage_finance());
create policy tl_custom_requests_participant_read on public.tl_custom_design_requests
  for select to authenticated using(customer_id=auth.uid() or designer_id=auth.uid() or public.tl_is_admin());
create policy tl_custom_requests_customer_insert on public.tl_custom_design_requests
  for insert to authenticated with check(
    customer_id=auth.uid() and status='request_submitted' and exists(
      select 1 from public.tl_fashion_studio_profiles p
      where p.id=studio_profile_id and p.owner_id=designer_id and p.status='approved'
    )
    and coalesce(array_length(reference_paths,1),0)<=5
    and not exists(select 1 from unnest(reference_paths) as ref(path) where (storage.foldername(ref.path))[1]<>auth.uid()::text)
  );
create policy tl_custom_quotes_participant_read on public.tl_custom_design_quotes
  for select to authenticated using(
    designer_id=auth.uid() or exists(select 1 from public.tl_custom_design_requests r where r.id=request_id and r.customer_id=auth.uid()) or public.tl_is_admin()
  );
create policy tl_custom_orders_participant_read on public.tl_custom_design_orders
  for select to authenticated using(customer_id=auth.uid() or designer_id=auth.uid() or public.tl_is_admin());
create policy tl_conversations_participant_read on public.tl_conversations
  for select to authenticated using(auth.uid() in (participant_one,participant_two) or public.tl_is_admin());
create policy tl_conversations_customer_insert on public.tl_conversations
  for insert to authenticated with check(
    design_request_id is not null and auth.uid() in (participant_one,participant_two) and participant_one<participant_two
    and exists(
      select 1 from public.tl_custom_design_requests r
      where r.id=design_request_id and auth.uid() in (r.customer_id,r.designer_id)
        and participant_one=least(r.customer_id,r.designer_id) and participant_two=greatest(r.customer_id,r.designer_id)
    )
  );
create policy tl_messages_participant_read on public.tl_messages
  for select to authenticated using(exists(
    select 1 from public.tl_conversations c where c.id=conversation_id and auth.uid() in (c.participant_one,c.participant_two)
  ));
create policy tl_messages_sender_insert on public.tl_messages
  for insert to authenticated with check(sender_id=auth.uid() and exists(
    select 1 from public.tl_conversations c where c.id=conversation_id and auth.uid() in (c.participant_one,c.participant_two)
  ) and (attachment_path is null or (storage.foldername(attachment_path))[1]=auth.uid()::text));
create policy tl_messages_participant_update_read on public.tl_messages
  for update to authenticated using(exists(
    select 1 from public.tl_conversations c where c.id=conversation_id and auth.uid() in (c.participant_one,c.participant_two)
  )) with check(exists(
    select 1 from public.tl_conversations c where c.id=conversation_id and auth.uid() in (c.participant_one,c.participant_two)
  ));
create policy tl_disputes_participant_read on public.tl_disputes
  for select to authenticated using(exists(
    select 1 from public.tl_orders o where o.id=order_id and auth.uid() in (o.buyer_id,o.seller_id)
  ) or public.tl_can_manage_support());
create policy tl_dispute_evidence_participant_read on public.tl_dispute_evidence
  for select to authenticated using(exists(
    select 1 from public.tl_disputes d join public.tl_orders o on o.id=d.order_id
    where d.id=dispute_id and auth.uid() in (o.buyer_id,o.seller_id)
  ) or public.tl_can_manage_support());
create policy tl_dispute_evidence_participant_insert on public.tl_dispute_evidence
  for insert to authenticated with check(submitted_by=auth.uid() and exists(
    select 1 from public.tl_disputes d join public.tl_orders o on o.id=d.order_id
    where d.id=dispute_id and auth.uid() in (o.buyer_id,o.seller_id)
  ) and (storage.foldername(file_path))[1]=auth.uid()::text);
create policy tl_reviews_public_approved_read on public.tl_reviews
  for select to anon,authenticated using(status='approved' or buyer_id=auth.uid() or public.tl_is_admin());
create policy tl_notifications_owner_read on public.tl_notifications
  for select to authenticated using(user_id=auth.uid());
create policy tl_notifications_owner_mark_read on public.tl_notifications
  for update to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy tl_admin_invitations_admin_read on public.tl_admin_invitations
  for select to authenticated using(public.tl_is_admin());

-- Private uploads for custom reference images and dispute evidence.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('tl-private-files','tl-private-files',false,10485760,array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict(id) do update set public=false,file_size_limit=10485760,allowed_mime_types=array['image/jpeg','image/png','image/webp','application/pdf'];
create policy tl_private_files_owner_insert on storage.objects
  for insert to authenticated with check(bucket_id='tl-private-files' and (storage.foldername(name))[1]=auth.uid()::text);
create policy tl_private_files_owner_read on storage.objects
  for select to authenticated using(bucket_id='tl-private-files' and (storage.foldername(name))[1]=auth.uid()::text);
create policy tl_private_files_participant_read on storage.objects
  for select to authenticated using(
    bucket_id='tl-private-files' and (
      exists(select 1 from public.tl_custom_design_requests r where auth.uid() in (r.customer_id,r.designer_id) and name=any(r.reference_paths))
      or exists(select 1 from public.tl_messages m join public.tl_conversations c on c.id=m.conversation_id where auth.uid() in (c.participant_one,c.participant_two) and m.attachment_path=name)
      or exists(select 1 from public.tl_dispute_evidence e join public.tl_disputes d on d.id=e.dispute_id join public.tl_orders o on o.id=d.order_id where auth.uid() in (o.buyer_id,o.seller_id) and e.file_path=name)
    )
  );
create policy tl_private_files_owner_delete on storage.objects
  for delete to authenticated using(bucket_id='tl-private-files' and (storage.foldername(name))[1]=auth.uid()::text);

-- No public role grant, direct payment mutation or client-side escrow mutation is provided.

-- Follow-up integrity refinements for the initial rollout.
-- A completed order may still be disputed after delivery; this does not imply provider funds are held.
alter table public.tl_disputes drop constraint if exists tl_disputes_resolution_check;
alter table public.tl_disputes add constraint tl_disputes_resolution_check
  check (resolution is null or resolution in ('close_no_refund','full_refund','partial_refund','return_and_refund','further_investigation'));

-- Allow support staff to inspect the order metadata needed to handle disputes.
drop policy if exists tl_orders_support_read on public.tl_orders;
create policy tl_orders_support_read on public.tl_orders
  for select to authenticated using(public.tl_can_manage_support());

-- Support staff must be able to inspect uploaded dispute evidence through the private bucket.
drop policy if exists tl_private_files_participant_read on storage.objects;
create policy tl_private_files_participant_read on storage.objects
  for select to authenticated using(
    bucket_id='tl-private-files' and (
      exists(select 1 from public.tl_custom_design_requests r where auth.uid() in (r.customer_id,r.designer_id) and name=any(r.reference_paths))
      or exists(select 1 from public.tl_messages m join public.tl_conversations c on c.id=m.conversation_id where auth.uid() in (c.participant_one,c.participant_two) and m.attachment_path=name)
      or exists(select 1 from public.tl_dispute_evidence e join public.tl_disputes d on d.id=e.dispute_id join public.tl_orders o on o.id=d.order_id where auth.uid() in (o.buyer_id,o.seller_id) and e.file_path=name)
      or (public.tl_can_manage_support() and exists(select 1 from public.tl_dispute_evidence e where e.file_path=name))
    )
  );

-- The expiry write and an exception cannot be committed in one transaction. Treat expired
-- quotes as non-actionable without attempting a write that would be rolled back.
create or replace function public.tl_customer_respond_to_design_quote(p_quote_id uuid,p_decision text)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare q public.tl_custom_design_quotes%rowtype; r public.tl_custom_design_requests%rowtype; new_order uuid;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  if p_decision not in ('accept','reject','changes_requested') then raise exception 'Invalid quote decision'; end if;
  select * into q from public.tl_custom_design_quotes where id=p_quote_id for update;
  if not found then raise exception 'Quote not found'; end if;
  select * into r from public.tl_custom_design_requests where id=q.request_id for update;
  if not found or r.customer_id<>auth.uid() then raise exception 'Not authorised'; end if;
  if q.status not in ('pending','changes_requested') then raise exception 'Quote is no longer actionable'; end if;
  if q.expires_at is not null and q.expires_at < now() then raise exception 'Quote has expired'; end if;
  if p_decision='reject' then
    update public.tl_custom_design_quotes set status='rejected' where id=q.id;
    update public.tl_custom_design_requests set status='discussion' where id=r.id;
    return null;
  elsif p_decision='changes_requested' then
    update public.tl_custom_design_quotes set status='changes_requested' where id=q.id;
    update public.tl_custom_design_requests set status='discussion' where id=r.id;
    return null;
  end if;
  update public.tl_custom_design_quotes set status='accepted' where id=q.id;
  insert into public.tl_custom_design_orders(request_id,quote_id,customer_id,designer_id,agreed_amount_kobo,agreed_timeline_days,status)
  values(r.id,q.id,r.customer_id,r.designer_id,q.amount_kobo,q.timeline_days,'awaiting_payment')
  returning id into new_order;
  update public.tl_custom_design_requests set status='awaiting_payment' where id=r.id;
  return new_order;
end; $$;
revoke all on function public.tl_customer_respond_to_design_quote(uuid,text) from public,anon;
grant execute on function public.tl_customer_respond_to_design_quote(uuid,text) to authenticated;

-- Completing a custom order requires explicit customer confirmation after the designer marks it ready.
create or replace function public.tl_customer_confirm_design_order(p_order_id uuid)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare o public.tl_custom_design_orders%rowtype;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  select * into o from public.tl_custom_design_orders where id=p_order_id and customer_id=auth.uid() for update;
  if not found then raise exception 'Custom order not found'; end if;
  if o.status<>'ready_for_delivery' then raise exception 'Designer must mark the order ready before completion'; end if;
  update public.tl_custom_design_orders set status='completed' where id=o.id;
  update public.tl_custom_design_requests set status='completed' where id=o.request_id;
  insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason)
  values(auth.uid(),'custom_order_completed','custom_design_order',o.id::text,'Customer confirmed completion');
end; $$;
revoke all on function public.tl_customer_confirm_design_order(uuid) from public,anon;
grant execute on function public.tl_customer_confirm_design_order(uuid) to authenticated;

-- Approved Fashion Studio owners receive the designer role, which is scoped to this marketplace app.
create or replace function public.tl_admin_moderate_studio_application(p_application_id uuid,p_status text,p_reason text default null)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare a public.tl_fashion_studio_applications%rowtype;
begin
 if not public.tl_is_admin() then raise exception 'Forbidden'; end if;
 if p_status not in ('approved','rejected') then raise exception 'Invalid status'; end if;
 select * into a from public.tl_fashion_studio_applications where id=p_application_id for update;
 if not found then raise exception 'Application not found'; end if;
 update public.tl_fashion_studio_applications set status=p_status,review_note=p_reason,reviewed_by=auth.uid(),reviewed_at=now() where id=p_application_id;
 if p_status='approved' then
  insert into public.tl_user_roles(user_id,role,granted_by) values(a.user_id,'designer',auth.uid()) on conflict do nothing;
  insert into public.tl_fashion_studio_profiles(owner_id,business_name,category,city,state,email,phone,description,website_url,status)
  values(a.user_id,a.business_name,a.category,a.city,a.state,a.email,a.phone,a.description,a.website_url,'approved')
  on conflict(owner_id) do update set business_name=excluded.business_name,category=excluded.category,city=excluded.city,state=excluded.state,email=excluded.email,phone=excluded.phone,description=excluded.description,website_url=excluded.website_url,status='approved';
 end if;
 insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason)
 values(auth.uid(),'studio_application_'||p_status,'studio_application',p_application_id::text,p_reason);
end; $$;
revoke all on function public.tl_admin_moderate_studio_application(uuid,text,text) from public,anon;
grant execute on function public.tl_admin_moderate_studio_application(uuid,text,text) to authenticated;

-- Allow disputes to be opened for delivered/completed orders too, subject to support review.
create or replace function public.tl_open_order_dispute(p_order_id uuid,p_reason text,p_description text)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare o public.tl_orders%rowtype; did uuid;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  if p_reason not in ('item_not_received','not_as_described','damaged_item','wrong_item','seller_non_fulfilment','custom_design_disagreement','other')
     or char_length(coalesce(p_description,'')) not between 10 and 5000 then raise exception 'Invalid dispute details'; end if;
  select * into o from public.tl_orders where id=p_order_id for update;
  if not found or auth.uid() not in (o.buyer_id,o.seller_id) then raise exception 'Order not found or not authorised'; end if;
  if o.payment_status not in ('successful','partially_refunded') or o.status in ('cancelled','refunded') then raise exception 'Order is not eligible for a dispute'; end if;
  if exists(select 1 from public.tl_disputes where order_id=o.id and status not in ('resolved','closed')) then raise exception 'An open dispute already exists'; end if;
  insert into public.tl_disputes(order_id,opened_by,reason,description) values(o.id,auth.uid(),p_reason,p_description) returning id into did;
  update public.tl_orders set status='dispute_open',updated_at=now() where id=o.id;
  insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason)
  values(auth.uid(),'order_dispute_opened','order',o.id::text,p_reason);
  return did;
end; $$;
revoke all on function public.tl_open_order_dispute(uuid,text,text) from public,anon;
grant execute on function public.tl_open_order_dispute(uuid,text,text) to authenticated;

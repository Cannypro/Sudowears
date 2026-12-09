-- Thrift Link marketplace schema. New tl_* names avoid collisions with older demo tables.
-- Review and apply to staging first. Never run unreviewed SQL on production.
create extension if not exists pgcrypto;

create table if not exists public.tl_profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 full_name text not null default '', phone text, city text, state text,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.tl_user_roles (
 user_id uuid not null references auth.users(id) on delete cascade,
 role text not null check(role in ('buyer','seller','designer','moderator','support_admin','finance_admin','admin','super_admin')),
 granted_at timestamptz not null default now(), granted_by uuid references auth.users(id) on delete set null,
 primary key(user_id,role)
);
create table if not exists public.tl_policy_acceptances (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 policy_type text not null check(policy_type in ('terms','privacy','seller_terms','fashion_studio_terms')),
 version text not null, accepted_at timestamptz not null default now(), unique(user_id,policy_type,version)
);
create table if not exists public.tl_seller_applications (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 legal_name text not null, store_name text not null, phone text not null, seller_type text not null,
 city text not null, state text not null, description text not null,
 status text not null default 'pending_review' check(status in ('pending_review','approved','rejected','suspended','changes_requested')),
 review_note text, reviewed_by uuid references auth.users(id) on delete set null, reviewed_at timestamptz,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index if not exists tl_seller_applications_status_idx on public.tl_seller_applications(status,created_at desc);
create table if not exists public.tl_seller_profiles (
 user_id uuid primary key references auth.users(id) on delete cascade, store_name text not null, slug text not null unique,
 description text, city text, state text, status text not null default 'approved' check(status in ('approved','suspended','closed')),
 verified_status boolean not null default false, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.tl_seller_payment_accounts (
 seller_id uuid primary key references auth.users(id) on delete cascade, provider text not null default 'flutterwave',
 subaccount_id text, onboarding_status text not null default 'not_started' check(onboarding_status in ('not_started','pending','ready','failed','disabled')),
 updated_at timestamptz not null default now()
);
create table if not exists public.tl_products (
 id uuid primary key default gen_random_uuid(), seller_id uuid not null references auth.users(id) on delete restrict,
 title text not null check(char_length(title) between 3 and 180), description text not null check(char_length(description) between 10 and 5000),
 category text not null, condition text not null check(condition in ('thrift','new','tailored')),
 price_kobo bigint not null check(price_kobo>0), currency text not null default 'NGN' check(currency='NGN'),
 stock_quantity integer not null default 1 check(stock_quantity>=0), image_url text, city text, state text,
 is_available boolean not null default true, is_sponsored boolean not null default false,
 status text not null default 'pending_review' check(status in ('draft','pending_review','approved','rejected','hidden','sold_out','archived')),
 moderation_note text, approved_by uuid references auth.users(id) on delete set null, approved_at timestamptz,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index if not exists tl_products_public_idx on public.tl_products(status,is_available,created_at desc);
create index if not exists tl_products_seller_idx on public.tl_products(seller_id,created_at desc);
create index if not exists tl_products_category_idx on public.tl_products(category,status);
create table if not exists public.tl_saved_products (
 user_id uuid not null references auth.users(id) on delete cascade, product_id uuid not null references public.tl_products(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(user_id,product_id)
);
create table if not exists public.tl_fashion_studio_applications (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 business_name text not null, category text not null, city text not null, state text not null, email text, phone text,
 description text not null, website_url text, status text not null default 'pending_review' check(status in ('pending_review','approved','rejected','suspended','changes_requested')),
 review_note text, reviewed_by uuid references auth.users(id) on delete set null, reviewed_at timestamptz,
 created_at timestamptz not null default now()
);
create index if not exists tl_studio_applications_status_idx on public.tl_fashion_studio_applications(status,created_at desc);
create table if not exists public.tl_fashion_studio_profiles (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null unique references auth.users(id) on delete cascade,
 business_name text not null, category text not null, city text not null, state text not null, email text, phone text,
 description text not null, website_url text, status text not null default 'approved' check(status in ('approved','suspended','hidden')),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.tl_orders (
 id uuid primary key default gen_random_uuid(), buyer_id uuid not null references auth.users(id) on delete restrict,
 seller_id uuid not null references auth.users(id) on delete restrict, seller_name text not null,
 currency text not null default 'NGN' check(currency='NGN'), subtotal_kobo bigint not null check(subtotal_kobo>0), total_kobo bigint not null check(total_kobo>0),
 commission_rate numeric(5,4) not null default 0.10 check(commission_rate between 0 and 1), commission_kobo bigint not null check(commission_kobo>=0),
 seller_allocation_kobo bigint not null check(seller_allocation_kobo>=0),
 status text not null default 'awaiting_payment' check(status in ('awaiting_payment','paid','seller_notified','preparing','delivery_arranged','delivered_or_received','completed','cancelled','dispute_open','refund_pending','partially_refunded','refunded')),
 payment_status text not null default 'pending' check(payment_status in ('pending','successful','failed','cancelled','partially_refunded','refunded','chargeback')),
 provider_transaction_id text, tx_ref text unique, payment_environment text not null default 'test' check(payment_environment in ('test','live')),
 completion_due_at timestamptz, completed_at timestamptz, buyer_delivery_note text,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index if not exists tl_orders_buyer_idx on public.tl_orders(buyer_id,created_at desc);
create index if not exists tl_orders_seller_idx on public.tl_orders(seller_id,created_at desc);
create index if not exists tl_orders_completion_idx on public.tl_orders(status,completion_due_at);
create table if not exists public.tl_order_items (
 id uuid primary key default gen_random_uuid(), order_id uuid not null references public.tl_orders(id) on delete restrict,
 product_id uuid references public.tl_products(id) on delete set null, seller_id uuid not null references auth.users(id) on delete restrict,
 product_title_snapshot text not null, quantity integer not null check(quantity>0), unit_price_kobo bigint not null check(unit_price_kobo>0),
 line_total_kobo bigint not null check(line_total_kobo>0), created_at timestamptz not null default now()
);
create table if not exists public.tl_payment_attempts (
 id uuid primary key default gen_random_uuid(), order_id uuid not null references public.tl_orders(id) on delete restrict,
 buyer_id uuid not null references auth.users(id) on delete restrict, tx_ref text not null unique, provider_transaction_id text,
 amount_kobo bigint not null, currency text not null default 'NGN',
 status text not null default 'initiated' check(status in ('initiated','pending','successful','failed','cancelled','needs_reconciliation')),
 provider_fee_kobo bigint, raw_status text, verified_at timestamptz, created_at timestamptz not null default now()
);
create table if not exists public.tl_sponsorship_settings (
 id integer primary key default 1 check(id=1), goods_price_kobo bigint not null default 0 check(goods_price_kobo>=0),
 business_price_kobo bigint not null default 0 check(business_price_kobo>=0), campaign_days integer not null default 7 check(campaign_days between 1 and 90),
 updated_at timestamptz not null default now()
);
insert into public.tl_sponsorship_settings(id) values(1) on conflict(id) do nothing;
create table if not exists public.tl_platform_settings (
 key text primary key, value jsonb not null default 'null'::jsonb, updated_by uuid references auth.users(id) on delete set null,
 updated_at timestamptz not null default now()
);
insert into public.tl_platform_settings(key,value) values('verified_seller_auto_approval','false'::jsonb) on conflict(key) do nothing;
create table if not exists public.tl_sponsored_campaigns (
 id uuid primary key default gen_random_uuid(), owner_id uuid not null references auth.users(id) on delete restrict,
 campaign_type text not null check(campaign_type in ('goods','business')), product_id uuid references public.tl_products(id) on delete restrict,
 studio_profile_id uuid references public.tl_fashion_studio_profiles(id) on delete restrict, price_kobo bigint not null check(price_kobo>=0),
 duration_days integer not null check(duration_days between 1 and 90),
 status text not null default 'pending_payment' check(status in ('pending_payment','paid_pending_review','approved_scheduled','active','paused','rejected','completed','expired','cancelled','refunded')),
 payment_ref text, starts_at timestamptz, ends_at timestamptz, created_at timestamptz not null default now()
);
create table if not exists public.tl_support_tickets (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 topic text not null, message text not null check(char_length(message) between 10 and 5000),
 status text not null default 'open' check(status in ('open','in_review','resolved','closed')), created_at timestamptz not null default now()
);
create table if not exists public.tl_admin_audit_logs (
 id uuid primary key default gen_random_uuid(), actor_id uuid references auth.users(id) on delete set null,
 action text not null, target_type text not null, target_id text, reason text, details jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now()
);

create or replace function public.tl_has_role(p_role text) returns boolean language sql stable security definer set search_path=public,pg_temp as $$
 select exists(select 1 from public.tl_user_roles r where r.user_id=auth.uid() and r.role=p_role);
$$;
create or replace function public.tl_is_admin() returns boolean language sql stable security definer set search_path=public,pg_temp as $$
 select exists(select 1 from public.tl_user_roles r where r.user_id=auth.uid() and r.role in ('admin','super_admin'));
$$;
create or replace function public.tl_can_moderate() returns boolean language sql stable security definer set search_path=public,pg_temp as $$
 select exists(select 1 from public.tl_user_roles r where r.user_id=auth.uid() and r.role in ('admin','super_admin','moderator'));
$$;
create or replace function public.tl_is_verified_seller(p_user_id uuid) returns boolean language sql stable security definer set search_path=public,pg_temp as $$
 select exists(select 1 from public.tl_seller_profiles s where s.user_id=p_user_id and s.status='approved' and s.verified_status=true)
 and exists(select 1 from public.tl_user_roles r where r.user_id=p_user_id and r.role='seller');
$$;

create or replace function public.tl_on_auth_user_created() returns trigger language plpgsql security definer set search_path=public,auth,pg_temp as $$
declare terms_v text; privacy_v text;
begin
 -- Ignore accounts created by the older demo or other applications sharing this Supabase project.
 if coalesce(new.raw_user_meta_data->>'tl_app','')<>'thrift_link' then return new; end if;
 terms_v:=new.raw_user_meta_data->>'terms_version'; privacy_v:=new.raw_user_meta_data->>'privacy_version';
 if coalesce(terms_v,'')='' or coalesce(privacy_v,'')='' then raise exception 'Current Terms and Privacy acceptance is required'; end if;
 insert into public.tl_profiles(id,full_name) values(new.id,coalesce(new.raw_user_meta_data->>'full_name','')) on conflict(id) do nothing;
 insert into public.tl_user_roles(user_id,role) values(new.id,'buyer') on conflict do nothing;
 insert into public.tl_policy_acceptances(user_id,policy_type,version) values(new.id,'terms',terms_v),(new.id,'privacy',privacy_v) on conflict do nothing;
 return new;
end; $$;
drop trigger if exists tl_auth_user_created on auth.users;
create trigger tl_auth_user_created after insert on auth.users for each row execute function public.tl_on_auth_user_created();

create or replace function public.tl_product_insert_moderation() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare enabled boolean;
begin
 select coalesce((value #>> '{}')::boolean,false) into enabled from public.tl_platform_settings where key='verified_seller_auto_approval';
 if enabled and public.tl_is_verified_seller(new.seller_id) then new.status:='approved'; new.approved_at:=now(); else new.status:='pending_review'; end if;
 return new;
end; $$;
drop trigger if exists tl_products_before_insert_moderation on public.tl_products;
create trigger tl_products_before_insert_moderation before insert on public.tl_products for each row execute function public.tl_product_insert_moderation();

-- RLS on all exposed tables
alter table public.tl_profiles enable row level security;
alter table public.tl_user_roles enable row level security;
alter table public.tl_policy_acceptances enable row level security;
alter table public.tl_seller_applications enable row level security;
alter table public.tl_seller_profiles enable row level security;
alter table public.tl_seller_payment_accounts enable row level security;
alter table public.tl_products enable row level security;
alter table public.tl_saved_products enable row level security;
alter table public.tl_fashion_studio_applications enable row level security;
alter table public.tl_fashion_studio_profiles enable row level security;
alter table public.tl_orders enable row level security;
alter table public.tl_order_items enable row level security;
alter table public.tl_payment_attempts enable row level security;
alter table public.tl_sponsorship_settings enable row level security;
alter table public.tl_platform_settings enable row level security;
alter table public.tl_sponsored_campaigns enable row level security;
alter table public.tl_support_tickets enable row level security;
alter table public.tl_admin_audit_logs enable row level security;

create policy tl_profiles_self_read on public.tl_profiles for select to authenticated using(id=auth.uid() or public.tl_is_admin());
create policy tl_profiles_self_update on public.tl_profiles for update to authenticated using(id=auth.uid()) with check(id=auth.uid());
create policy tl_roles_self_read on public.tl_user_roles for select to authenticated using(user_id=auth.uid() or public.tl_is_admin());
create policy tl_policy_self_read on public.tl_policy_acceptances for select to authenticated using(user_id=auth.uid() or public.tl_is_admin());
create policy tl_seller_app_own_read on public.tl_seller_applications for select to authenticated using(user_id=auth.uid() or public.tl_is_admin());
create policy tl_seller_app_own_insert on public.tl_seller_applications for insert to authenticated with check(user_id=auth.uid() and status='pending_review' and reviewed_by is null);
create policy tl_seller_app_admin_update on public.tl_seller_applications for update to authenticated using(public.tl_is_admin()) with check(public.tl_is_admin());
create policy tl_seller_public_read on public.tl_seller_profiles for select to anon,authenticated using(status='approved');
create policy tl_seller_owner_read on public.tl_seller_profiles for select to authenticated using(user_id=auth.uid() or public.tl_is_admin());
-- No browser policies for tl_seller_payment_accounts or tl_payment_attempts: service role only.
create policy tl_products_public_read on public.tl_products for select to anon,authenticated using(status='approved' and is_available=true and stock_quantity>0);
create policy tl_products_seller_read on public.tl_products for select to authenticated using(seller_id=auth.uid() or public.tl_is_admin());
create policy tl_products_seller_insert on public.tl_products for insert to authenticated with check(seller_id=auth.uid() and public.tl_has_role('seller'));
create policy tl_products_seller_update on public.tl_products for update to authenticated using(seller_id=auth.uid() and public.tl_has_role('seller')) with check(seller_id=auth.uid() and public.tl_has_role('seller') and status in ('draft','pending_review','approved'));
create policy tl_products_admin_update on public.tl_products for update to authenticated using(public.tl_can_moderate()) with check(public.tl_can_moderate());
create policy tl_saved_own_read on public.tl_saved_products for select to authenticated using(user_id=auth.uid());
create policy tl_saved_own_insert on public.tl_saved_products for insert to authenticated with check(user_id=auth.uid());
create policy tl_saved_own_delete on public.tl_saved_products for delete to authenticated using(user_id=auth.uid());
create policy tl_studio_application_own_read on public.tl_fashion_studio_applications for select to authenticated using(user_id=auth.uid() or public.tl_is_admin());
create policy tl_studio_application_own_insert on public.tl_fashion_studio_applications for insert to authenticated with check(user_id=auth.uid() and status='pending_review' and reviewed_by is null);
create policy tl_studio_application_admin_update on public.tl_fashion_studio_applications for update to authenticated using(public.tl_is_admin()) with check(public.tl_is_admin());
create policy tl_studio_public_read on public.tl_fashion_studio_profiles for select to anon,authenticated using(status='approved');
create policy tl_studio_owner_read on public.tl_fashion_studio_profiles for select to authenticated using(owner_id=auth.uid() or public.tl_is_admin());
create policy tl_orders_participant_read on public.tl_orders for select to authenticated using(buyer_id=auth.uid() or seller_id=auth.uid() or public.tl_is_admin());
create policy tl_order_items_participant_read on public.tl_order_items for select to authenticated using(exists(select 1 from public.tl_orders o where o.id=order_id and (o.buyer_id=auth.uid() or o.seller_id=auth.uid() or public.tl_is_admin())));
create policy tl_sponsorship_settings_read on public.tl_sponsorship_settings for select to anon,authenticated using(true);
create policy tl_sponsored_campaigns_owner_read on public.tl_sponsored_campaigns for select to authenticated using(owner_id=auth.uid() or public.tl_is_admin());
create policy tl_sponsored_campaigns_owner_insert on public.tl_sponsored_campaigns for insert to authenticated with check(owner_id=auth.uid() and status='pending_payment');
create policy tl_platform_settings_admin_read on public.tl_platform_settings for select to authenticated using(public.tl_is_admin());
create policy tl_platform_settings_admin_update on public.tl_platform_settings for update to authenticated using(public.tl_is_admin()) with check(public.tl_is_admin());
create policy tl_support_own_read on public.tl_support_tickets for select to authenticated using(user_id=auth.uid() or public.tl_is_admin());
create policy tl_support_own_insert on public.tl_support_tickets for insert to authenticated with check(user_id=auth.uid() and status='open');
create policy tl_audit_admin_read on public.tl_admin_audit_logs for select to authenticated using(public.tl_is_admin());

create or replace function public.tl_buyer_mark_order_complete(p_order_id uuid) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 update public.tl_orders set status='completed',completed_at=now(),updated_at=now()
 where id=p_order_id and buyer_id=auth.uid() and payment_status='successful' and status in ('paid','seller_notified','preparing','delivery_arranged','delivered_or_received');
 if not found then raise exception 'Order cannot be completed by this account or is not eligible'; end if;
end; $$;
grant execute on function public.tl_buyer_mark_order_complete(uuid) to authenticated;

create or replace function public.tl_admin_moderate_product(p_product_id uuid,p_status text,p_reason text default null) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if not public.tl_can_moderate() then raise exception 'Forbidden'; end if;
 if p_status not in ('approved','rejected','hidden') then raise exception 'Invalid product status'; end if;
 update public.tl_products set status=p_status,moderation_note=p_reason,approved_by=case when p_status='approved' then auth.uid() else approved_by end,approved_at=case when p_status='approved' then now() else approved_at end,updated_at=now() where id=p_product_id;
 if not found then raise exception 'Product not found'; end if;
 insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason) values(auth.uid(),'product_'||p_status,'product',p_product_id::text,p_reason);
end; $$;
grant execute on function public.tl_admin_moderate_product(uuid,text,text) to authenticated;

create or replace function public.tl_admin_moderate_seller_application(p_application_id uuid,p_status text,p_reason text default null) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare a public.tl_seller_applications%rowtype; s text;
begin
 if not public.tl_is_admin() then raise exception 'Forbidden'; end if;
 if p_status not in ('approved','rejected') then raise exception 'Invalid status'; end if;
 select * into a from public.tl_seller_applications where id=p_application_id for update;
 if not found then raise exception 'Application not found'; end if;
 update public.tl_seller_applications set status=p_status,review_note=p_reason,reviewed_by=auth.uid(),reviewed_at=now(),updated_at=now() where id=p_application_id;
 if p_status='approved' then
  insert into public.tl_user_roles(user_id,role,granted_by) values(a.user_id,'seller',auth.uid()) on conflict do nothing;
  s:=regexp_replace(lower(a.store_name),'[^a-z0-9]+','-','g');
  insert into public.tl_seller_profiles(user_id,store_name,slug,description,city,state,status)
  values(a.user_id,a.store_name,coalesce(nullif(trim(both '-' from s),''),'seller')||'-'||substr(a.user_id::text,1,6),a.description,a.city,a.state,'approved')
  on conflict(user_id) do update set store_name=excluded.store_name,description=excluded.description,city=excluded.city,state=excluded.state,status='approved';
 end if;
 insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason) values(auth.uid(),'seller_application_'||p_status,'seller_application',p_application_id::text,p_reason);
end; $$;
grant execute on function public.tl_admin_moderate_seller_application(uuid,text,text) to authenticated;

create or replace function public.tl_admin_moderate_studio_application(p_application_id uuid,p_status text,p_reason text default null) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare a public.tl_fashion_studio_applications%rowtype;
begin
 if not public.tl_is_admin() then raise exception 'Forbidden'; end if;
 if p_status not in ('approved','rejected') then raise exception 'Invalid status'; end if;
 select * into a from public.tl_fashion_studio_applications where id=p_application_id for update;
 if not found then raise exception 'Application not found'; end if;
 update public.tl_fashion_studio_applications set status=p_status,review_note=p_reason,reviewed_by=auth.uid(),reviewed_at=now() where id=p_application_id;
 if p_status='approved' then
  insert into public.tl_fashion_studio_profiles(owner_id,business_name,category,city,state,email,phone,description,website_url,status)
  values(a.user_id,a.business_name,a.category,a.city,a.state,a.email,a.phone,a.description,a.website_url,'approved')
  on conflict(owner_id) do update set business_name=excluded.business_name,category=excluded.category,city=excluded.city,state=excluded.state,email=excluded.email,phone=excluded.phone,description=excluded.description,website_url=excluded.website_url,status='approved';
 end if;
 insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason) values(auth.uid(),'studio_application_'||p_status,'studio_application',p_application_id::text,p_reason);
end; $$;
grant execute on function public.tl_admin_moderate_studio_application(uuid,text,text) to authenticated;

create or replace function public.tl_admin_set_verified_seller_auto_approval(p_enabled boolean) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if not public.tl_is_admin() then raise exception 'Forbidden'; end if;
 insert into public.tl_platform_settings(key,value,updated_by,updated_at) values('verified_seller_auto_approval',to_jsonb(p_enabled),auth.uid(),now())
 on conflict(key) do update set value=excluded.value,updated_by=excluded.updated_by,updated_at=now();
 insert into public.tl_admin_audit_logs(actor_id,action,target_type,reason,details) values(auth.uid(),'auto_approval_setting_changed','platform_setting','Admin setting change',jsonb_build_object('enabled',p_enabled));
end; $$;
grant execute on function public.tl_admin_set_verified_seller_auto_approval(boolean) to authenticated;

create or replace function public.tl_admin_update_sponsorship_prices(p_goods_price_kobo bigint,p_business_price_kobo bigint) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if not public.tl_is_admin() then raise exception 'Forbidden'; end if;
 if p_goods_price_kobo<0 or p_business_price_kobo<0 then raise exception 'Prices cannot be negative'; end if;
 update public.tl_sponsorship_settings set goods_price_kobo=p_goods_price_kobo,business_price_kobo=p_business_price_kobo,updated_at=now() where id=1;
 insert into public.tl_admin_audit_logs(actor_id,action,target_type,reason,details) values(auth.uid(),'sponsorship_prices_updated','sponsorship_settings','Admin pricing change',jsonb_build_object('goods_price_kobo',p_goods_price_kobo,'business_price_kobo',p_business_price_kobo));
end; $$;
grant execute on function public.tl_admin_update_sponsorship_prices(bigint,bigint) to authenticated;

create or replace function public.tl_auto_complete_orders() returns integer language plpgsql security definer set search_path=public,pg_temp as $$
declare affected integer;
begin
 if auth.role()<>'service_role' then raise exception 'Forbidden'; end if;
 update public.tl_orders set status='completed',completed_at=now(),updated_at=now()
 where payment_status='successful' and status in ('paid','seller_notified','preparing','delivery_arranged','delivered_or_received') and completion_due_at is not null and completion_due_at<=now();
 get diagnostics affected=row_count; return affected;
end; $$;
grant execute on function public.tl_auto_complete_orders() to service_role;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('tl-public-media','tl-public-media',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=true,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];
create policy tl_media_public_read on storage.objects for select to anon,authenticated using(bucket_id='tl-public-media');
create policy tl_media_owner_insert on storage.objects for insert to authenticated with check(bucket_id='tl-public-media' and (storage.foldername(name))[1]=auth.uid()::text);
create policy tl_media_owner_update on storage.objects for update to authenticated using(bucket_id='tl-public-media' and (storage.foldername(name))[1]=auth.uid()::text) with check(bucket_id='tl-public-media' and (storage.foldername(name))[1]=auth.uid()::text);
create policy tl_media_owner_delete on storage.objects for delete to authenticated using(bucket_id='tl-public-media' and (storage.foldername(name))[1]=auth.uid()::text);

-- Orders and payment attempts intentionally have no direct client insert/update policies.
-- Implement trusted stock reservation + order creation in the Edge Function before enabling checkout.

-- Checkout inventory reservation and immutable order snapshots. These RPCs are service-role only.
alter table public.tl_products add column if not exists reserved_quantity integer not null default 0 check(reserved_quantity>=0);

create or replace function public.tl_create_order_for_checkout(
 p_buyer_id uuid, p_items jsonb, p_delivery_note text, p_tx_ref text, p_environment text default 'test'
) returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare
 item jsonb; prod public.tl_products%rowtype; v_seller uuid; v_seller_name text;
 v_subtotal bigint:=0; v_qty integer; v_order_id uuid; v_commission bigint; v_seller_share bigint;
begin
 if auth.role()<>'service_role' then raise exception 'Forbidden'; end if;
 if p_environment not in ('test','live') then raise exception 'Invalid environment'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)<1 or jsonb_array_length(p_items)>20 then raise exception 'Invalid cart'; end if;
 for item in select value from jsonb_array_elements(p_items) loop
  v_qty:=greatest(1,least(20,coalesce((item->>'quantity')::integer,0)));
  select * into prod from public.tl_products where id=(item->>'product_id')::uuid for update;
  if not found or prod.status<>'approved' or not prod.is_available or prod.stock_quantity-prod.reserved_quantity<v_qty then raise exception 'An item is no longer available in the requested quantity'; end if;
  if v_seller is null then v_seller:=prod.seller_id; elsif v_seller<>prod.seller_id then raise exception 'Checkout must contain one seller only'; end if;
  v_subtotal:=v_subtotal+(prod.price_kobo*v_qty);
 end loop;
 if v_subtotal<=0 then raise exception 'Invalid checkout amount'; end if;
 select store_name into v_seller_name from public.tl_seller_profiles where user_id=v_seller and status='approved';
 if v_seller_name is null then raise exception 'Seller is not approved'; end if;
 v_commission:=round(v_subtotal*0.10)::bigint;
 v_seller_share:=v_subtotal-v_commission;
 insert into public.tl_orders(buyer_id,seller_id,seller_name,subtotal_kobo,total_kobo,commission_rate,commission_kobo,seller_allocation_kobo,status,payment_status,tx_ref,payment_environment,buyer_delivery_note)
 values(p_buyer_id,v_seller,v_seller_name,v_subtotal,v_subtotal,0.10,v_commission,v_seller_share,'awaiting_payment','pending',p_tx_ref,p_environment,left(coalesce(p_delivery_note,''),1000)) returning id into v_order_id;
 for item in select value from jsonb_array_elements(p_items) loop
  v_qty:=greatest(1,least(20,coalesce((item->>'quantity')::integer,0)));
  select * into prod from public.tl_products where id=(item->>'product_id')::uuid for update;
  update public.tl_products set reserved_quantity=reserved_quantity+v_qty,updated_at=now() where id=prod.id;
  insert into public.tl_order_items(order_id,product_id,seller_id,product_title_snapshot,quantity,unit_price_kobo,line_total_kobo)
  values(v_order_id,prod.id,prod.seller_id,prod.title,v_qty,prod.price_kobo,prod.price_kobo*v_qty);
 end loop;
 insert into public.tl_payment_attempts(order_id,buyer_id,tx_ref,amount_kobo,currency,status)
 values(v_order_id,p_buyer_id,p_tx_ref,v_subtotal,'NGN','initiated');
 return jsonb_build_object('order_id',v_order_id,'seller_id',v_seller,'seller_name',v_seller_name,'subtotal_kobo',v_subtotal,'commission_kobo',v_commission,'seller_allocation_kobo',v_seller_share,'tx_ref',p_tx_ref);
end; $$;
revoke all on function public.tl_create_order_for_checkout(uuid,jsonb,text,text,text) from public,anon,authenticated;
grant execute on function public.tl_create_order_for_checkout(uuid,jsonb,text,text,text) to service_role;

create or replace function public.tl_confirm_order_payment(p_order_id uuid,p_tx_ref text,p_provider_transaction_id text,p_provider_fee_kobo bigint default null)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare item record;
begin
 if auth.role()<>'service_role' then raise exception 'Forbidden'; end if;
 perform 1 from public.tl_orders where id=p_order_id and tx_ref=p_tx_ref and payment_status='pending' for update;
 if not found then
  if exists(select 1 from public.tl_orders where id=p_order_id and tx_ref=p_tx_ref and payment_status='successful') then return; end if;
  raise exception 'Order not found or no longer pending';
 end if;
 for item in select product_id,quantity from public.tl_order_items where order_id=p_order_id loop
  update public.tl_products set stock_quantity=stock_quantity-item.quantity,reserved_quantity=greatest(0,reserved_quantity-item.quantity),updated_at=now()
  where id=item.product_id and stock_quantity>=item.quantity;
  if not found then raise exception 'Stock reconciliation failed'; end if;
 end loop;
 update public.tl_orders set payment_status='successful',status='paid',provider_transaction_id=p_provider_transaction_id,completion_due_at=now()+interval '3 days',updated_at=now() where id=p_order_id;
 update public.tl_payment_attempts set status='successful',provider_transaction_id=p_provider_transaction_id,provider_fee_kobo=p_provider_fee_kobo,verified_at=now() where tx_ref=p_tx_ref;
end; $$;
revoke all on function public.tl_confirm_order_payment(uuid,text,text,bigint) from public,anon,authenticated;
grant execute on function public.tl_confirm_order_payment(uuid,text,text,bigint) to service_role;

create or replace function public.tl_fail_order_payment(p_order_id uuid,p_tx_ref text,p_status text default 'failed')
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare item record;
begin
 if auth.role()<>'service_role' then raise exception 'Forbidden'; end if;
 if p_status not in ('failed','cancelled') then raise exception 'Invalid failure status'; end if;
 update public.tl_orders set payment_status=p_status,status='cancelled',updated_at=now() where id=p_order_id and tx_ref=p_tx_ref and payment_status='pending';
 if not found then return; end if;
 for item in select product_id,quantity from public.tl_order_items where order_id=p_order_id loop
  update public.tl_products set reserved_quantity=greatest(0,reserved_quantity-item.quantity),updated_at=now() where id=item.product_id;
 end loop;
 update public.tl_payment_attempts set status=p_status where tx_ref=p_tx_ref;
end; $$;
revoke all on function public.tl_fail_order_payment(uuid,text,text) from public,anon,authenticated;
grant execute on function public.tl_fail_order_payment(uuid,text,text) to service_role;

-- Seller edits always return a listing to manual review; only an admin RPC can approve it.
create or replace function public.tl_product_force_review_on_seller_edit()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare enabled boolean;
begin
 if auth.uid()=old.seller_id and not public.tl_can_moderate() then
  select coalesce((value #>> '{}')::boolean,false) into enabled from public.tl_platform_settings where key='verified_seller_auto_approval';
  if enabled and public.tl_is_verified_seller(old.seller_id) then
   new.status:='approved'; new.approved_by:=null; new.approved_at:=now();
  else
   new.status:='pending_review'; new.approved_by:=null; new.approved_at:=null;
  end if;
  new.moderation_note:=null;
 end if;
 return new;
end; $$;
drop trigger if exists tl_product_force_review on public.tl_products;
create trigger tl_product_force_review before update on public.tl_products for each row execute function public.tl_product_force_review_on_seller_edit();

create or replace function public.tl_admin_set_seller_verified(p_seller_id uuid,p_verified boolean)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if not public.tl_is_admin() then raise exception 'Forbidden'; end if;
 update public.tl_seller_profiles set verified_status=p_verified,updated_at=now() where user_id=p_seller_id and status='approved';
 if not found then raise exception 'Approved seller profile not found'; end if;
 insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason,details)
 values(auth.uid(),case when p_verified then 'seller_verified' else 'seller_unverified' end,'seller',p_seller_id::text,'Admin verification decision',jsonb_build_object('verified',p_verified));
end; $$;
grant execute on function public.tl_admin_set_seller_verified(uuid,boolean) to authenticated;

create or replace function public.tl_admin_moderate_sponsored_campaign(p_campaign_id uuid,p_decision text)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare new_status text;
begin
 if not public.tl_is_admin() then raise exception 'Forbidden'; end if;
 if p_decision not in ('activate','reject','pause') then raise exception 'Invalid campaign decision'; end if;
 if p_decision='activate' then new_status:='active';
 elsif p_decision='reject' then new_status:='rejected'; else new_status:='paused'; end if;
 update public.tl_sponsored_campaigns set status=new_status,
   starts_at=case when p_decision='activate' then coalesce(starts_at,now()) else starts_at end,
   ends_at=case when p_decision='activate' then coalesce(ends_at,now()+(duration_days||' days')::interval) else ends_at end
 where id=p_campaign_id and (p_decision<>'activate' or status='paid_pending_review');
 if not found then raise exception 'Campaign not found or not ready for this decision'; end if;
 insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason)
 values(auth.uid(),'sponsored_campaign_'||new_status,'sponsored_campaign',p_campaign_id::text,'Admin campaign decision');
end; $$;
grant execute on function public.tl_admin_moderate_sponsored_campaign(uuid,text) to authenticated;

-- Public read models avoid relying on ambiguous PostgREST joins through auth.users.
-- security_invoker ensures the underlying table RLS policies still apply.
create or replace view public.tl_public_products
with (security_invoker = true) as
select
 p.id,p.seller_id,p.title,p.description,p.category,p.condition,p.price_kobo,p.currency,
 p.stock_quantity,p.image_url,p.city,p.state,p.is_available,p.created_at,p.updated_at,
 s.store_name,s.city as seller_city,s.verified_status,
 exists(
   select 1 from public.tl_sponsored_campaigns c
   where c.status='active' and c.starts_at<=now() and c.ends_at>=now()
     and ((c.campaign_type='goods' and c.product_id=p.id)
       or (c.campaign_type='business' and exists(select 1 from public.tl_fashion_studio_profiles fs where fs.id=c.studio_profile_id and fs.owner_id=p.seller_id and fs.status='approved')))
 ) as is_sponsored
from public.tl_products p
left join public.tl_seller_profiles s on s.user_id=p.seller_id
where p.status='approved' and p.is_available=true
  and p.stock_quantity-coalesce(p.reserved_quantity,0)>0;

grant select on public.tl_public_products to anon,authenticated;

drop policy if exists tl_products_public_read on public.tl_products;
create policy tl_products_public_read on public.tl_products for select to anon,authenticated
using(status='approved' and is_available=true and stock_quantity>coalesce(reserved_quantity,0));

create or replace view public.tl_public_studios
with (security_invoker = true) as
select s.id,s.owner_id,s.business_name,s.category,s.city,s.state,s.description,
 s.email,s.phone,s.website_url,s.created_at,
 exists(
   select 1 from public.tl_sponsored_campaigns c
   where c.campaign_type='business' and c.studio_profile_id=s.id and c.status='active'
     and c.starts_at<=now() and c.ends_at>=now()
 ) as is_sponsored
from public.tl_fashion_studio_profiles s
where s.status='approved';

grant select on public.tl_public_studios to anon,authenticated;

-- The client cannot choose a sponsorship price. The database applies the current admin price.
drop policy if exists tl_sponsored_campaigns_owner_insert on public.tl_sponsored_campaigns;
revoke insert,update,delete on public.tl_sponsored_campaigns from anon,authenticated;
create or replace function public.tl_create_sponsored_campaign(
 p_campaign_type text,p_product_id uuid default null,p_studio_profile_id uuid default null
) returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare
 v_owner uuid:=auth.uid(); v_price bigint; v_days integer; v_id uuid;
begin
 if v_owner is null then raise exception 'Sign in required'; end if;
 if p_campaign_type not in ('goods','business') then raise exception 'Invalid campaign type'; end if;
 select case when p_campaign_type='goods' then goods_price_kobo else business_price_kobo end,campaign_days
 into v_price,v_days from public.tl_sponsorship_settings where id=1;
 if coalesce(v_price,0)<=0 then raise exception 'This sponsorship price has not been configured'; end if;
 if p_campaign_type='goods' then
  if p_product_id is null or p_studio_profile_id is not null then raise exception 'Select one product'; end if;
  if not exists(select 1 from public.tl_products where id=p_product_id and seller_id=v_owner and status='approved' and is_available=true) then raise exception 'Only your own approved available product can be promoted'; end if;
 else
  if p_studio_profile_id is null or p_product_id is not null then raise exception 'Select one business profile'; end if;
  if not exists(select 1 from public.tl_fashion_studio_profiles where id=p_studio_profile_id and owner_id=v_owner and status='approved') then raise exception 'Only your own approved Fashion Studio profile can be promoted'; end if;
 end if;
 insert into public.tl_sponsored_campaigns(owner_id,campaign_type,product_id,studio_profile_id,price_kobo,duration_days,status)
 values(v_owner,p_campaign_type,p_product_id,p_studio_profile_id,v_price,v_days,'pending_payment') returning id into v_id;
 return v_id;
end; $$;
revoke all on function public.tl_create_sponsored_campaign(text,uuid,uuid) from public,anon;
grant execute on function public.tl_create_sponsored_campaign(text,uuid,uuid) to authenticated;

-- Admin stores only the Flutterwave subaccount ID after it has been provisioned and verified.
-- Bank account details are not collected or persisted by this function.
create or replace function public.tl_admin_set_seller_subaccount(p_seller_id uuid,p_subaccount_id text)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if not public.tl_is_admin() then raise exception 'Forbidden'; end if;
 if length(trim(coalesce(p_subaccount_id,'')))<3 or length(p_subaccount_id)>120 then raise exception 'Invalid subaccount ID'; end if;
 if not exists(select 1 from public.tl_seller_profiles where user_id=p_seller_id and status='approved') then raise exception 'Approved seller profile not found'; end if;
 insert into public.tl_seller_payment_accounts(seller_id,provider,subaccount_id,onboarding_status,updated_at)
 values(p_seller_id,'flutterwave',trim(p_subaccount_id),'ready',now())
 on conflict(seller_id) do update set provider='flutterwave',subaccount_id=excluded.subaccount_id,onboarding_status='ready',updated_at=now();
 insert into public.tl_admin_audit_logs(actor_id,action,target_type,target_id,reason)
 values(auth.uid(),'seller_subaccount_configured','seller',p_seller_id::text,'Flutterwave subaccount configured by admin');
end; $$;
revoke all on function public.tl_admin_set_seller_subaccount(uuid,text) from public,anon;
grant execute on function public.tl_admin_set_seller_subaccount(uuid,text) to authenticated;

create table if not exists public.tl_seller_settlements (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null unique references public.tl_orders(id) on delete restrict,
 seller_id uuid not null references auth.users(id) on delete restrict,
 gross_merchandise_kobo bigint not null check(gross_merchandise_kobo>=0),
 commission_kobo bigint not null check(commission_kobo>=0),
 seller_amount_kobo bigint not null check(seller_amount_kobo>=0),
 provider_fee_kobo bigint,
 provider text not null default 'flutterwave',
 provider_transaction_id text,
 status text not null default 'pending_provider_settlement' check(status in ('pending_provider_settlement','settled','failed','reversed','needs_review')),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
alter table public.tl_seller_settlements enable row level security;
drop policy if exists tl_seller_settlements_owner_read on public.tl_seller_settlements;
create policy tl_seller_settlements_owner_read on public.tl_seller_settlements for select to authenticated
using(seller_id=auth.uid() or public.tl_is_admin());
grant select on public.tl_seller_settlements to authenticated;

-- Replace the confirmation RPC to create an auditable seller allocation record.
create or replace function public.tl_confirm_order_payment(p_order_id uuid,p_tx_ref text,p_provider_transaction_id text,p_provider_fee_kobo bigint default null)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare item record; current_order public.tl_orders%rowtype;
begin
 if auth.role()<>'service_role' then raise exception 'Forbidden'; end if;
 select * into current_order from public.tl_orders where id=p_order_id and tx_ref=p_tx_ref for update;
 if not found then raise exception 'Order not found'; end if;
 if current_order.payment_status='successful' then return; end if;
 if current_order.payment_status<>'pending' then raise exception 'Order is no longer awaiting payment'; end if;
 for item in select product_id,quantity from public.tl_order_items where order_id=p_order_id loop
  update public.tl_products set stock_quantity=stock_quantity-item.quantity,reserved_quantity=greatest(0,reserved_quantity-item.quantity),updated_at=now()
  where id=item.product_id and stock_quantity>=item.quantity;
  if not found then raise exception 'Stock reconciliation failed; payment requires manual review'; end if;
 end loop;
 update public.tl_orders set payment_status='successful',status='paid',provider_transaction_id=p_provider_transaction_id,completion_due_at=now()+interval '3 days',updated_at=now() where id=p_order_id;
 update public.tl_payment_attempts set status='successful',provider_transaction_id=p_provider_transaction_id,provider_fee_kobo=p_provider_fee_kobo,verified_at=now() where tx_ref=p_tx_ref;
 insert into public.tl_seller_settlements(order_id,seller_id,gross_merchandise_kobo,commission_kobo,seller_amount_kobo,provider_fee_kobo,provider_transaction_id,status)
 values(current_order.id,current_order.seller_id,current_order.subtotal_kobo,current_order.commission_kobo,current_order.seller_allocation_kobo,p_provider_fee_kobo,p_provider_transaction_id,'pending_provider_settlement')
 on conflict(order_id) do nothing;
end; $$;
revoke all on function public.tl_confirm_order_payment(uuid,text,text,bigint) from public,anon,authenticated;
grant execute on function public.tl_confirm_order_payment(uuid,text,text,bigint) to service_role;

-- Keep the seller's stored public flag from being used as the sponsored marker.
-- Sponsorship labels are derived from currently active paid campaigns in the public views.


-- Owners may edit public profile fields but never their own approval/verification flags.
create or replace function public.tl_guard_seller_profile_owner_edit()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid()=old.user_id and not public.tl_is_admin() then
  new.user_id:=old.user_id; new.slug:=old.slug; new.status:=old.status; new.verified_status:=old.verified_status;
 end if;
 return new;
end; $$;
drop trigger if exists tl_guard_seller_profile_edit on public.tl_seller_profiles;
create trigger tl_guard_seller_profile_edit before update on public.tl_seller_profiles for each row execute function public.tl_guard_seller_profile_owner_edit();
drop policy if exists tl_seller_owner_update on public.tl_seller_profiles;
create policy tl_seller_owner_update on public.tl_seller_profiles for update to authenticated
using(user_id=auth.uid() and status='approved')
with check(user_id=auth.uid() and status='approved');

create or replace function public.tl_guard_studio_profile_owner_edit()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid()=old.owner_id and not public.tl_is_admin() then
  new.owner_id:=old.owner_id; new.status:=old.status;
 end if;
 return new;
end; $$;
drop trigger if exists tl_guard_studio_profile_edit on public.tl_fashion_studio_profiles;
create trigger tl_guard_studio_profile_edit before update on public.tl_fashion_studio_profiles for each row execute function public.tl_guard_studio_profile_owner_edit();
drop policy if exists tl_studio_owner_update on public.tl_fashion_studio_profiles;
create policy tl_studio_owner_update on public.tl_fashion_studio_profiles for update to authenticated
using(owner_id=auth.uid() and status='approved')
with check(owner_id=auth.uid() and status='approved');

create table if not exists public.tl_order_status_events (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.tl_orders(id) on delete cascade,
 actor_id uuid references auth.users(id) on delete set null,
 from_status text,
 to_status text not null,
 note text,
 created_at timestamptz not null default now()
);
alter table public.tl_order_status_events enable row level security;
drop policy if exists tl_order_status_events_participant_read on public.tl_order_status_events;
create policy tl_order_status_events_participant_read on public.tl_order_status_events for select to authenticated
using(exists(select 1 from public.tl_orders o where o.id=order_id and (o.buyer_id=auth.uid() or o.seller_id=auth.uid() or public.tl_is_admin())));
grant select on public.tl_order_status_events to authenticated;

create or replace function public.tl_seller_update_order_status(p_order_id uuid,p_status text,p_note text default null)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare old_status text;
begin
 if auth.uid() is null then raise exception 'Sign in required'; end if;
 if p_status not in ('preparing','delivery_arranged') then raise exception 'Invalid seller order status'; end if;
 select status into old_status from public.tl_orders where id=p_order_id and seller_id=auth.uid() and payment_status='successful' for update;
 if not found then raise exception 'Order not found for this seller'; end if;
 if p_status='preparing' and old_status not in ('paid','seller_notified') then raise exception 'Order cannot move to preparing from its current status'; end if;
 if p_status='delivery_arranged' and old_status not in ('preparing','delivery_arranged') then raise exception 'Order must be preparing before delivery is arranged'; end if;
 update public.tl_orders set status=p_status,updated_at=now() where id=p_order_id;
 insert into public.tl_order_status_events(order_id,actor_id,from_status,to_status,note)
 values(p_order_id,auth.uid(),old_status,p_status,left(coalesce(p_note,''),500));
end; $$;
revoke all on function public.tl_seller_update_order_status(uuid,text,text) from public,anon;
grant execute on function public.tl_seller_update_order_status(uuid,text,text) to authenticated;

drop policy if exists tl_sponsored_campaigns_public_active_read on public.tl_sponsored_campaigns;
create policy tl_sponsored_campaigns_public_active_read on public.tl_sponsored_campaigns for select to anon,authenticated
using(status='active' and starts_at<=now() and ends_at>=now());

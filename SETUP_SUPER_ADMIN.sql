-- Run this ONCE in Supabase SQL Editor after the owner has created and email-verified
-- the account with cannycatalyst16@gmail.com. This does not create or bypass authentication.
-- Keep this file private if you later add additional account identifiers.
do $$
declare
  owner_id uuid;
  owner_email text := 'cannycatalyst16@gmail.com';
begin
  select id into owner_id
  from auth.users
  where lower(email) = lower(owner_email)
    and email_confirmed_at is not null;

  if owner_id is null then
    raise exception 'Verified Supabase Auth user not found for %; create and verify the account first.', owner_email;
  end if;

  insert into public.tl_profiles(id, full_name)
  values(owner_id, 'Fadipe Adenike')
  on conflict(id) do update set full_name='Fadipe Adenike', updated_at=now();

  insert into public.tl_user_roles(user_id, role, granted_by)
  values(owner_id, 'super_admin', owner_id)
  on conflict(user_id, role) do nothing;

  insert into public.tl_admin_audit_logs(actor_id, action, target_type, target_id, reason, details)
  values(owner_id, 'initial_super_admin_configured', 'user', owner_id::text,
         'Initial owner account provisioned through the Supabase SQL Editor',
         jsonb_build_object('email', owner_email, 'role', 'super_admin'));
end $$;

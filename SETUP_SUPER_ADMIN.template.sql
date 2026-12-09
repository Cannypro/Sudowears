-- Run once in the Supabase SQL Editor after creating and verifying your own account.
-- Replace the placeholder with the exact auth.users.id for the owner account.
-- Do not expose or commit a version containing the real UUID.
insert into public.tl_user_roles(user_id, role)
values ('REPLACE_WITH_YOUR_AUTH_USER_UUID'::uuid, 'super_admin')
on conflict (user_id, role) do nothing;

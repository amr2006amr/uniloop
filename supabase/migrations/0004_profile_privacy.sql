-- Require authentication before any profile data is returned by PostgREST.
drop policy if exists "Profiles visible to community" on public.profiles;
drop policy if exists "Profiles visible to signed-in students" on public.profiles;
create policy "Profiles visible to signed-in students" on public.profiles for select
using(auth.uid() is not null);

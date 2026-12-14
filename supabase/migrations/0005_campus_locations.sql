-- Campus meeting choices are configured by authorised admins; this migration invents none.
create table public.campus_locations (
  id uuid primary key default gen_random_uuid(),
  university_id uuid not null references public.universities(id) on delete cascade,
  name text not null check(length(name) between 3 and 120),
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  unique(university_id,name)
);
alter table public.campus_locations enable row level security;
create policy "Active campus locations are visible" on public.campus_locations for select
using(is_active or public.is_admin());
create policy "Admins configure campus locations" on public.campus_locations for all
using(public.is_admin()) with check(public.is_admin());
alter table public.market_transactions add column meeting_location_id uuid references public.campus_locations(id);
alter table public.market_transactions drop column meeting_location;
create policy "Transactions include chosen campus location" on public.campus_locations for select
using(is_active and exists(select 1 from public.market_transactions t where t.meeting_location_id=id
  and (t.buyer_id=auth.uid() or t.seller_id=auth.uid())));

create function public.guard_exchange_location() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  if new.status='meetup_arranged' and new.meeting_location_id is null then
    raise exception 'Choose an approved campus meeting location first';
  end if;
  if new.meeting_location_id is not null and not exists(
    select 1 from public.campus_locations l join public.products p on p.university_id=l.university_id
    where l.id=new.meeting_location_id and l.is_active and p.id=new.product_id
  ) then raise exception 'Choose an active campus location for this university'; end if;
  return new;
end $$;
create trigger guard_exchange_location before insert or update of meeting_location_id,status,product_id
on public.market_transactions for each row execute function public.guard_exchange_location();

-- Additional workflow guards. Apply after 0001_marketplace_foundation.sql.
create function public.guard_profile_changes() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  if auth.uid() is not null and not public.is_admin() then
    if new.role is distinct from old.role or new.university_id is distinct from old.university_id then
      raise exception 'Role and university are managed by Uni Loop administrators';
    end if;
    if new.verification is distinct from old.verification and not (
      pg_trigger_depth()>1 and old.verification in ('unverified','rejected') and new.verification='pending'
    ) then raise exception 'Verification is managed by Uni Loop administrators'; end if;
  end if;
  return new;
end $$;
create trigger guard_profile_changes before update on public.profiles
for each row execute function public.guard_profile_changes();
drop policy if exists "Students update own profile" on public.profiles;
create policy "Students update own profile" on public.profiles for update
using(id=auth.uid() or public.is_admin()) with check(id=auth.uid() or public.is_admin());

create function public.guard_listing_publication() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  if new.status='active' and not exists(
    select 1 from public.profiles p where p.id=new.seller_id and p.verification='verified'
  ) then raise exception 'Student verification is required before a listing can go live'; end if;
  return new;
end $$;
create trigger guard_listing_publication before insert or update of status on public.products
for each row execute function public.guard_listing_publication();

create policy "Admins manage university settings" on public.universities for update
using(public.is_admin()) with check(public.is_admin());
create policy "Admins manage categories" on public.categories for all
using(public.is_admin()) with check(public.is_admin());
create policy "Admins update profiles" on public.profiles for update
using(public.is_admin()) with check(public.is_admin());

create function public.apply_verification_decision() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  if new.status is distinct from old.status and new.status in ('verified','rejected') then
    update public.profiles set verification=new.status where id=new.user_id;
    insert into public.notifications(user_id,kind,title,body)
    values(new.user_id,'verification_decision',
      case when new.status='verified' then 'Student status verified' else 'Verification needs another look' end,
      coalesce(new.reviewer_note,''));
    insert into public.admin_logs(actor_id,action,target_type,target_id,details)
    values(coalesce(new.reviewer_id,auth.uid()),'verification_decided','verification_submission',new.id,
      jsonb_build_object('status',new.status));
  end if;
  return new;
end $$;
create trigger verification_decision after update on public.verification_submissions
for each row execute function public.apply_verification_decision();
create unique index one_pending_verification_per_student on public.verification_submissions(user_id) where status='pending';
create function public.mark_verification_pending() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  update public.profiles set verification='pending' where id=new.user_id and verification in ('unverified','rejected');
  return new;
end $$;
create trigger verification_submission_pending after insert on public.verification_submissions
for each row execute function public.mark_verification_pending();

create policy "Offer parties update offer response" on public.offers for update
using(buyer_id=auth.uid() or seller_id=auth.uid() or public.is_admin())
with check(buyer_id=auth.uid() or seller_id=auth.uid() or public.is_admin());
create policy "Accepted offer creates transaction" on public.market_transactions for insert
with check(public.is_admin() or exists(
  select 1 from public.offers o where o.product_id=market_transactions.product_id
  and o.buyer_id=market_transactions.buyer_id and o.seller_id=market_transactions.seller_id
  and o.status='accepted' and (auth.uid()=o.buyer_id or auth.uid()=o.seller_id)
));
create policy "Participants append transaction history" on public.transaction_history for insert
with check(actor_id=auth.uid() and exists(
  select 1 from public.market_transactions t where t.id=transaction_id
  and (t.buyer_id=auth.uid() or t.seller_id=auth.uid())
));
create policy "Admins read all transactions" on public.market_transactions for select using(public.is_admin());
create policy "Admins read all reports" on public.reports for select using(public.is_admin());
create policy "Admins read all logs" on public.admin_logs for select using(public.is_admin());
create policy "Admins read all verification submissions" on public.verification_submissions for select using(public.is_admin());

create function public.finish_transaction_listing() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  if new.status='completed' and old.status is distinct from new.status then
    update public.products set status='sold' where id=new.product_id and status in ('active','reserved');
    insert into public.notifications(user_id,kind,title,body)
    values(new.buyer_id,'transaction_completed','Exchange marked complete','Remember to leave a review for your exchange.'),
          (new.seller_id,'transaction_completed','Exchange marked complete','Your item has found a new home.');
  end if;
  return new;
end $$;
create trigger transaction_completion after update on public.market_transactions
for each row execute function public.finish_transaction_listing();

create index offers_product_status_idx on public.offers(product_id,status,created_at desc);
create index transactions_buyer_idx on public.market_transactions(buyer_id,created_at desc);
create index transactions_seller_idx on public.market_transactions(seller_id,created_at desc);
create index reports_status_idx on public.reports(status,created_at desc);

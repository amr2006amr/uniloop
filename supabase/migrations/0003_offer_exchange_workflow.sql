-- Guard state changes and make accepting an offer create a private exchange record.
create unique index one_non_cancelled_transaction_per_product
  on public.market_transactions(product_id) where status <> 'cancelled';

create function public.guard_offer_response() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  if new.product_id is distinct from old.product_id or new.buyer_id is distinct from old.buyer_id
     or new.seller_id is distinct from old.seller_id or new.amount_myr is distinct from old.amount_myr then
    raise exception 'Offer details cannot be changed after submission';
  end if;
  if auth.uid() is not null and not public.is_admin() then
    if old.status <> 'pending' or not (
      (auth.uid()=old.seller_id and new.status in ('accepted','declined')) or
      (auth.uid()=old.buyer_id and new.status='withdrawn')
    ) then raise exception 'You cannot make this offer decision'; end if;
  end if;
  return new;
end $$;
create trigger guard_offer_response before update on public.offers
for each row execute function public.guard_offer_response();

create function public.reserve_product_for_exchange() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  update public.products set status='reserved' where id=new.product_id and status='active';
  if not found then raise exception 'This listing is no longer available'; end if;
  insert into public.transaction_history(transaction_id,actor_id,new_status,note)
  values(new.id,auth.uid(),'agreed','Offer accepted; direct campus exchange arranged.');
  return new;
end $$;
create trigger reserve_product_after_exchange after insert on public.market_transactions
for each row execute function public.reserve_product_for_exchange();

create function public.guard_transaction_progress() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  if new.product_id is distinct from old.product_id or new.buyer_id is distinct from old.buyer_id
     or new.seller_id is distinct from old.seller_id or new.agreed_price_myr is distinct from old.agreed_price_myr then
    raise exception 'Exchange participants and agreed price cannot be changed';
  end if;
  if auth.uid() is not null and not public.is_admin() then
    if auth.uid() not in (old.buyer_id,old.seller_id) then raise exception 'You are not part of this exchange'; end if;
    if new.status is distinct from old.status and not (
      (old.status='agreed' and new.status in ('meetup_arranged','cancelled','disputed')) or
      (old.status='meetup_arranged' and new.status in ('completed','cancelled','disputed'))
    ) then raise exception 'This exchange cannot move to that status'; end if;
  end if;
  if new.status is distinct from old.status then
    insert into public.transaction_history(transaction_id,actor_id,old_status,new_status)
    values(new.id,auth.uid(),old.status,new.status);
  end if;
  return new;
end $$;
create trigger guard_transaction_progress before update on public.market_transactions
for each row execute function public.guard_transaction_progress();

create policy "Exchange participants can read reserved listing details" on public.products for select
using(exists(select 1 from public.market_transactions t where t.product_id=products.id
  and t.status<>'cancelled' and (t.buyer_id=auth.uid() or t.seller_id=auth.uid())));

create function public.notify_new_message() returns trigger
language plpgsql security definer set search_path=public
as $$ declare recipient uuid; item_title text; begin
  select case when c.buyer_id=new.sender_id then c.seller_id else c.buyer_id end,p.title
  into recipient,item_title from public.conversations c join public.products p on p.id=c.product_id
  where c.id=new.conversation_id;
  insert into public.notifications(user_id,kind,title,body,target_path)
  values(recipient,'new_message','New message about '||item_title,left(new.body,180),'/#messages/'||new.conversation_id);
  return new;
end $$;
create trigger notification_after_message after insert on public.messages
for each row execute function public.notify_new_message();

create function public.notify_offer_event() returns trigger
language plpgsql security definer set search_path=public
as $$ declare recipient uuid; item_title text; note text; begin
  select title into item_title from public.products where id=new.product_id;
  if tg_op='INSERT' then
    recipient=new.seller_id;note='A student offered RM '||new.amount_myr||' for '||item_title;
    insert into public.notifications(user_id,kind,title,body,target_path)
    values(recipient,'new_offer','New price offer',note,'/#seller');
  elsif new.status is distinct from old.status and new.status in ('accepted','declined') then
    recipient=new.buyer_id;
    insert into public.notifications(user_id,kind,title,body,target_path)
    values(recipient,'offer_decision',case when new.status='accepted' then 'Offer accepted' else 'Offer declined' end,
      'Your offer for '||item_title||' was '||new.status,'/#transactions');
  end if;
  return new;
end $$;
create trigger notification_after_offer_insert after insert on public.offers
for each row execute function public.notify_offer_event();
create trigger notification_after_offer_update after update on public.offers
for each row execute function public.notify_offer_event();

create function public.notify_transaction_progress() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  if new.status is distinct from old.status and new.status<>'completed' then
    insert into public.notifications(user_id,kind,title,body,target_path)
    values(new.buyer_id,'transaction_update','Exchange status updated','Your exchange is now '||replace(new.status::text,'_',' '),'/#transactions'),
          (new.seller_id,'transaction_update','Exchange status updated','Your exchange is now '||replace(new.status::text,'_',' '),'/#transactions');
  end if;
  return new;
end $$;
create trigger notification_after_transaction_update after update on public.market_transactions
for each row execute function public.notify_transaction_progress();

create function public.notify_listing_moderation() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  if new.status is distinct from old.status and new.status in ('active','removed') then
    insert into public.notifications(user_id,kind,title,body,target_path)
    values(new.seller_id,'listing_decision',case when new.status='active' then 'Your listing is live' else 'Your listing was removed' end,
      new.title,'/#seller');
  end if;
  return new;
end $$;
create trigger notification_after_listing_moderation after update on public.products
for each row execute function public.notify_listing_moderation();

create function public.notify_report_update() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
  if new.status is distinct from old.status then
    insert into public.notifications(user_id,kind,title,body,target_path)
    values(new.reporter_id,'report_update','Report status updated','Your report is now '||new.status,'/#notifications');
  end if;
  return new;
end $$;
create trigger notification_after_report_update after update on public.reports
for each row execute function public.notify_report_update();

-- Uni Loop marketplace foundation. Apply to a new Supabase project.
create extension if not exists pgcrypto;

create type public.member_role as enum ('student', 'admin');
create type public.verification_state as enum ('unverified', 'pending', 'verified', 'rejected');
create type public.listing_state as enum ('draft', 'active', 'paused', 'reserved', 'sold', 'removed');
create type public.offer_state as enum ('pending', 'accepted', 'declined', 'withdrawn');
create type public.report_state as enum ('open', 'reviewing', 'resolved', 'dismissed');
create type public.transaction_state as enum ('agreed', 'meetup_arranged', 'completed', 'cancelled', 'disputed');

create table public.universities (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  is_active boolean not null default false,
  created_at timestamptz not null default now()
);
insert into public.universities(name, slug) values ('Universiti Tun Hussein Onn Malaysia', 'uthm');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  university_id uuid not null references public.universities(id),
  display_name text not null check (length(display_name) between 2 and 60),
  avatar_path text,
  bio text not null default '' check (length(bio) <= 500),
  role public.member_role not null default 'student',
  verification public.verification_state not null default 'unverified',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.verification_submissions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  method text not null check (method in ('university_email', 'student_id')),
  status public.verification_state not null default 'pending',
  private_document_path text,
  private_data jsonb not null default '{}'::jsonb,
  reviewer_id uuid references public.profiles(id),
  reviewer_note text,
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  check (method <> 'student_id' or private_document_path is not null)
);
create table public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  slug text not null unique,
  is_active boolean not null default true,
  sort_order integer not null default 0
);
insert into public.categories(name, slug, sort_order) values
 ('Books','books',1),('Electronics','electronics',2),('Room & living','room-living',3),('Clothing','clothing',4),('Sports','sports',5),('Other','other',6);
create table public.products (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles(id),
  university_id uuid not null references public.universities(id),
  category_id uuid not null references public.categories(id),
  title text not null check (length(title) between 3 and 100),
  description text not null default '' check (length(description) <= 3000),
  price_myr numeric(9,2) not null check (price_myr >= 0),
  condition text not null check (condition in ('like_new','good','well_loved')),
  status public.listing_state not null default 'draft',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index products_discovery_idx on public.products(university_id,status,created_at desc);
create index products_category_idx on public.products(category_id,status);
create table public.product_images (
  id uuid primary key default gen_random_uuid(), product_id uuid not null references public.products(id) on delete cascade,
  storage_path text not null unique, sort_order integer not null default 0, created_at timestamptz not null default now()
);
create table public.favourites (
  user_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  created_at timestamptz not null default now(), primary key(user_id,product_id)
);
create table public.conversations (
  id uuid primary key default gen_random_uuid(), product_id uuid not null references public.products(id),
  buyer_id uuid not null references public.profiles(id), seller_id uuid not null references public.profiles(id),
  created_at timestamptz not null default now(), unique(product_id,buyer_id), check(buyer_id <> seller_id)
);
create table public.messages (
  id uuid primary key default gen_random_uuid(), conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id), body text not null check(length(body) between 1 and 4000),
  created_at timestamptz not null default now(), read_at timestamptz
);
create index messages_conversation_idx on public.messages(conversation_id,created_at);
create table public.offers (
  id uuid primary key default gen_random_uuid(), product_id uuid not null references public.products(id),
  buyer_id uuid not null references public.profiles(id), seller_id uuid not null references public.profiles(id),
  amount_myr numeric(9,2) not null check(amount_myr >= 0), status public.offer_state not null default 'pending',
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(), check(buyer_id <> seller_id)
);
create table public.market_transactions (
  id uuid primary key default gen_random_uuid(), product_id uuid not null references public.products(id),
  buyer_id uuid not null references public.profiles(id), seller_id uuid not null references public.profiles(id),
  agreed_price_myr numeric(9,2) not null check(agreed_price_myr >= 0), meeting_location text,
  status public.transaction_state not null default 'agreed', created_at timestamptz not null default now(), updated_at timestamptz not null default now(), check(buyer_id <> seller_id)
);
create table public.transaction_history (
  id uuid primary key default gen_random_uuid(), transaction_id uuid not null references public.market_transactions(id) on delete cascade,
  actor_id uuid references public.profiles(id), old_status public.transaction_state, new_status public.transaction_state not null,
  note text, created_at timestamptz not null default now()
);
create table public.reviews (
  id uuid primary key default gen_random_uuid(), transaction_id uuid not null references public.market_transactions(id),
  author_id uuid not null references public.profiles(id), subject_id uuid not null references public.profiles(id),
  rating smallint not null check(rating between 1 and 5), body text not null default '' check(length(body) <= 1000),
  created_at timestamptz not null default now(), unique(transaction_id,author_id), check(author_id <> subject_id)
);
create table public.reports (
  id uuid primary key default gen_random_uuid(), reporter_id uuid not null references public.profiles(id),
  product_id uuid references public.products(id), subject_user_id uuid references public.profiles(id),
  category text not null, description text not null check(length(description) between 5 and 2000),
  status public.report_state not null default 'open', admin_action text, reviewer_id uuid references public.profiles(id),
  created_at timestamptz not null default now(), resolved_at timestamptz,
  check(product_id is not null or subject_user_id is not null)
);
create table public.notifications (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null, title text not null, body text not null default '', target_path text, read_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications(user_id,created_at desc);
create table public.admin_logs (
  id uuid primary key default gen_random_uuid(), actor_id uuid not null references public.profiles(id),
  action text not null, target_type text not null, target_id uuid, details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create function public.is_admin() returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles where id=auth.uid() and role='admin') $$;
create function public.handle_new_user() returns trigger language plpgsql security definer set search_path=public
as $$ begin
  insert into public.profiles(id,university_id,display_name)
  values(new.id,(select id from public.universities where slug='uthm'),coalesce(new.raw_user_meta_data->>'display_name','New student'));
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

alter table public.universities enable row level security;
alter table public.profiles enable row level security;
alter table public.verification_submissions enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.product_images enable row level security;
alter table public.favourites enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.offers enable row level security;
alter table public.market_transactions enable row level security;
alter table public.transaction_history enable row level security;
alter table public.reviews enable row level security;
alter table public.reports enable row level security;
alter table public.notifications enable row level security;
alter table public.admin_logs enable row level security;

create policy "Active universities are visible" on public.universities for select using(is_active or public.is_admin());
create policy "Categories are visible" on public.categories for select using(is_active or public.is_admin());
create policy "Profiles visible to signed-in students" on public.profiles for select using(auth.uid() is not null);
create policy "Students update own profile" on public.profiles for update using(id=auth.uid()) with check(id=auth.uid() and role='student' and verification=(select p.verification from public.profiles p where p.id=auth.uid()));
create policy "Users submit own verification" on public.verification_submissions for insert with check(user_id=auth.uid() and status='pending');
create policy "Users view own verification; admins review" on public.verification_submissions for select using(user_id=auth.uid() or public.is_admin());
create policy "Admins update verification" on public.verification_submissions for update using(public.is_admin()) with check(public.is_admin());
create policy "Active listings public, own drafts private" on public.products for select using((status='active' and exists(select 1 from public.universities u where u.id=university_id and u.is_active)) or seller_id=auth.uid() or public.is_admin());
create policy "Students create own listings" on public.products for insert with check(seller_id=auth.uid() and status in ('draft','active') and university_id=(select university_id from public.profiles where id=auth.uid()));
create policy "Sellers update own listings" on public.products for update using(seller_id=auth.uid() or public.is_admin()) with check((seller_id=auth.uid() and university_id=(select university_id from public.profiles where id=auth.uid())) or public.is_admin());
create policy "Product images follow visible product" on public.product_images for select using(exists(select 1 from public.products p where p.id=product_id and (p.status='active' or p.seller_id=auth.uid() or public.is_admin())));
create policy "Sellers manage product images" on public.product_images for all using(exists(select 1 from public.products p where p.id=product_id and (p.seller_id=auth.uid() or public.is_admin()))) with check(exists(select 1 from public.products p where p.id=product_id and (p.seller_id=auth.uid() or public.is_admin())));
create policy "Users manage own favourites" on public.favourites for all using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy "Conversation participants read" on public.conversations for select using(buyer_id=auth.uid() or seller_id=auth.uid() or public.is_admin());
create policy "Buyer starts conversation" on public.conversations for insert with check(buyer_id=auth.uid() and seller_id<>(auth.uid()) and seller_id=(select seller_id from public.products where id=product_id) and exists(select 1 from public.profiles p where p.id=auth.uid() and p.verification='verified'));
create policy "Participants read messages" on public.messages for select using(exists(select 1 from public.conversations c where c.id=conversation_id and (c.buyer_id=auth.uid() or c.seller_id=auth.uid())) or public.is_admin());
create policy "Participants send messages as self" on public.messages for insert with check(sender_id=auth.uid() and exists(select 1 from public.conversations c where c.id=conversation_id and (c.buyer_id=auth.uid() or c.seller_id=auth.uid())));
create policy "Offer parties read" on public.offers for select using(buyer_id=auth.uid() or seller_id=auth.uid() or public.is_admin());
create policy "Buyer creates offers" on public.offers for insert with check(buyer_id=auth.uid() and status='pending' and seller_id=(select seller_id from public.products where id=product_id) and exists(select 1 from public.profiles p where p.id=auth.uid() and p.verification='verified'));
create policy "Offer parties respond" on public.offers for update using(buyer_id=auth.uid() or seller_id=auth.uid() or public.is_admin()) with check((buyer_id=auth.uid() or seller_id=auth.uid() or public.is_admin()));
create policy "Transaction parties read" on public.market_transactions for select using(buyer_id=auth.uid() or seller_id=auth.uid() or public.is_admin());
create policy "Transaction parties update" on public.market_transactions for update using(buyer_id=auth.uid() or seller_id=auth.uid() or public.is_admin()) with check(buyer_id=auth.uid() or seller_id=auth.uid() or public.is_admin());
create policy "Transaction history private" on public.transaction_history for select using(exists(select 1 from public.market_transactions t where t.id=transaction_id and (t.buyer_id=auth.uid() or t.seller_id=auth.uid())) or public.is_admin());
create policy "Reviews visible to community" on public.reviews for select using(true);
create policy "Transaction participants review completed trade" on public.reviews for insert with check(author_id=auth.uid() and exists(select 1 from public.market_transactions t where t.id=transaction_id and t.status='completed' and ((t.buyer_id=auth.uid() and t.seller_id=subject_id) or (t.seller_id=auth.uid() and t.buyer_id=subject_id))));
create policy "Users create reports" on public.reports for insert with check(reporter_id=auth.uid() and status='open');
create policy "Reporter and admins read reports" on public.reports for select using(reporter_id=auth.uid() or public.is_admin());
create policy "Admins manage reports" on public.reports for update using(public.is_admin()) with check(public.is_admin());
create policy "Users read own notifications" on public.notifications for select using(user_id=auth.uid() or public.is_admin());
create policy "Users update own notifications" on public.notifications for update using(user_id=auth.uid()) with check(user_id=auth.uid());
create policy "Admins read activity log" on public.admin_logs for select using(public.is_admin());
create policy "Admins append activity log" on public.admin_logs for insert with check(public.is_admin() and actor_id=auth.uid());

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
 ('listing-images','listing-images',true,5242880,array['image/jpeg','image/png','image/webp']),
 ('verification-documents','verification-documents',false,5242880,array['image/jpeg','image/png','application/pdf'])
on conflict(id) do nothing;
create policy "Public listing photos readable" on storage.objects for select using(bucket_id='listing-images');
create policy "Signed-in users upload listing photos" on storage.objects for insert to authenticated with check(bucket_id='listing-images' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "Owners and admins manage listing photos" on storage.objects for delete to authenticated using(bucket_id='listing-images' and ((storage.foldername(name))[1]=auth.uid()::text or public.is_admin()));
create policy "Verification files private to owner and admins" on storage.objects for select to authenticated using(bucket_id='verification-documents' and ((storage.foldername(name))[1]=auth.uid()::text or public.is_admin()));
create policy "Users upload own verification file" on storage.objects for insert to authenticated with check(bucket_id='verification-documents' and (storage.foldername(name))[1]=auth.uid()::text);

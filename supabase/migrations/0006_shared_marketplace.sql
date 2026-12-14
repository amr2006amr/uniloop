-- Shared project marketplace. All writes use the server-side service role;
-- no service key is ever sent to the browser.
create extension if not exists pgcrypto;

create table if not exists public.marketplace_listings (
  id uuid primary key default gen_random_uuid(),
  title text not null check (length(title) between 3 and 100),
  seller_name text not null check (length(seller_name) between 2 and 50),
  seller_key_hash text not null,
  category text not null,
  condition text not null check (condition in ('Like new','Good','Well loved')),
  price_myr numeric(9,2) not null check (price_myr >= 0),
  meetup_area text not null default '',
  description text not null check (length(description) between 8 and 2000),
  image_urls jsonb not null check (jsonb_typeof(image_urls)='array' and jsonb_array_length(image_urls) between 1 and 5),
  created_at timestamptz not null default now()
);
create index if not exists marketplace_listings_recent_idx on public.marketplace_listings(created_at desc);

create table if not exists public.marketplace_conversations (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.marketplace_listings(id) on delete cascade,
  item_title text not null,
  buyer_name text not null check (length(buyer_name) between 2 and 50),
  seller_name text not null,
  buyer_key_hash text not null,
  seller_key_hash text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists marketplace_conversations_listing_idx on public.marketplace_conversations(listing_id);

create table if not exists public.marketplace_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.marketplace_conversations(id) on delete cascade,
  side text not null check (side in ('buyer','seller')),
  sender_name text not null,
  body text not null check (length(body) between 1 and 1000),
  offer_price_myr numeric(9,2) check (offer_price_myr is null or offer_price_myr >= 0),
  meetup_location text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists marketplace_messages_thread_idx on public.marketplace_messages(conversation_id,created_at);

alter table public.marketplace_listings enable row level security;
alter table public.marketplace_conversations enable row level security;
alter table public.marketplace_messages enable row level security;
-- Deliberately no client-facing policies: Vercel Functions use the service role.

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('marketplace-images','marketplace-images',true,1500000,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=true,file_size_limit=1500000,allowed_mime_types=array['image/jpeg','image/png','image/webp'];

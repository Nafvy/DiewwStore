create extension if not exists pgcrypto;

create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 email text unique,
 display_name text not null default '',
 role text not null default 'customer' check (role in ('customer','admin')),
 is_banned boolean not null default false,
 created_at timestamptz not null default now()
);
create table if not exists public.products (
 id uuid primary key default gen_random_uuid(),
 name text not null, slug text not null unique, category text not null default 'Lainnya',
 description text not null default '', image_url text not null default '',
 price bigint not null check(price>=0), compare_at_price bigint,
 stock integer not null default 0 check(stock>=0), is_active boolean not null default true,
 variants jsonb not null default '[]'::jsonb, sort_order integer not null default 0,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.wallets (
 user_id uuid primary key references public.profiles(id) on delete cascade,
 balance bigint not null default 0 check(balance>=0), updated_at timestamptz not null default now()
);
create table if not exists public.wallet_transactions (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id) on delete cascade,
 type text not null check(type in ('deposit','purchase','refund','adjustment')),
 amount bigint not null check(amount<>0), balance_after bigint not null check(balance_after>=0),
 reference text, note text not null default '', created_by uuid references public.profiles(id),
 created_at timestamptz not null default now()
);
create table if not exists public.orders (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles(id),
 product_id uuid references public.products(id) on delete set null, product_name text not null,
 variant_name text not null default '', quantity integer not null default 1 check(quantity>0),
 unit_price bigint not null check(unit_price>=0), total bigint not null check(total>=0),
 payment_method text not null check(payment_method in ('wallet','qris')),
 payment_status text not null default 'pending' check(payment_status in ('pending','paid','failed','expired','refunded')),
 fulfillment_status text not null default 'queued' check(fulfillment_status in ('queued','processing','completed','cancelled','failed')),
 payment_reference text unique, provider_reference text, created_at timestamptz not null default now()
);
create table if not exists public.store_settings (
 key text primary key, value jsonb not null default '{}'::jsonb,
 updated_at timestamptz not null default now(), updated_by uuid references public.profiles(id)
);

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.profiles where id=auth.uid() and role='admin' and is_banned=false); $$;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path=public
as $$ begin
 insert into public.profiles(id,email,display_name) values(new.id,new.email,coalesce(new.raw_user_meta_data->>'display_name','')) on conflict(id) do nothing;
 insert into public.wallets(user_id) values(new.id) on conflict(user_id) do nothing;
 return new;
end; $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.wallets enable row level security;
alter table public.wallet_transactions enable row level security;
alter table public.orders enable row level security;
alter table public.store_settings enable row level security;

create policy "profile self or admin read" on public.profiles for select to authenticated using(id=auth.uid() or public.is_admin());
create policy "admin manages profiles" on public.profiles for all to authenticated using(public.is_admin()) with check(public.is_admin());
create policy "public reads active products" on public.products for select to anon,authenticated using(is_active=true or public.is_admin());
create policy "admin manages products" on public.products for all to authenticated using(public.is_admin()) with check(public.is_admin());
create policy "wallet self or admin read" on public.wallets for select to authenticated using(user_id=auth.uid() or public.is_admin());
create policy "ledger self or admin read" on public.wallet_transactions for select to authenticated using(user_id=auth.uid() or public.is_admin());
create policy "orders self or admin read" on public.orders for select to authenticated using(user_id=auth.uid() or public.is_admin());
create policy "customer creates pending order" on public.orders for insert to authenticated with check(user_id=auth.uid() and payment_status='pending' and fulfillment_status='queued');
create policy "admin manages orders" on public.orders for all to authenticated using(public.is_admin()) with check(public.is_admin());
create policy "public reads store settings" on public.store_settings for select to anon,authenticated using(true);
create policy "admin manages store settings" on public.store_settings for all to authenticated using(public.is_admin()) with check(public.is_admin());

create or replace function public.admin_adjust_wallet(p_user_id uuid,p_amount bigint,p_note text default '')
returns bigint language plpgsql security definer set search_path=public
as $$
declare v_balance bigint;
begin
 if not public.is_admin() then raise exception 'admin_only'; end if;
 if p_amount=0 then raise exception 'amount_must_not_be_zero'; end if;
 insert into public.wallets(user_id,balance) values(p_user_id,0) on conflict(user_id) do nothing;
 select balance into v_balance from public.wallets where user_id=p_user_id for update;
 if v_balance+p_amount<0 then raise exception 'insufficient_balance'; end if;
 update public.wallets set balance=v_balance+p_amount,updated_at=now() where user_id=p_user_id;
 insert into public.wallet_transactions(user_id,type,amount,balance_after,note,created_by)
 values(p_user_id,'adjustment',p_amount,v_balance+p_amount,coalesce(p_note,''),auth.uid());
 return v_balance+p_amount;
end; $$;
revoke all on function public.admin_adjust_wallet(uuid,bigint,text) from public;
grant execute on function public.admin_adjust_wallet(uuid,bigint,text) to authenticated;

-- Create the admin user in Supabase Auth, then run this promotion statement.
update public.profiles p set role='admin'
where p.id=(select id from auth.users where lower(email)=lower('dieww@store.id') limit 1);

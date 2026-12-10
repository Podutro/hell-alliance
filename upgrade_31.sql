begin;
-- Additive migration; existing tables and roles are untouched.
create table if not exists public.hell31_roster(id uuid primary key default gen_random_uuid(), nickname text not null unique, account_id uuid unique references public.profiles(id) on delete set null, mentor_id uuid references public.profiles(id) on delete set null, task text, active boolean not null default true);
create table if not exists public.hell31_power(id uuid primary key default gen_random_uuid(), player_id uuid not null references public.hell31_roster(id), measured_on date not null, power bigint not null check(power>=0), sanctuary integer not null check(sanctuary between 1 and 100), unique(player_id,measured_on));
create table if not exists public.hell31_operations(id uuid primary key default gen_random_uuid(), title text not null, starts_at timestamptz not null, instructions text);
create table if not exists public.hell31_assignments(id uuid primary key default gen_random_uuid(), operation_id uuid not null references public.hell31_operations(id) on delete cascade, player_id uuid not null references public.hell31_roster(id), squad text not null, commander text, task text, unique(operation_id,player_id));
create table if not exists public.hell31_signups(event_key text not null, occurrence date not null, user_id uuid not null references public.profiles(id) on delete cascade default auth.uid(), status text not null check(status in ('Участвую','Резерв','Не участвую')), primary key(event_key,occurrence,user_id));
create table if not exists public.hell31_queue(id bigint generated always as identity primary key, user_id uuid not null references public.profiles(id) default auth.uid(), created_at timestamptz not null default now(), status text not null default 'waiting' check(status in ('waiting','done','cancelled')));
create unique index if not exists hell31_one_waiting on public.hell31_queue(user_id) where status='waiting';
create table if not exists public.hell31_awards(id uuid primary key default gen_random_uuid(), player_id uuid not null references public.hell31_roster(id), title text not null, reason text, awarded_on date not null default current_date);
create table if not exists public.hell31_notices(id uuid primary key default gen_random_uuid(), title text not null, body text, created_at timestamptz not null default now());
create table if not exists public.hell31_reads(notice_id uuid references public.hell31_notices(id) on delete cascade, user_id uuid references public.profiles(id) on delete cascade default auth.uid(), primary key(notice_id,user_id));
do $$ declare t text; begin foreach t in array array['hell31_roster','hell31_power','hell31_operations','hell31_assignments','hell31_awards','hell31_notices','hell31_signups','hell31_queue','hell31_reads'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from anon, authenticated',t);
 execute format('grant select,insert,update,delete on public.%I to authenticated',t);
 execute format('drop policy if exists h31_admin on public.%I',t);
 execute format('create policy h31_admin on public.%I for all to authenticated using (public.is_hell_admin()) with check (public.is_hell_admin())',t);
 if t not in ('hell31_reads') then
 execute format('drop policy if exists h31_read on public.%I',t);
 execute format('create policy h31_read on public.%I for select to authenticated using (true)',t);
 end if;
end loop; end $$;
drop policy if exists h31_self on public.hell31_signups;
create policy h31_self on public.hell31_signups for all to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
drop policy if exists h31_self on public.hell31_reads;
create policy h31_self on public.hell31_reads for all to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());
-- Queue writes only through controlled functions, except admin policy for management.
create or replace function public.hell31_join_queue() returns void language plpgsql security definer set search_path='' as $$ begin
 if auth.uid() is null then raise exception 'Login required'; end if;
 insert into public.hell31_queue(user_id) values(auth.uid()) on conflict(user_id) where status='waiting' do nothing;
end $$;
create or replace function public.hell31_leave_queue() returns void language sql security definer set search_path='' as $$ update public.hell31_queue set status='cancelled' where user_id=auth.uid() and status='waiting' $$;
create or replace function public.hell31_next_queue() returns void language plpgsql security definer set search_path='' as $$ begin
 if not public.is_hell_admin() then raise exception 'Forbidden'; end if;
 perform pg_advisory_xact_lock(310428);
 update public.hell31_queue set status='done' where id=(select id from public.hell31_queue where status='waiting' order by id limit 1);
end $$;
revoke all on function public.hell31_join_queue(),public.hell31_leave_queue(),public.hell31_next_queue() from public,anon;
grant execute on function public.hell31_join_queue(),public.hell31_leave_queue(),public.hell31_next_queue() to authenticated;
commit;

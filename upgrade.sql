begin;
alter table public.events add column if not exists repeat_days integer not null default 0 check (repeat_days between 0 and 365);
alter table public.leadership add column if not exists avatar_url text;
create table if not exists public.hell_audit (id uuid primary key default gen_random_uuid(), created_at timestamptz not null default now(), actor text not null, action text not null, table_name text not null);
alter table public.hell_audit enable row level security;
revoke all on public.hell_audit from anon, authenticated;
grant select on public.hell_audit to authenticated;
drop policy if exists audit_read on public.hell_audit;
create policy audit_read on public.hell_audit for select to authenticated using (public.is_hell_admin());
create or replace function public.hell_log() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if public.is_hell_admin() then
 insert into public.hell_audit(actor,action,table_name) values (coalesce((select nickname from public.profiles where id=auth.uid()),'R4/R5'),tg_op,tg_table_name);
 end if;
 return null;
end; $$;
revoke all on function public.hell_log() from public, anon, authenticated;
do $$ declare t text; begin foreach t in array array['events','caravans','leadership','announcements','guides','feedback'] loop
 execute format('drop trigger if exists hell_log_change on public.%I',t);
 execute format('create trigger hell_log_change after insert or update or delete on public.%I for each row execute function public.hell_log()',t);
end loop; end $$;
commit;

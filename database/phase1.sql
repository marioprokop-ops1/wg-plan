-- Development migration; review and test on staging before production.
-- Existing tenant identities and data are preserved. No administrator is seeded.
begin;
create schema if not exists wg_private;
revoke all on schema wg_private from public, anon, authenticated;
grant usage on schema wg_private to authenticated;

create table public.wg_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.wg_admins enable row level security;
revoke all on public.wg_admins from public, anon, authenticated;
grant select on public.wg_admins to authenticated;
create policy wg_admin_self on public.wg_admins for select to authenticated
using (user_id = (select auth.uid()));

create function wg_private.is_admin() returns boolean language sql stable security definer
set search_path = '' as $$
 select exists (select 1 from public.wg_admins a join auth.users u on u.id=a.user_id
 where a.user_id=(select auth.uid()) and u.email_confirmed_at is not null);
$$;
create function wg_private.is_resident() returns boolean language sql stable security definer
set search_path = '' as $$
 select exists (select 1 from public.residents r where r.user_id=(select auth.uid()) and r.active);
$$;
revoke all on function wg_private.is_admin(), wg_private.is_resident() from public, anon, authenticated;
grant execute on function wg_private.is_admin(), wg_private.is_resident() to authenticated;

-- Tighten broad grants and preserve only explicitly allowed operations.
revoke all on public.residents,public.cleaning_tasks,public.cleaning_assignments,
 public.waste_events,public.waste_assignments,public.documents from anon, authenticated;
grant select on public.residents,public.cleaning_tasks,
 public.waste_events,public.waste_assignments,public.documents to authenticated;
grant insert on public.cleaning_assignments to authenticated;
grant update (resident_id,completed,photo_path) on public.cleaning_assignments to authenticated;
grant update (completed) on public.waste_assignments to authenticated;

drop policy residents_read on public.residents;
create policy wg_residents_read on public.residents for select to authenticated
using ((select wg_private.is_admin()) or (active and user_id=(select auth.uid())));

drop policy cleaning_tasks_read on public.cleaning_tasks;
create policy wg_cleaning_tasks_read on public.cleaning_tasks for select to authenticated
using ((select wg_private.is_admin()) or ((select wg_private.is_resident()) and active));
drop policy cleaning_assignments_read on public.cleaning_assignments;
create policy wg_assignments_read on public.cleaning_assignments for select to authenticated
using ((select wg_private.is_admin()) or (select wg_private.is_resident()));
drop policy resident_update_cleaning on public.cleaning_assignments;
create policy wg_assignments_update on public.cleaning_assignments for update to authenticated
using ((select wg_private.is_admin()) or resident_id in (select id from public.residents where active and user_id=(select auth.uid())))
with check ((select wg_private.is_admin()) or resident_id in (select id from public.residents where active and user_id=(select auth.uid())));
create policy wg_assignments_admin_insert on public.cleaning_assignments for insert to authenticated
with check ((select wg_private.is_admin()));

drop policy waste_events_read on public.waste_events;
create policy wg_waste_read on public.waste_events for select to authenticated
using ((select wg_private.is_admin()) or (select wg_private.is_resident()));
drop policy waste_assignments_read on public.waste_assignments;
create policy wg_waste_assignments_read on public.waste_assignments for select to authenticated
using ((select wg_private.is_admin()) or (select wg_private.is_resident()));
drop policy resident_update_waste on public.waste_assignments;
create policy wg_waste_assignments_update on public.waste_assignments for update to authenticated
using ((select wg_private.is_admin()) or resident_id in (select id from public.residents where active and user_id=(select auth.uid())))
with check ((select wg_private.is_admin()) or resident_id in (select id from public.residents where active and user_id=(select auth.uid())));
drop policy documents_read on public.documents;
create policy wg_documents_read on public.documents for select to authenticated
using ((select wg_private.is_admin()) or (select wg_private.is_resident()));

-- Retain historical room assignment even if a resident later moves.
alter table public.cleaning_assignments add column assigned_room integer check (assigned_room between 1 and 3);
grant select (id,task_id,resident_id,week_start,assigned_room,completed,completed_at) on public.cleaning_assignments to authenticated;
update public.cleaning_assignments a set assigned_room=r.room_number
 from public.residents r where r.id=a.resident_id;
create unique index wg_one_active_resident_per_room on public.residents (room_number) where active;
create index wg_cleaning_assignee on public.cleaning_assignments(resident_id);
create index wg_waste_assignee on public.waste_assignments(resident_id);
create index wg_documents_uploader on public.documents(uploaded_by);

-- Photos are private; only the assigned resident may upload to their own assignment.
create policy wg_photos_insert on storage.objects for insert to authenticated
with check (bucket_id='cleaning-photos'
 and (storage.foldername(name))[1]=(select auth.uid())::text
 and exists (select 1 from public.cleaning_assignments a join public.residents r on r.id=a.resident_id
 where a.id::text=(storage.foldername(storage.objects.name))[2] and r.active and r.user_id=(select auth.uid()) and not a.completed));
create policy wg_photos_read on storage.objects for select to authenticated
using (bucket_id='cleaning-photos' and ((select wg_private.is_admin()) or
 ((select wg_private.is_resident()) and (storage.foldername(name))[1]=(select auth.uid())::text)));
create policy wg_documents_storage_read on storage.objects for select to authenticated
using (bucket_id='wg-documents' and ((select wg_private.is_admin()) or (select wg_private.is_resident())));

-- Enforce photo and timestamp server-side, not only in the browser.
create function wg_private.check_cleaning_completion() returns trigger language plpgsql
security invoker set search_path = '' as $$
begin
 if new.completed then
   if old.completed then
      if new.photo_path is distinct from old.photo_path or new.resident_id is distinct from old.resident_id
      then raise exception 'Completed assignments cannot be changed'; end if;
      new.completed_at := old.completed_at;
      return new;
   end if;
   if new.resident_id is null then raise exception 'No resident assigned'; end if;
   if exists (select 1 from public.cleaning_tasks t where t.id=new.task_id and t.requires_photo) then
      if new.photo_path is null or not exists (
        select 1 from storage.objects o join public.residents r on r.id=new.resident_id
        where o.bucket_id='cleaning-photos' and o.name=new.photo_path
        and (storage.foldername(o.name))[1]=r.user_id::text
        and (storage.foldername(o.name))[2]=new.id::text
      ) then raise exception 'Valid photo required'; end if;
   end if;
   new.completed_at:=now();
 else
   if old.completed and not (select wg_private.is_admin()) then
     raise exception 'Only admin may reopen completed assignment';
   end if;
   new.completed_at:=null;
 end if;
 return new;
end $$;
create trigger wg_cleaning_completion before update on public.cleaning_assignments
for each row execute function wg_private.check_cleaning_completion();
revoke all on function wg_private.check_cleaning_completion() from public, anon, authenticated;

create function wg_private.stamp_waste_completion() returns trigger language plpgsql
security invoker set search_path = '' as $$
begin
 if new.completed and not old.completed then new.completed_at:=now();
 elsif not new.completed then new.completed_at:=null;
 else new.completed_at:=old.completed_at; end if;
 return new;
end $$;
create trigger wg_waste_completion before update on public.waste_assignments
for each row execute function wg_private.stamp_waste_completion();
revoke all on function wg_private.stamp_waste_completion() from public, anon, authenticated;

-- Admin-only generator. Start week 2026-12-28: Room 1 bath, room 2 kitchen, room 3 hall.
-- Each week advances by one room; vacant rooms remain unassigned rather than overloading tenants.
-- No automated scheduler deployed yet: admin generates several weeks at once.
create function public.wg_generate_weeks(p_start date,p_weeks integer default 4)
returns integer language plpgsql security invoker set search_path = '' as $$
declare affected integer;
begin
 if not (select wg_private.is_admin()) then raise exception 'Admin access required'; end if;
 if p_start is null or extract(isodow from p_start)<>1 or p_weeks is null or p_weeks not between 1 and 52
 then raise exception 'Use a Monday and 1-52 weeks'; end if;
 if (select count(*) from public.cleaning_tasks where active and area in ('Bad','Küche','Flur'))<>3
 or (select count(distinct area) from public.cleaning_tasks where active and area in ('Bad','Küche','Flur'))<>3
 then raise exception 'Exactly one active task per area required'; end if;
 with weeks as (select p_start+(g*7) as monday from generate_series(0,p_weeks-1) g),
 planned as (
  select t.id as task_id,w.monday,
   1+mod(mod((w.monday-date '2026-12-28')/7 +
      case t.area when 'Bad' then 0 when 'Küche' then 1 else 2 end,3)+3,3) as room
  from weeks w cross join public.cleaning_tasks t where t.active and t.area in ('Bad','Küche','Flur')
 )
 insert into public.cleaning_assignments(task_id,week_start,assigned_room,resident_id)
 select p.task_id,p.monday,p.room,r.id from planned p
 left join public.residents r on r.active and r.room_number=p.room
 on conflict(task_id,week_start) do update set resident_id=excluded.resident_id
 where not cleaning_assignments.completed and cleaning_assignments.resident_id is null
 and cleaning_assignments.assigned_room=excluded.assigned_room and excluded.resident_id is not null;
 get diagnostics affected=row_count;
 return affected;
end $$;
revoke all on function public.wg_generate_weeks(date,integer) from public, anon, authenticated;
grant execute on function public.wg_generate_weeks(date,integer) to authenticated;
commit;

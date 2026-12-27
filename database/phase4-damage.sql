-- Phase 4: private damage reports and durable, per-account in-app notifications.
-- Apply only after phases 1–3 and after reviewing the deployment plan.
begin;
create table public.damage_reports (
 id uuid primary key default gen_random_uuid(),
 resident_id uuid not null references public.residents(id),
 title text not null check(char_length(btrim(title)) between 1 and 120),
 description text not null check(char_length(btrim(description)) between 1 and 4000),
 location text not null check(char_length(btrim(location)) between 1 and 160),
 category text not null check(category in ('Wasser/Sanitär','Heizung','Elektrik','Möbel/Inventar','Sonstiges')),
 priority text not null default 'normal' check(priority in ('normal','urgent')),
 status text not null default 'new' check(status in ('new','in_progress','waiting','resolved')),
 admin_note text check(char_length(admin_note)<=1500),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 resolved_at timestamptz
);
create index wg_damage_resident on public.damage_reports(resident_id);
create index wg_damage_status on public.damage_reports(status,created_at desc);
alter table public.damage_reports enable row level security;
revoke all on public.damage_reports from public,anon,authenticated;
grant select on public.damage_reports to authenticated;
grant insert (resident_id,title,description,location,category,priority) on public.damage_reports to authenticated;
grant update (status,admin_note) on public.damage_reports to authenticated;
create policy wg_damage_read on public.damage_reports for select to authenticated
using ((select wg_private.is_admin()) or resident_id in (select id from public.residents where active and user_id=(select auth.uid())));
create policy wg_damage_insert on public.damage_reports for insert to authenticated
with check (resident_id in (select id from public.residents where active and user_id=(select auth.uid())));
create policy wg_damage_admin_update on public.damage_reports for update to authenticated
using ((select wg_private.is_admin())) with check ((select wg_private.is_admin()));

create table public.damage_status_history (
 id uuid primary key default gen_random_uuid(),
 report_id uuid not null references public.damage_reports(id),
 status text not null check(status in ('new','in_progress','waiting','resolved')),
 note text,
 changed_at timestamptz not null default now()
);
create index wg_damage_history_report on public.damage_status_history(report_id,changed_at,id);
alter table public.damage_status_history enable row level security;
revoke all on public.damage_status_history from public,anon,authenticated;
grant select on public.damage_status_history to authenticated;
create policy wg_damage_history_read on public.damage_status_history for select to authenticated
using (exists(select 1 from public.damage_reports d where d.id=damage_status_history.report_id));

create table public.wg_notifications (
 id uuid primary key default gen_random_uuid(),
 recipient_user_id uuid not null references auth.users(id) on delete cascade,
 event_type text not null check(event_type in ('damage_new','damage_status')),
 report_id uuid not null references public.damage_reports(id),
 title text not null,
 message text not null,
 created_at timestamptz not null default now(),
 read_at timestamptz
);
create index wg_notifications_recipient on public.wg_notifications(recipient_user_id,created_at desc);
alter table public.wg_notifications enable row level security;
revoke all on public.wg_notifications from public,anon,authenticated;
grant select on public.wg_notifications to authenticated;
grant update(read_at) on public.wg_notifications to authenticated;
create policy wg_notification_read on public.wg_notifications for select to authenticated
using (recipient_user_id=(select auth.uid()) and ((select wg_private.is_admin()) or (select wg_private.is_resident())));
create policy wg_notification_mark_read on public.wg_notifications for update to authenticated
using (recipient_user_id=(select auth.uid()) and ((select wg_private.is_admin()) or (select wg_private.is_resident())))
with check (recipient_user_id=(select auth.uid()) and ((select wg_private.is_admin()) or (select wg_private.is_resident())));

create function wg_private.damage_stamp() returns trigger language plpgsql security invoker
set search_path = '' as $$
begin
 if new.status is distinct from old.status or new.admin_note is distinct from old.admin_note then
  new.updated_at:=now();
  if new.status='resolved' then new.resolved_at:=coalesce(old.resolved_at,now()); else new.resolved_at:=null; end if;
 end if;
 return new;
end $$;
create trigger wg_damage_stamp before update on public.damage_reports
for each row execute function wg_private.damage_stamp();
revoke all on function wg_private.damage_stamp() from public,anon,authenticated;

-- Trigger is not callable through the API. It inserts only notifications/history
-- for the report being created or changed by an already authorized operation.
create function wg_private.damage_notify() returns trigger language plpgsql security definer
set search_path = '' as $$
begin
 if tg_op='INSERT' then
  insert into public.damage_status_history(report_id,status,note) values(new.id,new.status,null);
  insert into public.wg_notifications(recipient_user_id,event_type,report_id,title,message)
  select a.user_id,'damage_new',new.id,'Neue Schadensmeldung',new.title
  from public.wg_admins a join auth.users u on u.id=a.user_id where u.email_confirmed_at is not null;
 elsif new.status is distinct from old.status or new.admin_note is distinct from old.admin_note then
  insert into public.damage_status_history(report_id,status,note) values(new.id,new.status,new.admin_note);
  insert into public.wg_notifications(recipient_user_id,event_type,report_id,title,message)
  select r.user_id,'damage_status',new.id,'Schadensmeldung aktualisiert',new.title
   from public.residents r where r.id=new.resident_id and r.active and r.user_id is not null;
 end if;
 return new;
end $$;
revoke all on function wg_private.damage_notify() from public,anon,authenticated;
create trigger wg_damage_notify after insert or update on public.damage_reports
for each row execute function wg_private.damage_notify();

-- Private Storage bucket. No public links, 8 MiB per photo, image MIME allowlist.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('wg-damage-photos','wg-damage-photos',false,8388608,array['image/jpeg','image/png','image/webp']);
create function wg_private.damage_photo_access(p_report text,p_owner text,p_upload boolean)
returns boolean language sql stable security definer set search_path = '' as $$
 select exists (
  select 1 from public.damage_reports d join public.residents r on r.id=d.resident_id
  where d.id::text=p_report and r.user_id::text=p_owner
   and (
    (not p_upload and wg_private.is_admin())
    or (r.active and r.user_id=auth.uid() and (not p_upload or d.status<>'resolved'))
   )
 )
$$;
revoke all on function wg_private.damage_photo_access(text,text,boolean) from public,anon,authenticated;
grant execute on function wg_private.damage_photo_access(text,text,boolean) to authenticated;
create policy wg_damage_photo_upload on storage.objects for insert to authenticated
with check (bucket_id='wg-damage-photos' and (storage.foldername(storage.objects.name))[1]=(select auth.uid())::text
 and wg_private.damage_photo_access((storage.foldername(storage.objects.name))[2],(storage.foldername(storage.objects.name))[1],true));
create policy wg_damage_photo_read on storage.objects for select to authenticated
using (bucket_id='wg-damage-photos' and wg_private.damage_photo_access((storage.foldername(storage.objects.name))[2],(storage.foldername(storage.objects.name))[1],false));

-- The browser receives a verified prefix, not any unrelated resident identity.
create function wg_private.damage_photo_prefix(p_report_id uuid) returns text language sql stable security definer
set search_path = '' as $$
 select r.user_id::text || '/' || d.id::text
 from public.damage_reports d join public.residents r on r.id=d.resident_id
 where d.id=p_report_id and wg_private.damage_photo_access(d.id::text,r.user_id::text,false)
$$;
create function public.wg_damage_photo_prefix(p_report_id uuid) returns text language sql stable security invoker
set search_path = '' as $$ select wg_private.damage_photo_prefix(p_report_id) $$;
revoke all on function wg_private.damage_photo_prefix(uuid),public.wg_damage_photo_prefix(uuid) from public,anon,authenticated;
grant execute on function wg_private.damage_photo_prefix(uuid),public.wg_damage_photo_prefix(uuid) to authenticated;
commit;

-- Phase 3: admin management, private documents, actual proof review history.
-- Review in local tests, then deploy after phase1 and phase2.
begin;
-- Residents: admin creates inactive profiles, can edit name/room and deactivate.
-- Auth account linkage is deliberately not exposed through the client.
grant insert (name,room_number,active) on public.residents to authenticated;
grant update (name,room_number,active) on public.residents to authenticated;
alter table public.residents add constraint wg_resident_name_length check (char_length(btrim(name)) between 1 and 120) not valid;
create policy wg_admin_resident_insert on public.residents for insert to authenticated
with check ((select wg_private.is_admin()) and not active and user_id is null and not is_admin);
create policy wg_admin_resident_update on public.residents for update to authenticated
using ((select wg_private.is_admin()))
with check ((select wg_private.is_admin()) and (not active or user_id is not null));
-- Keep past and completed assignments unchanged. Clear only current/future open
-- assignments of departing/moving residents. Planning/import can refill vacancies.
create function wg_private.release_open_assignments() returns trigger language plpgsql
security invoker set search_path = '' as $$
begin
 if old.active and (not new.active or old.room_number<>new.room_number) then
  update public.cleaning_assignments set resident_id=null
   where resident_id=old.id and not completed
   and week_start>=date_trunc('week',now() at time zone 'Europe/Berlin')::date;
  update public.waste_assignments a set resident_id=null
   from public.waste_events e
   where e.id=a.waste_event_id and a.resident_id=old.id and not a.completed
   and e.collection_date>=(now() at time zone 'Europe/Berlin')::date;
 end if;
 return new;
end $$;
create trigger wg_release_open_assignments after update of room_number,active on public.residents
for each row execute function wg_private.release_open_assignments();
revoke all on function wg_private.release_open_assignments() from public,anon,authenticated;

-- Documents: archive instead of deleting, no access to archived file for tenants.
alter table public.documents add column visible boolean not null default true;
alter table public.documents add constraint wg_document_title_length check(char_length(btrim(title)) between 1 and 160) not valid;
create unique index wg_documents_path on public.documents(file_path);
grant insert (title,category,file_path) on public.documents to authenticated;
grant update (title,category,visible) on public.documents to authenticated;
drop policy wg_documents_read on public.documents;
create policy wg_documents_read on public.documents for select to authenticated
using ((select wg_private.is_admin()) or (visible and (select wg_private.is_resident())));
create policy wg_document_admin_insert on public.documents for insert to authenticated
with check ((select wg_private.is_admin()) and exists (
 select 1 from storage.objects o where o.bucket_id='wg-documents' and o.name=documents.file_path
));
create policy wg_document_admin_update on public.documents for update to authenticated
using ((select wg_private.is_admin())) with check ((select wg_private.is_admin()));
-- Private helper avoids circular RLS between document metadata and storage.
create function wg_private.can_read_document(p_path text) returns boolean language sql stable security definer
set search_path = '' as $$
 select wg_private.is_resident() and exists(select 1 from public.documents d where d.visible and d.file_path=p_path)
$$;
revoke all on function wg_private.can_read_document(text) from public,anon,authenticated;
grant execute on function wg_private.can_read_document(text) to authenticated;
drop policy wg_documents_storage_read on storage.objects;
create policy wg_documents_storage_read on storage.objects for select to authenticated
using (bucket_id='wg-documents' and ((select wg_private.is_admin()) or
 wg_private.can_read_document(storage.objects.name)));
create policy wg_documents_storage_insert on storage.objects for insert to authenticated
with check (bucket_id='wg-documents' and (select wg_private.is_admin())
 and (storage.foldername(name))[1]='docs'
 and (storage.foldername(name))[2]=(select auth.uid())::text);

-- Review outcome is readable with the shared assignment, but private comments
-- and the exact photo path are returned only to an authorized admin/resident.
alter table public.cleaning_assignments add column review_status text not null default 'pending'
 check (review_status in ('pending','approved','rejected'));
grant select(review_status) on public.cleaning_assignments to authenticated;
create table public.cleaning_reviews (
 id uuid primary key default gen_random_uuid(),
 assignment_id uuid not null references public.cleaning_assignments(id),
 decision text not null check(decision in ('approved','rejected')),
 note text check(char_length(note)<=1000),
 photo_path text,
 reviewed_by uuid not null references auth.users(id),
 reviewed_at timestamptz not null default now()
);
create index wg_reviews_assignment on public.cleaning_reviews(assignment_id,reviewed_at desc);
alter table public.cleaning_reviews enable row level security;
revoke all on public.cleaning_reviews from public,anon,authenticated;
grant select on public.cleaning_reviews to authenticated;
create policy wg_review_admin_read on public.cleaning_reviews for select to authenticated using ((select wg_private.is_admin()));

-- Reset pending review after corrected submission. Internal trigger does not grant
-- anybody direct write access to review_status.
create function wg_private.reset_review() returns trigger language plpgsql
security invoker set search_path = '' as $$
begin
 if new.completed and not old.completed then new.review_status:='pending'; end if;
 return new;
end $$;
create trigger wg_reset_review before update on public.cleaning_assignments
for each row execute function wg_private.reset_review();
revoke all on function wg_private.reset_review() from public,anon,authenticated;

create function wg_private.cleaning_detail(p_assignment_id uuid) returns jsonb language plpgsql stable security definer
set search_path = '' as $$
declare a public.cleaning_assignments%rowtype; last_review public.cleaning_reviews%rowtype;
begin
 select * into a from public.cleaning_assignments where id=p_assignment_id;
 if not found or not (wg_private.is_admin() or exists (
  select 1 from public.residents r where r.id=a.resident_id and r.active and r.user_id=auth.uid()
 )) then raise exception 'Access denied'; end if;
 select * into last_review from public.cleaning_reviews where assignment_id=a.id order by reviewed_at desc,id desc limit 1;
 return jsonb_build_object('photo_path',coalesce(a.photo_path,last_review.photo_path),'review_note',last_review.note,
  'review_status',a.review_status,'reviewed_at',last_review.reviewed_at);
end $$;
create function public.wg_cleaning_detail(p_assignment_id uuid) returns jsonb language sql stable security invoker
set search_path = '' as $$ select wg_private.cleaning_detail(p_assignment_id) $$;
revoke all on function wg_private.cleaning_detail(uuid),public.wg_cleaning_detail(uuid) from public,anon,authenticated;
grant execute on function wg_private.cleaning_detail(uuid),public.wg_cleaning_detail(uuid) to authenticated;

create function wg_private.review_cleaning(p_assignment_id uuid,p_decision text,p_note text)
returns text language plpgsql security definer set search_path = '' as $$
declare a public.cleaning_assignments%rowtype; note_value text;
begin
 if not wg_private.is_admin() then raise exception 'Admin access required'; end if;
 if p_decision is null or p_decision not in ('approved','rejected') then raise exception 'Invalid decision'; end if;
 note_value:=nullif(btrim(coalesce(p_note,'')),'');
 if char_length(note_value)>1000 or (p_decision='rejected' and note_value is null) then
  raise exception 'A reason is required for rejection (max 1000 characters)';
 end if;
 select * into a from public.cleaning_assignments where id=p_assignment_id for update;
 if not found or not a.completed or a.review_status<>'pending' then raise exception 'No pending proof'; end if;
 insert into public.cleaning_reviews(assignment_id,decision,note,photo_path,reviewed_by)
 values(a.id,p_decision,note_value,a.photo_path,auth.uid());
 if p_decision='rejected' then
  update public.cleaning_assignments set review_status='rejected',completed=false,photo_path=null where id=a.id;
 else
  update public.cleaning_assignments set review_status='approved' where id=a.id;
 end if;
 return p_decision;
end $$;
create function public.wg_review_cleaning(p_assignment_id uuid,p_decision text,p_note text default null)
returns text language sql security invoker set search_path = '' as $$
 select wg_private.review_cleaning(p_assignment_id,p_decision,p_note)
$$;
revoke all on function wg_private.review_cleaning(uuid,text,text),public.wg_review_cleaning(uuid,text,text) from public,anon,authenticated;
grant execute on function wg_private.review_cleaning(uuid,text,text),public.wg_review_cleaning(uuid,text,text) to authenticated;
commit;

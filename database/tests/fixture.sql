-- Minimal local emulation of existing Supabase tables and Auth/Storage roles.
-- All identities are synthetic; no production data is copied.
create role anon nologin;
create role authenticated nologin;
create schema auth;
create schema storage;
create table auth.users(id uuid primary key,email_confirmed_at timestamptz);
create function auth.uid() returns uuid language sql stable as $$
 select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$$;
grant usage on schema auth,storage to anon,authenticated;
grant execute on function auth.uid() to anon,authenticated;
create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
insert into storage.buckets(id,name,public) values ('cleaning-photos','cleaning-photos',false),('wg-documents','wg-documents',false);
create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text references storage.buckets(id),name text,unique(bucket_id,name));
create function storage.foldername(name text) returns text[] language sql immutable as $$
 select case when cardinality(string_to_array(name,'/'))>1 then (string_to_array(name,'/'))[1:cardinality(string_to_array(name,'/'))-1] else array[]::text[] end
$$;
alter table storage.objects enable row level security;
grant select,insert,update,delete on storage.objects to authenticated,anon;
create table public.residents(id uuid primary key default gen_random_uuid(),user_id uuid unique references auth.users(id),name text not null,room_number integer not null check(room_number between 1 and 3),is_admin boolean not null default false,active boolean not null default true,created_at timestamptz default now());
create table public.cleaning_tasks(id uuid primary key default gen_random_uuid(),title text not null,description text,area text not null,requires_photo boolean not null default true,active boolean not null default true,created_at timestamptz default now());
create table public.cleaning_assignments(id uuid primary key default gen_random_uuid(),task_id uuid not null references public.cleaning_tasks(id),resident_id uuid references public.residents(id),week_start date not null,completed boolean not null default false,completed_at timestamptz,photo_path text,created_at timestamptz default now(),unique(task_id,week_start));
create table public.waste_events(id uuid primary key default gen_random_uuid(),waste_type text not null,collection_date date not null,address text not null default 'Dammstraße 69, Heilbronn',notes text,created_at timestamptz default now(),unique(waste_type,collection_date));
create table public.waste_assignments(id uuid primary key default gen_random_uuid(),waste_event_id uuid unique not null references public.waste_events(id),resident_id uuid references public.residents(id),completed boolean not null default false,completed_at timestamptz,created_at timestamptz default now());
create table public.documents(id uuid primary key default gen_random_uuid(),title text not null,category text,file_path text not null,uploaded_by uuid references public.residents(id),created_at timestamptz default now());
alter table residents enable row level security;
alter table cleaning_tasks enable row level security;
alter table cleaning_assignments enable row level security;
alter table waste_events enable row level security;
alter table waste_assignments enable row level security;
alter table documents enable row level security;
grant all on all tables in schema public to anon,authenticated;
create policy residents_read on residents for select to authenticated using(true);
create policy cleaning_tasks_read on cleaning_tasks for select to authenticated using(true);
create policy cleaning_assignments_read on cleaning_assignments for select to authenticated using(true);
create policy resident_update_cleaning on cleaning_assignments for update to authenticated using(resident_id in(select id from residents where user_id=auth.uid())) with check(resident_id in(select id from residents where user_id=auth.uid()));
create policy waste_events_read on waste_events for select to authenticated using(true);
create policy waste_assignments_read on waste_assignments for select to authenticated using(true);
create policy resident_update_waste on waste_assignments for update to authenticated using(resident_id in(select id from residents where user_id=auth.uid())) with check(resident_id in(select id from residents where user_id=auth.uid()));
create policy documents_read on documents for select to authenticated using(true);
insert into auth.users values ('00000000-0000-0000-0000-000000000001',now()),('00000000-0000-0000-0000-000000000002',now()),('00000000-0000-0000-0000-000000000003',now()),('00000000-0000-0000-0000-000000000004',now()),('00000000-0000-0000-0000-000000000005',null);
insert into residents(id,user_id,name,room_number,active) values
 ('10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','Test A',1,true),
 ('10000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000002','Test B',2,true),
 ('10000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000004','Inactive Test',3,false);
insert into cleaning_tasks(title,area) values ('Bad & Gäste-WC reinigen','Bad'),('Küche reinigen','Küche'),('Flur & Müll','Flur');

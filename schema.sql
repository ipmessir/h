-- هم‌دان، مرحله ۲: کد ورود کلاس، نام مدرس، درخواست عضویت امن.
-- بعد از schema.sql اجرا شود. اطلاعات موجود حذف نمی‌شود.

alter table public.classes add column if not exists join_code text;
update public.classes set join_code = upper(substr(md5(random()::text || id::text), 1, 8)) where join_code is null;
alter table public.classes alter column join_code set not null;
alter table public.classes alter column join_code set default upper(substr(md5(random()::text || clock_timestamp()::text), 1, 8));
create unique index if not exists classes_join_code_key on public.classes (join_code);
alter table public.classes add column if not exists owner_name text not null default '';

create or replace function public.set_owner_name() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.owner_name := coalesce((select name from profiles where id = new.owner), '');
  return new;
end $$;

drop trigger if exists classes_owner_name on public.classes;
create trigger classes_owner_name before insert on public.classes
for each row execute function public.set_owner_name();

-- عضویت فقط از مسیر تابع امن زیر
drop policy if exists member_join on public.class_members;
revoke insert on public.class_members from authenticated, anon;

create or replace function public.request_join(code text) returns text
language plpgsql security definer set search_path = public as $$
declare c classes; s text;
begin
  if auth.uid() is null then return 'auth'; end if;
  select * into c from classes where join_code = upper(trim(code)) and not archived;
  if not found then return 'not_found'; end if;
  if c.owner = auth.uid() then return 'owner'; end if;
  select status into s from class_members where class_id = c.id and user_id = auth.uid();
  if s is not null then return s; end if;
  if c.capacity is not null and (select count(*) from class_members where class_id = c.id and status = 'approved') >= c.capacity then
    return 'full';
  end if;
  insert into class_members (class_id, user_id) values (c.id, auth.uid());
  return 'pending';
end $$;

revoke execute on function public.request_join(text) from public, anon;
grant execute on function public.request_join(text) to authenticated;

-- مدرس نام اعضای کلاس خودش را ببیند
create or replace function public.shares_class_owner(p uuid) returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from class_members m join classes c on c.id = m.class_id where m.user_id = p and c.owner = auth.uid()) $$;

drop policy if exists profile_read_members on public.profiles;
create policy profile_read_members on public.profiles for select to authenticated
  using (public.shares_class_owner(id));

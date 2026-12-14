-- هم‌دان: پایگاه داده. کل این فایل را یک‌بار در Supabase > SQL Editor اجرا کنید.

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null default '',
  role text not null default 'student'
    check (role in ('student','university_student','professor','teacher','instructor','admin')),
  created_at timestamptz not null default now()
);

create table public.classes (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 2 and 120),
  subject text,
  level text,
  description text,
  starts_at timestamptz,
  capacity int check (capacity is null or capacity > 0),
  is_public boolean not null default true,
  archived boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.class_members (
  class_id uuid references public.classes(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','approved')),
  joined_at timestamptz not null default now(),
  primary key (class_id, user_id)
);

create index on public.classes (is_public, starts_at);
create index on public.class_members (user_id);

-- ساخت خودکار پروفایل هنگام ثبت‌نام (نقش مدیر از این مسیر قابل انتخاب نیست)
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare r text := coalesce(new.raw_user_meta_data->>'role', 'student');
begin
  if r not in ('student','university_student','professor','teacher','instructor') then r := 'student'; end if;
  insert into public.profiles (id, name, role)
  values (new.id, left(coalesce(new.raw_user_meta_data->>'name', ''), 100), r);
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
for each row execute function public.handle_new_user();

-- توابع کمکی برای دسترسی (جلوگیری از حلقه بین جدول‌ها)
create function public.owns_class(c uuid) returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from classes where id = c and owner = auth.uid()) $$;

create function public.is_member(c uuid) returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from class_members where class_id = c and user_id = auth.uid() and status = 'approved') $$;

create function public.is_teacher() returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from profiles where id = auth.uid() and role in ('professor','teacher','instructor','admin')) $$;

create function public.is_admin() returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from profiles where id = auth.uid() and role = 'admin') $$;

-- سطح دسترسی
alter table public.profiles enable row level security;
alter table public.classes enable row level security;
alter table public.class_members enable row level security;

revoke update on public.profiles from authenticated, anon;
grant update (name) on public.profiles to authenticated;

create policy "profile_read" on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin());
create policy "profile_edit" on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

create policy "class_read" on public.classes for select
  using (is_public or owner = auth.uid() or public.is_member(id) or public.is_admin());
create policy "class_create" on public.classes for insert to authenticated
  with check (owner = auth.uid() and public.is_teacher());
create policy "class_edit" on public.classes for update to authenticated
  using (owner = auth.uid() or public.is_admin()) with check (owner = auth.uid() or public.is_admin());
create policy "class_delete" on public.classes for delete to authenticated
  using (owner = auth.uid() or public.is_admin());

create policy "member_read" on public.class_members for select to authenticated
  using (user_id = auth.uid() or public.owns_class(class_id) or public.is_admin());
create policy "member_join" on public.class_members for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending');
create policy "member_manage" on public.class_members for update to authenticated
  using (public.owns_class(class_id)) with check (public.owns_class(class_id));
create policy "member_remove" on public.class_members for delete to authenticated
  using (user_id = auth.uid() or public.owns_class(class_id));

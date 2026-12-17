-- هم‌دان، مرحله ۳: اطلاعیه‌ها و تکالیف کلاس. بعد از update-2.sql اجرا شود.
-- اطلاعات موجود حذف نمی‌شود.

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null references public.classes(id) on delete cascade,
  author uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 2 and 150),
  body text not null default '' check (char_length(body) <= 4000),
  created_at timestamptz not null default now()
);
create index if not exists announcements_class_idx on public.announcements (class_id, created_at desc);

create table if not exists public.assignments (
  id uuid primary key default gen_random_uuid(),
  seq bigint generated always as identity unique,
  class_id uuid not null references public.classes(id) on delete cascade,
  title text not null check (char_length(title) between 2 and 150),
  description text not null default '' check (char_length(description) <= 4000),
  due_at timestamptz,
  max_score numeric not null default 20 check (max_score > 0 and max_score <= 1000),
  created_at timestamptz not null default now()
);
create index if not exists assignments_class_idx on public.assignments (class_id, created_at desc);

create table if not exists public.assignment_submissions (
  assignment_id uuid not null references public.assignments(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  answer text not null default '' check (char_length(answer) <= 8000),
  submitted_at timestamptz not null default now(),
  score numeric check (score >= 0),
  feedback text check (char_length(feedback) <= 2000),
  graded_at timestamptz,
  primary key (assignment_id, student_id)
);

alter table public.announcements enable row level security;
alter table public.assignments enable row level security;
alter table public.assignment_submissions enable row level security;

create or replace function public.owns_assignment(a uuid) returns boolean
language sql stable security definer set search_path = public as
$$ select exists (select 1 from assignments s join classes c on c.id = s.class_id where s.id = a and c.owner = auth.uid()) $$;

drop policy if exists ann_read on public.announcements;
drop policy if exists ann_add on public.announcements;
drop policy if exists ann_del on public.announcements;
create policy ann_read on public.announcements for select to authenticated
  using (public.owns_class(class_id) or public.is_member(class_id) or public.is_admin());
create policy ann_add on public.announcements for insert to authenticated
  with check (public.owns_class(class_id) and author = auth.uid());
create policy ann_del on public.announcements for delete to authenticated
  using (public.owns_class(class_id));

drop policy if exists asg_read on public.assignments;
drop policy if exists asg_add on public.assignments;
drop policy if exists asg_del on public.assignments;
create policy asg_read on public.assignments for select to authenticated
  using (public.owns_class(class_id) or public.is_member(class_id) or public.is_admin());
create policy asg_add on public.assignments for insert to authenticated
  with check (public.owns_class(class_id));
create policy asg_del on public.assignments for delete to authenticated
  using (public.owns_class(class_id));

-- پاسخ‌ها فقط از مسیر توابع امن نوشته می‌شوند
revoke insert, update, delete on public.assignment_submissions from authenticated, anon;
drop policy if exists sub_read on public.assignment_submissions;
create policy sub_read on public.assignment_submissions for select to authenticated
  using (student_id = auth.uid() or public.owns_assignment(assignment_id) or public.is_admin());

create or replace function public.submit_assignment(aid uuid, ans text) returns text
language plpgsql security definer set search_path = public as $$
declare a assignments; s assignment_submissions;
begin
  select * into a from assignments where id = aid;
  if not found then return 'not_found'; end if;
  if not exists (select 1 from class_members where class_id = a.class_id and user_id = auth.uid() and status = 'approved') then
    return 'forbidden';
  end if;
  if a.due_at is not null and now() > a.due_at then return 'late'; end if;
  select * into s from assignment_submissions where assignment_id = aid and student_id = auth.uid();
  if found and s.graded_at is not null then return 'graded'; end if;
  insert into assignment_submissions (assignment_id, student_id, answer)
  values (aid, auth.uid(), left(coalesce(ans, ''), 8000))
  on conflict (assignment_id, student_id) do update set answer = excluded.answer, submitted_at = now();
  return 'ok';
end $$;

create or replace function public.grade_submission(aid uuid, sid uuid, sc numeric, fb text) returns text
language plpgsql security definer set search_path = public as $$
declare a assignments;
begin
  select * into a from assignments where id = aid;
  if not found then return 'not_found'; end if;
  if not exists (select 1 from classes where id = a.class_id and owner = auth.uid()) then return 'forbidden'; end if;
  if sc is null or sc < 0 or sc > a.max_score then return 'invalid'; end if;
  update assignment_submissions set score = sc, feedback = left(fb, 2000), graded_at = now()
  where assignment_id = aid and student_id = sid;
  if not found then return 'not_found'; end if;
  return 'ok';
end $$;

revoke execute on function public.submit_assignment(uuid, text) from public, anon;
revoke execute on function public.grade_submission(uuid, uuid, numeric, text) from public, anon;
grant execute on function public.submit_assignment(uuid, text) to authenticated;
grant execute on function public.grade_submission(uuid, uuid, numeric, text) to authenticated;

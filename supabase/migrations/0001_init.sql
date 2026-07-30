-- Records / Insights / Goals persistence + gamification schema.
-- Run once in the Supabase SQL editor (or via `supabase db push`).
--
-- Keep the badge and challenge seeds in sync with
-- lib/data/in_memory_repository.dart (kBadgeCatalog / kChallengeCatalog).

-- ---------------------------------------------------------------------------
-- profiles: one row per auth user, created automatically on signup.
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text,
  xp integer not null default 0,
  level integer not null default 1,
  current_streak integer not null default 0,
  longest_streak integer not null default 0,
  last_active_date date,
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "profiles select own" on public.profiles
  for select using (auth.uid() = id);
create policy "profiles insert own" on public.profiles
  for insert with check (auth.uid() = id);
create policy "profiles update own" on public.profiles
  for update using (auth.uid() = id);

-- Auto-create a profile row when a user signs up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, new.raw_user_meta_data ->> 'display_name')
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- sessions: one row per completed set (End Set). Per-set aggregates only —
-- no row-per-rep.
-- ---------------------------------------------------------------------------
create table if not exists public.sessions (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  exercise text not null check (exercise in ('squat', 'pushup', 'deadlift')),
  reps integer not null,
  good_reps integer not null default 0,
  form_score real not null default 0,
  avg_primary_angle real,
  depth_variance real,
  avg_tempo_seconds real,
  avg_symmetry real,
  duration_seconds integer not null default 0,
  points_earned integer not null default 0,
  started_at timestamptz not null,
  ended_at timestamptz not null,
  created_at timestamptz not null default now()
);

create index if not exists sessions_user_exercise_idx
  on public.sessions (user_id, exercise);
create index if not exists sessions_user_created_idx
  on public.sessions (user_id, created_at desc);

alter table public.sessions enable row level security;

create policy "sessions select own" on public.sessions
  for select using (auth.uid() = user_id);
create policy "sessions insert own" on public.sessions
  for insert with check (auth.uid() = user_id);

-- ---------------------------------------------------------------------------
-- goals
-- ---------------------------------------------------------------------------
create table if not exists public.goals (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  exercise text not null check (exercise in ('squat', 'pushup', 'deadlift')),
  title text not null,
  target_reps integer not null check (target_reps > 0),
  current_reps integer not null default 0,
  completed boolean not null default false,
  completed_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists goals_user_idx on public.goals (user_id);

alter table public.goals enable row level security;

create policy "goals select own" on public.goals
  for select using (auth.uid() = user_id);
create policy "goals insert own" on public.goals
  for insert with check (auth.uid() = user_id);
create policy "goals update own" on public.goals
  for update using (auth.uid() = user_id);
create policy "goals delete own" on public.goals
  for delete using (auth.uid() = user_id);

-- ---------------------------------------------------------------------------
-- badges (catalog, read-only) + user_badges
-- ---------------------------------------------------------------------------
create table if not exists public.badges (
  key text primary key,
  title text not null,
  description text not null default '',
  icon text not null default 'emoji_events',
  xp_reward integer not null default 0
);

alter table public.badges enable row level security;

create policy "badges readable" on public.badges
  for select using (auth.role() = 'authenticated');

create table if not exists public.user_badges (
  user_id uuid not null references auth.users (id) on delete cascade,
  badge_key text not null references public.badges (key),
  earned_at timestamptz not null default now(),
  primary key (user_id, badge_key)
);

alter table public.user_badges enable row level security;

create policy "user_badges select own" on public.user_badges
  for select using (auth.uid() = user_id);
create policy "user_badges insert own" on public.user_badges
  for insert with check (auth.uid() = user_id);

-- ---------------------------------------------------------------------------
-- challenges (catalog, read-only) + user_challenge_progress
-- ---------------------------------------------------------------------------
create table if not exists public.challenges (
  key text primary key,
  title text not null,
  description text not null default '',
  cadence text not null check (cadence in ('daily', 'weekly')),
  metric text not null check (metric in ('reps', 'sets', 'good_reps', 'exercises')),
  target integer not null check (target > 0),
  xp_reward integer not null default 0
);

alter table public.challenges enable row level security;

create policy "challenges readable" on public.challenges
  for select using (auth.role() = 'authenticated');

create table if not exists public.user_challenge_progress (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  challenge_key text not null references public.challenges (key),
  period_start date not null,
  progress integer not null default 0,
  completed boolean not null default false,
  completed_at timestamptz,
  unique (user_id, challenge_key, period_start)
);

alter table public.user_challenge_progress enable row level security;

create policy "challenge_progress select own" on public.user_challenge_progress
  for select using (auth.uid() = user_id);
create policy "challenge_progress insert own" on public.user_challenge_progress
  for insert with check (auth.uid() = user_id);
create policy "challenge_progress update own" on public.user_challenge_progress
  for update using (auth.uid() = user_id);

-- ---------------------------------------------------------------------------
-- Seeds (match kBadgeCatalog / kChallengeCatalog in the app)
-- ---------------------------------------------------------------------------
insert into public.badges (key, title, description, icon, xp_reward) values
  ('first_set', 'First Set', 'Complete your first set', 'play_arrow', 25),
  ('reps_100', 'Century', 'Reach 100 total reps', 'looks_one', 25),
  ('reps_500', 'Five Hundred', 'Reach 500 total reps', 'military_tech', 50),
  ('streak_7', 'On Fire', 'Keep a 7-day streak', 'local_fire_department', 75),
  ('perfect_form', 'Perfect Form', 'Finish a set of 8+ reps with 100% good form', 'verified', 50),
  ('three_exercises', 'Well Rounded', 'Train all three exercises', 'fitness_center', 40),
  ('first_goal', 'Goal Getter', 'Complete your first goal', 'flag', 50),
  ('level_5', 'Level 5', 'Reach level 5', 'star', 50)
on conflict (key) do nothing;

insert into public.challenges (key, title, description, cadence, metric, target, xp_reward) values
  ('daily_reps_30', 'Daily Grind', 'Do 30 reps today', 'daily', 'reps', 30, 30),
  ('daily_sets_3', 'Triple Set', 'Complete 3 sets today', 'daily', 'sets', 3, 30),
  ('daily_good_reps_15', 'Clean Reps', 'Do 15 good-form reps today', 'daily', 'good_reps', 15, 30),
  ('weekly_reps_200', 'Weekly Volume', 'Do 200 reps this week', 'weekly', 'reps', 200, 100),
  ('weekly_sets_10', 'Weekly Routine', 'Complete 10 sets this week', 'weekly', 'sets', 10, 100),
  ('weekly_all_exercises', 'Full Spectrum', 'Train all 3 exercises this week', 'weekly', 'exercises', 3, 100)
on conflict (key) do nothing;

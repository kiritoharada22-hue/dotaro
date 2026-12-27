-- Tempo Cloud Sync & Sharing Schema for Supabase (PostgreSQL)
-- Paste into Supabase Dashboard -> SQL Editor -> Run

create table if not exists public.tempo_items (
  id text primary key,
  user_id uuid references auth.users(id) on delete cascade,
  workspace_key text not null default 'default',
  type text not null check (type in ('schedule', 'deadline', 'routine')),
  title text not null,
  notes text not null default '',
  start_at timestamptz,
  end_at timestamptz,
  due_at timestamptz,
  start_by_at timestamptz,
  repeat_rule_json text not null default '{}',
  priority integer not null default 1,
  status text not null default 'active',
  snoozed_until timestamptz,
  subtasks_json text not null default '[]',
  routine_steps_json text not null default '[]',
  links_json text not null default '[]',
  attachments_json text not null default '[]',
  location_json text,
  external_calendar_id text,
  extra_json text not null default '{}',
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

alter table public.tempo_items add column if not exists extra_json text not null default '{}';

create table if not exists public.tempo_completions (
  id text primary key,
  user_id uuid references auth.users(id) on delete cascade,
  workspace_key text not null default 'default',
  item_id text not null,
  date_key text not null,
  state text not null check (state in ('done', 'skipped', 'removed')),
  completed_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.tempo_shares (
  share_code text primary key,
  title text not null,
  payload_json text not null,
  created_at timestamptz not null default now()
);

create index if not exists idx_tempo_items_workspace on public.tempo_items (workspace_key, updated_at);
create index if not exists idx_tempo_completions_workspace on public.tempo_completions (workspace_key, date_key);

-- Row Level Security (enable and tune for authenticated single-user or personal workspace key)
alter table public.tempo_items enable row level security;
alter table public.tempo_completions enable row level security;
alter table public.tempo_shares enable row level security;

-- Authenticated user policies
create policy "Users manage own items" on public.tempo_items
  for all using (auth.uid() = user_id or user_id is null)
  with check (auth.uid() = user_id or user_id is null);

create policy "Users manage own completions" on public.tempo_completions
  for all using (auth.uid() = user_id or user_id is null)
  with check (auth.uid() = user_id or user_id is null);

create policy "Anyone can read shared snapshots by code" on public.tempo_shares
  for select using (true);

create policy "Anyone can create shared snapshots" on public.tempo_shares
  for insert with check (true);

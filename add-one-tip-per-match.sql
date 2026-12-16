-- Match tips 💡: one tip per player per match (added 2026-12-16, owner's rule).
--
-- take_match_tip(match_id) -> the tip's text, or null when there's no tip yet
--   The first call picks a random tip from match_tips() and stores it for the
--   player (match_tip_taken). Every later call returns that same tip, on any
--   device. A new tip is only handed out before kickoff. When nothing is
--   available yet nothing is stored, so the player can still get one later.
--   "N players already predicted" is only picked when it's the only tip.
-- match_tips() lists every tip, so players can no longer call it themselves
-- (that would get around the rule); same for the background job's function.
-- Safe to re-run.

begin;

create table if not exists match_tip_taken (
  user_id uuid not null references users(id) on delete cascade,
  match_id uuid not null references matches(id) on delete cascade,
  kind text not null,
  text text not null,
  taken_at timestamptz not null default now(),
  primary key (user_id, match_id)
);
alter table match_tip_taken enable row level security;  -- no policies: only via take_match_tip()

create or replace function take_match_tip(p_match_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_tip jsonb;
  v_text text;
begin
  if v_uid is null then
    return null;
  end if;

  select text into v_text from match_tip_taken where user_id = v_uid and match_id = p_match_id;
  if found then
    return v_text;
  end if;

  if not exists (select 1 from matches where id = p_match_id and kickoff_at > now()) then
    return null;
  end if;

  select t into v_tip
  from jsonb_array_elements(match_tips(p_match_id)) t
  order by (t ->> 'kind' = 'count'), random()
  limit 1;
  if v_tip is null then
    return null;
  end if;

  -- Two taps at once: the first one stored wins, and both get it.
  insert into match_tip_taken (user_id, match_id, kind, text)
  values (v_uid, p_match_id, v_tip ->> 'kind', v_tip ->> 'text')
  on conflict (user_id, match_id) do nothing;

  select text into v_text from match_tip_taken where user_id = v_uid and match_id = p_match_id;
  return v_text;
end;
$$;

revoke all on function take_match_tip(uuid) from public, anon;
grant execute on function take_match_tip(uuid) to authenticated;
revoke all on function match_tips(uuid) from public, anon, authenticated;
revoke all on function tips_h2h_tick() from public, anon, authenticated;

commit;

-- Check: players may call take_match_tip (true) but not match_tips (false).
select has_function_privilege('authenticated', 'take_match_tip(uuid)', 'execute') as can_take_tip,
       has_function_privilege('authenticated', 'match_tips(uuid)', 'execute') as can_list_all_tips;

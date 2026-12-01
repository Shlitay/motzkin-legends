-- "My season" card + milestone road (added 2026-12-01, owner's request).
-- Personal only: every function reads auth.uid() and returns the caller's
-- own numbers (plus league-wide averages, never another player's rows).
--
--   my_season_stats(season_id)  -> jsonb for the /my-season screen and the
--                                  profile card (null = current season).
--   my_milestone_status()        -> current season's bullseye / towards
--                                  counts + the milestone levels already
--                                  celebrated (for the popup).
--   mark_my_milestones_seen(...) -> remembers the celebrated levels so each
--                                  popup shows once.
--
-- Counting rules (owner, 2026-12-01):
--   * per season;
--   * only finished matches (is_final) in rounds the player was approved for;
--   * bullseye = exact score; towards = right result, NOT exact. The two are
--     separate: a bullseye never also counts on the towards track;
--   * milestone every 5 bullseyes and every 10 towards.
--
-- Safe to re-run.

begin;

create table if not exists milestone_seen (
  user_id uuid not null references users(id) on delete cascade,
  season_id uuid not null references seasons(id) on delete cascade,
  exact_level int not null default 0,
  towards_level int not null default 0,
  updated_at timestamptz not null default now(),
  primary key (user_id, season_id)
);

-- No policies: only reachable through the security definer functions below.
alter table milestone_seen enable row level security;

-- 1) my_season_stats ---------------------------------------------------------
create or replace function my_season_stats(p_season_id uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_season uuid := coalesce(p_season_id, current_season_id());
  v_result jsonb;
begin
  if v_uid is null then
    return null;
  end if;

  with
  israeli(team) as (values
    ('בית"ר ירושלים'), ('בני סכנין'), ('הפועל באר שבע'), ('הפועל חיפה'),
    ('הפועל קריית שמונה'), ('הפועל ירושלים'), ('הפועל פתח תקווה'),
    ('הפועל רמת גן'), ('הפועל תל אביב'), ('עירוני טבריה'), ('מכבי חיפה'),
    ('מכבי פתח תקווה'), ('מכבי נתניה'), ('מכבי תל אביב')
  ),
  -- Every approved player's predictions on this season's finished matches.
  allp as (
    select p.user_id, p.pred_home_score as ph, p.pred_away_score as pa,
           m.home_team, m.away_team, m.home_score as hs, m.away_score as aw,
           m.is_main_event,
           (m.home_team in (select team from israeli) and m.away_team in (select team from israeli)) as il,
           case
             when p.pred_home_score = m.home_score and p.pred_away_score = m.away_score then 'exact'
             when sign(p.pred_home_score - p.pred_away_score) = sign(m.home_score - m.away_score) then 'towards'
             else 'miss'
           end as kind
    from predictions p
    join matches m on m.id = p.match_id
    join rounds r on r.id = m.round_id
    join round_participation rp
      on rp.round_id = r.id and rp.user_id = p.user_id and rp.payment_status = 'approved'
    where r.season_id = v_season
      and m.is_final
      and m.home_score is not null
      and m.away_score is not null
  ),
  mine as (select * from allp where user_id = v_uid),
  -- Finished rounds of the season, approved players only.
  fin as (
    select rp.user_id, r.round_number, rp.rank, rp.total_points,
           rp.exact_score_count, rp.correct_result_count, r.id as round_id
    from round_participation rp
    join rounds r on r.id = rp.round_id
    where r.season_id = v_season
      and r.status = 'finished'
      and rp.payment_status = 'approved'
  )
  select jsonb_build_object(
    'season_id', v_season,
    'season_name', (select name from seasons where id = v_season),
    'seasons', (
      select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name) order by s.start_date desc nulls last), '[]'::jsonb)
      from seasons s
      where s.id = current_season_id()
         or exists (
           select 1 from round_participation rp join rounds r on r.id = rp.round_id
           where rp.user_id = v_uid and rp.payment_status = 'approved' and r.season_id = s.id
         )
    ),
    'matches', (select count(*) from mine),
    'exact', (select count(*) from mine where kind = 'exact'),
    'towards', (select count(*) from mine where kind = 'towards'),
    'miss', (select count(*) from mine where kind = 'miss'),
    'league_matches', (select count(*) from allp),
    'league_exact', (select count(*) from allp where kind = 'exact'),
    'league_towards', (select count(*) from allp where kind = 'towards'),
    'league_avg_round_points', (select round(avg(total_points)::numeric, 1) from fin),
    'rounds', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'round', f.round_number,
        'rank', f.rank,
        'points', f.total_points,
        'exact', f.exact_score_count,
        'towards', f.correct_result_count,
        'players', (select count(*) from fin f2 where f2.round_id = f.round_id)
      ) order by f.round_number), '[]'::jsonb)
      from fin f
      where f.user_id = v_uid
    ),
    'teams', (
      select coalesce(jsonb_agg(jsonb_build_object('team', t.team, 'n', t.n, 'scored', t.scored)), '[]'::jsonb)
      from (
        select team, count(*) as n, count(*) filter (where kind <> 'miss') as scored
        from mine, unnest(array[home_team, away_team]) as team
        group by team
      ) t
    ),
    'fav_score', (
      select jsonb_build_object('hi', hi, 'lo', lo, 'n', n, 'exact', ex)
      from (
        select greatest(ph, pa) as hi, least(ph, pa) as lo, count(*) as n,
               count(*) filter (where kind = 'exact') as ex
        from mine
        group by 1, 2
        order by n desc, ex desc
        limit 1
      ) f
    ),
    'main', (
      select jsonb_build_object(
        'n', count(*),
        'scored', count(*) filter (where kind <> 'miss'),
        'exact', count(*) filter (where kind = 'exact'))
      from mine where is_main_event
    ),
    'israeli', (
      select jsonb_build_object('n', count(*), 'scored', count(*) filter (where kind <> 'miss'))
      from mine where il
    ),
    'europe', (
      select jsonb_build_object('n', count(*), 'scored', count(*) filter (where kind <> 'miss'))
      from mine where not il
    ),
    'bias', (
      select jsonb_build_object(
        'pred_home', count(*) filter (where ph > pa),
        'pred_draw', count(*) filter (where ph = pa),
        'pred_away', count(*) filter (where ph < pa),
        'real_home', count(*) filter (where hs > aw),
        'real_draw', count(*) filter (where hs = aw),
        'real_away', count(*) filter (where hs < aw))
      from mine
    ),
    'exact_seen', coalesce((select exact_level from milestone_seen where user_id = v_uid and season_id = v_season), 0),
    'towards_seen', coalesce((select towards_level from milestone_seen where user_id = v_uid and season_id = v_season), 0)
  )
  into v_result;

  return v_result;
end;
$$;

revoke all on function my_season_stats(uuid) from public;
grant execute on function my_season_stats(uuid) to authenticated;

-- 2) my_milestone_status -----------------------------------------------------
-- Cheap version for the popup check on every page load.
create or replace function my_milestone_status()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select case when auth.uid() is null then null else jsonb_build_object(
    'season_id', s.id,
    'season_name', s.name,
    'exact', coalesce(c.exact, 0),
    'towards', coalesce(c.towards, 0),
    'matches', coalesce(c.n, 0),
    'exact_seen', coalesce(ms.exact_level, 0),
    'towards_seen', coalesce(ms.towards_level, 0)
  ) end
  from seasons s
  left join lateral (
    select
      count(*) as n,
      count(*) filter (where p.pred_home_score = m.home_score and p.pred_away_score = m.away_score) as exact,
      count(*) filter (
        where not (p.pred_home_score = m.home_score and p.pred_away_score = m.away_score)
          and sign(p.pred_home_score - p.pred_away_score) = sign(m.home_score - m.away_score)
      ) as towards
    from predictions p
    join matches m on m.id = p.match_id
    join rounds r on r.id = m.round_id
    join round_participation rp
      on rp.round_id = r.id and rp.user_id = p.user_id and rp.payment_status = 'approved'
    where p.user_id = auth.uid()
      and r.season_id = s.id
      and m.is_final
      and m.home_score is not null
      and m.away_score is not null
  ) c on true
  left join milestone_seen ms on ms.user_id = auth.uid() and ms.season_id = s.id
  where s.id = current_season_id()
$$;

revoke all on function my_milestone_status() from public;
grant execute on function my_milestone_status() to authenticated;

-- 3) mark_my_milestones_seen -------------------------------------------------
-- Only ever moves the levels up.
create or replace function mark_my_milestones_seen(p_season_id uuid, p_exact_level int, p_towards_level int)
returns void
language sql
security definer
set search_path = public
as $$
  insert into milestone_seen (user_id, season_id, exact_level, towards_level)
  select auth.uid(), p_season_id, greatest(p_exact_level, 0), greatest(p_towards_level, 0)
  where auth.uid() is not null
  on conflict (user_id, season_id) do update
  set exact_level = greatest(milestone_seen.exact_level, excluded.exact_level),
      towards_level = greatest(milestone_seen.towards_level, excluded.towards_level),
      updated_at = now();
$$;

revoke all on function mark_my_milestones_seen(uuid, int, int) from public;
grant execute on function mark_my_milestones_seen(uuid, int, int) to authenticated;

commit;

-- Check (run as the owner in the SQL editor auth.uid() is null, so this just
-- confirms the functions exist):
select proname from pg_proc
where proname in ('my_season_stats', 'my_milestone_status', 'mark_my_milestones_seen');

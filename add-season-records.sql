-- "שיאי העונה" on /stats (added 2026-12-07, owner's request): the best single
-- round of the season, league-wide, in three categories:
--   exact   = most bullseyes in one round (exact_score_count)
--   towards = most "towards" in one round (correct_result_count: right
--             result but not the exact score, as everywhere in the app)
--   points  = most points in one round (total_points)
-- Finished rounds of the season, approved players only. Every player tied on
-- the top value is listed, each with the round it was set in.
--
-- season_records(p_season_id default current season) -> jsonb
--   {exact|towards|points: {value, holders: [{name, avatar, round}]}}
-- A category with no finished rounds yet has value null and no holders.
-- Safe to re-run.

begin;

create or replace function season_records(p_season_id uuid default null)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with rows as (
    select coalesce(u.nickname, u.full_name) as name, u.avatar, r.round_number as round,
      rp.exact_score_count as exact, rp.correct_result_count as towards, rp.total_points as points
    from round_participation rp
    join rounds r on r.id = rp.round_id
      and r.season_id = coalesce(p_season_id, current_season_id())
      and r.status = 'finished'
    join users u on u.id = rp.user_id
    where rp.payment_status = 'approved'
  ),
  best as (
    select max(exact) as exact, max(towards) as towards, max(points) as points from rows
  )
  select jsonb_build_object(
    'exact', jsonb_build_object(
      'value', b.exact,
      'holders', (select coalesce(jsonb_agg(jsonb_build_object('name', x.name, 'avatar', x.avatar, 'round', x.round) order by x.round, x.name), '[]'::jsonb)
                  from rows x where b.exact > 0 and x.exact = b.exact)),
    'towards', jsonb_build_object(
      'value', b.towards,
      'holders', (select coalesce(jsonb_agg(jsonb_build_object('name', x.name, 'avatar', x.avatar, 'round', x.round) order by x.round, x.name), '[]'::jsonb)
                  from rows x where b.towards > 0 and x.towards = b.towards)),
    'points', jsonb_build_object(
      'value', b.points,
      'holders', (select coalesce(jsonb_agg(jsonb_build_object('name', x.name, 'avatar', x.avatar, 'round', x.round) order by x.round, x.name), '[]'::jsonb)
                  from rows x where b.points > 0 and x.points = b.points))
  )
  from best b;
$$;

grant execute on function season_records(uuid) to authenticated;

commit;

-- Check: the current season's records.
select season_records();

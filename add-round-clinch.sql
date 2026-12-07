-- Round winner decided early (added 2026-12-07, owner's request): with matches
-- still to play, the leader may already be uncatchable. /leaderboard then
-- marks them as the round's winner.
--
-- round_clinch(round_id) -> jsonb or null
--   Only for a round in progress (status 'locked'). Players: everyone in the
--   round except rejected ones (the same set recompute_round_standings ranks).
--   secured = points from FINAL matches only (a live match's points can still
--             change, so they don't count yet).
--   ceiling = secured + the most each player could still get from every
--             match that isn't final: their prediction coming true exactly
--             (draw_hit_points for a predicted draw, win_hit_points for a
--             predicted win, from the latest scoring_rules); 0 with no
--             prediction.
--   The leader on secured points has clinched when their secured points are
--   STRICTLY above every other player's ceiling (a possible tie goes to the
--   tiebreakers, so it doesn't count as decided). Returns
--   {user_id, name, secured, best_rival_ceiling, matches_left}, or null.
-- Safe to re-run.

begin;

create or replace function round_clinch(p_round_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with rules as (
    select win_hit_points as win_hit, draw_hit_points as draw_hit
    from scoring_rules order by effective_from desc limit 1
  ),
  players as (
    select rp.user_id
    from round_participation rp
    join rounds r on r.id = rp.round_id and r.status = 'locked'
    where rp.round_id = p_round_id
      and rp.payment_status <> 'rejected'
  ),
  open_matches as (
    select m.id from matches m where m.round_id = p_round_id and not m.is_final
  ),
  totals as (
    select pl.user_id,
      coalesce((
        select sum(coalesce(p.points_earned, 0))
        from predictions p join matches m on m.id = p.match_id
        where p.user_id = pl.user_id and m.round_id = p_round_id and m.is_final
      ), 0) as secured,
      coalesce((
        select sum(case when p.pred_home_score = p.pred_away_score then ru.draw_hit else ru.win_hit end)
        from predictions p
        join open_matches om on om.id = p.match_id
        cross join rules ru
        where p.user_id = pl.user_id
      ), 0) as upside
    from players pl
  ),
  leader as (
    select t.* from totals t order by t.secured desc limit 1
  )
  select case
    when (select count(*) from open_matches) = 0 then null
    when (select count(*) from totals) < 2 then null
    when l.secured > (select max(t.secured + t.upside) from totals t where t.user_id <> l.user_id)
      then jsonb_build_object(
        'user_id', l.user_id,
        'name', (select coalesce(u.nickname, u.full_name) from users u where u.id = l.user_id),
        'secured', l.secured,
        'best_rival_ceiling', (select max(t.secured + t.upside) from totals t where t.user_id <> l.user_id),
        'matches_left', (select count(*) from open_matches)
      )
    else null
  end
  from leader l;
$$;

grant execute on function round_clinch(uuid) to authenticated;

commit;

-- Check: the current round in progress (null = not decided yet).
select r.round_number, round_clinch(r.id)
from rounds r
where r.season_id = current_season_id() and r.status = 'locked';

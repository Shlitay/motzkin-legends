-- Round winner decided early (added 2026-12-07, owner's request): with matches
-- still to play, the leader may already be uncatchable. /leaderboard then
-- marks them as the round's winner.
--
-- round_clinch(round_id) -> jsonb or null
--   Only for a round in progress (status 'locked'). Players: everyone in the
--   round except rejected ones (the same set recompute_round_standings ranks).
--   Points count from FINAL matches only (a live match can still change).
--   For every match that isn't final, it tries every final score 0-0 .. 9-9
--   with the real scoring (compute_prediction_points + latest scoring_rules)
--   and takes, per rival, the most that rival can gain ON the leader in that
--   match (the same result usually scores for the leader too: v1 ignored
--   that and was far too cautious). The leader has clinched when their points
--   are STRICTLY above every rival's points + those gains (a possible tie goes
--   to the tiebreakers, so it doesn't count). Returns
--   {user_id, name, secured, best_rival_case, matches_left}, or null.
-- v2 2026-12-07 (v1 only compared with each rival's own maximum).
-- v3 2026-12-07: a rival who can at best TIE on points is no threat when the
--   leader already has more bullseyes than that rival could still reach
--   (bullseyes are the 1st tiebreaker). Later tiebreakers aren't modelled:
--   a tie on bullseyes too stays undecided.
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
    select win_hit_points as wh, win_towards_points as wt, same_diff_bonus_points as sd,
      draw_hit_points as dh, draw_towards_points as dt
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
  secured as (
    select pl.user_id,
      coalesce((
        select sum(coalesce(p.points_earned, 0))
        from predictions p join matches m on m.id = p.match_id
        where p.user_id = pl.user_id and m.round_id = p_round_id and m.is_final
      ), 0) as pts,
      (select count(*)
        from predictions p join matches m on m.id = p.match_id
        where p.user_id = pl.user_id and m.round_id = p_round_id and m.is_final
          and p.pred_home_score = m.home_score and p.pred_away_score = m.away_score
      ) as ex
    from players pl
  ),
  leader as (
    select s.user_id, s.pts, s.ex from secured s order by s.pts desc, s.ex desc limit 1
  ),
  grid as (
    select h, a from generate_series(0, 9) h cross join generate_series(0, 9) a
  ),
  -- For each rival and each match not final: the most they can gain ON the
  -- leader in that match, over every possible final score.
  gaps as (
    select s.user_id, om.id as match_id,
      max(
        coalesce(compute_prediction_points(rp.pred_home_score, rp.pred_away_score, g.h, g.a, ru.wh, ru.wt, ru.sd, ru.dh, ru.dt), 0)
        - coalesce(compute_prediction_points(lp.pred_home_score, lp.pred_away_score, g.h, g.a, ru.wh, ru.wt, ru.sd, ru.dh, ru.dt), 0)
      ) as gap
    from secured s
    cross join leader l
    cross join open_matches om
    cross join grid g
    cross join rules ru
    left join predictions rp on rp.user_id = s.user_id and rp.match_id = om.id
    left join predictions lp on lp.user_id = l.user_id and lp.match_id = om.id
    where s.user_id <> l.user_id
    group by s.user_id, om.id
  ),
  rivals as (
    select s.user_id, s.pts + coalesce(sum(g.gap), 0) as best_case,
      -- the most bullseyes the rival can end with: every open match exact
      s.ex + (select count(*) from predictions p join open_matches om on om.id = p.match_id
              where p.user_id = s.user_id) as max_ex
    from secured s
    cross join leader l
    left join gaps g on g.user_id = s.user_id
    where s.user_id <> l.user_id
    group by s.user_id, s.pts, s.ex
  ),
  -- A rival who can at best TIE on points still can't win if the leader
  -- already has more bullseyes than the rival could possibly reach (the 1st
  -- tiebreaker). A tie on bullseyes too goes to later tiebreakers: not decided.
  threats as (
    select r.* from rivals r cross join leader l
    where r.best_case > l.pts
       or (r.best_case = l.pts and r.max_ex >= l.ex)
  )
  select case
    when (select count(*) from open_matches) = 0 then null
    when (select count(*) from rivals) = 0 then null
    when not exists (select 1 from threats)
      then jsonb_build_object(
        'user_id', l.user_id,
        'name', (select coalesce(u.nickname, u.full_name) from users u where u.id = l.user_id),
        'secured', l.pts,
        'best_rival_case', (select max(best_case) from rivals),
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

-- If null: the leader's points from final matches next to the round's top 5
-- (points from final matches only).
select coalesce(u.nickname, u.full_name) as player,
  sum(coalesce(p.points_earned, 0)) filter (where m.is_final) as final_points,
  count(*) filter (where m.is_final and p.pred_home_score = m.home_score and p.pred_away_score = m.away_score) as final_bullseyes,
  count(*) filter (where not m.is_final) as predictions_left
from rounds r
join round_participation rp on rp.round_id = r.id and rp.payment_status <> 'rejected'
join users u on u.id = rp.user_id
left join predictions p on p.user_id = rp.user_id
left join matches m on m.id = p.match_id and m.round_id = r.id
where r.season_id = current_season_id() and r.status = 'locked'
group by u.id, u.nickname, u.full_name
order by final_points desc nulls last
limit 5;

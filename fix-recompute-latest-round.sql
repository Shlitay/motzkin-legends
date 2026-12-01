-- Recalculate the standings of the current season's latest finished round
-- (added 2026-12-01). The owner saw 3rd and 4th place level on points and
-- stats; every match had its odds stored, so the round's ranks are simply
-- recomputed with all four tiebreakers (points -> bullseyes -> main match ->
-- sum of the odds of the results scored), for every place, not just first.
-- Uses the app's own recompute_round_standings() (latest definition in
-- add-odds-tiebreak.sql); nothing else changes. Safe to re-run.
--
-- The result shows the new order with each tiebreaker value.

select recompute_round_standings(rd.id)
from rounds rd
where rd.season_id = (select id from seasons order by start_date desc nulls last limit 1)
  and rd.status = 'finished'
order by rd.round_number desc
limit 1;

with r as (
  select rd.id, rd.round_number
  from rounds rd
  where rd.season_id = (select id from seasons order by start_date desc nulls last limit 1)
    and rd.status = 'finished'
  order by rd.round_number desc
  limit 1
),
main as (
  select m.id from matches m join r on r.id = m.round_id where m.is_main_event
),
odds as (
  select p.user_id,
    sum(case
          when m.home_score > m.away_score then m.odds_home
          when m.home_score < m.away_score then m.odds_away
          else m.odds_draw
        end) as odds_sum
  from predictions p
  join matches m on m.id = p.match_id
  join r on r.id = m.round_id
  where m.is_final and coalesce(p.points_earned, 0) > 0
  group by p.user_id
)
select r.round_number,
       rp.rank,
       coalesce(u.nickname, u.full_name) as player,
       rp.total_points,
       rp.exact_score_count as bullseyes,
       coalesce(mp.points_earned, 0) as main_match_points,
       round(o.odds_sum, 2) as odds_sum
from round_participation rp
join r on r.id = rp.round_id
join users u on u.id = rp.user_id
left join predictions mp on mp.user_id = rp.user_id and mp.match_id = (select id from main)
left join odds o on o.user_id = rp.user_id
where rp.payment_status = 'approved'
order by rp.rank nulls last, player;

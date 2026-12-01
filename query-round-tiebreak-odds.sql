-- Read-only check of the 4th tiebreaker (odds) for the current season's
-- latest finished round (added 2026-12-01; the owner saw 3rd and 4th place
-- level on points and stats and wanted to confirm the order). Changes nothing.
--
-- Result 1: the round's standings with every tiebreaker value, so a tie
--           can be read off directly ("odds_sum" is the 4th tiebreaker).
-- Result 2: the round's matches and their stored odds; a match with no odds
--           (odds_home null) adds nothing to anyone's odds_sum.
-- To check another round, replace the round_number subquery with a number.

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
        end) as odds_sum,
    count(*) filter (where m.odds_home is null) as scored_matches_without_odds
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
       round(o.odds_sum, 2) as odds_sum,
       o.scored_matches_without_odds
from round_participation rp
join r on r.id = rp.round_id
join users u on u.id = rp.user_id
left join predictions mp on mp.user_id = rp.user_id and mp.match_id = (select id from main)
left join odds o on o.user_id = rp.user_id
where rp.payment_status = 'approved'
order by rp.rank nulls last, player;

select m.kickoff_at at time zone 'Asia/Jerusalem' as kickoff_israel,
       m.home_team, m.away_team, m.home_score, m.away_score,
       m.odds_home, m.odds_draw, m.odds_away, m.odds_attempts, m.is_main_event
from matches m
where m.round_id = (
  select rd.id from rounds rd
  where rd.season_id = (select id from seasons order by start_date desc nulls last limit 1)
    and rd.status = 'finished'
  order by rd.round_number desc
  limit 1
)
order by m.kickoff_at;

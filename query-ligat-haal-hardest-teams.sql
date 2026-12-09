-- Fun stat (added 2026-12-09, owner's request): which Israeli Premier League
-- team is the hardest to predict. Read-only: run it in the SQL editor.
--
-- Every finished Ligat Ha'Al match (both teams in 'Israeli Premier League'),
-- all seasons, every prediction by a non-rejected player in that round. A
-- match counts for both of its teams. Per team:
--   avg_points  = average points a prediction earned on its matches
--   hit_pct     = % of predictions with the right result (1/X/2)
--   exact_pct   = % of predictions with the exact score
-- Sorted hardest first (lowest hit rate, then lowest average).

with israeli as (
  select t.name
  from teams t
  join team_leagues tl on tl.team_id = t.id
  join leagues l on l.id = tl.league_id and l.name = 'Israeli Premier League'
),
games as (
  select m.*
  from matches m
  where m.home_score is not null and m.away_score is not null
    and m.home_team in (select name from israeli)
    and m.away_team in (select name from israeli)
),
preds as (
  select g.home_team, g.away_team, p.points_earned,
    sign(p.pred_home_score - p.pred_away_score) = sign(g.home_score - g.away_score) as hit,
    p.pred_home_score = g.home_score and p.pred_away_score = g.away_score as exact
  from games g
  join predictions p on p.match_id = g.id
  join round_participation rp on rp.round_id = g.round_id and rp.user_id = p.user_id
    and rp.payment_status <> 'rejected'
),
per_team as (
  select home_team as team, points_earned, hit, exact from preds
  union all
  select away_team, points_earned, hit, exact from preds
)
select team,
  count(*) as predictions,
  round(avg(coalesce(points_earned, 0)), 2) as avg_points,
  round(100.0 * avg(hit::int), 0) as hit_pct,
  round(100.0 * avg(exact::int), 0) as exact_pct
from per_team
group by team
having count(*) >= 20
order by hit_pct asc, avg_points asc;

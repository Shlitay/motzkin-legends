-- Fun stat (added 2026-12-09, owner's request): which Israeli Premier League
-- team is the hardest to predict. Read-only: run it in the SQL editor.
--
-- Every finished Ligat Ha'Al match (both teams in 'Israeli Premier League'),
-- all seasons, every prediction by a non-rejected player in that round. A
-- match counts for both of its teams. Per team:
--   total_points = all the points the whole league earned on its matches
--   matches      = how many of its matches are in that total
--   avg_points   = average points a prediction earned on its matches
--   hit_pct     = % of predictions with the right result (1/X/2)
--   exact_pct   = % of predictions with the exact score
-- Sorted by total_points, lowest first (the owner's pick, 2026-12-09). A
-- team with fewer matches has a smaller total, so check matches/avg_points
-- before calling it "the hardest".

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
  select g.id as match_id, g.home_team, g.away_team, p.points_earned,
    sign(p.pred_home_score - p.pred_away_score) = sign(g.home_score - g.away_score) as hit,
    p.pred_home_score = g.home_score and p.pred_away_score = g.away_score as exact
  from games g
  join predictions p on p.match_id = g.id
  join round_participation rp on rp.round_id = g.round_id and rp.user_id = p.user_id
    and rp.payment_status <> 'rejected'
),
per_team as (
  select match_id, home_team as team, points_earned, hit, exact from preds
  union all
  select match_id, away_team, points_earned, hit, exact from preds
)
select team,
  sum(coalesce(points_earned, 0)) as total_points,
  count(distinct match_id) as matches,
  count(*) as predictions,
  round(avg(coalesce(points_earned, 0)), 2) as avg_points,
  round(100.0 * avg(hit::int), 0) as hit_pct,
  round(100.0 * avg(exact::int), 0) as exact_pct
from per_team
group by team
having count(*) >= 20
order by total_points asc;

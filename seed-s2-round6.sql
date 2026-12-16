-- Season 2, round 6 (added 2026-12-16).
--   Saturday 19.12 (5): Hapoel Tel Aviv-Hapoel Haifa, Ironi Tiberias-
--                       Kiryat Shmona, Maccabi Petah Tikva-Bnei Sakhnin,
--                       Maccabi Netanya-Beitar Jerusalem, Roma-Juventus.
--   Sunday 20.12 (5): Freiburg-Stuttgart, Celta Vigo-Atletico Madrid,
--                     Go Ahead Eagles-Ajax, Arsenal-Man Utd, Hapoel Beer
--                     Sheva-Hapoel Ramat Gan.
--   Monday 21.12 (2): Maccabi Haifa-Maccabi Tel Aviv, Athletic Bilbao-Betis.
-- 12 matches. Two fixtures were swapped out by the owner the same day:
-- Liverpool-Tottenham (for Roma-Juventus) and Atalanta-Napoli (for
-- Celta-Atletico). The deletes below remove them if an earlier version of
-- this file already inserted them (their predictions first, since
-- predictions don't cascade).
-- Source: user-provided screenshots, 2026-12-16. Left team is home (LTR).
-- Times IST (UTC+2) -> UTC -2h. Deadline = first kickoff, re-synced at the
-- end so a re-run after an earlier match is added moves it too.
-- predictions_open_at left unset (open now), per migration 34. Odds are not
-- seeded: score_feed_odds_tick() fetches them after the matches.
-- Three new teams (crests in public/team-logos/): Freiburg (Bundesliga, API
-- ID 160), Celta Vigo (La Liga, 538) and Go Ahead Eagles (Eredivisie, 410).
-- Roma (497) and Stuttgart (172) get their missing team_api_ids rows so the
-- score feed and head-to-head tips can find them.
--
-- Safe to re-run: a match is inserted only if that exact fixture isn't in
-- round 6 yet, so re-running an updated version (more days) only adds
-- what's new.

begin;

insert into teams (name) values ('פרייבורג'), ('סלטה ויגו'), ('גו אהד איגלס')
on conflict (name) do nothing;

insert into team_leagues (team_id, league_id)
select t.id, l.id
from (values ('פרייבורג', 'Bundesliga'), ('סלטה ויגו', 'La Liga'), ('גו אהד איגלס', 'Eredivisie')) as x(team, league)
join teams t on t.name = x.team
join leagues l on l.name = x.league
on conflict do nothing;

-- No conflict target: skips a team that already has a row or an ID that's
-- already mapped.
insert into team_api_ids (team_name, api_team_id, api_name) values
  ('רומא',     497, 'AS Roma'),
  ('שטוטגרט',  172, 'VfB Stuttgart'),
  ('פרייבורג', 160, 'SC Freiburg'),
  ('סלטה ויגו', 538, 'Celta Vigo'),
  ('גו אהד איגלס', 410, 'GO Ahead Eagles')
on conflict do nothing;

insert into rounds (season_id, round_number, deadline_at, status)
select s.id, 6, '2026-12-19T13:00:00Z'::timestamptz, 'open'
from seasons s
where s.name = 'עונה 2'
on conflict (season_id, round_number) do nothing;

insert into matches (round_id, home_team, away_team, kickoff_at)
select r.id, f.home_team, f.away_team, f.kickoff_at
from rounds r
join seasons s on s.id = r.season_id and s.name = 'עונה 2'
cross join (values
  -- Saturday 19.12
  ('הפועל תל אביב',   'הפועל חיפה',        '2026-12-19T13:00:00Z'::timestamptz),
  ('עירוני טבריה',    'הפועל קריית שמונה', '2026-12-19T16:00:00Z'::timestamptz),
  ('מכבי פתח תקווה',  'בני סכנין',         '2026-12-19T16:00:00Z'::timestamptz),
  ('מכבי נתניה',      'בית"ר ירושלים',     '2026-12-19T17:30:00Z'::timestamptz),
  ('רומא',            'יובנטוס',           '2026-12-19T19:45:00Z'::timestamptz),
  -- Sunday 20.12
  ('פרייבורג',        'שטוטגרט',           '2026-12-20T14:30:00Z'::timestamptz),
  ('סלטה ויגו',       'אתלטיקו מדריד',     '2026-12-20T15:15:00Z'::timestamptz),
  ('גו אהד איגלס',    'אייאקס',            '2026-12-20T15:45:00Z'::timestamptz),
  ('ארסנל',           'מנצ׳סטר יונייטד',   '2026-12-20T16:30:00Z'::timestamptz),
  ('הפועל באר שבע',   'הפועל רמת גן',      '2026-12-20T18:15:00Z'::timestamptz),
  -- Monday 21.12
  ('מכבי חיפה',       'מכבי תל אביב',      '2026-12-21T18:30:00Z'::timestamptz),
  ('אתלטיק בילבאו',   'בטיס',              '2026-12-21T20:00:00Z'::timestamptz)
) as f(home_team, away_team, kickoff_at)
where r.round_number = 6
  and not exists (
    select 1 from matches m
    where m.round_id = r.id
      and m.home_team = f.home_team
      and m.away_team = f.away_team
  );

-- Dropped fixtures (see the header).
delete from predictions p
using matches m, rounds r, seasons s
where p.match_id = m.id and m.round_id = r.id and r.season_id = s.id
  and s.name = 'עונה 2' and r.round_number = 6
  and (m.home_team, m.away_team) in (('ליברפול', 'טוטנהאם'), ('אטלנטה', 'נאפולי'));

delete from matches m
using rounds r, seasons s
where m.round_id = r.id and r.season_id = s.id
  and s.name = 'עונה 2' and r.round_number = 6
  and (m.home_team, m.away_team) in (('ליברפול', 'טוטנהאם'), ('אטלנטה', 'נאפולי'));

-- deadline = first kickoff
update rounds r
set deadline_at = (select min(m.kickoff_at) from matches m where m.round_id = r.id)
where r.season_id = (select id from seasons where name = 'עונה 2')
  and r.round_number = 6;

commit;

-- Check: round 6's matches, first and last kickoff.
select r.round_number, r.deadline_at, count(m.id) as matches,
       min(m.kickoff_at) as first_kickoff, max(m.kickoff_at) as last_kickoff
from rounds r
join seasons s on s.id = r.season_id and s.name = 'עונה 2'
left join matches m on m.round_id = r.id
where r.round_number = 6
group by r.round_number, r.deadline_at;

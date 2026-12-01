-- Season 2, round 4 (added 2026-12-01).
--   Saturday 5.12 (5): Chelsea-Liverpool + 4 Israeli Premier League
--   Sunday 6.12 (4): Lazio-Atalanta, Athletic Bilbao-Real Madrid,
--                    Tottenham-Arsenal, Beitar-Hapoel Beer Sheva
--   Monday 7.12 (2): Maccabi Netanya-Maccabi Petah Tikva, Bnei Sakhnin-Hapoel Tel Aviv.
-- Source: user-provided screenshots, 2026-12-01. Left team is home (LTR).
-- Times IST (UTC+2) -> UTC -2h. Deadline = first kickoff, re-synced at the
-- end so a re-run after an earlier match is added moves it too.
-- predictions_open_at left unset (open now), per migration 34. Odds are not
-- seeded: score_feed_odds_tick() fetches them after the matches.
-- One new team: Athletic Bilbao (La Liga, API ID 531, crest in
-- public/team-logos/). Every other team already exists with a crest. Two
-- get their missing team_api_ids row so the score feed links their matches:
-- Tottenham (API ID 47) and Maccabi Petah Tikva (by API name, ID unknown,
-- like Hapoel Tel Aviv).
--
-- Safe to re-run: a match is inserted only if that exact fixture isn't in
-- round 4 yet, so re-running an updated version (more days) only adds
-- what's new.

begin;

insert into teams (name) values ('אתלטיק בילבאו')
on conflict (name) do nothing;

insert into team_leagues (team_id, league_id)
select t.id, l.id from teams t join leagues l on l.name = 'La Liga'
where t.name = 'אתלטיק בילבאו'
on conflict do nothing;

-- No conflict target: skips a team that already has a row or an ID that's
-- already mapped.
insert into team_api_ids (team_name, api_team_id, api_name) values
  ('טוטנהאם',        47,   'Tottenham'),
  ('מכבי פתח תקווה', null, 'Maccabi Petah Tikva'),
  ('אתלטיק בילבאו',  531,  'Athletic Club')
on conflict do nothing;

insert into rounds (season_id, round_number, deadline_at, status)
select s.id, 4, '2026-12-05T12:30:00Z'::timestamptz, 'open'
from seasons s
where s.name = 'עונה 2'
on conflict (season_id, round_number) do nothing;

insert into matches (round_id, home_team, away_team, kickoff_at)
select r.id, f.home_team, f.away_team, f.kickoff_at
from rounds r
join seasons s on s.id = r.season_id and s.name = 'עונה 2'
cross join (values
  -- Saturday 5.12
  ('צ׳לסי',           'ליברפול',           '2026-12-05T12:30:00Z'::timestamptz),
  ('מכבי תל אביב',    'עירוני טבריה',      '2026-12-05T13:00:00Z'::timestamptz),
  ('הפועל פתח תקווה', 'הפועל קריית שמונה', '2026-12-05T15:30:00Z'::timestamptz),
  ('הפועל רמת גן',    'הפועל ירושלים',     '2026-12-05T16:00:00Z'::timestamptz),
  ('הפועל חיפה',      'מכבי חיפה',         '2026-12-05T17:30:00Z'::timestamptz),
  -- Sunday 6.12
  ('לאציו',           'אטלנטה',            '2026-12-06T14:00:00Z'::timestamptz),
  ('אתלטיק בילבאו',   'ריאל מדריד',        '2026-12-06T15:15:00Z'::timestamptz),
  ('טוטנהאם',         'ארסנל',             '2026-12-06T16:30:00Z'::timestamptz),
  ('בית"ר ירושלים',   'הפועל באר שבע',     '2026-12-06T18:30:00Z'::timestamptz),
  -- Monday 7.12
  ('מכבי נתניה',      'מכבי פתח תקווה',    '2026-12-07T17:45:00Z'::timestamptz),
  ('בני סכנין',       'הפועל תל אביב',     '2026-12-07T18:00:00Z'::timestamptz)
) as f(home_team, away_team, kickoff_at)
where r.round_number = 4
  and not exists (
    select 1 from matches m
    where m.round_id = r.id
      and m.home_team = f.home_team
      and m.away_team = f.away_team
  );

-- deadline = first kickoff
update rounds r
set deadline_at = (select min(m.kickoff_at) from matches m where m.round_id = r.id)
where r.season_id = (select id from seasons where name = 'עונה 2')
  and r.round_number = 4;

commit;

-- Check: round 4's matches, first and last kickoff.
select r.round_number, r.deadline_at, count(m.id) as matches,
       min(m.kickoff_at) as first_kickoff, max(m.kickoff_at) as last_kickoff
from rounds r
join seasons s on s.id = r.season_id and s.name = 'עונה 2'
left join matches m on m.round_id = r.id
where r.round_number = 4
group by r.round_number, r.deadline_at;

-- Season 2, round 5 (added 2026-12-09).
--   Saturday 12.12 (6): Bnei Sakhnin-Maccabi Netanya, Hapoel Ramat Gan-
--                       Maccabi Haifa, Kiryat Shmona-Maccabi Petah Tikva,
--                       PSG-Paris FC, Maccabi Tel Aviv-Hapoel Jerusalem,
--                       Man City-Chelsea.
--   Sunday 13.12 (3): Werder Bremen-Leverkusen, Lyon-Marseille,
--                     Napoli-AC Milan.
--   Monday 14.12 (2): Hapoel Haifa-Hapoel Beer Sheva, Beitar-Hapoel Tel Aviv.
-- 11 matches. Espanyol-Celta Vigo was added and then dropped by the owner
-- the same day: the delete below removes it if an earlier version of this
-- file already inserted it (its predictions first, since predictions don't
-- cascade). Celta's crest stays in the app for a later round.
-- Source: user-provided screenshots, 2026-12-09. Left team is home (LTR).
-- Times IST (UTC+2) -> UTC -2h. Deadline = first kickoff, re-synced at the
-- end so a re-run after an earlier match is added moves it too.
-- predictions_open_at left unset (open now), per migration 34. Odds are not
-- seeded: score_feed_odds_tick() fetches them after the matches.
-- Three new teams (crests in public/team-logos/, from media.api-sports.io):
-- Paris FC (Ligue 1, API ID 114), AC Milan (Serie A, 489, "מילאן") and
-- Werder Bremen (Bundesliga, 162).
-- Every other team already exists with a crest. Hapoel Jerusalem gets a
-- by-name team_api_ids row (no row found in the repo's SQL; skipped if one
-- exists), like Hapoel Tel Aviv.
--
-- Safe to re-run: a match is inserted only if that exact fixture isn't in
-- round 5 yet, so re-running an updated version (more days) only adds
-- what's new.

begin;

insert into teams (name) values ('פריז FC'), ('מילאן'), ('ורדר ברמן')
on conflict (name) do nothing;

insert into team_leagues (team_id, league_id)
select t.id, l.id
from (values ('פריז FC', 'Ligue 1'), ('מילאן', 'Serie A'), ('ורדר ברמן', 'Bundesliga')) as x(team, league)
join teams t on t.name = x.team
join leagues l on l.name = x.league
on conflict do nothing;

-- No conflict target: skips a team that already has a row or an ID that's
-- already mapped.
insert into team_api_ids (team_name, api_team_id, api_name) values
  ('פריז FC',       114,  'Paris FC'),
  ('מילאן',         489,  'AC Milan'),
  ('ורדר ברמן',     162,  'Werder Bremen'),
  ('הפועל ירושלים', null, 'Hapoel Jerusalem')
on conflict do nothing;

insert into rounds (season_id, round_number, deadline_at, status)
select s.id, 5, '2026-12-12T13:00:00Z'::timestamptz, 'open'
from seasons s
where s.name = 'עונה 2'
on conflict (season_id, round_number) do nothing;

insert into matches (round_id, home_team, away_team, kickoff_at)
select r.id, f.home_team, f.away_team, f.kickoff_at
from rounds r
join seasons s on s.id = r.season_id and s.name = 'עונה 2'
cross join (values
  -- Saturday 12.12
  ('בני סכנין',         'מכבי נתניה',       '2026-12-12T13:00:00Z'::timestamptz),
  ('הפועל רמת גן',      'מכבי חיפה',        '2026-12-12T15:30:00Z'::timestamptz),
  ('הפועל קריית שמונה', 'מכבי פתח תקווה',   '2026-12-12T16:00:00Z'::timestamptz),
  ('פריז סן ז׳רמן',     'פריז FC',          '2026-12-12T16:15:00Z'::timestamptz),
  ('מכבי תל אביב',      'הפועל ירושלים',    '2026-12-12T17:00:00Z'::timestamptz),
  ('מנצ׳סטר סיטי',      'צ׳לסי',            '2026-12-12T17:30:00Z'::timestamptz),
  -- Sunday 13.12
  ('ורדר ברמן',         'באייר לברקוזן',    '2026-12-13T18:30:00Z'::timestamptz),
  ('ליון',              'מארסיי',           '2026-12-13T19:45:00Z'::timestamptz),
  ('נאפולי',            'מילאן',            '2026-12-13T19:45:00Z'::timestamptz),
  -- Monday 14.12
  ('הפועל חיפה',        'הפועל באר שבע',    '2026-12-14T18:00:00Z'::timestamptz),
  ('בית"ר ירושלים',     'הפועל תל אביב',    '2026-12-14T18:30:00Z'::timestamptz)
) as f(home_team, away_team, kickoff_at)
where r.round_number = 5
  and not exists (
    select 1 from matches m
    where m.round_id = r.id
      and m.home_team = f.home_team
      and m.away_team = f.away_team
  );

-- Dropped fixture (see the header).
delete from predictions p
using matches m, rounds r, seasons s
where p.match_id = m.id and m.round_id = r.id and r.season_id = s.id
  and s.name = 'עונה 2' and r.round_number = 5
  and m.home_team = 'אספניול' and m.away_team = 'סלטה ויגו';

delete from matches m
using rounds r, seasons s
where m.round_id = r.id and r.season_id = s.id
  and s.name = 'עונה 2' and r.round_number = 5
  and m.home_team = 'אספניול' and m.away_team = 'סלטה ויגו';

-- deadline = first kickoff
update rounds r
set deadline_at = (select min(m.kickoff_at) from matches m where m.round_id = r.id)
where r.season_id = (select id from seasons where name = 'עונה 2')
  and r.round_number = 5;

commit;

-- Check: round 5's matches, first and last kickoff.
select r.round_number, r.deadline_at, count(m.id) as matches,
       min(m.kickoff_at) as first_kickoff, max(m.kickoff_at) as last_kickoff
from rounds r
join seasons s on s.id = r.season_id and s.name = 'עונה 2'
left join matches m on m.round_id = r.id
where r.round_number = 5
group by r.round_number, r.deadline_at;

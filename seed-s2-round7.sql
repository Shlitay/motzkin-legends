-- Season 2, round 7 (added 2026-12-24).
--   Saturday 26.12 (6): Bnei Sakhnin-Hapoel Beer Sheva, West Ham-Norwich,
--                       Tottenham-Bournemouth,
--                       Maccabi Haifa-Hapoel Raanana, Beitar Jerusalem-MS
--                       Ashdod (State Cup), Newcastle-Man City.
--   Sunday 27.12 (5): Coventry-Chelsea, Man Utd-Nottingham Forest, Gent-
--                     Antwerp, Hapoel Tel Aviv-Maccabi Tel Aviv (State Cup),
--                     Crystal Palace-Arsenal.
-- 11 matches (West Ham-Norwich and Tottenham-Bournemouth added the same day). Cup matches: the score feed stores the 90-minute score
-- (score.fulltime), so extra time and penalties don't count.
-- Source: user-provided screenshots, 2026-12-23. Left team is home (LTR).
-- Times IST (UTC+2) -> UTC -2h. Deadline = first kickoff, re-synced at the
-- end so a re-run after an earlier match is added moves it too.
-- predictions_open_at left unset (open now), per migration 34. Odds are not
-- seeded: score_feed_odds_tick() fetches them after the matches.
-- New teams (crests in public/team-logos/, from media.api-sports.io, each
-- checked by eye): Nottingham Forest (65), Crystal Palace (52), Coventry
-- (1346), Gent (631), Antwerp (740), West Ham (48), Norwich (71),
-- Bournemouth (35). Hapoel Raanana and MS Ashdod: no crest
-- and no API ID yet, by-name rows only (like Hapoel Tel Aviv), so no
-- head-to-head tips for their matches.
--
-- Safe to re-run: a match is inserted only if that exact fixture isn't in
-- round 7 yet, so re-running an updated version (more days) only adds
-- what's new.

begin;

insert into leagues (name) values ('Belgian Pro League')
on conflict (name) do nothing;

insert into teams (name) values
  ('נוטינגהאם פורסט'), ('קריסטל פאלאס'), ('קובנטרי'), ('גנט'), ('אנטוורפן'),
  ('הפועל רעננה'), ('מ.ס. אשדוד'), ('ווסטהאם'), ('נוריץ׳'), ('בורנמות׳')
on conflict (name) do nothing;

insert into team_leagues (team_id, league_id)
select t.id, l.id
from (values
  ('נוטינגהאם פורסט', 'Premier League'),
  ('קריסטל פאלאס',    'Premier League'),
  ('גנט',              'Belgian Pro League'),
  ('אנטוורפן',         'Belgian Pro League')
) as x(team, league)
join teams t on t.name = x.team
join leagues l on l.name = x.league
on conflict do nothing;

-- No conflict target: skips a team that already has a row or an ID that's
-- already mapped.
insert into team_api_ids (team_name, api_team_id, api_name) values
  ('נוטינגהאם פורסט', 65,   'Nottingham Forest'),
  ('קריסטל פאלאס',    52,   'Crystal Palace'),
  ('קובנטרי',         1346, 'Coventry'),
  ('גנט',              631,  'Gent'),
  ('אנטוורפן',         740,  'Antwerp'),
  ('ווסטהאם',          48,   'West Ham'),
  ('נוריץ׳',           71,   'Norwich'),
  ('בורנמות׳',         35,   'Bournemouth'),
  ('הפועל רעננה',     null, 'Hapoel Raanana'),
  ('מ.ס. אשדוד',      null, 'Ashdod')
on conflict do nothing;

insert into rounds (season_id, round_number, deadline_at, status)
select s.id, 7, '2026-12-26T13:00:00Z'::timestamptz, 'open'
from seasons s
where s.name = 'עונה 2'
on conflict (season_id, round_number) do nothing;

insert into matches (round_id, home_team, away_team, kickoff_at)
select r.id, f.home_team, f.away_team, f.kickoff_at
from rounds r
join seasons s on s.id = r.season_id and s.name = 'עונה 2'
cross join (values
  -- Saturday 26.12
  ('בני סכנין',        'הפועל באר שבע',    '2026-12-26T13:00:00Z'::timestamptz),
  ('ווסטהאם',          'נוריץ׳',           '2026-12-26T15:00:00Z'::timestamptz),
  ('טוטנהאם',          'בורנמות׳',         '2026-12-26T15:00:00Z'::timestamptz),
  ('מכבי חיפה',        'הפועל רעננה',      '2026-12-26T15:30:00Z'::timestamptz),
  ('בית"ר ירושלים',    'מ.ס. אשדוד',       '2026-12-26T18:00:00Z'::timestamptz),
  ('ניוקאסל',          'מנצ׳סטר סיטי',     '2026-12-26T20:00:00Z'::timestamptz),
  -- Sunday 27.12
  ('קובנטרי',          'צ׳לסי',            '2026-12-27T14:00:00Z'::timestamptz),
  ('מנצ׳סטר יונייטד',  'נוטינגהאם פורסט',  '2026-12-27T16:30:00Z'::timestamptz),
  ('גנט',              'אנטוורפן',         '2026-12-27T17:30:00Z'::timestamptz),
  ('הפועל תל אביב',    'מכבי תל אביב',     '2026-12-27T18:00:00Z'::timestamptz),
  ('קריסטל פאלאס',     'ארסנל',            '2026-12-27T19:00:00Z'::timestamptz)
) as f(home_team, away_team, kickoff_at)
where r.round_number = 7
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
  and r.round_number = 7;

commit;

-- Check: round 7's matches, first and last kickoff (Israel time).
select r.round_number, count(m.id) as matches,
       to_char(min(m.kickoff_at) at time zone 'Asia/Jerusalem', 'DD.MM HH24:MI') as first_kickoff,
       to_char(max(m.kickoff_at) at time zone 'Asia/Jerusalem', 'DD.MM HH24:MI') as last_kickoff,
       to_char(r.deadline_at at time zone 'Asia/Jerusalem', 'DD.MM HH24:MI') as deadline
from rounds r
join seasons s on s.id = r.season_id and s.name = 'עונה 2'
left join matches m on m.round_id = r.id
where r.round_number = 7
group by r.round_number, r.deadline_at;

-- Season 2, round 8 (added 2026-12-30).
--   Saturday 2.1 (5): Maccabi Haifa-Kiryat Shmona, Maccabi Netanya-Hapoel
--                     Ramat Gan, Hapoel Jerusalem-Ironi Tiberias, Bnei
--                     Sakhnin-Hapoel Haifa, Maccabi Petah Tikva-Beitar.
--   Sunday 3.1 (5):   Rangers-Celtic, Villarreal-Sevilla, Chelsea-Newcastle,
--                     Lille-Strasbourg, Hapoel Beer Sheva-Hapoel Petah Tikva.
--   Monday 4.1 (1):   Hapoel Tel Aviv-Maccabi Tel Aviv (added the same day).
-- 11 matches (Monday and Villarreal-Sevilla added the same day). Source: user-provided screenshots, 2026-12-30. Left team is
-- home. Times IST (UTC+2) -> UTC -2h. Deadline = first kickoff, re-synced
-- at the end so a re-run after an earlier match is added moves it too.
-- New teams, each with its API-Football ID from the API's own team lists
-- (teams?league=179/61&season=2024, 2026-12-30) and crest from
-- media.api-sports.io, checked by eye: Rangers (257), Celtic (247),
-- Strasbourg (95). Adds the Scottish Premiership.
--
-- Safe to re-run: a match is inserted only if that exact fixture isn't in
-- round 8 yet.

begin;

insert into leagues (name) values ('Scottish Premiership')
on conflict (name) do nothing;

insert into teams (name) values ('ריינג׳רס'), ('סלטיק'), ('שטרסבורג')
on conflict (name) do nothing;

insert into team_leagues (team_id, league_id)
select t.id, l.id
from (values
  ('ריינג׳רס',  'Scottish Premiership'),
  ('סלטיק',     'Scottish Premiership'),
  ('שטרסבורג',  'Ligue 1')
) as x(team, league)
join teams t on t.name = x.team
join leagues l on l.name = x.league
on conflict do nothing;

insert into team_api_ids (team_name, api_team_id, api_name) values
  ('ריינג׳רס', 257, 'Rangers'),
  ('סלטיק',    247, 'Celtic'),
  ('שטרסבורג', 95,  'Strasbourg')
on conflict do nothing;

insert into rounds (season_id, round_number, deadline_at, status)
select s.id, 8, '2027-01-02T13:00:00Z'::timestamptz, 'open'
from seasons s
where s.name = 'עונה 2'
on conflict (season_id, round_number) do nothing;

insert into matches (round_id, home_team, away_team, kickoff_at)
select r.id, f.home_team, f.away_team, f.kickoff_at
from rounds r
join seasons s on s.id = r.season_id and s.name = 'עונה 2'
cross join (values
  -- Saturday 2.1
  ('מכבי חיפה',       'הפועל קריית שמונה', '2027-01-02T13:00:00Z'::timestamptz),
  ('מכבי נתניה',      'הפועל רמת גן',      '2027-01-02T15:30:00Z'::timestamptz),
  ('הפועל ירושלים',   'עירוני טבריה',      '2027-01-02T16:00:00Z'::timestamptz),
  ('בני סכנין',       'הפועל חיפה',        '2027-01-02T16:00:00Z'::timestamptz),
  ('מכבי פתח תקווה',  'בית"ר ירושלים',     '2027-01-02T17:30:00Z'::timestamptz),
  -- Sunday 3.1
  ('ריינג׳רס',        'סלטיק',             '2027-01-03T12:00:00Z'::timestamptz),
  ('ויאריאל',         'סביליה',            '2027-01-03T13:00:00Z'::timestamptz),
  ('צ׳לסי',           'ניוקאסל',           '2027-01-03T14:00:00Z'::timestamptz),
  ('ליל',             'שטרסבורג',          '2027-01-03T16:15:00Z'::timestamptz),
  ('הפועל באר שבע',   'הפועל פתח תקווה',   '2027-01-03T18:15:00Z'::timestamptz),
  -- Monday 4.1
  ('הפועל תל אביב',   'מכבי תל אביב',      '2027-01-04T18:30:00Z'::timestamptz)
) as f(home_team, away_team, kickoff_at)
where r.round_number = 8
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
  and r.round_number = 8;

commit;

-- Check: round 8's matches, first and last kickoff (Israel time), and any
-- team of the round still without an API ID (expected: none).
select r.round_number, count(m.id) as matches,
       to_char(min(m.kickoff_at) at time zone 'Asia/Jerusalem', 'DD.MM HH24:MI') as first_kickoff,
       to_char(max(m.kickoff_at) at time zone 'Asia/Jerusalem', 'DD.MM HH24:MI') as last_kickoff,
       to_char(r.deadline_at at time zone 'Asia/Jerusalem', 'DD.MM HH24:MI') as deadline,
       (select string_agg(distinct x.team, ', ')
        from (select home_team as team from matches where round_id = r.id
              union select away_team from matches where round_id = r.id) x
        left join team_api_ids t on t.team_name = x.team
        where t.api_team_id is null) as teams_without_api_id
from rounds r
join seasons s on s.id = r.season_id and s.name = 'עונה 2'
left join matches m on m.round_id = r.id
where r.round_number = 8
group by r.id, r.round_number, r.deadline_at;

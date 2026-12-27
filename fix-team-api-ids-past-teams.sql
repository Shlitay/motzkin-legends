-- API team IDs for the last by-name teams (added 2026-12-27). The check at
-- the end of score-feed-safety-net.sql (#94) listed 25 teams from past
-- rounds with no API ID: season 2 round 1's national teams, Boca-River,
-- Bayern and Maccabi Petah Tikva. IDs taken from API-Football's own team
-- lists (teams?league=32/128/78/383&season=2024, 2026-12-27), not guessed.
-- Inserts the 3 teams that had no row at all. A team that already has an
-- ID, or an ID already held by another name, is left alone. Safe to re-run.

begin;

insert into team_api_ids (team_name, api_team_id, api_name)
select x.team_name, x.api_team_id, x.api_name
from (values
  ('אוקראינה',       772,  'Ukraine'),
  ('איטליה',         768,  'Italy'),
  ('אלבניה',         778,  'Albania'),
  ('אנגליה',         10,   'England'),
  ('באיירן מינכן',   157,  'Bayern München'),
  ('בוקה ג׳וניורס',  451,  'Boca Juniors'),
  ('בלארוס',         1100, 'Belarus'),
  ('בלגיה',          1,    'Belgium'),
  ('גרמניה',         25,   'Germany'),
  ('דנמרק',          21,   'Denmark'),
  ('הולנד',          1118, 'Netherlands'),
  ('יוון',           1117, 'Greece'),
  ('ישראל',          1116, 'Israel'),
  ('מכבי פתח תקווה', 4495, 'Maccabi Petah Tikva'),
  ('ספרד',           9,    'Spain'),
  ('סרביה',          14,   'Serbia'),
  ('פולין',          24,   'Poland'),
  ('פורטוגל',        27,   'Portugal'),
  ('צ׳כיה',          770,  'Czechia'),
  ('צפון אירלנד',    771,  'Northern Ireland'),
  ('צרפת',           2,    'France'),
  ('קוסובו',         1111, 'Kosovo'),
  ('קרואטיה',        3,    'Croatia'),
  ('רומניה',         774,  'Romania'),
  ('ריבר פלייט',     435,  'River Plate')
) as x(team_name, api_team_id, api_name)
where not exists (select 1 from team_api_ids t where t.api_team_id = x.api_team_id)
on conflict (team_name) do update
  set api_team_id = excluded.api_team_id, api_name = excluded.api_name
  where team_api_ids.api_team_id is null;

commit;

-- Check (same as #94's): teams of the last 60 days' matches still without
-- an API ID. Expected: no rows.
select x.team as team_name, coalesce(t.api_name, '(no team_api_ids row)') as api_name
from (select home_team as team from matches where kickoff_at > now() - interval '60 days'
      union
      select away_team from matches where kickoff_at > now() - interval '60 days') x
left join team_api_ids t on t.team_name = x.team
where t.api_team_id is null
order by 1;

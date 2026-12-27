-- The score feed missed Maccabi Haifa-Hapoel Raanana (State Cup, 26.12;
-- the owner entered 2-0 by hand). seed-s2-round7.sql mapped הפועל רעננה by
-- name only as 'Hapoel Raanana', and API-Football calls it "Hapoel Ra'anana"
-- (checked on the 26.12 fixtures list, 2026-12-27), so no fixture matched.
-- Pins both by-name teams from round 7 to their API team IDs, so name
-- spelling no longer matters and their matches get head-to-head tips:
--   הפועל רעננה -> 4509 "Hapoel Ra'anana"
--   מ.ס. אשדוד  -> 4507 "Ashdod" (its name matched, Beitar-Ashdod updated)
-- The manual 2-0 stays (result_source = manual). Safe to re-run.

begin;

update team_api_ids set api_team_id = 4509, api_name = 'Hapoel Ra''anana'
where team_name = 'הפועל רעננה';

update team_api_ids set api_team_id = 4507, api_name = 'Ashdod'
where team_name = 'מ.ס. אשדוד';

commit;

-- Check: both rows with their IDs.
select team_name, api_team_id, api_name
from team_api_ids
where team_name in ('הפועל רעננה', 'מ.ס. אשדוד')
order by team_name;

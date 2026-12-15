-- Match tips, feasibility test (added 2026-12-15, owner's request): what does
-- the FREE API-Football plan return for head-to-head and recent form, with no
-- season parameter? Uses the score feed's key from Vault. 3 requests out of
-- the 100 a day (not counted in score_feed.requests_today).
--
-- Pair tested: Maccabi Tel Aviv (604) vs Maccabi Haifa (4195).
--
-- HOW TO RUN: select and run STEP 1 only, wait ~10 seconds, then select and
-- run STEP 2 only. Send a screenshot of STEP 2. STEP 3 cleans up.

-- ===== STEP 1: send the 3 requests =====
create table if not exists tips_api_test (label text primary key, request_id bigint);

insert into tips_api_test (label, request_id)
select x.label, net.http_get(
    url := 'https://v3.football.api-sports.io/' || x.path,
    params := x.params,
    headers := jsonb_build_object('x-apisports-key',
      (select decrypted_secret from vault.decrypted_secrets where name = 'api_football_key')),
    timeout_milliseconds := 30000)
from (values
  ('1 h2h last 5',      'fixtures/headtohead', '{"h2h": "604-4195", "last": "5"}'::jsonb),
  ('2 h2h all',         'fixtures/headtohead', '{"h2h": "604-4195"}'::jsonb),
  ('3 team form last 5','fixtures',            '{"team": "604", "last": "5"}'::jsonb)
) as x(label, path, params)
on conflict (label) do update set request_id = excluded.request_id;

-- ===== STEP 2: read the answers (after ~10 seconds) =====
select t.label,
  r.status_code,
  r.content::jsonb -> 'errors' as errors,
  r.content::jsonb -> 'results' as results,
  (select string_agg(
      (f -> 'fixture' ->> 'date')::date || ' ' ||
      (f -> 'teams' -> 'home' ->> 'name') || ' ' ||
      coalesce(f -> 'goals' ->> 'home', '-') || '-' || coalesce(f -> 'goals' ->> 'away', '-') || ' ' ||
      (f -> 'teams' -> 'away' ->> 'name'), ' | ' order by (f -> 'fixture' ->> 'date') desc)
   from (select f from jsonb_array_elements(r.content::jsonb -> 'response') f
         order by (f -> 'fixture' ->> 'date') desc limit 5) z
  ) as latest_5
from tips_api_test t
left join net._http_response r on r.id = t.request_id
order by t.label;

-- ===== STEP 3: clean up (after you've sent the screenshot) =====
-- drop table tips_api_test;

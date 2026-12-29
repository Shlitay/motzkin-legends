-- Score feed: keep the request counter in step with API-Football's real
-- daily usage (added 2026-12-29). On 27.12 the feed counted only its own
-- requests (cap 97 of the API's 100) while ~6 more were made by hand that
-- day (team-ID lookups); the API hit its real limit at 23:02 Israel time,
-- 90 minutes into Crystal Palace-Arsenal, and refused every request after
-- that, so the owner ended the match by hand (1-1, correct).
--
-- New cron job score-feed-quota (every 5 minutes) runs
-- score_feed_quota_tick(): it asks the API's /status endpoint, which does
-- NOT count toward the quota, how many requests were used today, and raises
-- score_feed.requests_today to that number when it's higher. The feed's
-- spreading (score-feed-smart-interval.sql), the odds and the tips all read
-- requests_today, so they slow down by themselves when requests are made
-- outside the feed. Never lowers the counter; a reading taken before 00:00
-- UTC is not applied to the next day. Nothing else changes.
--
-- Safe to re-run.

begin;

alter table score_feed
  add column if not exists quota_request_id bigint,
  add column if not exists quota_request_at timestamptz,
  add column if not exists quota_checked_at timestamptz,
  add column if not exists api_requests_current int;

create or replace function score_feed_quota_tick()
returns void
language plpgsql
security definer
as $$
declare
  s score_feed%rowtype;
  v_resp record;
  v_cur int;
  v_key text;
  v_today date := (now() at time zone 'UTC')::date;
begin
  select * into s from score_feed where id = 1 for update;

  -- Step 1: read the previous /status answer, if it has arrived.
  if s.quota_request_id is not null then
    select status_code, content into v_resp
    from net._http_response where id = s.quota_request_id;

    if found then
      begin
        if v_resp.status_code = 200 then
          v_cur := (v_resp.content::jsonb -> 'response' -> 'requests' ->> 'current')::int;
        end if;
      exception when others then
        v_cur := null;
      end;

      -- Only a reading taken today (UTC) counts for today.
      if v_cur is not null and (s.quota_request_at at time zone 'UTC')::date = v_today then
        if s.requests_day is distinct from v_today then
          update score_feed set requests_day = v_today, requests_today = v_cur where id = 1;
        elsif v_cur > s.requests_today then
          update score_feed set requests_today = v_cur where id = 1;
        end if;
        update score_feed set api_requests_current = v_cur, quota_checked_at = now() where id = 1;
      end if;

      update score_feed set quota_request_id = null where id = 1;
    elsif s.quota_request_at < now() - interval '3 minutes' then
      update score_feed set quota_request_id = null where id = 1;
    else
      return;  -- still waiting for it
    end if;
  end if;

  -- Step 2: ask again.
  select decrypted_secret into v_key from vault.decrypted_secrets where name = 'api_football_key';
  if v_key is null then
    return;
  end if;

  update score_feed
  set quota_request_id = net.http_get(
        url := 'https://v3.football.api-sports.io/status',
        headers := jsonb_build_object('x-apisports-key', v_key),
        timeout_milliseconds := 30000
      ),
      quota_request_at = now()
  where id = 1;
end;
$$;

revoke all on function score_feed_quota_tick() from public, anon, authenticated;

select cron.schedule('score-feed-quota', '*/5 * * * *', 'select score_feed_quota_tick()');

commit;

-- Check: the new job, and the counter (api_requests_current fills in
-- within 10 minutes).
select jobid, jobname, schedule from cron.job where jobname = 'score-feed-quota';

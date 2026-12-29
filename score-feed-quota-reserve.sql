-- Score feed: slow down as the daily quota runs short, and keep requests
-- back for final whistles (added 2026-12-29, owner's request after
-- Crystal Palace-Arsenal on 27.12 lost its final score to the API's daily
-- limit; see also score-feed-quota-sync.sql, which makes the counter real).
--
-- score_feed_tick(), redefined from score-feed-smart-interval.sql (its
-- latest definition). Only the interval logic changed:
--   * 2 requests per match still to finish today (UTC) are kept back, so
--     the spreading uses daily_cap - used - 2 - reserve;
--   * when that runs short the gap between checks grows up to 30 minutes
--     (was capped at 15);
--   * when only the reserve is left, the feed checks only matches due to
--     end (110+ minutes after kickoff), every 10 minutes, until they end.
-- The hard stop at daily_cap is unchanged.
--
-- Safe to re-run.

begin;

create or replace function score_feed_tick()
returns void
language plpgsql
security definer
as $$
declare
  s score_feed%rowtype;
  v_resp record;
  v_summary text;
  v_dates date[];
  v_date date;
  v_key text;
  v_today date := (now() at time zone 'UTC')::date;
  v_recent boolean;
  v_used int;
  v_interval int;
  v_left int;
  v_play_minutes int;
  v_ht_until timestamptz;
  v_reserve int;
begin
  select * into s from score_feed where id = 1 for update;

  -- Step 1: handle the previous request's response, if it has arrived.
  if s.last_request_id is not null then
    select status_code, content, error_msg, timed_out into v_resp
    from net._http_response where id = s.last_request_id;

    if found then
      begin
        if v_resp.status_code = 200 then
          v_summary := score_feed_apply(v_resp.content::jsonb);
          update score_feed set last_checked_at = now(), last_error = null, last_error_at = null where id = 1;
          if v_summary is not null then
            update score_feed set last_update_at = now(), last_update_summary = v_summary where id = 1;
          end if;
        else
          update score_feed
          set last_error = format('HTTP %s %s', coalesce(v_resp.status_code::text, ''), coalesce(v_resp.error_msg, '')),
              last_error_at = now()
          where id = 1;
        end if;
      exception when others then
        update score_feed set last_error = sqlerrm, last_error_at = now() where id = 1;
      end;
      update score_feed set last_request_id = null where id = 1;
      s.last_request_id := null;
    elsif s.last_request_at < now() - interval '3 minutes' then
      update score_feed
      set last_request_id = null, last_error = 'no response from the API', last_error_at = now()
      where id = 1;
      s.last_request_id := null;
    else
      return;  -- still waiting for it
    end if;
  end if;

  if s.paused then
    return;
  end if;

  -- Step 2: is any match live right now?
  -- Unfinished matches stay eligible for 8 hours, so a match the cap cut off
  -- late at night still gets its final score once the quota resets at 00:00
  -- UTC (the 4-hour window used to close at that exact moment for a 22:00
  -- Israel kickoff).
  select array_agg(distinct (kickoff_at at time zone 'UTC')::date order by (kickoff_at at time zone 'UTC')::date),
         bool_or(kickoff_at > now() - interval '4 hours')
  into v_dates, v_recent
  from matches
  where not is_final
    and kickoff_at <= now()
    and kickoff_at > now() - interval '8 hours';

  if v_dates is null then
    return;
  end if;

  v_used := case when s.requests_day = v_today then s.requests_today else 0 end;

  -- Spread what's left of today's quota over the playing minutes still ahead
  -- today, instead of a fixed 5 minutes that runs out by the evening. A
  -- match is "in play" from kickoff to +48 min and from +62 to +115 min
  -- (half-time skipped); one still unfinished after that counts as 20 more
  -- minutes. Overlapping matches count once — one request covers them all.
  -- Minutes after 00:00 UTC (02:00 Israel) don't count: the quota resets.
  -- 2 requests stay in reserve.
  -- Kept back for final whistles (score-feed-quota-reserve.sql): 2
  -- requests for every match still to finish today (UTC), so the last
  -- match of the day always gets its final score.
  select 2 * count(*) into v_reserve
  from matches m
  where not m.is_final
    and m.kickoff_at > now() - interval '4 hours'
    and m.kickoff_at < (v_today + 1)::timestamp at time zone 'UTC';

  v_left := s.daily_cap - v_used - 2 - v_reserve;

  select count(*) into v_play_minutes
  from generate_series(
         date_trunc('minute', now()),
         (v_today + 1)::timestamp at time zone 'UTC' - interval '1 minute',
         interval '1 minute'
       ) t
  where exists (
    select 1 from matches m
    where not m.is_final
      and m.kickoff_at > now() - interval '4 hours'
      and (
        (t >= m.kickoff_at and t < m.kickoff_at + interval '48 minutes')
        or (t >= m.kickoff_at + interval '62 minutes'
            and t < greatest(m.kickoff_at + interval '115 minutes', now() + interval '20 minutes'))
      )
  );

  if v_left > 0 then
    v_interval := ceil(v_play_minutes::numeric / v_left)::int;
    -- interval_minutes is the fastest allowed. When the quota runs short
    -- the gap grows up to 30 minutes (was capped at 15, which could spend
    -- the last requests before the final whistle).
    v_interval := least(greatest(v_interval, s.interval_minutes), 30);
  else
    -- Only the reserve is left: check only for final whistles (a match
    -- 110+ minutes after kickoff), every 10 minutes.
    if not exists (
      select 1 from matches m
      where not m.is_final
        and m.kickoff_at <= now() - interval '110 minutes'
        and m.kickoff_at > now() - interval '8 hours'
    ) then
      return;
    end if;
    v_interval := 10;
  end if;

  -- Only stragglers past the 4-hour mark: finishing them isn't urgent, and a
  -- match that never finishes (abandoned, postponed) mustn't burn the quota.
  if not v_recent then
    v_interval := greatest(v_interval, 30);
  end if;

  -- Half-time: when every match being played is at half-time, wait for the
  -- second half (about 62 minutes after the earliest of their kickoffs).
  select min(m.kickoff_at) + interval '62 minutes' into v_ht_until
  from matches m
  where not m.is_final
    and m.kickoff_at <= now()
    and m.kickoff_at > now() - interval '4 hours'
  having bool_and(m.live_status = 'HT');

  if v_ht_until is not null and now() < v_ht_until then
    return;
  end if;

  if s.last_request_at is not null
     and now() < s.last_request_at + make_interval(mins => v_interval) - interval '20 seconds' then
    return;
  end if;

  if s.requests_day is distinct from v_today then
    update score_feed set requests_day = v_today, requests_today = 0 where id = 1;
    s.requests_today := 0;
  end if;

  if s.requests_today >= s.daily_cap then
    update score_feed set last_error = 'daily request cap reached', last_error_at = now() where id = 1;
    return;
  end if;

  select decrypted_secret into v_key from vault.decrypted_secrets where name = 'api_football_key';
  if v_key is null then
    update score_feed set last_error = 'API key missing from Vault', last_error_at = now() where id = 1;
    return;
  end if;

  -- Matches on two dates at once (rare): alternate between them.
  v_date := v_dates[1];
  if array_length(v_dates, 1) > 1 and s.last_request_date = v_dates[1] then
    v_date := v_dates[2];
  end if;

  update score_feed
  set last_request_id = net.http_get(
        url := 'https://v3.football.api-sports.io/fixtures',
        params := jsonb_build_object('date', v_date::text),
        headers := jsonb_build_object('x-apisports-key', v_key),
        timeout_milliseconds := 30000
      ),
      last_request_at = now(),
      last_request_date = v_date,
      requests_today = requests_today + 1
  where id = 1;
end;
$$;

commit;

-- Check: the feed's counter and settings.
select daily_cap, interval_minutes, requests_day, requests_today from score_feed where id = 1;

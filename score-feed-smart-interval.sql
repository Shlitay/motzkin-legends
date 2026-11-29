-- Score feed: smarter use of the free plan's 100 requests a day (added
-- 2026-11-29). The owner saw live scores update every 10–12 minutes: the
-- feed checked every 5 minutes until 70 requests were used, then every 10,
-- and on a full match day the 70 ran out by the afternoon. The odds lookups
-- (1 request per finished match) also ate into the same quota mid-match-day.
--
-- 1) daily_cap 90 -> 97 (the API's own limit is 100; 3 kept spare) and
--    interval_minutes 5 -> 2, now the *fastest* allowed check.
-- 2) score_feed_tick(), redefined from score-feed-finish-late-matches.sql
--    (its latest definition). Only the interval logic in step 2 changed:
--      * the remaining quota is spread evenly over the playing minutes still
--        ahead today, so a light day gets checks every 2–3 minutes and a
--        busy one an even pace all day instead of 5-then-10
--      * half-time is skipped (no checks while every match being played is
--        at half-time)
--      * never slower than 15 minutes; stragglers past 4 hours stay at 30
-- 3) score_feed_odds_tick(), redefined from add-odds-tiebreak.sql (its
--    latest and only definition): no odds requests while a match is live or
--    starts within 2 hours, so match-day requests all go to live scores.
--
-- Safe to re-run.

begin;

update score_feed set daily_cap = 97, interval_minutes = 2 where id = 1;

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
  v_left := s.daily_cap - v_used - 2;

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

  v_interval := ceil(v_play_minutes::numeric / greatest(v_left, 1))::int;
  -- interval_minutes is the fastest allowed; never slower than 15.
  v_interval := least(greatest(v_interval, s.interval_minutes), 15);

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

create or replace function score_feed_odds_tick()
returns void
language plpgsql
security definer
as $$
declare
  s score_feed%rowtype;
  v_resp record;
  v_payload jsonb;
  v_bm jsonb;
  v_values jsonb;
  v_home numeric;
  v_draw numeric;
  v_away numeric;
  v_round uuid;
  v_match matches%rowtype;
  v_key text;
  v_today date := (now() at time zone 'UTC')::date;
begin
  select * into s from score_feed where id = 1 for update;

  -- Step 1: the previous odds request's response.
  if s.odds_request_id is not null then
    select status_code, content, error_msg into v_resp
    from net._http_response where id = s.odds_request_id;

    if found then
      begin
        if v_resp.status_code = 200 then
          v_payload := v_resp.content::jsonb;
          -- Bet365 (id 8) when it has the match, otherwise the first bookmaker.
          select b into v_bm
          from jsonb_array_elements(coalesce(v_payload -> 'response' -> 0 -> 'bookmakers', '[]'::jsonb)) b
          order by ((b ->> 'id')::int = 8) desc
          limit 1;

          select bet -> 'values' into v_values
          from jsonb_array_elements(coalesce(v_bm -> 'bets', '[]'::jsonb)) bet
          where (bet ->> 'id')::int = 1
          limit 1;

          select max((v ->> 'odd')::numeric) filter (where v ->> 'value' = 'Home'),
                 max((v ->> 'odd')::numeric) filter (where v ->> 'value' = 'Draw'),
                 max((v ->> 'odd')::numeric) filter (where v ->> 'value' = 'Away')
          into v_home, v_draw, v_away
          from jsonb_array_elements(coalesce(v_values, '[]'::jsonb)) v;

          if v_home is not null and v_draw is not null and v_away is not null then
            update matches
            set odds_home = v_home, odds_draw = v_draw, odds_away = v_away
            where id = s.odds_match_id
            returning round_id into v_round;
            perform recompute_round_standings(v_round);
            update score_feed set odds_last_error = null where id = 1;
          else
            update score_feed
            set odds_last_error = left('no odds in response: ' || coalesce(v_payload ->> 'errors', ''), 300)
            where id = 1;
          end if;
        else
          update score_feed
          set odds_last_error = format('HTTP %s %s', coalesce(v_resp.status_code::text, ''), coalesce(v_resp.error_msg, ''))
          where id = 1;
        end if;
      exception when others then
        update score_feed set odds_last_error = sqlerrm where id = 1;
      end;
      update score_feed set odds_request_id = null, odds_match_id = null where id = 1;
      return;
    elsif s.odds_request_at < now() - interval '3 minutes' then
      update score_feed
      set odds_request_id = null, odds_match_id = null, odds_last_error = 'no response from the API'
      where id = 1;
    end if;
    return;
  end if;

  if s.paused then
    return;
  end if;

  -- Step 2: an ended match without odds. The API keeps odds about 7 days
  -- after a match; two tries each so a match with no odds can't burn quota.
  select * into v_match
  from matches
  where is_final
    and api_fixture_id is not null
    and odds_home is null
    and odds_attempts < 2
    and kickoff_at > now() - interval '6 days'
  order by kickoff_at
  limit 1;

  if v_match.id is null then
    return;
  end if;

  -- Live scores first: no odds requests while a match is being played or
  -- about to start. The odds wait for the quiet hours (the API keeps them
  -- about a week), so match-day requests all go to live scores.
  if exists (
    select 1 from matches m
    where not m.is_final
      and m.kickoff_at < now() + interval '2 hours'
      and m.kickoff_at > now() - interval '4 hours'
  ) then
    return;
  end if;

  if s.requests_day is distinct from v_today then
    update score_feed set requests_day = v_today, requests_today = 0 where id = 1;
    s.requests_today := 0;
  end if;

  -- Live scores come first: keep 15 requests of the daily cap for them.
  if s.requests_today >= s.daily_cap - 15 then
    return;
  end if;

  select decrypted_secret into v_key from vault.decrypted_secrets where name = 'api_football_key';
  if v_key is null then
    return;
  end if;

  update matches set odds_attempts = odds_attempts + 1 where id = v_match.id;

  update score_feed
  set odds_request_id = net.http_get(
        url := 'https://v3.football.api-sports.io/odds',
        params := jsonb_build_object('fixture', v_match.api_fixture_id::text, 'bet', '1'),
        headers := jsonb_build_object('x-apisports-key', v_key),
        timeout_milliseconds := 30000
      ),
      odds_request_at = now(),
      odds_match_id = v_match.id,
      requests_today = requests_today + 1
  where id = 1;
end;
$$;

commit;

select interval_minutes, daily_cap, requests_today from score_feed where id = 1;

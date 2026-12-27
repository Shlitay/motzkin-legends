-- Score feed safety net (added 2026-12-27, owner's request after the feed
-- missed Maccabi Haifa-Hapoel Raanana on 26.12: a by-name team row said
-- 'Hapoel Raanana' and API-Football says "Hapoel Ra'anana").
--
-- 1) score_feed_apply() learns a team it can't recognise. When a fixture
--    doesn't match by both teams, but ONE side matches a match in the app
--    and the kickoff is the same (within 20 minutes), it's that match: a
--    team never plays two matches at once. The feed links the fixture,
--    saves the other team's API ID into team_api_ids (only if that team had
--    no ID yet, and the ID isn't already used by another name), updates
--    the score as usual and writes "זוהתה קבוצה: ..." into the summary on
--    /manager. Only when exactly one match fits; otherwise nothing changes.
--    Redefined from its latest definition (add-result-source.sql); the rest
--    of the function is unchanged.
-- 2) score_feed_health() for /manager's "עדכון אוטומטי" section, manager
--    only. Warns about:
--      no_id - a team in an upcoming match (or one from the last day)
--              without an API team ID (matched only by its name, which is
--              how 26.12 went wrong);
--      stuck - a match that kicked off over 3 hours ago (last 3 days) and
--              still has no final result: check it and enter it by hand.
-- 3) Pins Hapoel Tel Aviv to API team ID 4501 (checked on the 27.12
--    fixtures list; it was the last by-name row in round 7).
--
-- Safe to re-run.

begin;

-- Does this team row match the API side (by ID, or by name if no ID)?
create or replace function score_feed_team_is(p_team text, p_api_id int, p_api_name text)
returns boolean
language sql
stable
security definer
as $$
  select exists (
    select 1 from team_api_ids t
    where t.team_name = p_team
      and (t.api_team_id = p_api_id or lower(t.api_name) = lower(p_api_name))
  );
$$;

create or replace function score_feed_apply(p_payload jsonb)
returns text
language plpgsql
security definer
as $$
declare
  f jsonb;
  v_errors jsonb := p_payload -> 'errors';
  v_fixture_id bigint;
  v_status text;
  v_home int;
  v_away int;
  v_final boolean;
  v_match matches%rowtype;
  v_changes text[] := '{}';
  v_home_id int;
  v_away_id int;
  v_home_name text;
  v_away_name text;
  v_kickoff timestamptz;
  v_candidates int;
  v_learn_team text;
  v_learn_id int;
  v_learn_name text;
begin
  if v_errors is not null and (
       (jsonb_typeof(v_errors) = 'object' and v_errors <> '{}'::jsonb)
    or (jsonb_typeof(v_errors) = 'array' and jsonb_array_length(v_errors) > 0)
  ) then
    raise exception 'API error: %', v_errors::text;
  end if;

  -- Default predictions and the 0-0 kickoff baseline first, exactly as
  -- when someone opens the app.
  perform lock_expired_rounds();

  for f in select value from jsonb_array_elements(coalesce(p_payload -> 'response', '[]'::jsonb))
  loop
    v_fixture_id := (f -> 'fixture' ->> 'id')::bigint;
    v_home_id := (f -> 'teams' -> 'home' ->> 'id')::int;
    v_away_id := (f -> 'teams' -> 'away' ->> 'id')::int;
    v_home_name := f -> 'teams' -> 'home' ->> 'name';
    v_away_name := f -> 'teams' -> 'away' ->> 'name';
    v_kickoff := (f -> 'fixture' ->> 'date')::timestamptz;

    -- SELECT INTO with no row sets every field to null, so v_match.id
    -- doubles as the "found" check here and below.
    select * into v_match from matches where api_fixture_id = v_fixture_id;

    if v_match.id is null then
      select m.* into v_match
      from matches m
      where m.api_fixture_id is null
        and score_feed_team_is(m.home_team, v_home_id, v_home_name)
        and score_feed_team_is(m.away_team, v_away_id, v_away_name)
        and abs(extract(epoch from (m.kickoff_at - v_kickoff))) <= 6 * 3600
      limit 1;

      -- Safety net (1): one side matches, same kickoff, and the other
      -- team has no API ID yet. Exactly one such match, or skip.
      if v_match.id is null then
        select count(*) into v_candidates
        from matches m
        where m.api_fixture_id is null
          and not m.is_final
          and abs(extract(epoch from (m.kickoff_at - v_kickoff))) <= 20 * 60
          and (
               (score_feed_team_is(m.home_team, v_home_id, v_home_name)
                and not score_feed_team_is(m.away_team, v_away_id, v_away_name)
                and not exists (select 1 from team_api_ids t
                                where t.team_name = m.away_team and t.api_team_id is not null))
            or (score_feed_team_is(m.away_team, v_away_id, v_away_name)
                and not score_feed_team_is(m.home_team, v_home_id, v_home_name)
                and not exists (select 1 from team_api_ids t
                                where t.team_name = m.home_team and t.api_team_id is not null))
          );

        if v_candidates = 1 then
          select m.* into v_match
          from matches m
          where m.api_fixture_id is null
            and not m.is_final
            and abs(extract(epoch from (m.kickoff_at - v_kickoff))) <= 20 * 60
            and (
                 (score_feed_team_is(m.home_team, v_home_id, v_home_name)
                  and not score_feed_team_is(m.away_team, v_away_id, v_away_name)
                  and not exists (select 1 from team_api_ids t
                                  where t.team_name = m.away_team and t.api_team_id is not null))
              or (score_feed_team_is(m.away_team, v_away_id, v_away_name)
                  and not score_feed_team_is(m.home_team, v_home_id, v_home_name)
                  and not exists (select 1 from team_api_ids t
                                  where t.team_name = m.home_team and t.api_team_id is not null))
            );

          if score_feed_team_is(v_match.home_team, v_home_id, v_home_name) then
            v_learn_team := v_match.away_team;
            v_learn_id := v_away_id;
            v_learn_name := v_away_name;
          else
            v_learn_team := v_match.home_team;
            v_learn_id := v_home_id;
            v_learn_name := v_home_name;
          end if;

          -- Learn the ID unless another team name already holds it.
          if v_learn_id is not null
             and not exists (select 1 from team_api_ids where api_team_id = v_learn_id) then
            insert into team_api_ids (team_name, api_team_id, api_name)
            values (v_learn_team, v_learn_id, v_learn_name)
            on conflict (team_name) do update
              set api_team_id = excluded.api_team_id, api_name = excluded.api_name
              where team_api_ids.api_team_id is null;
          end if;

          v_changes := v_changes || format('זוהתה קבוצה: %s = %s', v_learn_team, v_learn_name);
        end if;
      end if;

      if v_match.id is null then
        continue;
      end if;

      update matches set api_fixture_id = v_fixture_id where id = v_match.id;
    end if;

    if v_match.is_final or v_match.kickoff_at > now() then
      continue;
    end if;

    v_status := f -> 'fixture' -> 'status' ->> 'short';

    if v_status in ('1H', 'HT', '2H', 'ET', 'BT', 'P', 'LIVE') then
      v_home := (f -> 'goals' ->> 'home')::int;
      v_away := (f -> 'goals' ->> 'away')::int;
      v_final := false;
    elsif v_status in ('FT', 'AET', 'PEN') then
      v_home := coalesce((f -> 'score' -> 'fulltime' ->> 'home')::int, (f -> 'goals' ->> 'home')::int);
      v_away := coalesce((f -> 'score' -> 'fulltime' ->> 'away')::int, (f -> 'goals' ->> 'away')::int);
      v_final := true;
    else
      continue;  -- not started, postponed, cancelled, abandoned, etc.
    end if;

    if v_home is null or v_away is null then
      continue;
    end if;

    -- Match clock for the live badge on /predictions. The page adds the
    -- minutes passed since live_updated_at, so it keeps ticking between
    -- the feed's 5-minute checks.
    update matches
    set live_status = v_status,
        live_minute = (f -> 'fixture' -> 'status' ->> 'elapsed')::int,
        live_extra = (f -> 'fixture' -> 'status' ->> 'extra')::int,
        live_updated_at = now()
    where id = v_match.id;

    -- A result the manager entered by hand is never overwritten
    -- (add-result-source.sql). The live clock above still updates.
    if v_match.result_source = 'manual' then
      continue;
    end if;

    if v_match.home_score is distinct from v_home
       or v_match.away_score is distinct from v_away
       or v_final then
      perform apply_match_result(v_match.id, v_home, v_away, v_final);
      update matches set result_source = 'auto' where id = v_match.id;
      -- Away score first on purpose: the summary is shown in a Hebrew
      -- (RTL) line, where "a-b" still renders left to right, so this puts
      -- each team's goals next to its own name (same as MatchRow's
      -- "תוצאה נוכחית" line).
      v_changes := v_changes || format('%s %s-%s %s%s',
        v_match.home_team, v_away, v_home, v_match.away_team,
        case when v_final then ' (סיום)' else '' end);
    end if;
  end loop;

  return nullif(array_to_string(v_changes, ' · '), '');
end;
$$;

-- (2) Warnings for /manager.
create or replace function score_feed_health()
returns table (kind text, label text, kickoff_at timestamptz)
language sql
stable
security definer
as $$
  select * from (
    select distinct on (x.team) 'no_id'::text, x.team, x.kickoff_at
    from (
      select m.home_team as team, m.kickoff_at from matches m
      where m.kickoff_at >= now() - interval '1 day' and not m.is_final
      union all
      select m.away_team, m.kickoff_at from matches m
      where m.kickoff_at >= now() - interval '1 day' and not m.is_final
    ) x
    where not exists (select 1 from team_api_ids t
                      where t.team_name = x.team and t.api_team_id is not null)
    order by x.team, x.kickoff_at
  ) a
  where is_manager()
  union all
  select 'stuck'::text, m.home_team || ' – ' || m.away_team, m.kickoff_at
  from matches m
  where is_manager()
    and not m.is_final
    and m.kickoff_at < now() - interval '3 hours'
    and m.kickoff_at > now() - interval '3 days'
  order by 1, 3;
$$;

revoke all on function score_feed_health() from public, anon;
grant execute on function score_feed_health() to authenticated;
revoke all on function score_feed_team_is(text, int, text) from public, anon, authenticated;

-- (3) Hapoel Tel Aviv: from by-name to its ID.
update team_api_ids set api_team_id = 4501, api_name = 'Hapoel Tel Aviv'
where team_name = 'הפועל תל אביב'
  and not exists (select 1 from team_api_ids where api_team_id = 4501);

commit;

-- Check: teams of the last 60 days' matches that still have no API ID
-- (expected: none).
select x.team as team_name, coalesce(t.api_name, '(no team_api_ids row)') as api_name
from (select home_team as team from matches where kickoff_at > now() - interval '60 days'
      union
      select away_team from matches where kickoff_at > now() - interval '60 days') x
left join team_api_ids t on t.team_name = x.team
where t.api_team_id is null
order by 1;

-- Match tips 💡, head-to-head from API-Football (added 2026-12-15, owner's
-- request). Follows add-match-tips.sql (#86), which reads match_tip_facts.
--
-- Free-plan test (query-tips-api-test.sql, 2026-12-15): fixtures/headtohead
-- with only h2h=<id>-<id> works and returns every meeting, this season's
-- included (MTA-Haifa: 47). The "last" parameter is blocked on the free plan,
-- so the last 5 finished meetings are picked here. Team form
-- (fixtures?team=..&last=5) is blocked too; form comes from our own data.
--
-- tips_h2h_tick(), every 10 minutes (pg_cron "match-tips-h2h"):
--   1) collects answers that arrived and writes up to 3 facts per match:
--        h2h        who won more of the last (up to) 5 finished meetings
--        h2h_last   the last meeting's result and date
--        h2h_goals  average goals in those meetings
--   2) sends 1 request per match of an OPEN round that hasn't kicked off,
--      when both teams have an API team id (team_api_ids); at most 5 per
--      tick. Each match is asked once (match_tip_requests). Shares the score
--      feed's daily counter and keeps 30 requests spare for live scores;
--      does nothing while the feed is paused in /manager.
-- About 11 requests per round. Safe to re-run.

begin;

drop table if exists tips_api_test;  -- the one-off test's table

create table if not exists match_tip_requests (
  match_id uuid primary key references matches(id) on delete cascade,
  request_id bigint,
  requested_at timestamptz not null default now(),
  done boolean not null default false
);
alter table match_tip_requests enable row level security;  -- no policies: database only

create or replace function tips_h2h_tick()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  q record;
  m matches%rowtype;
  v_home_id int;
  v_away_id int;
  v_body jsonb;
  v_n int; v_wh int; v_wa int; v_d int; v_goals numeric;
  v_last jsonb;
  v_lh int; v_la int; v_last_home_id int;
  v_gh int; v_ga int;  -- last meeting, from OUR home team's side
  v_date text;
  s score_feed%rowtype;
  v_today date := (now() at time zone 'UTC')::date;
  v_key text;
  v_budget int;
begin
  -- 1) collect
  for q in
    select r.match_id, r.request_id, r.requested_at, h.status_code, h.content
    from match_tip_requests r
    left join net._http_response h on h.id = r.request_id
    where not r.done
  loop
    if q.status_code is null then
      -- no answer yet; give up after 30 minutes
      if q.requested_at < now() - interval '30 minutes' then
        update match_tip_requests set done = true where match_id = q.match_id;
      end if;
      continue;
    end if;

    update match_tip_requests set done = true where match_id = q.match_id;
    if q.status_code <> 200 then
      continue;
    end if;
    v_body := q.content::jsonb;
    if jsonb_typeof(v_body -> 'errors') = 'object' and v_body -> 'errors' <> '{}'::jsonb then
      continue;
    end if;

    select * into m from matches where id = q.match_id;
    select api_team_id into v_home_id from team_api_ids where team_name = m.home_team;
    select api_team_id into v_away_id from team_api_ids where team_name = m.away_team;

    with last5 as (
      select (f -> 'teams' -> 'home' ->> 'id')::int as hid,
             (f -> 'goals' ->> 'home')::int as gh,
             (f -> 'goals' ->> 'away')::int as ga,
             (f -> 'fixture' ->> 'date')::timestamptz as d
      from jsonb_array_elements(coalesce(v_body -> 'response', '[]'::jsonb)) f
      where f -> 'fixture' -> 'status' ->> 'short' in ('FT', 'AET', 'PEN')
        and f -> 'goals' ->> 'home' is not null
      order by (f -> 'fixture' ->> 'date')::timestamptz desc
      limit 5
    )
    select count(*),
      count(*) filter (where (hid = v_home_id and gh > ga) or (hid <> v_home_id and ga > gh)),
      count(*) filter (where (hid = v_away_id and gh > ga) or (hid <> v_away_id and ga > gh)),
      count(*) filter (where gh = ga),
      avg(gh + ga),
      (select jsonb_build_object('hid', l.hid, 'gh', l.gh, 'ga', l.ga, 'd', l.d) from last5 l order by l.d desc limit 1)
    into v_n, v_wh, v_wa, v_d, v_goals, v_last
    from last5;

    if v_n = 0 then
      continue;
    end if;

    -- last meeting, from our home team's side
    v_last_home_id := (v_last ->> 'hid')::int;
    v_lh := (v_last ->> 'gh')::int;
    v_la := (v_last ->> 'ga')::int;
    if v_last_home_id = v_home_id then
      v_gh := v_lh; v_ga := v_la;
    else
      v_gh := v_la; v_ga := v_lh;
    end if;
    v_date := to_char(((v_last ->> 'd')::timestamptz) at time zone 'Asia/Jerusalem', 'DD.MM.YY');

    insert into match_tip_facts (match_id, kind, text) values (m.id, 'h2h_last',
      'במפגש האחרון ביניהן (' || v_date || ') '
      || case
           when v_gh > v_ga then m.home_team || ' ניצחה ' || v_gh || '-' || v_ga || '.'
           when v_ga > v_gh then m.away_team || ' ניצחה ' || v_ga || '-' || v_gh || '.'
           else 'נגמר בתיקו ' || v_gh || '-' || v_ga || '.'
         end)
    on conflict (match_id, kind) do update set text = excluded.text, created_at = now();

    if v_n >= 2 then
      insert into match_tip_facts (match_id, kind, text) values (m.id, 'h2h',
        case
          when v_wh > v_wa then
            m.home_team || ' ניצחה ב־' || v_wh || ' מתוך ' || v_n || ' המפגשים האחרונים מול ' || m.away_team || ' ⚔️'
          when v_wa > v_wh then
            m.away_team || ' ניצחה ב־' || v_wa || ' מתוך ' || v_n || ' המפגשים האחרונים מול ' || m.home_team || ' ⚔️'
          when v_d = v_n then
            v_n || ' המפגשים האחרונים בין ' || m.home_team || ' לבין ' || m.away_team || ' נגמרו כולם בתיקו 🤝'
          else
            'ב־' || v_n || ' המפגשים האחרונים בין ' || m.home_team || ' לבין ' || m.away_team || ': '
            || v_wh || ' ניצחונות לכל צד' || case when v_d > 0 then ' ו־' || v_d || ' תיקו' else '' end || '. שוויון מוחלט ⚖️'
        end)
      on conflict (match_id, kind) do update set text = excluded.text, created_at = now();

      insert into match_tip_facts (match_id, kind, text) values (m.id, 'h2h_goals',
        'ב־' || v_n || ' המפגשים האחרונים בין ' || m.home_team || ' לבין ' || m.away_team
        || ' נכבשו בממוצע ' || round(v_goals, 1) || ' שערים למשחק.')
      on conflict (match_id, kind) do update set text = excluded.text, created_at = now();
    end if;
  end loop;

  -- 2) request
  select * into s from score_feed where id = 1;
  if not found or s.paused then
    return;
  end if;
  if s.requests_day is distinct from v_today then
    update score_feed set requests_day = v_today, requests_today = 0 where id = 1;
    s.requests_today := 0;
  end if;
  v_budget := least(5, s.daily_cap - 30 - s.requests_today);
  if v_budget <= 0 then
    return;
  end if;

  select decrypted_secret into v_key from vault.decrypted_secrets where name = 'api_football_key';
  if v_key is null then
    return;
  end if;

  for q in
    select mt.id as match_id, th.api_team_id as hid, ta.api_team_id as aid
    from matches mt
    join rounds r on r.id = mt.round_id and r.status = 'open'
    join team_api_ids th on th.team_name = mt.home_team and th.api_team_id is not null
    join team_api_ids ta on ta.team_name = mt.away_team and ta.api_team_id is not null
    where mt.kickoff_at > now()
      and not exists (select 1 from match_tip_requests x where x.match_id = mt.id)
    order by mt.kickoff_at
    limit v_budget
  loop
    insert into match_tip_requests (match_id, request_id)
    values (q.match_id, net.http_get(
      url := 'https://v3.football.api-sports.io/fixtures/headtohead',
      params := jsonb_build_object('h2h', q.hid || '-' || q.aid),
      headers := jsonb_build_object('x-apisports-key', v_key),
      timeout_milliseconds := 30000));
    update score_feed set requests_today = requests_today + 1 where id = 1;
  end loop;
end;
$$;

commit;

select cron.schedule('match-tips-h2h', '*/10 * * * *', 'select tips_h2h_tick()');

-- Check (run again 10-20 minutes after a round is opened): the head-to-head
-- facts of the open round, and matches still waiting or skipped (a team
-- without an API team id gets no head-to-head).
-- select m.home_team || ' – ' || m.away_team as match, f.kind, f.text
-- from rounds r join matches m on m.round_id = r.id
-- left join match_tip_facts f on f.match_id = m.id
-- where r.status = 'open'
-- order by m.kickoff_at, f.kind;

-- Match tips 💡, wording fixes (added 2026-12-16, after the first real check on
-- season 2 round 6). Redefines functions from add-match-tips.sql (#86) and
-- add-match-tip-h2h.sql (#87); this file is now their latest definition.
--   tips_wdl_phrase  "2 תיקו" -> "2 תוצאות תיקו".
--   match_tips       the league's hit rate shows only when it says something:
--                    40% or less, or 60% and up.
--   tips_h2h_tick    "Juventus won 1 of the last 5" hid 4 draws. Now: mostly
--                    draws says so, a team is named only when it won more than
--                    half, and anything else gives the full balance
--                    (new helper tips_h2h_phrase).
-- Open rounds are asked again (about 9 requests) so their stored tips get the
-- new wording: up to 5 matches every 10 minutes, collected on the next run.
-- The old tips keep showing until then. Safe to re-run.

begin;

create or replace function tips_wdl_phrase(w int, d int, l int)
returns text
language sql
immutable
as $$
  with parts as (
    select ord, txt from (values
      (1, case when w = 1 then 'ניצחון' when w > 1 then w || ' ניצחונות' end),
      (2, case when d = 1 then 'תיקו' when d > 1 then d || ' תוצאות תיקו' end),
      (3, case when l = 1 then 'הפסד' when l > 1 then l || ' הפסדים' end)
    ) v(ord, txt)
    where txt is not null
  ),
  numbered as (
    select txt, row_number() over (order by ord) as i, count(*) over () as n from parts
  )
  select string_agg(
    case when i = n and n > 1 then (case when txt ~ '^[0-9]' then 'ו־' else 'ו' end) || txt else txt end,
    case when i = n then ' ' else ', ' end
    order by i)
  from numbered;
$$;

create or replace function tips_h2h_phrase(p_home text, p_away text, wh int, wa int, d int)
returns text
language sql
immutable
as $$
  with parts as (
    select ord, txt from (values
      (1, case when wh = 1 then 'ניצחון ל' || p_home when wh > 1 then wh || ' ניצחונות ל' || p_home end),
      (2, case when wa = 1 then 'ניצחון ל' || p_away when wa > 1 then wa || ' ניצחונות ל' || p_away end),
      (3, case when d = 1 then 'תיקו' when d > 1 then d || ' תוצאות תיקו' end)
    ) v(ord, txt)
    where txt is not null
  ),
  numbered as (
    select txt, row_number() over (order by ord) as i, count(*) over () as n from parts
  )
  select string_agg(
    case when i = n and n > 1 then (case when txt ~ '^[0-9]' then 'ו־' else 'ו' end) || txt else txt end,
    case when i = n then ' ' else ', ' end
    order by i)
  from numbered;
$$;

create or replace function match_tips(p_match_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_match matches%rowtype;
  v_team text;
  v_tips jsonb := '[]'::jsonb;
  v_w int; v_d int; v_l int; v_n int;
  v_preds int; v_hits int; v_exact int;
  v_goals numeric;
  v_pct int;
  v_uid uuid := auth.uid();
begin
  select * into v_match from matches where id = p_match_id;
  if not found then
    return v_tips;
  end if;

  foreach v_team in array array[v_match.home_team, v_match.away_team] loop

    -- form: last 3 finished matches of the team
    select count(*) filter (where gf > ga), count(*) filter (where gf = ga), count(*) filter (where gf < ga), count(*)
    into v_w, v_d, v_l, v_n
    from (
      select case when m.home_team = v_team then m.home_score else m.away_score end as gf,
             case when m.home_team = v_team then m.away_score else m.home_score end as ga
      from matches m
      where (m.home_team = v_team or m.away_team = v_team)
        and m.is_final and m.home_score is not null and m.away_score is not null
        and m.id <> p_match_id
      order by m.kickoff_at desc
      limit 3
    ) last3;
    if v_n = 3 then
      v_tips := v_tips || jsonb_build_object('kind', 'form', 'text',
        case
          when v_w = 3 then v_team || ' מגיעה עם 3 ניצחונות רצופים במשחקים שלנו 🔥'
          when v_l = 3 then v_team || ' הפסידה ב־3 המשחקים האחרונים שלה אצלנו 📉'
          when v_d = 3 then '3 המשחקים האחרונים של ' || v_team || ' אצלנו נגמרו בתיקו 🤝'
          else 'ב־3 המשחקים האחרונים של ' || v_team || ' אצלנו: ' || tips_wdl_phrase(v_w, v_d, v_l) || '.'
        end);
    end if;

    -- hitrate: how often the league reads this team right
    select count(*),
           count(*) filter (where sign(p.pred_home_score - p.pred_away_score) = sign(m.home_score - m.away_score))
    into v_preds, v_hits
    from matches m
    join predictions p on p.match_id = m.id
    join round_participation rp on rp.round_id = m.round_id and rp.user_id = p.user_id
      and rp.payment_status <> 'rejected'
    where (m.home_team = v_team or m.away_team = v_team)
      and m.is_final and m.home_score is not null and m.away_score is not null;
    v_pct := case when v_preds >= 20 then round(100.0 * v_hits / v_preds) end;
    if v_pct <= 40 or v_pct >= 60 then
      v_tips := v_tips || jsonb_build_object('kind', 'hitrate', 'text',
        case
          when v_pct <= 40 then 'קשה לקרוא את ' || v_team || ': רק ' || v_pct || '% מהניחושים של הליגה על המשחקים שלה צדקו בכיוון 🧱'
          else v_team || ' קבוצה צפויה: ' || v_pct || '% מהניחושים של הליגה על המשחקים שלה צדקו בכיוון 🎯'
        end);
    end if;

    -- goals and draws in the team's finished matches
    select count(*), avg(m.home_score + m.away_score), count(*) filter (where m.home_score = m.away_score)
    into v_n, v_goals, v_d
    from matches m
    where (m.home_team = v_team or m.away_team = v_team)
      and m.is_final and m.home_score is not null and m.away_score is not null;
    if v_n >= 5 then
      v_tips := v_tips || jsonb_build_object('kind', 'goals', 'text',
        case
          when v_goals >= 3 then 'במשחקים של ' || v_team || ' אצלנו נכבשים בממוצע ' || round(v_goals, 1) || ' שערים. אל תתביישו עם המספרים ⚽'
          when v_goals < 2 then 'במשחקים של ' || v_team || ' אצלנו נכבשים בממוצע רק ' || round(v_goals, 1) || ' שערים. תוצאה נמוכה זה כיוון 🔒'
          else 'במשחקים של ' || v_team || ' אצלנו נכבשים בממוצע ' || round(v_goals, 1) || ' שערים.'
        end);
      if v_d * 10 >= v_n * 3 then
        v_tips := v_tips || jsonb_build_object('kind', 'draws', 'text',
          v_d || ' מתוך ' || v_n || ' המשחקים של ' || v_team || ' אצלנו נגמרו בתיקו 🤝');
      end if;
    end if;

    -- mine: the caller's own record on this team
    if v_uid is not null then
      select count(*),
             count(*) filter (where sign(p.pred_home_score - p.pred_away_score) = sign(m.home_score - m.away_score)),
             count(*) filter (where p.pred_home_score = m.home_score and p.pred_away_score = m.away_score)
      into v_preds, v_hits, v_exact
      from matches m
      join predictions p on p.match_id = m.id and p.user_id = v_uid
      where (m.home_team = v_team or m.away_team = v_team)
        and m.is_final and m.home_score is not null and m.away_score is not null;
      if v_preds >= 3 then
        v_tips := v_tips || jsonb_build_object('kind', 'mine', 'text',
          'ניחשת ' || v_preds || ' משחקים של ' || v_team || ' וצדקת בכיוון ב־' || v_hits
          || case when v_exact > 0 then ' (' || v_exact || ' בול)' else '' end || '. '
          || case
               when v_hits * 10 >= v_preds * 6 then 'היא הקבוצה שלך 💪'
               when v_hits = 0 then 'אולי הפעם? 🤞'
               else 'הזדמנות לשפר 😉'
             end);
      end if;
    end if;
  end loop;

  -- how many already predicted this match (count only)
  select count(*) into v_n
  from predictions p
  join round_participation rp on rp.round_id = v_match.round_id and rp.user_id = p.user_id
    and rp.payment_status <> 'rejected'
  where p.match_id = p_match_id;
  if v_n >= 3 then
    v_tips := v_tips || jsonb_build_object('kind', 'count', 'text',
      'כבר ' || v_n || ' שחקנים ניחשו את המשחק הזה. מה הם ניחשו? ייחשף כשהמשחקים של אותו יום יתחילו 👀');
  end if;

  -- stored API facts (head-to-head etc.)
  v_tips := v_tips || coalesce(
    (select jsonb_agg(jsonb_build_object('kind', f.kind, 'text', f.text)) from match_tip_facts f where f.match_id = p_match_id),
    '[]'::jsonb);

  return v_tips;
end;
$$;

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
          when v_d = v_n then
            v_n || ' המפגשים האחרונים בין ' || m.home_team || ' לבין ' || m.away_team || ' נגמרו כולם בתיקו 🤝'
          when v_d * 2 > v_n then
            v_d || ' מתוך ' || v_n || ' המפגשים האחרונים בין ' || m.home_team || ' לבין ' || m.away_team || ' נגמרו בתיקו 🤝'
          when v_wh * 2 > v_n then
            m.home_team || ' ניצחה ב־' || v_wh || ' מתוך ' || v_n || ' המפגשים האחרונים מול ' || m.away_team || ' ⚔️'
          when v_wa * 2 > v_n then
            m.away_team || ' ניצחה ב־' || v_wa || ' מתוך ' || v_n || ' המפגשים האחרונים מול ' || m.home_team || ' ⚔️'
          else
            'ב־' || v_n || ' המפגשים האחרונים: ' || tips_h2h_phrase(m.home_team, m.away_team, v_wh, v_wa, v_d) || ' ⚖️'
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

-- Ask again for matches of open rounds.
delete from match_tip_requests q
using matches m, rounds r
where m.id = q.match_id and r.id = m.round_id
  and r.status = 'open' and m.kickoff_at > now();

commit;

-- Check (after ~30 minutes): the stored head-to-head tips of the open round.
select m.home_team || ' – ' || m.away_team as match, f.text, f.created_at
from rounds r
join matches m on m.round_id = r.id
join match_tip_facts f on f.match_id = m.id and f.kind = 'h2h'
where r.season_id = current_season_id() and r.status = 'open'
order by m.kickoff_at;

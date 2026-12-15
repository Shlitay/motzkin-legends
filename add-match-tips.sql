-- Match tips 💡 (added 2026-12-15, owner's request): before kickoff every match
-- card on /predictions has a tip button. Each tap shows a random tip about
-- the match, never the same one twice in a row (picked in the app).
--
-- match_tips(match_id) -> jsonb array of {kind, text}
--   Built live from the league's OWN history (no API calls), per team:
--     form     last 3 finished matches of the team in the app (streaks too)
--     hitrate  % of the league's predictions on its matches that got the
--              result right (20+ predictions)
--     goals    average goals in its matches (5+ matches)
--     draws    share of its matches that ended in a draw (5+, 30%+)
--     mine     the caller's own record on its matches (3+ predictions)
--   plus for the match: how many players already predicted it (3+; only the
--   count, never what they picked), and any stored API facts (match_tip_facts,
--   e.g. head-to-head, filled in later by a separate migration).
-- "Finished" = is_final with a score. Predictions count only for players not
-- rejected in that round. Matches that aren't final are never used.
-- Safe to re-run.

begin;

-- Facts from API-Football (head-to-head etc.), written by the database only.
create table if not exists match_tip_facts (
  match_id uuid not null references matches(id) on delete cascade,
  kind text not null,
  text text not null,
  created_at timestamptz not null default now(),
  primary key (match_id, kind)
);
alter table match_tip_facts enable row level security;  -- no policies: read via match_tips()

-- "2 ניצחונות, תיקו והפסד"
create or replace function tips_wdl_phrase(w int, d int, l int)
returns text
language sql
immutable
as $$
  with parts as (
    select ord, txt from (values
      (1, case when w = 1 then 'ניצחון' when w > 1 then w || ' ניצחונות' end),
      (2, case when d = 1 then 'תיקו' when d > 1 then d || ' תיקו' end),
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
    if v_preds >= 20 then
      v_pct := round(100.0 * v_hits / v_preds);
      v_tips := v_tips || jsonb_build_object('kind', 'hitrate', 'text',
        case
          when v_pct <= 40 then 'קשה לקרוא את ' || v_team || ': רק ' || v_pct || '% מהניחושים של הליגה על המשחקים שלה צדקו בכיוון 🧱'
          when v_pct >= 60 then v_team || ' קבוצה צפויה: ' || v_pct || '% מהניחושים של הליגה על המשחקים שלה צדקו בכיוון 🎯'
          else 'על משחקים של ' || v_team || ' הליגה צודקת בכיוון ב־' || v_pct || '% מהניחושים.'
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

grant execute on function match_tips(uuid) to authenticated;

commit;

-- Check: the tips for every match of the open round (the "mine" tips are
-- missing here, because the SQL editor has no logged-in player).
select m.home_team || ' – ' || m.away_team as match, t ->> 'kind' as kind, t ->> 'text' as tip
from rounds r
join matches m on m.round_id = r.id
cross join lateral jsonb_array_elements(match_tips(m.id)) t
where r.season_id = current_season_id() and r.status = 'open'
order by m.kickoff_at, kind;

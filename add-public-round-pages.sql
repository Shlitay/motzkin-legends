-- Public round pages (added 2026-12-30, for the AdSense retry): a page per
-- round that anyone can read without signing in, built from the round's
-- own data, plus the owner's short text per round.
--
-- 1) rounds.public_note: the owner's text for the round, shown at the top
--    of its public page and on the home page. Set from /manager through
--    set_round_public_note() (manager only).
-- 2) public_rounds(): the current season's rounds for the archive and the
--    home page: season number (by start date), round number, status,
--    first and last kickoff, match count. Nothing about players.
-- 3) public_round(season_no, round_number): one round's page. Safe data
--    only, never a player's own prediction or a real name:
--      * matches with kickoff and result;
--      * for a match whose day has locked (the same rule as the app: its
--        Israel-date's first kickoff has passed): how many predicted it,
--        % home win / draw / away win and the most common score;
--      * for a final match: how many hit the exact score, % right on
--        direction;
--      * once the round is finished: total bullseyes, the surprise of the
--        round (the final match fewest got right on direction), and the
--        winner's NICKNAME and points (owner's call: nickname only; a
--        winner with no nickname shows no name).
--    Rejected players are left out of every count.
-- Both readable by anon (logged-out visitors) and signed-in users.
--
-- Safe to re-run.

begin;

alter table rounds add column if not exists public_note text;

create or replace function set_round_public_note(p_round_id uuid, p_note text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not is_manager() then
    raise exception 'not allowed';
  end if;
  update rounds
  set public_note = nullif(btrim(coalesce(p_note, '')), '')
  where id = p_round_id;
end;
$$;

revoke all on function set_round_public_note(uuid, text) from public, anon;
grant execute on function set_round_public_note(uuid, text) to authenticated;

create or replace function public_rounds()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with s as (
    select id, name, row_number() over (order by start_date nulls first, id) as season_no
    from seasons
  )
  select coalesce(jsonb_agg(x order by x.round_number desc), '[]'::jsonb)
  from (
    select s.season_no, s.name as season_name, r.round_number, r.status,
           min(m.kickoff_at) as first_kickoff, max(m.kickoff_at) as last_kickoff,
           count(m.id)::int as matches,
           (r.public_note is not null) as has_note
    from rounds r
    join s on s.id = r.season_id
    join matches m on m.round_id = r.id
    where r.season_id = current_season_id()
    group by s.season_no, s.name, r.id, r.round_number, r.status, r.public_note
  ) x;
$$;

create or replace function public_round(p_season_no int, p_round_number int)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_round_id uuid;
  v_round_number int;
  v_status text;
  v_note text;
  v_deadline timestamptz;
  v_season_name text;
  v_matches jsonb;
  v_summary jsonb;
  v_participants int;
begin
  select r.id, r.round_number, r.status, r.public_note, r.deadline_at, s.name
  into v_round_id, v_round_number, v_status, v_note, v_deadline, v_season_name
  from (
    select id, name, row_number() over (order by start_date nulls first, id) as season_no
    from seasons
  ) s
  join rounds r on r.season_id = s.id
  where s.season_no = p_season_no and r.round_number = p_round_number
    and r.season_id = current_season_id();

  if v_round_id is null then
    return null;
  end if;

  select count(distinct p.user_id)::int into v_participants
  from predictions p
  join matches m on m.id = p.match_id
  where m.round_id = v_round_id
    and not exists (select 1 from round_participation rp
                    where rp.round_id = v_round_id and rp.user_id = p.user_id
                      and rp.payment_status = 'rejected');

  with ms as (
    select m.*,
           now() >= (select min(m2.kickoff_at) from matches m2
                     where m2.round_id = m.round_id
                       and (m2.kickoff_at at time zone 'Asia/Jerusalem')::date
                         = (m.kickoff_at at time zone 'Asia/Jerusalem')::date) as locked
    from matches m
    where m.round_id = v_round_id
  ),
  ps as (
    select p.match_id, p.pred_home_score as h, p.pred_away_score as a
    from predictions p
    join ms on ms.id = p.match_id and ms.locked
    where not exists (select 1 from round_participation rp
                      where rp.round_id = v_round_id and rp.user_id = p.user_id
                        and rp.payment_status = 'rejected')
  ),
  agg as (
    select ms.id,
           count(ps.match_id)::int as n,
           count(*) filter (where ps.h > ps.a)::int as home_w,
           count(*) filter (where ps.h = ps.a)::int as draws,
           count(*) filter (where ps.h < ps.a)::int as away_w,
           count(*) filter (where ms.is_final and ps.h = ms.home_score and ps.a = ms.away_score)::int as exact,
           count(*) filter (where ms.is_final and sign(ps.h - ps.a) = sign(ms.home_score - ms.away_score))::int as direction
    from ms
    left join ps on ps.match_id = ms.id
    group by ms.id
  ),
  top_score as (
    select distinct on (match_id) match_id, h, a, count(*)::int as c
    from ps
    group by match_id, h, a
    order by match_id, count(*) desc, h, a
  )
  select jsonb_agg(jsonb_build_object(
           'home', ms.home_team,
           'away', ms.away_team,
           'kickoff_at', ms.kickoff_at,
           'locked', ms.locked,
           'is_final', ms.is_final,
           'is_main', coalesce(ms.is_main_event, false),
           'home_score', case when ms.locked then ms.home_score end,
           'away_score', case when ms.locked then ms.away_score end,
           'predictions', case when ms.locked then agg.n end,
           'pct_home', case when ms.locked and agg.n > 0 then round(100.0 * agg.home_w / agg.n) end,
           'pct_draw', case when ms.locked and agg.n > 0 then round(100.0 * agg.draws / agg.n) end,
           'pct_away', case when ms.locked and agg.n > 0 then round(100.0 * agg.away_w / agg.n) end,
           'top_score', case when ms.locked and ts.c is not null then ts.h || '-' || ts.a end,
           'top_score_pct', case when ms.locked and agg.n > 0 and ts.c is not null then round(100.0 * ts.c / agg.n) end,
           'exact', case when ms.is_final then agg.exact end,
           'pct_direction', case when ms.is_final and agg.n > 0 then round(100.0 * agg.direction / agg.n) end
         ) order by ms.kickoff_at, ms.home_team)
  into v_matches
  from ms
  join agg on agg.id = ms.id
  left join top_score ts on ts.match_id = ms.id;

  if v_status = 'finished' then
    select jsonb_build_object(
      'bullseyes', (select coalesce(sum((x ->> 'exact')::int), 0) from jsonb_array_elements(v_matches) x),
      'surprise', (select x from jsonb_array_elements(v_matches) x
                   where (x ->> 'is_final')::boolean and (x ->> 'predictions')::int > 0
                   order by (x ->> 'pct_direction')::int, (x ->> 'kickoff_at')
                   limit 1),
      'winner_nickname', (select u.nickname from round_participation rp
                          join users u on u.id = rp.user_id
                          where rp.round_id = v_round_id and rp.payment_status <> 'rejected' and rp.rank = 1
                          order by rp.total_points desc limit 1),
      'winner_points', (select rp.total_points from round_participation rp
                        where rp.round_id = v_round_id and rp.payment_status <> 'rejected' and rp.rank = 1
                        order by rp.total_points desc limit 1),
      'winners', (select count(*)::int from round_participation rp
                  where rp.round_id = v_round_id and rp.payment_status <> 'rejected' and rp.rank = 1)
    ) into v_summary;
  end if;

  return jsonb_build_object(
    'season_no', p_season_no,
    'season_name', v_season_name,
    'round_number', v_round_number,
    'status', v_status,
    'note', v_note,
    'participants', case when now() >= v_deadline then v_participants end,
    'matches', coalesce(v_matches, '[]'::jsonb),
    'summary', v_summary
  );
end;
$$;

revoke all on function public_rounds() from public;
revoke all on function public_round(int, int) from public;
grant execute on function public_rounds() to anon, authenticated;
grant execute on function public_round(int, int) to anon, authenticated;

commit;

-- Check: the archive list, and round 7's summary (as a logged-out visitor
-- would get it).
select jsonb_array_length(public_rounds()) as rounds_listed,
       public_round(2, 7) -> 'summary' ->> 'winner_nickname' as round7_winner,
       public_round(2, 7) -> 'summary' -> 'surprise' ->> 'home' as round7_surprise_home,
       public_round(2, 7) ->> 'participants' as round7_participants;

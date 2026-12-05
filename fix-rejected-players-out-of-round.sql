-- Rejected players are out of the round (added 2026-12-05, owner's report:
-- "Gal F", rejected for season 2 round 4, still showed in the round).
-- A rejected round_participation row was still ranked, so it could take a
-- place (and push others down, which also moves who is 2nd/3rd for free
-- rounds), and its points still counted in the season table.
--
-- 1) recompute_round_standings(): ranks non-rejected players only and clears
--    the rank of rejected ones. Redefined from its latest definition
--    (add-odds-tiebreak.sql); the only changes are the payment_status filter
--    and the final update.
-- 2) round_participant_count(): no longer counts rejected players (it sets
--    the jackpot split and the free-round 12/13 threshold).
-- 2b) season_stats: leaves out rejected rounds. Redefined from
--    start-season-2.sql with only the join condition changed.
-- 3) Recomputes the current season's rounds that are not open, so the ranks
--    are right now.
-- The app also hides rejected players in the round leaderboard and the
-- "everyone's predictions" list.
--
-- 'waiting' is NOT filtered out: /manager's end-of-round reset can flip a past
-- round's statuses back to 'waiting'. Safe to re-run.

begin;

create or replace function recompute_round_standings(p_round_id uuid)
returns void
language plpgsql
security definer
as $$
begin
  update round_participation rp
  set total_points = coalesce(agg.total_points, 0),
      exact_score_count = coalesce(agg.exact_count, 0),
      correct_result_count = coalesce(agg.correct_count, 0)
  from round_participation rp0
  left join (
    select p.user_id,
      coalesce(sum(p.points_earned), 0) as total_points,
      count(*) filter (
        where p.pred_home_score = m.home_score and p.pred_away_score = m.away_score
      ) as exact_count,
      count(*) filter (
        where m.home_score is not null
          and not (p.pred_home_score = m.home_score and p.pred_away_score = m.away_score)
          and sign(p.pred_home_score - p.pred_away_score) = sign(m.home_score - m.away_score)
      ) as correct_count
    from predictions p
    join matches m on m.id = p.match_id
    where m.round_id = p_round_id
      and (m.is_final or m.kickoff_at <= now())
    group by p.user_id
  ) agg on agg.user_id = rp0.user_id
  where rp.id = rp0.id and rp.round_id = p_round_id;

  update round_participation rp
  set previous_rank = rp.rank,
      rank = ranked.rnk
  from (
    select rp2.id,
      rank() over (
        order by
          rp2.total_points desc,
          rp2.exact_score_count desc,
          coalesce(main_event_pred.points_earned, 0) desc,
          coalesce(diff.difficulty, 0) desc
      ) as rnk
    from round_participation rp2
    left join matches me
      on me.round_id = p_round_id and me.is_main_event
      and (me.is_final or me.kickoff_at <= now())
    left join predictions main_event_pred
      on main_event_pred.user_id = rp2.user_id and main_event_pred.match_id = me.id
    -- 4th: sum of the pre-match odds of the results the player got right.
    left join (
      select p.user_id,
        sum(case
              when m.home_score > m.away_score then m.odds_home
              when m.home_score < m.away_score then m.odds_away
              else m.odds_draw
            end) as difficulty
      from predictions p
      join matches m on m.id = p.match_id
      where m.round_id = p_round_id
        and m.is_final
        and coalesce(p.points_earned, 0) > 0
      group by p.user_id
    ) diff on diff.user_id = rp2.user_id
    where rp2.round_id = p_round_id
      and rp2.payment_status <> 'rejected'
  ) ranked
  where rp.id = ranked.id;

  -- A rejected player isn't in the round: no place in it.
  update round_participation rp
  set previous_rank = rp.rank, rank = null
  where rp.round_id = p_round_id
    and rp.payment_status = 'rejected'
    and rp.rank is not null;
end;
$$;


grant execute on function recompute_round_standings(uuid) to authenticated;

-- round_participant_count(): the payout / free-round player count. Redefined
-- from add-round-participant-count-function.sql: still everyone with
-- predictions in the round, minus players rejected for it.
create or replace function round_participant_count(p_round_id uuid)
returns int
language sql
security definer
stable
as $$
  select count(distinct p.user_id)::int
  from predictions p
  join matches m on m.id = p.match_id
  where m.round_id = p_round_id
    and not exists (
      select 1 from round_participation rp
      where rp.round_id = p_round_id
        and rp.user_id = p.user_id
        and rp.payment_status = 'rejected'
    );
$$;

grant execute on function round_participant_count(uuid) to authenticated;

create or replace view season_stats as
select
  u.id as user_id,
  u.full_name,
  count(rp.id) filter (
    where r.status <> 'open'
      and exists (
        select 1 from predictions p
        join matches m on m.id = p.match_id
        where m.round_id = rp.round_id and p.user_id = rp.user_id
      )
  ) as rounds_played,
  count(rp.id) filter (where rp.is_round_winner) as rounds_won,
  coalesce(sum(rp.total_points), 0) as total_points,
  coalesce(sum(rp.exact_score_count), 0) as season_hits,
  coalesce(sum(rp.correct_result_count), 0) as season_towards,
  round(
    avg(rp.total_points) filter (
      where r.status <> 'open'
        and exists (
          select 1 from predictions p
          join matches m on m.id = p.match_id
          where m.round_id = rp.round_id and p.user_id = rp.user_id
        )
    ),
    2
  ) as avg_points,
  u.avatar,
  coalesce(u.nickname, u.full_name) as display_name
from users u
left join (
  round_participation rp
  join rounds r on r.id = rp.round_id and r.season_id = current_season_id()
) on rp.user_id = u.id and rp.payment_status <> 'rejected'
where u.role = 'participant'
group by u.id, u.full_name, u.avatar, u.nickname;

alter view season_stats set (security_invoker = false);

select recompute_round_standings(r.id)
from rounds r
where r.season_id = current_season_id()
  and r.status <> 'open';

commit;

-- Check: the rejected players of the current season and their (now empty) rank.
select r.round_number, coalesce(u.nickname, u.full_name) as player, rp.payment_status, rp.rank
from round_participation rp
join rounds r on r.id = rp.round_id and r.season_id = current_season_id()
join users u on u.id = rp.user_id
where rp.payment_status = 'rejected'
order by r.round_number;

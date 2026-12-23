# Plan: going public in stages. Stage 1 in detail

Written 2026-12-23 for the owner's review. Nothing here is built yet.

## Goal

Let other friend groups play Prediction Legends, each with its own table,
manager and payments, without disturbing the current league.

## Main decision: groups play the same rounds (stage 1)

In stage 1 every group plays the **same rounds and matches** as today. You
(the app admin) keep building one round a week, exactly as now. A group gets
its own:

- players (invite link)
- round table and season table
- manager (approve / remove players, popup message, tiebreaker star)
- jackpot, payments and free rounds

Why: building rounds is the hardest part to open up (it needs API-Football
Pro and a match picker, see stage 3). Sharing rounds lets us test whether
other groups stay engaged **before** paying for that. One score feed and one
set of tips keep serving everyone, so running costs barely change.

A player can be in more than one group. Their predictions are per match, so
the same predictions count in every group they're in.

Open question for you: is "same rounds for everyone" good enough for the
pilot, or must a group choose its own matches from day one? (If yes, stage 3
moves before the pilot and API-Football Pro becomes a cost from the start.)

## The stages

| Stage | What | Who can join | New monthly cost |
|---|---|---|---|
| **1. Foundation** | Groups, a manager per group, invite links, privacy fixes | Your league only (moved into "group #1") | none |
| **2. Pilot** | 2–3 groups you know, created by you by hand | Invited groups | none, maybe Supabase Pro ($25) |
| **3. Match catalog** | Shared fixtures from the API; group managers build their own rounds | Pilot groups | API-Football Pro (~$19) |
| **4. Open sign-up** | Anyone creates a group and a season; public pages, sharing | Everyone | Vercel Pro ($20) once it's commercial |

Decide after the pilot (stage 2) whether to continue to 3 and 4.

## Stage 1 in detail

### Database

New tables:

- `player_groups`: id, name, invite_code (random, unique), created_by,
  created_at, entry_fee (display only, default ₪30), paybox_link.
  (Not called `leagues`: that table already holds football leagues.)
- `group_members`: group_id, user_id, role (`manager` / `player`), status
  (`active` / `removed`), joined_at. Primary key (group_id, user_id).

Changed tables (a `group_id` column, filled with group #1 for all existing rows):

| Table | Change |
|---|---|
| `round_participation` | add `group_id`; unique key becomes (user_id, round_id, group_id). Payment, rank, points, free rounds are per group |
| `round_popup` | today a single row (id = 1) → one row per group |
| `round_intro_seen` | add `group_id` |
| `nickname_locks` | per group |
| `round_comments`, `news_strip`, `milestone_seen` | check each one; per group where it shows group content |

Unchanged and shared by everyone: `seasons`, `rounds`, `matches`,
`predictions`, `teams`, `team_api_ids`, `score_feed`, match tips tables,
`scoring_rules` (one scoring system for now).

### Functions to redefine (each from its latest definition)

- `is_manager()` → `is_group_manager(group_id)`. Keep a separate **app admin**
  (today's `users.role = 'manager'`, i.e. you) for building rounds, the score
  feed and results.
- `recompute_round_standings(round)`: rank **within each group**
  (`partition by group_id`). It's called from many places; the signature stays.
- `round_participant_count(round)` → per group (jackpot split and the 12/13
  free-round line).
- `free_rounds_earned`, `my_free_rounds`, `use_free_round`,
  `confirm_my_payment`, `backfill_late_approval`: take a group.
- `round_clinch`, `season_records`, `my_season_stats`, `my_season_balance`,
  `season_stats` view: per group.
- `lock_expired_rounds` and the score feed: no change (shared matches), but
  they must recompute standings for every group.

### Security (row-level rules)

- A player reads round tables, predictions of others and names **only in
  groups they belong to**.
- **Fix the exposed emails**: today every signed-in user can read every
  user's email. Move to a view without email, or column-level permissions.
- A group manager can approve/remove only in their own group.
- Test with two fake groups that nothing leaks across.

### Screens

- **Group switcher** in the top bar, shown only when a player is in more than
  one group. The chosen group is remembered.
- **Join page** `/join/<invite_code>`: sign in with Google → choose avatar →
  joined. Replaces "anyone who signs in is in".
- **/manager** becomes per group: approvals, popup message, tiebreaker star
  (star is per round today, it stays shared in stage 1, see open questions),
  invite link with a copy button. Results / score feed / building rounds stay
  in an **admin** area only you can see.
- Leaderboard, predictions "everyone's picks", stats, participant card,
  jackpot badge, rejected popup: filter by the current group.
- **Avatars**: unique within a group instead of across the whole app (removes
  the 30-player limit).

### Moving your league (the risky part)

1. One migration creates group #1 ("Motzkin Legends"), adds every current
   user as a member, makes you its manager and fills `group_id` everywhere.
2. Run it **between rounds** (after a Monday, before the next round opens).
3. Before: export a snapshot of the season table and each round's ranks.
   After: compare. They must be identical.
4. App code and migration go live together; your players should see no
   difference except the invite link in /manager.
5. Rollback plan: the old columns stay until the new version has run a full
   round.

### Out of scope for stage 1

Choosing matches per group, different scoring per group, open sign-up,
public group pages, languages other than Hebrew, collecting money in the app
(the app never holds money; each group's manager handles Paybox as you do).

### Effort and risk

- Roughly 3–4 weeks of evening-pace work across 3–4 releases, mostly in the
  database and the manager screen.
- Highest risk: ranking and free rounds after the move. Mitigation: snapshot
  comparison and local tests with copies of real rounds (as with the tips).
- Every round in between must keep working, so the work lands between rounds.

## Stage 2: pilot (short)

- 2–3 groups whose managers you know and trust to stay active.
- You create the group and send the manager the invite link.
- Measure for 4–6 rounds: players per round, how many come back, visits per
  week (GA4 per group), what the managers ask for.
- Success line (suggestion): at least 2 groups with 8+ players for 4 rounds
  in a row. Below that, stop and keep the app for your league.

## Money (later stages)

- Costs at full public launch: about $60–65 a month (API-Football Pro,
  Supabase Pro, Vercel Pro).
- Income ideas: paid plan per group (₪20–30 a season), a sponsor per group,
  public round pages for search traffic and maybe ads.
- Get legal advice before the app takes any part of a group's prize money.

## Decisions needed from you

1. Same rounds for all groups in stage 1, or own matches from the start?
2. Tiebreaker star and popup: one per round for everyone (simpler), or per group?
3. Can a player be in several groups? (Planned: yes.)
4. Group names and invite links: may a group manager rename the group and
   reset the link?
5. Who are the 2–3 pilot groups?

// Milestone road (add-my-season-stats.sql): per season, a star every 5
// bullseyes and a badge every 10 towards. The two tracks are separate — a
// bullseye never also counts as a towards.
export const EXACT_STEP = 5;
export const TOWARDS_STEP = 10;

export type MilestoneStatus = {
  season_id: string;
  season_name: string;
  exact: number;
  towards: number;
  matches: number;
  exact_seen: number;
  towards_seen: number;
};

// Highest milestone reached (0 = none yet).
export function reachedLevel(count: number, step: number): number {
  return Math.floor(count / step) * step;
}

// Five stations to draw: start one step behind the last one reached, so the
// player always sees where they came from and what's ahead.
export function roadStations(count: number, step: number): number[] {
  const reached = reachedLevel(count, step);
  const start = Math.max(step, reached - step);
  return Array.from({ length: 5 }, (_, i) => start + i * step);
}

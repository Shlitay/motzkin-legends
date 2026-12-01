"use client";

import { Fragment, useId } from "react";
import { EXACT_STEP, TOWARDS_STEP, reachedLevel, roadStations } from "@/lib/milestones";

// Gold star badge for a reached bullseye milestone (also used big in the
// milestone popup).
export function StarBadge({ value, size = 46 }: { value: number; size?: number }) {
  const id = useId();
  return (
    <span className="relative inline-grid shrink-0 place-items-center" style={{ width: size, height: size }}>
      <svg aria-hidden="true" viewBox="0 0 24 24" className="absolute inset-0 h-full w-full">
        <defs>
          <linearGradient id={id} x1="0" y1="0" x2="1" y2="1">
            <stop offset="0" stopColor="#b8901f" />
            <stop offset=".45" stopColor="#fff1b8" />
            <stop offset="1" stopColor="#c9a227" />
          </linearGradient>
        </defs>
        <path
          d="M12 1.8l3 6.4 7 .8-5.2 4.8 1.4 6.9L12 17.2l-6.2 3.5 1.4-6.9L2 9l7-.8z"
          fill={`url(#${id})`}
          stroke="#a8841a"
          strokeWidth=".8"
        />
      </svg>
      <span
        className="relative font-display font-bold text-gold-ink"
        style={{ fontSize: Math.round(size * 0.3), top: Math.round(size * 0.05) }}
      >
        {value}
      </span>
    </span>
  );
}

function Track({ kind, count }: { kind: "exact" | "towards"; count: number }) {
  const exact = kind === "exact";
  const step = exact ? EXACT_STEP : TOWARDS_STEP;
  const reached = reachedLevel(count, step);
  const next = reached + step;
  const stations = roadStations(count, step);
  const fillColor = exact ? "#c9a227" : "#1b6b3c";

  return (
    <div className="flex flex-col gap-2">
      <div className="flex items-baseline justify-between">
        <span className="text-[13px] font-extrabold">
          {exact ? "⭐ בולים" : "⚽ בכיוון"}: {count}
        </span>
        <span className="text-xs font-bold text-muted">
          עוד {next - count} {exact ? "לכוכב הבא" : "לתג הבא"}
        </span>
      </div>
      <div className="flex items-center" aria-label={`${count} ${exact ? "בולים" : "בכיוון"}, היעד הבא ${next}`}>
        {stations.map((s, i) => {
          const done = s <= reached;
          const isNext = s === next;
          // Segment leading from the previous station to this one.
          const prev = i === 0 ? null : stations[i - 1];
          const pct = prev === null ? 0 : Math.max(0, Math.min(100, ((count - prev) / step) * 100));
          return (
            <Fragment key={s}>
              {prev !== null && (
                <span
                  aria-hidden="true"
                  className="-mx-0.5 h-1.5 flex-1 rounded-full"
                  style={{ background: `linear-gradient(to left, ${fillColor} ${pct}%, #d9dad3 ${pct}%)` }}
                />
              )}
              {done && exact ? (
                <span className="relative z-[1] grid h-[38px] w-[38px] shrink-0 place-items-center">
                  <StarBadge value={s} size={46} />
                </span>
              ) : (
                <span
                  className={
                    "relative z-[1] grid h-[38px] w-[38px] shrink-0 place-items-center rounded-full font-display text-sm font-bold " +
                    (done
                      ? "bg-pitch-600 text-white shadow-[0_0_0_3px_#e6f2ea]"
                      : isNext
                        ? exact
                          ? "border-2 border-gold-500 bg-[#fff8dc] text-gold-ink"
                          : "border-2 border-pitch-600 bg-green-50 text-pitch-600"
                        : "border-2 border-dashed border-[#c4c6bd] bg-[#ecece6] text-[#9a9d95]")
                  }
                >
                  {s}
                </span>
              )}
            </Fragment>
          );
        })}
      </div>
    </div>
  );
}

// The two milestone tracks plus the "counted separately" note.
export default function SeasonRoad({ exact, towards }: { exact: number; towards: number }) {
  return (
    <div className="flex flex-col gap-3">
      <Track kind="exact" count={exact} />
      <Track kind="towards" count={towards} />
      <p className="flex gap-1.5 rounded-[10px] bg-[#f0efe6] px-2.5 py-[7px] text-[11.5px] leading-snug text-muted">
        <span aria-hidden="true">ℹ️</span>
        <span>בולים ובכיוון נספרים בנפרד: בול לא נספר גם במסלול הבכיוון.</span>
      </p>
    </div>
  );
}

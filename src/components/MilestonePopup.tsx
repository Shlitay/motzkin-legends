"use client";

import { useEffect, useState } from "react";
import { StarBadge } from "@/components/SeasonRoad";
import { EXACT_STEP, TOWARDS_STEP, reachedLevel, type MilestoneStatus } from "@/lib/milestones";
import { createClient } from "@/lib/supabase/client";

type Pending = { kind: "exact" | "towards"; level: number };

const CONFETTI = [
  { top: "6%", right: "10%", c: "#c9a227", r: 20, d: 0 },
  { top: "12%", right: "70%", c: "#1b6b3c", r: -30, d: 0.3 },
  { top: "3%", right: "42%", c: "#fff1b8", r: 60, d: 0.15 },
  { top: "20%", right: "88%", c: "#e8c65a", r: 10, d: 0.45 },
  { top: "24%", right: "4%", c: "#e6f2ea", r: -50, d: 0.6 },
  { top: "9%", right: "28%", c: "#1b6b3c", r: 40, d: 0.75 },
  { top: "15%", right: "55%", c: "#c9a227", r: -15, d: 0.9 },
  { top: "4%", right: "82%", c: "#e6f2ea", r: 75, d: 0.2 },
];

// Shown once per new milestone (a star every 5 bullseyes, a badge every 10
// towards, per season), the next time the player opens the app after the
// score update that crossed it. Mounted from BottomNav, so it runs on every
// player page.
export default function MilestonePopup() {
  const [supabase] = useState(() => createClient());
  const [season, setSeason] = useState<{ id: string; name: string } | null>(null);
  const [queue, setQueue] = useState<Pending[]>([]);

  useEffect(() => {
    let active = true;
    (async () => {
      const { data } = await supabase.rpc("my_milestone_status");
      const st = data as MilestoneStatus | null;
      if (!active || !st) return;
      const pending: Pending[] = [];
      const ex = reachedLevel(st.exact, EXACT_STEP);
      const tw = reachedLevel(st.towards, TOWARDS_STEP);
      if (ex > st.exact_seen) pending.push({ kind: "exact", level: ex });
      if (tw > st.towards_seen) pending.push({ kind: "towards", level: tw });
      setSeason({ id: st.season_id, name: st.season_name });
      setQueue(pending);
    })();
    return () => {
      active = false;
    };
  }, [supabase]);

  const current = queue[0];
  if (!current || !season) return null;

  const exact = current.kind === "exact";
  const step = exact ? EXACT_STEP : TOWARDS_STEP;
  const word = exact ? "בולים" : "בכיוון";
  const nth = current.level / step;
  const shareText = `${exact ? "⭐" : "⚽"} הגעתי ל־${current.level} ${word} ב${season.name} של Prediction Legends! https://prediction-legends.com`;

  async function dismiss() {
    const seen = current;
    setQueue((q) => q.slice(1));
    await supabase.rpc("mark_my_milestones_seen", {
      p_season_id: season!.id,
      p_exact_level: seen.kind === "exact" ? seen.level : 0,
      p_towards_level: seen.kind === "towards" ? seen.level : 0,
    });
  }

  return (
    <div className="fixed inset-0 z-[60] grid place-items-center overflow-hidden bg-[rgba(11,42,23,.7)] p-5">
      <div aria-hidden="true">
        {CONFETTI.map((p, i) => (
          <i
            key={i}
            className="pl-confetti absolute block h-3.5 w-2 rounded-sm"
            style={{ top: p.top, right: p.right, background: p.c, rotate: `${p.r}deg`, animationDelay: `${p.d}s` }}
          />
        ))}
      </div>
      <section
        role="dialog"
        aria-modal="true"
        aria-label={`אבן דרך חדשה: ${current.level} ${word}`}
        className="relative flex w-full max-w-sm flex-col items-center gap-2.5 rounded-3xl bg-chalk px-5 pb-[18px] pt-[26px] text-center shadow-[0_20px_50px_rgba(0,0,0,.35)]"
      >
        <span
          aria-hidden="true"
          className="pointer-events-none absolute top-0 h-[190px] w-[190px] rounded-full bg-[radial-gradient(circle,rgba(255,241,184,.85),transparent_65%)]"
        />
        <span className="relative text-xs font-extrabold tracking-wide text-pitch-600">אבן דרך חדשה ב{season.name}</span>
        <span className="pl-pop relative my-1 drop-shadow-[0_6px_14px_rgba(201,162,39,.5)]">
          {exact ? (
            <StarBadge value={current.level} size={120} />
          ) : (
            <span className="grid h-[110px] w-[110px] place-items-center rounded-full bg-pitch-600 font-display text-[38px] font-bold text-white shadow-[0_0_0_6px_#e6f2ea]">
              {current.level}
            </span>
          )}
        </span>
        <h2 className="relative font-display text-[28px] font-bold">
          {current.level} {word}!
        </h2>
        <p className="relative text-sm leading-relaxed text-muted">
          {exact ? "כוכב" : "תג"} מספר {nth} שלך העונה.
          <br />
          הבא בתור: {current.level + step} {word}.
        </p>
        <button
          type="button"
          onClick={() => void dismiss()}
          className="relative h-[50px] w-full rounded-[14px] bg-pitch-800 text-base font-extrabold text-chalk hover:bg-pitch-900"
        >
          יאללה, ממשיכים
        </button>
        <a
          href={`https://wa.me/?text=${encodeURIComponent(shareText)}`}
          target="_blank"
          rel="noopener noreferrer"
          className="relative min-h-9 text-[13px] font-extrabold leading-9 text-pitch-600"
        >
          שיתוף בוואטסאפ
        </a>
      </section>
    </div>
  );
}

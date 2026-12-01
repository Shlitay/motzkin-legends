"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import SeasonRoad from "@/components/SeasonRoad";
import type { MilestoneStatus } from "@/lib/milestones";
import { createClient } from "@/lib/supabase/client";

// "העונה שלי" card in the profile sheet: the milestone road + a link to the
// full /my-season screen. Personal only (my_milestone_status reads auth.uid()).
export default function MySeasonCard() {
  const [status, setStatus] = useState<MilestoneStatus | null>(null);

  useEffect(() => {
    let active = true;
    (async () => {
      const supabase = createClient();
      const { data } = await supabase.rpc("my_milestone_status");
      if (active && data) setStatus(data as MilestoneStatus);
    })();
    return () => {
      active = false;
    };
  }, []);

  if (!status) return null;

  return (
    <section className="border-gold flex flex-col gap-3 rounded-[18px] px-3.5 pb-2.5 pt-3.5">
      <div className="flex items-center justify-between">
        <span className="font-display text-lg font-semibold">העונה שלי</span>
        <span className="text-[11.5px] font-bold text-muted">
          {status.season_name} · {status.matches} משחקים שהסתיימו
        </span>
      </div>
      <SeasonRoad exact={status.exact} towards={status.towards} />
      <Link
        href="/my-season"
        className="border-t border-line pt-2.5 text-center text-[13px] font-extrabold text-pitch-600"
      >
        לכל הנתונים שלי ←
      </Link>
    </section>
  );
}

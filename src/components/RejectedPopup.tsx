"use client";

import { useEffect, useState } from "react";
import { getCurrentRound } from "@/lib/currentRound";
import { createClient } from "@/lib/supabase/client";

// Tells a player the manager removed from the current round why they're out
// (owner's request, 2026-12-19). Removing someone in /manager is only for not
// paying, so the text says so. Shown until they tap the button, once per
// round on each device.
export default function RejectedPopup() {
  const [round, setRound] = useState<{ key: string; number: number } | null>(null);

  useEffect(() => {
    const supabase = createClient();
    (async () => {
      const [
        {
          data: { user },
        },
        current,
      ] = await Promise.all([supabase.auth.getUser(), getCurrentRound(supabase)]);
      if (!user || !current) return;
      const key = `rejected-popup-seen:${user.id}:${current.id}`;
      if (wasSeen(key)) return;
      const { data } = await supabase
        .from("round_participation")
        .select("payment_status")
        .eq("user_id", user.id)
        .eq("round_id", current.id)
        .maybeSingle();
      if (data?.payment_status === "rejected") setRound({ key, number: current.round_number });
    })();
  }, []);

  if (!round) return null;

  function dismiss() {
    if (round) markSeen(round.key);
    setRound(null);
  }

  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center bg-[rgba(11,42,23,.62)] px-[18px]">
      <section
        role="dialog"
        aria-modal="true"
        aria-labelledby="rejected-title"
        className="flex w-full max-w-sm flex-col gap-4 rounded-[26px] bg-chalk px-5 pb-5 pt-6 text-center shadow-[0_24px_60px_rgba(0,0,0,.45)]"
      >
        <div className="flex flex-col gap-2">
          <h2 id="rejected-title" className="text-xl font-black leading-tight">
            הוסרתם ממחזור {round.number}
          </h2>
          <p className="text-[15px] leading-relaxed text-[#2E3A32]">
            לא קיבלנו מכם תשלום על המחזור, ולכן הוסרתם ממנו.
            <br />
            אתם מוזמנים להצטרף למחזור הבא! ⚽
          </p>
          <p className="text-[13px] text-muted">כבר שילמתם? פנו למנהל.</p>
        </div>
        <button
          type="button"
          onClick={dismiss}
          className="flex h-[52px] items-center justify-center rounded-[14px] bg-pitch-800 text-base font-extrabold text-chalk hover:bg-pitch-900"
        >
          הבנתי
        </button>
      </section>
    </div>
  );
}

// Storage can be blocked: then the popup just shows again next time.
function wasSeen(key: string) {
  try {
    return localStorage.getItem(key) === "1";
  } catch {
    return false;
  }
}

function markSeen(key: string) {
  try {
    localStorage.setItem(key, "1");
  } catch {}
}

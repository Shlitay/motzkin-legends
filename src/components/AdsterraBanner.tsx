"use client";

import { usePathname } from "next/navigation";
import { useEffect, useRef } from "react";

// PAUSED 2026-12-08 (after season 2 round 4): NOT rendered anywhere. CPM was
// $0 over 1,145 impressions on 5-7.12, so it can't fund API-Football Pro.
// To bring it back: render <AdsterraBanner /> in BottomNav before
// <FloatingCountdown />, move FloatingCountdown to bottom-[134px] and the
// BottomNav pages (leaderboard/predictions/rules/stats) to pb-[180px].
//
// Adult ads were switched OFF by Adsterra support on 2026-12-05 (the site
// had them on by default).
//
// Adsterra "Banner 320x50" (unit 32634808), shown as a sticky strip right
// above the bottom nav. Loaded straight into the page the way Adsterra's
// snippet does it: a sandboxed srcdoc frame (tried 2026-12-05) hides our
// domain from the ad server and it serves nothing. The script reads
// window.atOptions and inserts its ad iframe next to itself
// (document.currentScript), so each load = fresh atOptions + a new <script>
// in the slot.
export const ADSTERRA_HEIGHT = 50;

const KEY = "09621558784b18928a3752af43666907";
const SRC = `https://czernik.org/22/${KEY}`;

// Players sit on /predictions and /leaderboard for ~8-10 minutes, so the
// banner also reloads on a timer: only while the tab is visible, so a phone
// left in a pocket doesn't count fake impressions.
const REFRESH_MS = 45_000;

declare global {
  interface Window {
    atOptions?: Record<string, unknown>;
  }
}

export default function AdsterraBanner() {
  const pathname = usePathname();
  const slot = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const el = slot.current;
    if (!el) return;

    function load() {
      if (!el) return;
      el.replaceChildren();
      window.atOptions = { key: KEY, format: "iframe", height: 50, width: 320, params: {} };
      const s = document.createElement("script");
      s.src = SRC;
      s.setAttribute("data-cfasync", "false");
      el.appendChild(s);
    }

    load();
    const id = setInterval(() => {
      if (document.visibilityState === "visible") load();
    }, REFRESH_MS);
    return () => {
      clearInterval(id);
      el.replaceChildren();
    };
  }, [pathname]);

  return (
    <div className="fixed bottom-[68px] left-0 right-0 z-40 flex h-[50px] justify-center overflow-hidden border-t border-line bg-surface">
      <div ref={slot} className="h-[50px] w-[320px]" />
    </div>
  );
}

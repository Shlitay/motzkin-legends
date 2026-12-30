"use client";

import Script from "next/script";
import { usePathname } from "next/navigation";

// AdSense policy: no Google ads on screens without publisher content (sign-in,
// onboarding, admin). So the script loads only on the content pages below.
// The site is already verified, so it no longer has to be in every page's
// server HTML.
// The home page and the public round pages carry real content since
// 2026-12-30 (HomeSections, /rounds).
const AD_PATHS = new Set(["/", "/about", "/rules", "/rounds", "/predictions", "/leaderboard"]);

export default function AdSense() {
  const pathname = usePathname();
  if (!AD_PATHS.has(pathname) && !pathname.startsWith("/rounds/")) return null;
  return (
    <Script
      id="adsense"
      async
      strategy="afterInteractive"
      src="https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=ca-pub-5971476129281770"
      crossOrigin="anonymous"
    />
  );
}

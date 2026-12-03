"use client";

import { usePathname } from "next/navigation";

// Adsterra "Banner 320x50" (unit 32634808), shown as a sticky strip right
// above the bottom nav. The ad script is obfuscated third-party code that
// fingerprints the browser and touches localStorage, so it runs inside a
// sandboxed srcdoc frame WITHOUT allow-same-origin: it gets an opaque origin
// and can't read our cookies / the Supabase session in localStorage.
// Re-keyed on every route change so each page view loads a fresh ad.
export const ADSTERRA_HEIGHT = 50;

const KEY = "09621558784b18928a3752af43666907";
const DOC = `<!doctype html><html><head><meta charset="utf-8"><style>html,body{margin:0;padding:0;overflow:hidden;background:transparent}body{display:flex;justify-content:center}</style></head><body><script>atOptions={'key':'${KEY}','format':'iframe','height':50,'width':320,'params':{}};</script><script data-cfasync="false" src="https://czernik.org/22/${KEY}"></script></body></html>`;

export default function AdsterraBanner() {
  const pathname = usePathname();
  return (
    <div className="fixed bottom-[68px] left-0 right-0 z-40 flex h-[50px] justify-center border-t border-line bg-surface">
      <iframe
        key={pathname}
        title="פרסומת"
        srcDoc={DOC}
        width={320}
        height={ADSTERRA_HEIGHT}
        scrolling="no"
        sandbox="allow-scripts allow-popups allow-popups-to-escape-sandbox allow-top-navigation-by-user-activation"
        className="block border-0"
      />
    </div>
  );
}

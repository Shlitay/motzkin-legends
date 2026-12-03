// /ads.txt — our own AdSense line. Ezoic's managed list was merged in here
// from 2026-11-25 until Ezoic turned the site down (2026-12-03).
const ADSENSE_LINE = "google.com, pub-5971476129281770, DIRECT, f08c47fec0942fa0";

export function GET() {
  return new Response(ADSENSE_LINE + "\n", { headers: { "Content-Type": "text/plain; charset=utf-8" } });
}

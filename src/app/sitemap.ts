import type { MetadataRoute } from "next";
import { getPublicRounds, roundSlug } from "@/lib/publicRounds";

const BASE = "https://prediction-legends.com";

export const revalidate = 3600;

// Only the pages a logged-out visitor can read, plus a page per round of the
// current season (add-public-round-pages.sql).
export default async function sitemap(): Promise<MetadataRoute.Sitemap> {
  const pages = ["", "/about", "/rules", "/rounds", "/contact", "/privacy"].map((path) => ({ url: BASE + path }));
  const rounds = (await getPublicRounds()).map((r) => ({
    url: `${BASE}/rounds/${roundSlug(r)}`,
    lastModified: new Date(r.last_kickoff),
  }));
  return [...pages, ...rounds];
}

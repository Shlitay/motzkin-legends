// Renamed from mock-data.ts (2026-09-16) — this file hasn't held mock data
// in a long time; every export here is real, live reference data used
// throughout the app.

// Mirrors the `teams` table in schema.sql — club crest shown next to each
// team name. Keys are Hebrew (see add-hebrew-team-names.sql) since that's
// what matches.home_team/away_team hold once that migration runs — must
// stay in sync with it. Files self-hosted in public/team-logos/ (fetched
// from football-logos.cc, 256x256 PNGs) rather than hotlinked, so the app
// doesn't depend on that site's CDN staying up.
export const TEAM_LOGOS: Record<string, string> = {
  'בית"ר ירושלים': "/team-logos/beitar-jerusalem.png",
  "בני סכנין": "/team-logos/bnei-sakhnin.png",
  "הפועל באר שבע": "/team-logos/hapoel-beer-sheva.png",
  "הפועל חיפה": "/team-logos/hapoel-haifa.png",
  "הפועל קריית שמונה": "/team-logos/hapoel-kiryat-shmona.png",
  "הפועל ירושלים": "/team-logos/hapoel-jerusalem.png",
  "הפועל פתח תקווה": "/team-logos/hapoel-petah-tikva.png",
  "הפועל רמת גן": "/team-logos/hapoel-ramat-gan.png",
  "הפועל תל אביב": "/team-logos/hapoel-tel-aviv.png",
  "עירוני טבריה": "/team-logos/ironi-tiberias.png",
  "מכבי חיפה": "/team-logos/maccabi-haifa.png",
  "מכבי פתח תקווה": "/team-logos/maccabi-petah-tikva.png",
  "מכבי נתניה": "/team-logos/maccabi-netanya.png",
  "מכבי תל אביב": "/team-logos/maccabi-tel-aviv.png",

  // European clubs, added 2026-09-16 for round 5 onward (10 matches/round).
  "ארסנל": "/team-logos/arsenal.png",
  "ברייטון": "/team-logos/brighton.png",
  "דורטמונד": "/team-logos/borussia-dortmund.png",
  "שטוטגרט": "/team-logos/vfb-stuttgart.png",
  "אינטר מילאן": "/team-logos/inter-milan.png",
  "רומא": "/team-logos/roma.png",
  "ברצלונה": "/team-logos/barcelona.png",
  "סביליה": "/team-logos/sevilla.png",

  // Champions League clubs, added 2026-09-29 for round 6 (all-CL round).
  "סבאח": "/team-logos/sabah.png",
  "סלאביה פראג": "/team-logos/slavia-praha.png",
  "לאנס": "/team-logos/rc-lens.png",
  "ספורטינג": "/team-logos/sporting-cp.png",
  "ויאריאל": "/team-logos/villarreal.png",
  "נאפולי": "/team-logos/napoli.png",
  "ויקינג": "/team-logos/viking.png",
  "באיירן מינכן": "/team-logos/bayern-munchen.png",
  "אתלטיקו מדריד": "/team-logos/atletico-madrid.png",
  "מנצ׳סטר יונייטד": "/team-logos/manchester-united.png",
  "קלאב בריז׳": "/team-logos/club-brugge.png",
  "לייפציג": "/team-logos/rb-leipzig.png",
  "PSV איינדהובן": "/team-logos/psv.png",
  "גלטסראיי": "/team-logos/galatasaray.png",
  "ליל": "/team-logos/lille.png",
  "לאסק לינץ": "/team-logos/lask.png",
  "ליברפול": "/team-logos/liverpool.png",
  "פיינורד": "/team-logos/feyenoord.png",
  "קומו": "/team-logos/como-1907.png",
  "בודו/גלימט": "/team-logos/bodo-glimt.png",
  "שחטאר דונייצק": "/team-logos/shakhtar.png",
  "איאק אתונה": "/team-logos/aek-athens.png",
  "פריז סן ז׳רמן": "/team-logos/paris-saint-germain.png",
  "מנצ׳סטר סיטי": "/team-logos/manchester-city.png",
  "ריאל מדריד": "/team-logos/real-madrid.png",
  "פורטו": "/team-logos/fc-porto.png",
  "בטיס": "/team-logos/real-betis.png",
  "פנרבחצ׳ה": "/team-logos/fenerbahce.png",
  "אסטון וילה": "/team-logos/aston-villa.png",
  "סלובאן ברטיסלבה": "/team-logos/slovan-bratislava.png",

  // Round 7 additions, 2026-10-15.
  "לידס": "/team-logos/leeds-united.png",
  "לאציו": "/team-logos/lazio.png",
  "יובנטוס": "/team-logos/juventus.png",

  // Round 8 additions, 2026-10-20.
  "צ׳לסי": "/team-logos/chelsea.png",
  "טוטנהאם": "/team-logos/tottenham.png",

  // Round 9 additions, 2026-10-28.
  "בוקה ג׳וניורס": "/team-logos/boca-juniors.png",
  "ריבר פלייט": "/team-logos/river-plate.png",

  // Round 10 additions, 2026-11-03.
  "מארסיי": "/team-logos/marseille.png",
  "ולנסיה": "/team-logos/valencia.png",
  "הופנהיים": "/team-logos/hoffenheim.png",
  "שאלקה 04": "/team-logos/schalke-04.png",
  "טוונטה": "/team-logos/twente.png",
  "אייאקס": "/team-logos/ajax.png",
  // Round 11 additions, 2026-11-09.
  "ליון": "/team-logos/lyon.png",
  "מונאקו": "/team-logos/monaco.png",
  "באייר לברקוזן": "/team-logos/bayer-leverkusen.png",
  "אספניול": "/team-logos/espanyol.png",
  "חטאפה": "/team-logos/getafe.png",
  // Season 2 round 2 additions, 2026-11-18.
  "ניוקאסל": "/team-logos/newcastle-united.png",
  "ניס": "/team-logos/nice.png",
  "אטלנטה": "/team-logos/atalanta.png",
  "בורוסיה מנשנגלדבאך": "/team-logos/borussia-monchengladbach.png",
  "האל סיטי": "/team-logos/hull-city.png",
  // Season 2 round 4, 2026-12-01.
  "אתלטיק בילבאו": "/team-logos/athletic-bilbao.png",
  // Season 2 round 5, 2026-12-09 (crests from media.api-sports.io, 150x150).
  "פריז FC": "/team-logos/paris-fc.png",
  "מילאן": "/team-logos/ac-milan.png",
  "ורדר ברמן": "/team-logos/werder-bremen.png",
  "סלטה ויגו": "/team-logos/celta-vigo.png",
  // Season 2 round 6, 2026-12-16 (crests from media.api-sports.io, 150x150).
  "פרייבורג": "/team-logos/freiburg.png",
  "גו אהד איגלס": "/team-logos/go-ahead-eagles.png",
  // National teams (season 2, round 1 — 14–16.11.2026). Crests from football-logos.cc, 256x256.
  "קוסובו": "/team-logos/nt-kosovo.png",
  "ישראל": "/team-logos/nt-israel.png",
  "צפון אירלנד": "/team-logos/nt-northern-ireland.png",
  "אוקראינה": "/team-logos/nt-ukraine.png",
  "פורטוגל": "/team-logos/nt-portugal.png",
  "דנמרק": "/team-logos/nt-denmark.png",
  "רומניה": "/team-logos/nt-romania.png",
  "פולין": "/team-logos/nt-poland.png",
  "בלארוס": "/team-logos/nt-belarus.png",
  "אלבניה": "/team-logos/nt-albania.png",
  "ספרד": "/team-logos/nt-spain.png",
  "אנגליה": "/team-logos/nt-england.png",
  "קרואטיה": "/team-logos/nt-croatia.png",
  "צ׳כיה": "/team-logos/nt-czechia.png",
  "צרפת": "/team-logos/nt-france.png",
  "טורקיה": "/team-logos/nt-turkey.png",
  "בלגיה": "/team-logos/nt-belgium.png",
  "איטליה": "/team-logos/nt-italy.png",
  "יוון": "/team-logos/nt-greece.png",
  "סרביה": "/team-logos/nt-serbia.png",
  "גרמניה": "/team-logos/nt-germany.png",
  "הולנד": "/team-logos/nt-netherlands.png",
  // Season 2 round 7 additions, 2026-12-24.
  "נוטינגהאם פורסט": "/team-logos/nottingham-forest.png",
  "קריסטל פאלאס": "/team-logos/crystal-palace.png",
  "קובנטרי": "/team-logos/coventry-city.png",
  "גנט": "/team-logos/gent.png",
  "אנטוורפן": "/team-logos/antwerp.png",
  "ווסטהאם": "/team-logos/west-ham.png",
  "נוריץ׳": "/team-logos/norwich.png",
  "בורנמות׳": "/team-logos/bournemouth.png",
  "ריינג׳רס": "/team-logos/rangers.png",
  "סלטיק": "/team-logos/celtic.png",
  "שטרסבורג": "/team-logos/strasbourg.png",
  "מ.ס. אשדוד": "/team-logos/ms-ashdod.png",
  "הפועל רעננה": "/team-logos/hapoel-raanana.png",
};

// Shortened display forms for full team names that wrap to two lines in
// the small match-row boxes on /predictions. Only for display — matches
// still key off the full name from home_team/away_team everywhere else
// (TEAM_LOGOS lookup, comparisons, etc).
export const TEAM_SHORT_NAMES: Record<string, string> = {
  "הפועל באר שבע": 'הפועל ב"ש',
  "הפועל תל אביב": 'הפועל ת"א',
  "הפועל קריית שמונה": 'הפועל ק"ש',
  "מכבי פתח תקווה": 'מכבי פ"ת',
  "הפועל פתח תקווה": 'הפועל פ"ת',

  // Champions League names long enough to wrap the same way — reported
  // live for Man Utd vs Atletico Madrid (round 6), shortened the other
  // comparably-long ones pre-emptively rather than one bug report at a
  // time. Kept each short form unambiguous against any other team in the
  // roster (e.g. "מנצ'" alone would collide between City and United).
  "מנצ׳סטר יונייטד": "מנצ' יונייטד",
  "מנצ׳סטר סיטי": "מנצ' סיטי",
  "אתלטיקו מדריד": "אתלטיקו",
  "באיירן מינכן": "באיירן",
  "באייר לברקוזן": "לברקוזן",
  "בורוסיה מנשנגלדבאך": "גלדבאך",
  "אתלטיק בילבאו": "בילבאו",
  "גו אהד איגלס": "גו אהד",
  "שחטאר דונייצק": "שחטאר",
  "פריז סן ז׳רמן": "PSG",
  "בוקה ג׳וניורס": "בוקה",
  "ריבר פלייט": "ריבר",
  "PSV איינדהובן": "PSV",
  "סלובאן ברטיסלבה": "סלובאן",
  "נוטינגהאם פורסט": "פורסט",
  "קריסטל פאלאס": "פאלאס",
};

export function shortTeamName(team: string): string {
  return TEAM_SHORT_NAMES[team] ?? team;
}

// The 30-avatar library (DiceBear "Croodles", CC BY 4.0 — credited on
// /privacy). Files live in public/avatars/<id>.svg; users.avatar stores the
// id, unique per player (add-unique-avatars.sql).
export const AVATAR_LIBRARY = Array.from({ length: 30 }, (_, i) => `avatar-${String(i + 1).padStart(2, "0")}`);

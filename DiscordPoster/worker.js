// -----------------------------------------------------------------------------
// Cys's Guild Hall - Discord sign-up bot (Cloudflare Worker)
//
// Posts Guild Hall calendar events to a Discord channel with sign-up buttons
// (Tank / Healer / Melee / Ranged / Flex / Tentative / Can't come / Remove me / Change character),
// Raid-Helper style. Sign-ups from Discord and from the game are merged into one
// post. The Discord poster on your PC sends the game's side (POST /sync) and
// fetches the Discord side for Guild Hall (GET /signups).
//
// Raid teams (optional): with TEAMS_URL set, the post gives out the seats of a raid.
// Core raiders of the team always get one, then the tanks and healers still needed,
// then damage (melee and ranged apart when the event says how many of each). Everyone else is on a waitlist. A core raider who says tentative keeps
// a held seat until 24 hours before the raid. The raid planner on the audit page
// reads the same sign-ups from GET /raids (character names only, no Discord accounts).
//
// Cloudflare settings (Worker > Settings):
//   Variables and secrets:
//     DISCORD_PUBLIC_KEY   (text)    Developer Portal > General Information > Public Key
//     DISCORD_BOT_TOKEN    (secret)  Developer Portal > Bot > Reset Token
//     CHANNEL_ID           (text)    the raid channel's ID
//     SYNC_KEY             (secret)  any long random password; the same goes in the PC poster
//     PING_ROLE_ID         (text, optional) role pinged when a new event is posted
//     TEAMS_URL            (text, optional) roster.json of the raid audit page
//     BIRTHDAY_CHANNEL     (text, optional) channel name or ID for happy birthday posts
//     EMOJI                (text, optional) JSON: {"class":{"WARRIOR":"<:warrior:123>"},"role":{"T":"<:tank:456>"}}
//   Bindings:
//     D1 database bound as  DB
// -----------------------------------------------------------------------------

const API = "https://discord.com/api/v10";
const GOLD = 0xd9a421;
const GREY = 0x6b6b6b;
const TEAM_COLOR = { 1: GOLD, 2: 0x4fa3ff, 3: 0xb884ff, 4: 0xff9a4a };
const CLASS_ORDER = ["WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"];
const CLASS_NAME = { WARRIOR: "Warrior", PALADIN: "Paladin", HUNTER: "Hunter", ROGUE: "Rogue", PRIEST: "Priest",
  SHAMAN: "Shaman", MAGE: "Mage", WARLOCK: "Warlock", DRUID: "Druid" };
// the bot's own emoji (Developer Portal > Guild Hall > Emojis)
const CLASS_EMOJI = {
  WARRIOR: "<:Warrior:1580428530506928168>", PALADIN: "<:Paladin:1580428522613243924>",
  HUNTER: "<:Hunter:1580428519849205904>", ROGUE: "<:Rogue:1580428525737869392>",
  PRIEST: "<:Priest:1580428524244697108>", SHAMAN: "<:Shaman:1580428527482961920>",
  MAGE: "<:Mage:1580428521233326110>", WARLOCK: "<:Warlock:1580428528925802506>",
  DRUID: "<:Druid:1580428518230335528>",
};
const ROLE_EMOJI = {
  T: "<:Tank:1580429029977235476>", H: "<:Healer:1580429028492447927>",
  M: "<:DPS:1580429027032965150>", R: "<:Ranged:1580429562104512622>", F: "🔄", none: "❔",
};
const ROLE_NAME = { T: "Tank", H: "Healer", M: "Melee", R: "Ranged", F: "Flex" };
// "D" (DPS) from older Guild Hall versions counts as Melee
function normRole(r) { if (r === "D") return "M"; return ROLE_NAME[r] ? r : null; }
const STATUS_TEXT = { going: "signed up", tentative: "tentative", out: "not coming", removed: "removed" };

export default {
  // optional: with a Cron Trigger on the Worker, held seats open on time even when nobody is around
  async scheduled(event, env, ctx) {
    await init(env.DB);
    await refreshPosts(env);
    await birthdays(env);
  },
  async fetch(req, env, ctx) {
    const url = new URL(req.url);
    try {
      await init(env.DB);
      if (req.method === "POST" && url.pathname === "/interactions") return await interactions(req, env, ctx);
      if (url.pathname === "/sync" || url.pathname === "/signups") {
        if (!env.SYNC_KEY || req.headers.get("Authorization") !== "Bearer " + String(env.SYNC_KEY).trim()) return new Response("no", { status: 401 });
        if (req.method === "POST" && url.pathname === "/sync") {
          const done = await sync(await req.json(), env);
          ctx.waitUntil(refreshPosts(env));
          return json(done);
        }
        if (req.method === "GET" && url.pathname === "/signups") {
          ctx.waitUntil(refreshPosts(env));
          ctx.waitUntil(birthdays(env));
          return json(await allSignups(env));
        }
      }
      if (req.method === "GET" && url.pathname === "/raids") return await raids(env, ctx);
      if (url.pathname === "/") return new Response("Cys's Guild Hall sign-up bot is running.");
      return new Response("not found", { status: 404 });
    } catch (e) {
      console.log("error", e && e.stack || e);
      return new Response("error: " + (e && e.message || e), { status: 500 });
    }
  },
};

// -----------------------------------------------------------------------------
// Storage (D1). Tables are made on first use.
// -----------------------------------------------------------------------------
let ready = false;
async function init(db) {
  if (ready) return;
  await db.batch([
    db.prepare("CREATE TABLE IF NOT EXISTS events (key TEXT PRIMARY KEY, game TEXT, saved INTEGER, at INTEGER, msg TEXT)"),
    db.prepare("CREATE TABLE IF NOT EXISTS signups (key TEXT, user TEXT, char TEXT, class TEXT, role TEXT, status TEXT, t INTEGER, PRIMARY KEY (key, user))"),
    db.prepare("CREATE TABLE IF NOT EXISTS users (user TEXT PRIMARY KEY, char TEXT, class TEXT)"),
    db.prepare("CREATE TABLE IF NOT EXISTS kv (k TEXT PRIMARY KEY, v TEXT)"),
    // tentative people who changed their answer after the held seats opened up (t = when)
    db.prepare("CREATE TABLE IF NOT EXISTS late (key TEXT, char TEXT, t INTEGER, PRIMARY KEY (key, char))"),
  ]);
  // since = place in line; databases from before 1.9.2 don't have it yet
  const cols = (await db.prepare("PRAGMA table_info(signups)").all()).results || [];
  if (!cols.some((c) => c.name === "since")) {
    try {
      await db.prepare("ALTER TABLE signups ADD COLUMN since INTEGER").run();
    } catch (e) {
      if (!/duplicate column/i.test(String(e && e.message))) throw e;  // two requests at once
    }
  }
  ready = true;
}

async function getKv(env, k) {
  const row = await env.DB.prepare("SELECT v FROM kv WHERE k = ?").bind(k).first();
  return row ? row.v : null;
}
async function setKv(env, k, v) {
  await env.DB.prepare("INSERT OR REPLACE INTO kv (k, v) VALUES (?, ?)").bind(k, String(v)).run();
}

async function getEvent(env, key) {
  const row = await env.DB.prepare("SELECT * FROM events WHERE key = ?").bind(key).first();
  if (!row) return null;
  row.gameObj = JSON.parse(row.game || "{}");
  row.late = await getLate(env, key);
  return row;
}

async function getLate(env, key) {
  const r = await env.DB.prepare("SELECT char, t FROM late WHERE key = ?").bind(key).all();
  return Object.fromEntries((r.results || []).map((x) => [x.char, x.t]));
}

// Call after an answer changed, with everyone's answers from before (merge()). From HOLD on,
// a tentative raider who changes the answer has no first claim on a seat anymore.
async function markLate(env, ev, before) {
  const now = Math.floor(Date.now() / 1000);
  if (now < ev.gameObj.at - HOLD) {
    // moved to a later day: everyone starts fresh
    if (Object.keys(ev.late).length) await env.DB.prepare("DELETE FROM late WHERE key = ?").bind(ev.key).run();
    ev.late = {};
    return;
  }
  const answers = (list) => new Map(list.map((p) => [p.n.toLowerCase(), p.b]));
  const was = answers(before);
  const is = answers(merge(ev.gameObj, await getSignups(env, ev.key), ev.saved));
  for (const k of new Set([...was.keys(), ...is.keys()])) {
    const left = was.get(k) === "tentative" && is.get(k) !== "tentative";
    const back = ev.late[k] && is.get(k) === "going" && was.get(k) !== "going";
    if (!left && !back) continue;
    ev.late[k] = now;
    await env.DB.prepare("INSERT OR REPLACE INTO late (key, char, t) VALUES (?, ?, ?)").bind(ev.key, k, now).run();
  }
}

async function getSignups(env, key) {
  const r = await env.DB.prepare("SELECT * FROM signups WHERE key = ? ORDER BY COALESCE(since, t), t").bind(key).all();
  return r.results || [];
}

async function getRoster(env) {
  const row = await env.DB.prepare("SELECT v FROM kv WHERE k = 'roster'").first();
  return row ? JSON.parse(row.v) : [];
}

// "cys", "Cys Valorguard", "cys-valorguard" -> roster entry
function findChar(roster, text) {
  const want = text.trim().replace(/-/g, " ").replace(/\s+/g, " ").toLowerCase();
  if (!want) return null;
  let hit = roster.find((p) => p.n.toLowerCase() === want);
  if (hit) return hit;
  const first = roster.filter((p) => p.n.toLowerCase().split(" ")[0] === want);
  if (first.length === 1) return first[0];
  // same first name more than once: the one in the newest roster
  const cur = first.filter((p) => !p.o);
  return cur.length === 1 ? cur[0] : null;
}

// Save the roster from the game. Names missing from it are kept (o = 1, from an older
// roster), so a half-loaded roster doesn't lose anyone's class.
async function saveRoster(env, list) {
  const row = await env.DB.prepare("SELECT v FROM kv WHERE k = 'roster'").first();
  const fresh = list.filter((p) => p && p.n).map((p) => ({ n: p.n, c: p.c }));
  const have = new Set(fresh.map((p) => p.n.toLowerCase()));
  const kept = (row ? JSON.parse(row.v) : []).filter((p) => !have.has(p.n.toLowerCase())).map((p) => ({ n: p.n, c: p.c, o: 1 }));
  const roster = fresh.concat(kept).slice(0, 3000);
  const v = JSON.stringify(roster);
  if (!row || row.v !== v) await env.DB.prepare("INSERT OR REPLACE INTO kv (k, v) VALUES ('roster', ?)").bind(v).run();
  return roster;
}

// People who signed up before the roster had them: look their class up again.
// Returns the keys of the open events that changed.
async function fillClasses(env, roster, now) {
  const changed = new Set();
  const users = (await env.DB.prepare("SELECT user, char FROM users WHERE class IS NULL").all()).results || [];
  for (const u of users) {
    const hit = findChar(roster, u.char);
    if (hit && hit.c) await env.DB.prepare("UPDATE users SET char = ?, class = ? WHERE user = ?").bind(hit.n, hit.c, u.user).run();
  }
  const rows = (await env.DB.prepare(
    "SELECT s.key, s.user, s.char FROM signups s JOIN events e ON e.key = s.key WHERE s.class IS NULL AND e.at > ?"
  ).bind(now - 3600).all()).results || [];
  for (const s of rows) {
    const hit = findChar(roster, s.char);
    if (!hit || !hit.c) continue;
    await env.DB.prepare("UPDATE signups SET char = ?, class = ? WHERE key = ? AND user = ?").bind(hit.n, hit.c, s.key, s.user).run();
    changed.add(s.key);
  }
  return changed;
}

// -----------------------------------------------------------------------------
// Raid teams (roster.json of the raid audit page) and seats
// -----------------------------------------------------------------------------
const TEAMS_EVERY = 60;  // seconds between two looks at roster.json
const HOLD = 24 * 3600;  // a tentative core raider's seat is held until this long before the raid
const LOOK = 5;  // raise it when the look of the post changes: open posts are redone once after a deploy
const CORE_MARK = "⭐";
const TEAM_ROLE = { tank: "T", heal: "H", melee: "M", ranged: "R" };

function num(v, fallback) { const n = Number(v); return v != null && Number.isFinite(n) && n >= 0 ? n : fallback; }

// only what the seats need, so other changes to the file don't touch the posts
function readTeams(file) {
  if (!file || !Array.isArray(file.characters)) return null;
  const had = Array.isArray(file.teams) && file.teams.length > 0;
  const teams = (had ? file.teams : [{ id: "1", name: "Raid team 1" }]).map((t) => ({
    id: String(t.id), name: String(t.name || ""), size: num(t.size, 10) || 10, tanks: num(t.tanks, 2), healers: num(t.healers, 2),
  }));
  const chars = {};
  for (const c of file.characters) {
    if (!c || !c.name) continue;
    let team = had ? (c.team == null ? null : String(c.team)) : (c.group === "main" ? "1" : null);
    if (!teams.some((t) => t.id === team)) team = null;
    const main = team !== null && c.group === "main";
    chars[String(c.name).toLowerCase()] = { team, main, core: main && !!c.core, r: TEAM_ROLE[c.role] || "M" };
  }
  return { teams, chars };
}

// The copy in the database is used unless it's older than TEAMS_EVERY and look = true.
// A page that doesn't answer never takes the teams away.
async function getTeams(env, look) {
  const link = String(env.TEAMS_URL || "").trim();
  if (!link) return null;
  const have = await getKv(env, "teams");
  const now = Math.floor(Date.now() / 1000);
  if (have && (!look || now - Number(await getKv(env, "teamsAt") || 0) < TEAMS_EVERY)) return JSON.parse(have);
  try {
    const res = await fetch(link + (link.includes("?") ? "&" : "?") + "t=" + Math.floor(now / TEAMS_EVERY), { signal: AbortSignal.timeout(have ? 5000 : 1500) });
    if (!res.ok) throw new Error("answered " + res.status);
    const teams = readTeams(await res.json());
    if (!teams) throw new Error("has no characters");
    const text = JSON.stringify(teams);
    if (text !== have) await setKv(env, "teams", text);
    await setKv(env, "teamsAt", now);
    return teams;
  } catch (e) {
    console.log("TEAMS_URL", e && e.message || e);
    if (have) await setKv(env, "teamsAt", now);
    return have ? JSON.parse(have) : null;
  }
}

function plain(s) { return " " + String(s || "").toLowerCase().replace(/[^a-z0-9]+/g, " ").trim() + " "; }

// The line Guild Hall (1.12.0+) puts at the end of a raid's description:
// "Team 2, 20 seats: 2 tanks, 4 healers, 8 melee, 6 ranged" (also in SeatLine / ReadLine, CalendarPanel.lua)
const SEAT_LINE = /(?:Team (\d+), )?(\d+) seats: (\d+) tanks?, (\d+) healers?, (\d+) melee, (\d+) ranged/;
const TEAM_LINE = /(?:^|\n)Team (\d+)\s*$/;
function readLine(desc) {
  const text = String(desc || "");
  const m = SEAT_LINE.exec(text);
  if (m) {
    const [size, tanks, healers, melee, ranged] = m.slice(2).map(Number);
    if (size >= 1 && size <= 40 && tanks + healers + melee + ranged <= size) {
      return { team: m[1], seats: { size, tanks, healers, melee, ranged }, rest: text.replace(SEAT_LINE, "").trim() };
    }
  }
  const t = TEAM_LINE.exec(text);
  return { team: t ? t[1] : undefined, rest: t ? text.replace(TEAM_LINE, "").trim() : text };
}

// raids with a fixed size, by a word of their name
const RAID_SIZE = [["hyjal", 20], ["barrow", 10], ["onyxia", 40]];

// Which team and how many seats. Team: from the title ("Raid team 2", "team 2"), else Guild Hall's
// line in the description, else the first team. Seats: that line, else "25 man" in the title, else the
// raid's own size, else the team's. Only raids have seats.
// any = the melee and ranged numbers don't count anymore: HOLD before the raid they open to any damage.
function planOf(g, teams) {
  if (!teams || !teams.teams.length || g.kind !== "Raid") return null;
  const title = plain(g.title);
  let team = teams.teams.filter((t) => t.name.trim() && title.includes(plain(t.name))).sort((a, b) => b.name.length - a.name.length)[0];
  const no = / team (\d+) /.exec(title);
  if (!team && no) team = teams.teams.find((t) => plain(t.name).includes(` team ${no[1]} `)) || teams.teams.find((t) => t.id === no[1]);
  const line = readLine(g.desc);
  if (!team && line.team) team = teams.teams.find((t) => plain(t.name).includes(` team ${line.team} `)) || teams.teams.find((t) => t.id === line.team);
  team = team || teams.teams[0];
  const any = Date.now() / 1000 >= g.at - HOLD;
  if (line.seats) return Object.assign({ team: team.id, name: team.name, any }, line.seats);
  const man = / (\d+) ?man /.exec(title);
  const known = RAID_SIZE.filter(([word]) => title.includes(" " + word));
  const size = man && Number(man[1]) >= 5 && Number(man[1]) <= 40 ? Number(man[1]) : known.length === 1 ? known[0][1] : team.size;
  // a bigger or smaller raid than usual: healers grow with it, tanks stay
  const healers = size === team.size ? team.healers : Math.round(team.healers * size / team.size);
  return { team: team.id, name: team.name, size, tanks: team.tanks, healers };
}

// Same rules in the raid planner (lineup() in the audit page's index.html) and in Guild Hall
// (Seats() in RaidInvite.lua): change all three.
// Core first, always; then the held seats of tentative core. Then tanks and healers up to the
// numbers wanted, then damage (fill()). Within each step: raiders of this team, its bench, reserves,
// other teams; earlier sign-ups first.
// line = people in line, in order: { n, r, held, late }. A late core raider (was tentative when the
// held seats opened up) never takes the seat of someone who signed up before, but keeps a seat
// that was still free then.
// Returns null when the team has no core: then the post has no seats.
function seat(plan, teams, line) {
  if (!plan || !Object.values(teams.chars).some((c) => c.team === plan.team && c.core)) return null;
  const rank = (c) => !c || c.team === null ? 3 : c.team !== plan.team ? 4 : c.core ? 0 : c.main ? 1 : 2;
  const all = line.map((p, i) => {
    const c = teams.chars[p.n.toLowerCase()];
    const k = rank(c);
    return { p, i, core: k === 0, held: k === 0 && !!p.held, late: k === 0 && !!p.late,
      k: k !== 0 ? k : p.late ? 5 : p.held ? 0.5 : 0, r: p.r || (c && c.r) || null };
  }).filter((x) => x.held || !x.p.held);
  for (const x of all) {
    if (x.late && fill(plan, all.filter((y) => y.i <= x.i)).seated.includes(x)) x.k = 0.7;
  }
  return fill(plan, all);
}

// With plan.melee / plan.ranged, damage is seated up to those numbers too and the seats nobody
// fits stay open, until plan.any. Flex and no role take either kind.
function fill(plan, people) {
  let rest = people.slice().sort((a, b) => a.k - b.k || a.i - b.i);
  const seated = [];
  const free = () => plan.size - seated.length;
  const take = (f, max) => {
    let n = 0;
    rest = rest.filter((x) => {
      if (n < max && free() > 0 && f(x)) { seated.push(x); n++; return false; }
      return true;
    });
    return n;
  };
  take((x) => x.k < 1, 99);
  const has = (r) => seated.filter((x) => x.r === r).length;
  const open = [];
  let spare = has("F");
  for (const [r, want] of [["T", plan.tanks], ["H", plan.healers]]) {
    let need = Math.max(0, want - has(r));
    for (let k = 1; k <= 4 && need > 0; k++) {
      need -= take((x) => x.k === k && x.r === r, need);
      need -= take((x) => x.k === k && x.r === "F", need);
    }
    // late core only where no core flex covers it already
    for (const w of [r, "F"]) need -= take((x) => x.k === 5 && x.r === w, Math.max(0, need - spare));
    const cover = Math.min(spare, need);
    spare -= cover;
    need -= cover;
    for (let i = 0; i < need; i++) open.push(r);
  }
  open.length = Math.min(open.length, free());
  const damage = (x) => x.r !== "T" && x.r !== "H";
  const split = plan.melee != null && !plan.any;
  const left = { M: plan.melee || 0, R: plan.ranged || 0 };
  if (split) {
    let more = Math.max(0, plan.size - plan.tanks - plan.healers - left.M - left.R);  // seats for any damage
    const use = (r) => { if (left[r] > 0) left[r]--; else more = Math.max(0, more - 1); };
    for (const x of seated) if (x.r in left) use(x.r);
    take((x) => {
      if (!damage(x) || free() <= open.length || (x.r in left && left[x.r] + more <= 0)) return false;
      if (x.r in left) use(x.r);
      return true;
    }, 99);
    let n = free() - open.length;
    while (left.M + left.R > n) left[left.M >= left.R ? "M" : "R"]--;
    for (const r of ["M", "R"]) for (let i = 0; i < left[r]; i++) open.push(r);
  } else {
    take(damage, Math.max(0, free() - open.length));
  }
  // no seat left to hold: they're simply tentative
  const wait = rest.filter((x) => !x.held).map((x) => Object.assign(x, {
    why: x.k === 0 ? "every seat is taken by core raiders"
      : x.r === "T" && has("T") >= plan.tanks ? "there are enough tanks"
      : x.r === "H" && has("H") >= plan.healers ? "there are enough healers"
      : free() > 0 ? "the open seats are held for " + [...new Set(open)].map((r) => ({ T: "a tank", H: "a healer", M: "melee", R: "ranged" })[r]).join(" and ")
      : "the raid is full",
  })).sort((a, b) => a.k - b.k || a.i - b.i);
  while (open.length < free()) open.push("D");
  return { seated: seated.sort((a, b) => a.i - b.i), wait, open };
}

// Everyone's answer, with held / late set, late ones at the place in line of their late answer
function answers(ev, signups) {
  const now = Math.floor(Date.now() / 1000);
  const hold = now < ev.gameObj.at - HOLD;
  const since = new Map(signups.slice().reverse().map((s) => [s.char.toLowerCase(), s.since || s.t]));
  return merge(ev.gameObj, signups, ev.saved).map((p, i) => {
    const late = !hold && p.b === "going" && ev.late[p.n.toLowerCase()];
    const o = late || (p.game ? -1 : since.get(p.n.toLowerCase()) || 0);
    return { p: Object.assign(p, hold && p.b === "tentative" ? { held: true } : null, late ? { late: true } : null), o, i };
  }).sort((a, b) => a.o - b.o || a.i - b.i).map((x) => x.p);
}

function seatsOf(ev, signups, teams) {
  const plan = planOf(ev.gameObj, teams);
  if (!plan) return null;
  const L = seat(plan, teams, answers(ev, signups).filter((p) => p.b === "going" || p.held));
  return L && Object.assign(L, { plan, cut: ev.gameObj.at - HOLD });
}

// roster.json changed: bring the posts of upcoming raids up to date
async function refreshPosts(env) {
  try {
    const teams = await getTeams(env, true);
    if (!teams) return;
    const now = Math.floor(Date.now() / 1000);
    // raids whose held seats opened up since the last look
    const opened = (await env.DB.prepare("SELECT key FROM events WHERE at > ? AND at <= ? AND msg IS NOT NULL ORDER BY key").bind(now - 3600, now + HOLD).all()).results || [];
    const mark = LOOK + opened.map((e) => e.key).join() + JSON.stringify(teams);
    if (await getKv(env, "teamsPosted") === mark) return;
    const rows = (await env.DB.prepare("SELECT key FROM events WHERE at > ? AND msg IS NOT NULL").bind(now - 3600).all()).results || [];
    for (const row of rows) {
      const ev = await getEvent(env, row.key);
      if (ev && ev.msg && ev.gameObj.kind === "Raid") await publish(env, ev, teams, true);
    }
    await setKv(env, "teamsPosted", mark);
  } catch (e) {
    console.log("refreshPosts", e && e.message || e);
  }
}

// Upcoming raids with everyone's answer, for the raid planner. Public: character names only.
async function raids(env, ctx) {
  const open = { "Access-Control-Allow-Origin": "*", "Cache-Control": "no-store" };
  const teams = await getTeams(env, true);
  if (!teams) return json({ error: "TEAMS_URL isn't set on the bot, or that page doesn't answer." }, 503, open);
  ctx.waitUntil(refreshPosts(env));
  const now = Math.floor(Date.now() / 1000);
  const rows = (await env.DB.prepare("SELECT key FROM events WHERE at > ? ORDER BY at").bind(now - 6 * 3600).all()).results || [];
  const events = [];
  for (const row of rows) {
    const ev = await getEvent(env, row.key);
    const plan = ev && !ev.gameObj.cancelled && planOf(ev.gameObj, teams);
    if (!plan) continue;
    events.push({ key: ev.key, title: ev.gameObj.title, at: ev.gameObj.at, team: plan.team, size: plan.size, tanks: plan.tanks, healers: plan.healers,
      melee: plan.melee, ranged: plan.ranged, hold: ev.gameObj.at - HOLD,
      who: answers(ev, await getSignups(env, ev.key)).map((p) => ({ n: p.n, c: p.c, r: p.r, b: p.b, late: p.late })) });
  }
  return json({ events }, 200, open);
}

// -----------------------------------------------------------------------------
// The post
// -----------------------------------------------------------------------------
function emojiSet(env) {
  let extra = {};
  try { extra = env.EMOJI ? JSON.parse(env.EMOJI) : {}; } catch (e) { extra = {}; }
  return {
    cls: Object.assign({}, CLASS_EMOJI, extra.class || {}),
    role: Object.assign({}, ROLE_EMOJI, extra.role || {}),
  };
}

// "<:tank:123>" -> { name: "tank", id: "123" };  "🛡️" -> { name: "🛡️" }
function buttonEmoji(text) {
  const m = /^<a?:(\w+):(\d+)>$/.exec(text || "");
  return m ? { name: m[1], id: m[2] } : { name: text };
}

function safe(s) { return String(s || "").replace(/([*_~`|>\\])/g, "\\$1"); }
function cut(s, n) { s = String(s || ""); return s.length <= n ? s : s.slice(0, n - 3) + "..."; }

// game list + Discord sign-ups -> one list; the newer answer wins for a character in both
function merge(game, signups, saved) {
  const map = new Map();
  const order = [];
  for (const p of game.who || []) {
    if (!p || !p.n) continue;
    const k = p.n.toLowerCase();
    map.set(k, { n: p.n, c: p.c, r: normRole(p.r), b: p.b, src: "game" });
    order.push(k);
  }
  for (const s of signups) {
    const k = s.char.toLowerCase();
    const cur = map.get(k);
    const disc = { n: s.char, c: s.class || (cur && cur.c), r: normRole(s.role) || (cur && cur.r), b: s.status, src: "discord" };
    if (!cur) {
      map.set(k, disc);
      order.push(k);
    } else if (s.t >= (saved || 0)) {
      map.set(k, disc);
    } else if (!cur.r && normRole(s.role)) {
      cur.r = normRole(s.role);
    }
  }
  const game1 = new Set((game.who || []).filter((p) => p && p.n).map((p) => p.n.toLowerCase()));
  return order.map((k) => Object.assign(map.get(k), { game: game1.has(k) })).filter((p) => p.b !== "removed" && p.b !== "none");
}

function render(ev, signups, env, teams) {
  const g = ev.gameObj;
  const E = emojiSet(env);
  const now = Math.floor(Date.now() / 1000);
  const who = merge(g, signups, ev.saved);
  const going = who.filter((p) => p.b === "going");
  const isHeld = (n) => !!L && L.seated.some((x) => x.held && x.p.n === n);
  const stand = who.filter((p) => p.b === "standby");
  const out = who.filter((p) => p.b === "out");
  const at = g.at;
  const L = g.cancelled ? null : seatsOf(ev, signups, teams);
  const plan = L ? L.plan : planOf(g, teams);
  const line = readLine(g.desc);
  const aim = plan || (g.kind === "Raid" && line.seats) || null;  // the numbers wanted
  const tent = who.filter((p) => p.b === "tentative" && !isHeld(p.n));
  const inRaid = L ? L.seated.map((x) => x.p) : going;
  const ci = (c) => (c && E.cls[c]) || E.role.none;
  const ri = (r) => (r && E.role[r]) || E.role.none;

  const lines = [];
  if (g.cancelled) lines.push("**This event was cancelled.**", "");
  if (line.rest) lines.push(line.rest, "");
  const head = [];
  if (g.by) head.push(`👑 **${safe(g.by)}**`);
  head.push(`👥 **${going.length}** signed up`);
  if (L) head.push(`🪑 **${L.seated.length}** of **${L.plan.size}** seats`);
  lines.push(head.join("   "));
  lines.push(`📅 <t:${at}:D>   🕗 <t:${at}:t>   ⏳ <t:${at}:R>`, "");
  if (L) {
    const need = [["T", "tank"], ["H", "healer"], ["M", "melee"], ["R", "ranged"], ["D", "any damage"]].map(([r, l]) => [L.open.filter((x) => x === r).length, l]).filter((x) => x[0]);
    const held = L.seated.filter((x) => x.held).length;
    if (held) lines.push(`⏳ **${held}** ${held === 1 ? "seat" : "seats"} held for tentative core until <t:${L.cut}:f>`, "");
    if (need.length) lines.push("**Still open:** " + need.map(([n, l]) => `${n} ${l}${n > 1 && (l === "tank" || l === "healer") ? "s" : ""}`).join(", "));
    if (L.open.includes("M") || L.open.includes("R")) lines.push(`Open melee and ranged seats go to any damage from <t:${L.cut}:f>`);
    if (need.length) lines.push("");
  }
  // class totals of everyone going (with seats: everyone who has one): "🤎 2 Warriors   💗 3 Paladins"
  const classes = CLASS_ORDER.concat([...new Set(inRaid.map((p) => p.c).filter((c) => c && !CLASS_ORDER.includes(c)))]);
  const totals = [];
  for (const c of classes) {
    const n = inRaid.filter((p) => p.c === c).length;
    if (!n) continue;
    const name = CLASS_NAME[c] || c;
    totals.push(`${ci(c)} **${n}** ${n === 1 ? name : name + "s"}`);
  }
  if (totals.length) lines.push(totals.join("   "));

  // one column per role, numbered in sign-up order
  const core = new Set(L ? L.seated.filter((x) => x.core).map((x) => x.p) : []);
  // core raiders have the star, so only the others are counted
  const place = new Map(inRaid.filter((p) => !core.has(p)).map((p, i) => [p, i + 1]));
  const roleOf = new Map(L ? L.seated.map((x) => [x.p, x.r]) : going.map((p) => [p, p.r]));
  // the star stands in for the number: behind the name it wrapped to a line of its own
  const row = (p) => `${core.has(p) ? CORE_MARK : "`" + place.get(p) + "`"} ${ci(p.c)} ${safe(p.n)}${p.held ? " *(held)*" : ""}`;
  const fields = [];
  for (const [r, label] of [["T", "Tanks"], ["H", "Healers"], [null], ["M", "Melee"], ["R", "Ranged"], [null]]) {
    if (!r) { fields.push({ name: "\u200b", value: "\u200b", inline: true }); continue; }
    const list = inRaid.filter((p) => roleOf.get(p) === r);
    // "Melee (3/8)": how many of the number wanted
    const want = aim && (L || line.seats) ? { T: aim.tanks, H: aim.healers, M: aim.melee, R: aim.ranged }[r] : null;
    fields.push({ name: `${E.role[r]} ${label} (${list.length}${want != null ? "/" + want : ""})`, inline: true,
      value: list.length ? cut(list.map(row).join("\n"), 1024) : "-" });
  }
  // players who fill whatever is needed, on a line of their own
  const flex = inRaid.filter((p) => roleOf.get(p) === "F");
  fields.push({ name: `${E.role.F} Flex (${flex.length})`, inline: false,
    value: flex.length ? cut(flex.map(row).join("\n"), 1024) : "-" });
  const noRole = inRaid.filter((p) => !ROLE_NAME[roleOf.get(p)]);
  if (noRole.length) {
    fields.push({ name: `${E.role.none} No role picked (${noRole.length})`, inline: false,
      value: cut(noRole.map(row).join("\n"), 1024) });
  }
  if (L && L.wait.length) {
    fields.push({ name: `Waitlist (${L.wait.length})`, inline: false,
      value: cut(L.wait.map((x, i) => `\`${i + 1}\` ${ci(x.p.c)} ${safe(x.p.n)}${x.r ? " " + ri(x.r) : ""}`).join("\n"), 1024) });
  }
  for (const [label, list] of [["Tentative", tent], ["Standby", stand], ["Not coming", out]]) {
    if (!list.length) continue;
    fields.push({ name: `${label} (${list.length})`, inline: false,
      value: cut(list.map((p) => `${ci(p.c)} ${safe(p.n)}`).join(", "), 1024) });
  }
  // a little plug
  fields.push({ name: "​", inline: false,
    value: "✨ Sign up, see who's coming and find your guild's crafters in game: get **[Cys's Guild Hall on CurseForge](https://www.curseforge.com/projects/1817389)**" });

  // which team: named on top, each with its own color. Guilds with one team don't see it.
  const teamName = plan && teams && teams.teams.length > 1 ? plan.name : g.kind === "Raid" && line.team ? "Team " + line.team : "";
  const teamNo = (/(\d+)\s*$/.exec(teamName) || [])[1] || (teamName && plan ? plan.team : "");

  const embed = {
    author: { name: cut([g.guild, g.kind || "Event", teamName].filter(Boolean).join(" · "), 256) },
    title: cut(g.cancelled ? `~~${g.title}~~  (Cancelled)` : g.title, 256),
    description: cut(lines.join("\n"), 4000),
    color: g.cancelled ? GREY : TEAM_COLOR[teamNo] || GOLD,
    fields,
    footer: { text: (core.size ? `${CORE_MARK} Core raider: seated first\n` : "") + "Cys's Guild Hall · Sign up with the buttons or in game: Guild Hall > Raids" },
    timestamp: new Date().toISOString(),
  };
  const closed = g.cancelled || at < now - 3600;
  const key = ev.key;
  const btn = (id, label, emoji, style) => {
    const b = { type: 2, style, label, custom_id: `gh:${key}:${id}`, disabled: !!closed };
    if (emoji) b.emoji = buttonEmoji(emoji);
    return b;
  };
  const components = [
    { type: 1, components: [
      btn("T", "Tank", E.role.T, 2), btn("H", "Healer", E.role.H, 2), btn("M", "Melee", E.role.M, 2), btn("R", "Ranged", E.role.R, 2),
      btn("F", "Flex", E.role.F, 2),
    ] },
    { type: 1, components: [
      btn("tentative", "Tentative", null, 2), btn("out", "Can't come", null, 4),
      btn("remove", "Remove me", null, 2), btn("char", "Change character", null, 2),
    ] },
  ];
  const msg = { embeds: [embed], components, allowed_mentions: { parse: [] } };
  // digits only: a pasted ID often carries a stray space or line break
  const roleId = String(env.PING_ROLE_ID || "").replace(/\D/g, "");
  if (roleId) {
    msg.content = `<@&${roleId}>`;
    msg.allowed_mentions = { roles: [roleId] };
  }
  return msg;
}

async function discord(env, method, path, body) {
  for (let tryNo = 0; tryNo < 3; tryNo++) {
    const res = await fetch(API + path, {
      method,
      headers: { Authorization: "Bot " + String(env.DISCORD_BOT_TOKEN || "").trim(), "Content-Type": "application/json" },
      body: body ? JSON.stringify(body) : undefined,
    });
    if (res.status === 429 && tryNo < 2) {
      const wait = Number((await res.json().catch(() => ({}))).retry_after || 1);
      await new Promise((r) => setTimeout(r, Math.min(wait, 5) * 1000));
      continue;
    }
    return res;
  }
}

// post the event, or edit its post; a post deleted in Discord is posted again
// (not with editOnly)
async function publish(env, ev, teams, editOnly) {
  const msg = render(ev, await getSignups(env, ev.key), env, teams);
  const now = Math.floor(Date.now() / 1000);
  // another request is posting this event right now (two syncs at once)
  const pending = /^pending:(\d+)$/.exec(ev.msg || "");
  if (pending && now - Number(pending[1]) < 60) return "skipped";
  if (ev.msg && !pending) {
    const res = await discord(env, "PATCH", `/channels/${channel(env)}/messages/${ev.msg}`, msg);
    if (res.ok) return "updated";
    if (res.status !== 404) throw new Error(`Discord said ${res.status}: ${await res.text()}`);
  }
  if (editOnly) return "skipped";
  // claim the post first, so only one request makes it
  const claim = `pending:${now}`;
  const got = await env.DB.prepare("UPDATE events SET msg = ? WHERE key = ? AND msg IS ?").bind(claim, ev.key, ev.msg || null).run();
  if (!got.meta || got.meta.changes !== 1) return "skipped";
  const res = await discord(env, "POST", `/channels/${channel(env)}/messages`, msg);
  if (!res.ok) {
    await env.DB.prepare("UPDATE events SET msg = NULL WHERE key = ? AND msg = ?").bind(ev.key, claim).run();
    throw new Error(`Discord said ${res.status}: ${await res.text()}`);
  }
  const made = await res.json();
  await env.DB.prepare("UPDATE events SET msg = ? WHERE key = ?").bind(made.id, ev.key).run();
  return "posted";
}

// -----------------------------------------------------------------------------
// From the PC poster: the game's side of every marked event (and the guild roster)
// -----------------------------------------------------------------------------
async function sync(body, env) {
  const now = Math.floor(Date.now() / 1000);
  const saved = Number(body.saved) || now;
  const result = { posted: [], updated: [], skipped: [], errors: [] };
  const teams = await getTeams(env, true);
  let changed = new Set();
  if (Array.isArray(body.roster) && body.roster.length) {
    changed = await fillClasses(env, await saveRoster(env, body.roster), now);
  }
  for (const e of body.events || []) {
    if (!e || !e.key || !e.at) continue;
    const key = String(e.key);
    const game = JSON.stringify({ title: e.title, kind: e.kind, at: e.at, desc: e.desc, by: e.by, guild: e.guild,
      cancelled: !!e.cancelled, who: e.who || [] });
    const old = await getEvent(env, key);
    if (!old) {
      // nothing new to start for cancelled or long-started events
      if (e.cancelled || e.at < now - 3600) continue;
      await env.DB.prepare("INSERT INTO events (key, game, saved, at, msg) VALUES (?, ?, ?, ?, NULL) ON CONFLICT (key) DO NOTHING").bind(key, game, saved, e.at).run();
    } else if (old.game === game && old.msg) {
      continue;  // a changed class is sent below
    } else {
      const before = merge(old.gameObj, await getSignups(env, key), old.saved);
      await env.DB.prepare("UPDATE events SET game = ?, saved = ?, at = ? WHERE key = ?").bind(game, saved, e.at, key).run();
      await markLate(env, await getEvent(env, key), before);
    }
    changed.delete(key);
    try {
      const done = await publish(env, await getEvent(env, key), teams);
      result[done].push(e.title);
    } catch (err) {
      result.errors.push(`${e.title}: ${err.message}`);
    }
  }
  // posts where only someone's class was filled in
  for (const key of changed) {
    const ev = await getEvent(env, key);
    if (!ev || !ev.msg) continue;
    try {
      result[await publish(env, ev, teams)].push(ev.gameObj.title);
    } catch (err) {
      result.errors.push(`${ev.gameObj.title}: ${err.message}`);
    }
  }
  if (body.bdays && Number.isFinite(body.bdays.zone)) await setKv(env, "bdays", JSON.stringify(body.bdays));
  const bday = await birthdays(env, true);
  if (bday.posted) result.posted.push(bday.posted);
  if (bday.error) result.errors.push(bday.error);
  Object.assign(result, await allSignups(env));
  return result;
}

// -----------------------------------------------------------------------------
// Birthdays (optional, needs BIRTHDAY_CHANNEL): one post on the day, from 9:00 realm time.
// The list comes from Guild Hall with every save: { zone, guild, list: [{ n, c, d = month * 100 + day }] }
// Looked at with every message from the PC poster, and on a Cron Trigger if there is one.
// -----------------------------------------------------------------------------
const BDAY_FROM = 9;
const BDAY_RETRY = 600;  // seconds to wait after Discord refused a post

// The channel's ID, from an ID or a name in the same server as CHANNEL_ID
async function birthdayChannel(env, want) {
  if (/^\d{15,}$/.test(want)) return want;
  const name = want.replace(/^#/, "").toLowerCase();
  const have = JSON.parse(await getKv(env, "bdayChannel") || "null");
  if (have && have.name === name && have.home === channel(env)) return have.id;
  const ask = async (path) => {
    const res = await discord(env, "GET", path);
    if (!res.ok) throw new Error(`Discord said ${res.status}: ${await res.text()}`);
    return res.json();
  };
  const home = await ask(`/channels/${channel(env)}`);
  const all = await ask(`/guilds/${home.guild_id}/channels`);
  const hit = all.find((c) => (c.type === 0 || c.type === 5) && c.name.toLowerCase() === name);
  if (!hit) throw new Error(`there is no channel named #${name}`);
  await setKv(env, "bdayChannel", JSON.stringify({ name, home: channel(env), id: hit.id }));
  return hit.id;
}

async function birthdays(env, now) {
  const want = String(env.BIRTHDAY_CHANNEL || "").trim();
  if (!want) return {};
  const claimed = [];
  try {
    const data = JSON.parse(await getKv(env, "bdays") || "null");
    if (!data) return {};
    const secs = Math.floor(Date.now() / 1000);
    const t = new Date((secs + data.zone) * 1000);  // read with getUTC...: realm time
    if (t.getUTCHours() < BDAY_FROM) return {};
    const y = t.getUTCFullYear();
    const leap = y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0);
    const day = (t.getUTCMonth() + 1) * 100 + t.getUTCDate();
    const list = (Array.isArray(data.list) ? data.list : []).filter((p) => p && p.n && (p.d === 229 && !leap ? 228 : p.d) === day);
    if (!list.length) return {};
    if (!now && secs - Number(await getKv(env, "bdayFail") || 0) < BDAY_RETRY) return {};
    // claim every name first, so two requests at once never post it twice
    const head = `bday:${y * 10000 + day}:`;
    for (const p of list) {
      const got = await env.DB.prepare("INSERT INTO kv (k, v) VALUES (?, '1') ON CONFLICT (k) DO NOTHING").bind(head + p.n.toLowerCase()).run();
      if (got.meta && got.meta.changes === 1) claimed.push(p);
    }
    if (!claimed.length) return {};
    try {
      const id = await birthdayChannel(env, want);
      const E = emojiSet(env);
      const who = claimed.map((p) => `${(p.c && E.cls[p.c]) || "🎉"} **${safe(p.n)}**`);
      const embed = {
        title: claimed.length === 1 ? "🎂 Happy birthday!" : "🎂 Happy birthdays!",
        description: cut(claimed.length === 1 ? `It's ${who[0]}'s birthday today.\nWish them a great day!`
          : `Today we celebrate:\n${who.join("\n")}\n\nWish them a great day!`, 4000),
        color: GOLD,
        footer: { text: (data.guild ? data.guild + " · " : "") + "Set yours in game: Guild Hall > Members > Birthdays" },
      };
      const res = await discord(env, "POST", `/channels/${id}/messages`, { embeds: [embed], allowed_mentions: { parse: [] } });
      if (!res.ok) {
        await env.DB.prepare("DELETE FROM kv WHERE k = 'bdayChannel'").run();  // the channel may have been made anew
        throw new Error(res.status === 403 ? `the bot may not post in ${want}. Give it View Channel, Send Messages and Embed Links there` : `Discord said ${res.status}: ${await res.text()}`);
      }
    } catch (e) {
      for (const p of claimed) await env.DB.prepare("DELETE FROM kv WHERE k = ?").bind(head + p.n.toLowerCase()).run();
      await setKv(env, "bdayFail", secs);
      throw e;
    }
    await env.DB.prepare("DELETE FROM kv WHERE k LIKE 'bday:%' AND k < ?").bind(head).run();
    return { posted: "Happy birthday: " + claimed.map((p) => p.n).join(", ") };
  } catch (e) {
    console.log("birthdays", e && e.message || e);
    return { error: "the birthday post: " + (e && e.message || e) };
  }
}

// Discord sign-ups of events that haven't ended, for Guild Hall
async function allSignups(env) {
  const since = Math.floor(Date.now() / 1000) - 2 * 86400;
  const r = await env.DB.prepare(
    "SELECT s.key, s.char, s.class, s.role, s.status, s.t, s.since FROM signups s JOIN events e ON e.key = s.key WHERE e.at > ? ORDER BY s.t"
  ).bind(since).all();
  const events = {};
  for (const s of r.results || []) {
    (events[s.key] = events[s.key] || []).push({ n: s.char, c: s.class, r: s.role, b: s.status, t: s.t, o: s.since || s.t });
  }
  return { events, teams: await seatRules(env, since) };
}

// For Guild Hall's Invite + groups: who is on which team, and the size of every raid.
// It gives out the seats itself (Seats() in RaidInvite.lua, the same rules as seat() here).
async function seatRules(env, since) {
  const teams = await getTeams(env, false);
  if (!teams) return null;
  const plans = {};
  const rows = (await env.DB.prepare("SELECT key, game FROM events WHERE at > ?").bind(since).all()).results || [];
  for (const row of rows) {
    const plan = planOf(JSON.parse(row.game || "{}"), teams);
    if (!plan) continue;
    const cut = JSON.parse(row.game).at - HOLD;
    plans[row.key] = Object.assign(plan, { cut, late: Math.floor(Date.now() / 1000) < cut ? {} : await getLate(env, row.key) });
  }
  return { chars: teams.chars, plans };
}

// -----------------------------------------------------------------------------
// Button clicks and the character pop-up
// -----------------------------------------------------------------------------
async function verify(req, env) {
  const sig = req.headers.get("X-Signature-Ed25519");
  const ts = req.headers.get("X-Signature-Timestamp");
  const body = await req.text();
  if (!sig || !ts || !env.DISCORD_PUBLIC_KEY) return null;
  const hex = (h) => new Uint8Array(h.match(/../g).map((b) => parseInt(b, 16)));
  let key;
  try {
    key = await crypto.subtle.importKey("raw", hex(String(env.DISCORD_PUBLIC_KEY).trim()), { name: "Ed25519" }, false, ["verify"]);
  } catch (e) {
    key = await crypto.subtle.importKey("raw", hex(String(env.DISCORD_PUBLIC_KEY).trim()), { name: "NODE-ED25519", namedCurve: "NODE-ED25519" }, false, ["verify"]);
  }
  const ok = await crypto.subtle.verify(key.algorithm, key, hex(sig), new TextEncoder().encode(ts + body));
  return ok ? JSON.parse(body) : null;
}

function ephemeral(content) { return json({ type: 4, data: { content, flags: 64 } }); }

function charModal(key, act, current) {
  return json({ type: 9, data: {
    custom_id: `ghm:${key}:${act}`,
    title: "Which character?",
    components: [{ type: 1, components: [{
      type: 4, custom_id: "char", style: 1, label: "Your character name (as in game)",
      min_length: 2, max_length: 40, required: true, placeholder: "Cys Valorguard", value: current || undefined,
    }] }],
  } });
}

async function followup(i, content) {
  await fetch(`${API}/webhooks/${i.application_id}/${i.token}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ content, flags: 64 }),
  });
}

async function apply(env, key, uid, user, act) {
  const now = Math.floor(Date.now() / 1000);
  let role = null, status;
  if (act === "D") act = "M";  // buttons on posts made before the Melee / Ranged split
  if (ROLE_NAME[act]) { role = act; status = "going"; }
  else if (act === "tentative") status = "tentative";
  else if (act === "out") status = "out";
  else if (act === "remove") status = "removed";
  else return null;
  await env.DB.prepare(
    `INSERT INTO signups (key, user, char, class, role, status, t, since) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT (key, user) DO UPDATE SET char = excluded.char, class = excluded.class,
       role = COALESCE(excluded.role, signups.role), status = excluded.status, t = excluded.t,
       since = CASE WHEN signups.status = 'going' AND excluded.status = 'going' THEN COALESCE(signups.since, signups.t) ELSE excluded.since END`
  ).bind(key, uid, user.char, user.class || null, role, status, now, now).run();
  if (status === "removed") return "You're off **{t}**.";
  const r = await env.DB.prepare("SELECT role FROM signups WHERE key = ? AND user = ?").bind(key, uid).first();
  const roleText = r && r.role ? ` (${ROLE_NAME[r.role]})` : "";
  return `**${safe(user.char)}** is ${STATUS_TEXT[status]}${roleText} for **{t}**.`;
}

// "You have a seat." / "You're number 2 on the waitlist: ..."; nothing without seats
function seatText(ev, signups, teams, char) {
  const L = seatsOf(ev, signups, teams);
  if (!L) return "";
  const n = char.toLowerCase();
  if (L.seated.some((x) => x.held && x.p.n.toLowerCase() === n)) {
    return `\nYour seat is held until <t:${L.cut}:f>. Pick your role before then to keep it.`;
  }
  const me = teams.chars[n];
  if (me && me.core && me.team === L.plan.team && merge(ev.gameObj, signups, ev.saved).some((p) => p.b === "tentative" && p.n.toLowerCase() === n)) {
    return "\nYou don't have a seat while you're tentative.";
  }
  if (L.seated.some((x) => x.p.n.toLowerCase() === n)) return "\nYou have a seat right now.";
  const at = L.wait.findIndex((x) => x.p.n.toLowerCase() === n);
  return at < 0 ? "" : `\nYou're number ${at + 1} on the waitlist: ${L.wait[at].why}. If a seat opens up for you, the post shows it.`;
}

async function interactions(req, env, ctx) {
  const i = await verify(req, env);
  if (!i) return new Response("bad signature", { status: 401 });
  if (i.type === 1) return json({ type: 1 });

  const uid = (i.member && i.member.user && i.member.user.id) || (i.user && i.user.id);
  const [prefix, key, act] = String((i.data && i.data.custom_id) || "").split(":");
  const ev = key ? await getEvent(env, key) : null;
  if (!ev) return ephemeral("This event isn't tracked anymore.");
  const g = ev.gameObj;
  const now = Math.floor(Date.now() / 1000);

  // button
  if (i.type === 3 && prefix === "gh") {
    const user = await env.DB.prepare("SELECT * FROM users WHERE user = ?").bind(uid).first();
    if (act === "char") return charModal(key, "none", user && user.char);
    if (!user) return charModal(key, act);
    if (g.cancelled) return ephemeral("This event was cancelled.");
    if (g.at < now - 3600) return ephemeral("This event already started.");
    if (!user.class) {
      const hit = findChar(await getRoster(env), user.char);
      if (hit && hit.c) {
        user.char = hit.n;
        user.class = hit.c;
        await env.DB.prepare("UPDATE users SET char = ?, class = ? WHERE user = ?").bind(hit.n, hit.c, uid).run();
      }
    }
    const before = merge(g, await getSignups(env, key), ev.saved);
    const text = await apply(env, key, uid, user, act);
    await markLate(env, ev, before);
    const list = await getSignups(env, key);
    const teams = await getTeams(env, false);
    ctx.waitUntil(followup(i, (text || "Done.").replace("{t}", () => safe(g.title)) + seatText(ev, list, teams, user.char) + "\nNot you? Use **Change character**."));
    return json({ type: 7, data: render(ev, list, env, teams) });
  }

  // character pop-up sent
  if (i.type === 5 && prefix === "ghm") {
    const typed = String(i.data.components[0].components[0].value || "").trim();
    const hit = findChar(await getRoster(env), typed);
    const user = { char: hit ? hit.n : typed.replace(/\s+/g, " "), class: hit ? hit.c : null };
    await env.DB.prepare("INSERT OR REPLACE INTO users (user, char, class) VALUES (?, ?, ?)").bind(uid, user.char, user.class).run();
    // carry the new character over to sign-ups that haven't happened yet
    await env.DB.prepare(
      "UPDATE signups SET char = ?, class = ? WHERE user = ? AND key IN (SELECT key FROM events WHERE at > ?)"
    ).bind(user.char, user.class, uid, now - 3600).run();
    let text = `Saved: you're **${safe(user.char)}**.`;
    if (!hit) text += " I couldn't find that name in the guild roster, so there's no class icon yet. If the spelling is right, it fills in by itself once the roster has you; if not, use **Change character**.";
    if (act !== "none" && !g.cancelled && g.at >= now - 3600) {
      const before = merge(g, await getSignups(env, key), ev.saved);
      const done = await apply(env, key, uid, user, act);
      await markLate(env, ev, before);
      if (done) text += "\n" + done.replace("{t}", () => safe(g.title));
    }
    const list = await getSignups(env, key);
    const teams = await getTeams(env, false);
    if (act !== "none") text += seatText(ev, list, teams, user.char);
    ctx.waitUntil(followup(i, text));
    return json({ type: 7, data: render(ev, list, env, teams) });
  }
  return ephemeral("Unknown button.");
}

function channel(env) { return String(env.CHANNEL_ID || "").replace(/\D/g, ""); }

function json(obj, status, extra) {
  return new Response(JSON.stringify(obj), { status: status || 200, headers: Object.assign({ "Content-Type": "application/json; charset=utf-8" }, extra) });
}

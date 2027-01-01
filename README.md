# Cys's Guild Hall

A guild crafting directory for World of Warcraft Forever, by **Cyserin (Cys)**.

> Not the same addon as **Guildhall** by Ryggsekken (YippYapp, `/gh`, ships LibForever-1.0). Cys's Guild Hall installs as the `CysGuildHall` folder, opens with `/guildhall`, and needs no libraries.

Works for any guild. Every member who runs it shares the recipes they know, so anyone can search an item and see who in the guild can make it.

## Features
- **Home page**: search items, players and professions in one box, browse by profession, see what is waiting on you (craft requests, raid prep you owe) and the next raid with its role counts.
- **My Crafts**: your own characters in one place. Craft cooldowns (Mooncloth, transmutes, Salt Shaker) with the time left, a checklist of what you can make yourself and what is missing, and materials counted on every character plus the guild bank (`/guildhall mycrafts`).
- **Search any item or recipe** to see who can craft it, online first, with their skill level. Alts share a line with their main: each player picks their main and alts in Options (characters on the same account join by themselves), else a note that says alt and names the main.
- **Reagents with have / need**: counts from your bags and bank, with a Make -/+ for several crafts.
- **Level filter**: sort crafts by the level needed to use or equip them, or show only what fits your level.
- **Craft from the window** when you know the recipe and carry the reagents (it opens your profession window first).
- **Shopping list** for missing reagents: opens beside the auction house, click a line to search for it (`/guildhall shop`).
- **Guild bank recipes**: opening the guild bank tells you which recipes in it nobody in the guild has learned (optionally in guild chat).
- **Filter by profession, item type and specialization**. Crafters show their specialization (Armorsmith, Gnomish, Tribal...), and items only one specialization can make say so.
- **Craft requests**: ask the guild to make something and pick how you want it (mail it to me, or meet to trade); a crafter claims it, opens the recipe or crafts it right from the request, and it is marked done by itself when the item is traded or mailed. Finished items go into the trade window by themselves (switch in Options). If you like, Guild Hall says in guild chat when you claim or finish one (Options, off by default).
- **Materials pop-up**: when a crafter claims your request you see each reagent as needed, (what you have) and what the crafter has, plus what is still short between you two (`/guildhall mats` reopens it).
- **Recipes nobody has** (Crafting > Show): professions nobody in the guild has, and recipes nobody knows yet, for every profession anyone in the guild has (full recipe lists are shared, so you don't need the profession yourself). Each shows where to learn it: trainers and vendors visited (Waylaid supply quartermasters included) are marked automatically, boss / quest drops come from the Forever Dungeon Journal addon when you have it, and opening a recipe asks the guild for what a guildmate has read.
- **Raid prep** (Raids > Show): officers set guild targets (an item, how many the guild needs and when), listed under the day they're due with that day's raid. Each target lists the item and the materials from its recipe, with how much of each is still open and who is on it; crafters claim how many they will make, gatherers claim an amount of a material, and everyone keeps their delivered count up to date, so the guild sees the progress.
- **Raids tab**: a month calendar with the guild's events on their days (last month, this month and next), straight from the game's calendar. Sign up, go tentative or remove yourself; pick your role (Tank / Healer / Melee / Ranged / Flex) and see who is coming in a column per role, plus a class count. Officers click a day or New event to add events (sign-up or announcement) that everyone sees in the game's calendar; for a raid they pick which one, the raid team and how many tanks, healers, melee and ranged it needs. The creator can edit or delete them. Raid Prep targets due that day show on the event, and a pop-up reminds you 15 minutes before an event you signed up for. Officers can **Post to Discord**: see the `DiscordPoster` folder.
- **Invite + groups** (Raids > Show, officers and raid leaders): one invite list of everyone who signed up in Guild Hall, the game's calendar or Discord, with who is here, offline or on another character. Invite them all with one button, let it suggest groups (tanks and healers spread, melee and ranged together), change them by clicking or dragging, and sort the raid. With the Discord bot connected to a raid audit page, it ticks who has a seat (core raiders first) and shows the waitlist. The Raids page then shows seats, held seats and the waitlist to everyone in the guild who has 1.9.5 or newer.
- **New events in guild chat**: one line when an event lands on the guild calendar, also when it was added in the game's own calendar (off by default). Guildmates with Guild Hall get a pop-up.
- **Main's name in guild chat**: "Bobalt (Bob)" next to an alt's name.
- **Members tab**: every member with alts folded under their main, with their level and where they are or when they were last on. Pick one for their rank, notes and professions, plus a line per alt that opens to its professions and skill. Officers get promotion rules and an inactive list under Officer tools.
- **Summons, portals and food** (Need a ride? on Home): ask the guild's Warlocks for a summon and its Mages for a portal or food and water. Whoever said they help gets a pop-up with I'll do it and an Invite button. Can also say it in guild chat (off by default).
- **Birthdays** (Members > Show): set yours, day and month only, and see whose is next. They show on the Raids calendar. Guild chat can say happy birthday on the day (off by default), and the Discord bot can post it in a channel you choose. Officers can fill in members who don't run Guild Hall.
- **Promote or remove a list** (Members > Show > Officer tools): rules like Initiate to Member from level 25, or away for 30+ days on every character. Check the list, then press the button or Ctrl+Shift+K, about seven names per press. Players can be marked always keep.
- **History** (Members > Show, officers): who joined, left or was removed, promotions, level-ups and note changes with dates, also from while you were offline. Join dates, a note for officers and a do not invite list, shared between officers who run Guild Hall. Copies the data of Guild Roster Manager, and exports the member list for a spreadsheet.
- **Options**: tooltip names, chat notes, materials pop-up, guild news pop-ups, minimap button, how long done requests stay listed, and your characters' professions (dropped ones are removed by themselves at login).
- **Mail it**: at a mailbox, the Send Mail tab shows your claimed requests whose requester asked for mail. One click fills in their name and a subject and attaches the crafted items; you press Send, and the request is marked done when it goes out.
- **Version check**: a quiet chat note when a guildmate runs a newer Guild Hall, and who runs which version in Options (`/guildhall versions`).
- **Guild news pop-ups**: a small note when a guildmate adds a profession, learns new recipes or adds their birthday (click it to browse that profession).
- **No Bind on Pickup items**: recipes that make BoP items are left out, since a guildmate can't hand them over.
- **Guild crafters on item tooltips** (`/guildhall tooltip` to turn off).
- **Quiet sync**: hidden guild addon messages, throttled, paused in combat. Only shares professions, skill levels, recipe IDs, specializations, each profession's full recipe list, where recipes are learned, a crafter's reagent counts for requests they claimed, raid prep targets and claims, your birthday (day and month) if you set it, summons, portals or food you ask for or help with, and your craft cooldown timers if you turn that on.

## Works with other addons
Guild Hall runs on its own: none of these are required.
- **Forever Dungeon Journal**: adds which boss or quest a recipe comes from, under Recipes nobody has. Without it you still see the trainers and vendors that you or a guildmate visited.
- **Auctionator** or **TradeSkillMaster**: auction prices on the shopping list, per item and in total. Without one the list works the same, just without prices.
- **Guild Roster Manager**: History can copy its data once (join dates, notes, bans, former members). After that you don't need it anymore.
- **Cys's UI** or **Cys's Guild Recruiter**: their recruiter skips players on your do not invite list. Guild Hall also takes over the border color you picked in Cys's UI.

## Getting started
On your first login a welcome window walks you through setup:
1. Click **Initialize**: loads the guild roster and says hello to guildmates already running the addon, so their crafting data starts coming in.
2. Open each of your crafting professions once. A checklist ticks them off as they are read and shared.
3. Once every profession is read, the addon syncs with the guild and you're all set.

Each of your characters gets the welcome once. `/guildhall welcome` shows it again.

Everyone in the guild needs the addon for their recipes to show up. Data travels as hidden guild addon messages, so a guildmate's recipes arrive when you are both online (anyone who already has them passes them on too).

## Use
- `/guildhall` opens the window; `/guildhall <item>` searches. Minimap button: left click Crafting, right click Requests.
- `/guildhall gaps`, `/guildhall requests`, `/guildhall prep`, `/guildhall calendar`, `/guildhall invite`, `/guildhall roster`, `/guildhall birthdays`, `/guildhall rides`, `/guildhall options` open those tabs.
- `/guildhall news` (or What's new in Options) shows what changed; it also opens once by itself after an update. Full history: [CHANGELOG.md](CHANGELOG.md).
- `/guildhall versions` lists who runs which version; `/guildhall check` shows what the addon knows; `/guildhall sync` asks the guild for newer data.

## Coming later
Guild bank / bank-alt stock with have / need / missing (once the guild bank is open on Forever).

## Feedback
Found a bug or have an idea? Open an issue on GitHub.

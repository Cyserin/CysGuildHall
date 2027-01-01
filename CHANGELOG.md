# Changelog

All notable changes to Cys's Guild Hall, by Cyserin (Cys). Newest first.

## 1.12.0
- **Raid teams and seats in the New event form.** For a raid, pick:
  - **Raid**: Barrow Deeps (10), Hyjal Summit (20) or Onyxia's Lair (40) fills in the title and the seats.
  - **Team** 1 to 4: goes at the end of the title, and has its own color on the calendar and on Discord.
  - **Seats**: how many tanks, healers, melee and ranged. Guild Hall remembers your numbers per raid size.
- The Raids page shows how many of each you have, like Melee 3/8. The seats are also one line in the event's description, so guildmates without Guild Hall see them too.
- **Melee and ranged have their own seats** (with the Discord bot and a raid audit page). Seats nobody fits stay open for them until 24 hours before the raid, then any damage in line takes them. Core raiders are still seated first, and a tentative core raider's seat is still held until 24 hours before.
- Discord post: the team's name and color, and how many of each role are wanted. A raid with Hyjal, Barrow or Onyxia in the title gets that raid's size when nothing else says it.
- Fixed: pressing Edit before an event had loaded opened the form without its description.
- For the Discord bot: paste the new `worker.js` into Cloudflare and restart the Discord poster.

## 1.11.0
- **Summons, portals and food from guildmates** (Need a ride? on Home, Members > Show, or `/guildhall rides`): ask the guild's Warlocks for a summon, or its Mages for a portal or food and water. Free, between guildmates.
  - Warlocks and Mages tick what they help with. Only they get the pop-up, with an I'll do it button and then Invite. Never in a fight, a dungeon or a raid.
  - The one who asked sees who is on it. An ask nobody takes runs out after 15 minutes.
  - The page also shows which guild Warlocks and Mages are online and where they are. Click one to whisper.
  - Ask in guild chat too (off by default): one line for guildmates who don't run Guild Hall.
- Guildmates need 1.11.0 to see an ask in Guild Hall.
- New files: exit and restart World of Warcraft after updating, a /reload is not enough.

## 1.10.3
- Fixed a Lua error from the guild history when a system message came in during a dungeon or raid fight.

## 1.10.2
- **Craft requests are marked done by themselves when you trade.** Hand over the crafted item for a request you claimed, and it's done as soon as the trade goes through. Mailing it with Mail it already did this.
  - Only part of the order? Guild Hall keeps count and the request stays open until the rest is traded.
  - It also works for an enchant you put on their item in the trade window, and when one of you trades on an alt.
  - The Done button is still there for everything else.
- **Finished items go into the trade window by themselves.** Open a trade with someone whose request you claimed: what they asked for goes in from your bags, and so does what you craft while the window is open. Never more than they asked for, and you still press Trade yourself.
  - Take an item out again and it stays out. Off switch in Options: Put finished requests in the trade window.

## 1.10.1
- **Pop-up when a guildmate adds their birthday**, with the date. Click it for the Birthdays page. Ones added while you were offline come together in one pop-up. The Guild news pop-ups switch in Options turns it off.

## 1.10.0
- **Birthdays** (Members > Show > Birthdays, or `/guildhall birthdays`): set yours, day and month only, and see whose is next. It counts for all your characters, and you can remove it at any time.
  - Officers can fill in members who don't run Guild Hall. What a player sets or removes themselves always wins.
- **Birthdays on the Raids calendar**: the name shows on the day, last month to next month. Click it for the member card.
- **Guild chat says happy birthday** (off by default, tick it on the Birthdays page): one line on the day, from 9:00 realm time. If several people have it on, only one says it.
- **Happy birthday on Discord** (optional, with the Discord sign-up bot): one post on the day in a channel you choose. Paste the new `DiscordPoster/worker.js` into Cloudflare and add the variable `BIRTHDAY_CHANNEL`; see the README in `DiscordPoster`.
- On the day everyone with 1.10.0 also gets a pop-up and a line on the Home page, and the member card shows the date.
- New files: exit and restart World of Warcraft after updating, a /reload is not enough.

## 1.9.8
- **Open recipe button** on Crafting and on Requests, for every recipe your character knows: it opens your profession window right on that recipe.
- **Craft a request from Guild Hall**: when you've claimed it, the profession window is open and the materials are in your bags, that button turns into Craft. For an enchant on someone else's item, open the trade first, press Craft, then click the item in the trade window.
- **Requests show if the person asking has the materials.** Crafters see how many of each one they have in bags and bank, and what they still need, before claiming it. It updates while they play.
  - If the materials are somewhere else, like on an alt, they can press "I have the materials" on their open request. It then shows as full.
  - Both sides need 1.9.8 for this.
- A finished request no longer says that you're missing its materials.

## 1.9.7
- **Craft requests in guild chat**: one line when you claim a request and one when it's done, with what was asked for and by whom, like "Claimed: 2x Flask of the Titans for Bob Smith." Off until you turn it on in Options, and it only speaks for your own requests and claims.
- **Shopping list** closes together with the Guild Hall window. At the auction house it stays open.

## 1.9.6
- **Members page, tidier card.** Every profession has a skill bar that turns gold at 300, main professions come before Cooking, First Aid and Fishing, and alts are sorted by level.
  - Hover the seal beside a name to see which version of Guild Hall they run. That line is gone from the card, so more alts fit without scrolling.
  - Long zone names have more room in the list.
- **Crafters page**: the card has the same skill bars, with profession and class icons, and it scrolls instead of leaving out the last professions.
- **Shopping list**: it opens beside the Guild Hall window and no longer ends up behind it. You can still drag it away.

## 1.9.5
- **The Raids page shows the seats of your raid teams**, like the Discord post does (optional, with the Discord sign-up bot connected to a raid audit page).
  - Core raiders have a star, a tentative one's held seat shows in their role, and everyone without a seat is on a Waitlist line with their place.
  - The top says how many seats are taken. Under your own answer you see if you have a seat, until when it's held, or your place on the waitlist.
- **Everyone in the guild sees it, not just the PC with the Discord poster.** An officer's Guild Hall passes on the raid teams and the Discord sign-ups, so guildmates on 1.9.5 also see who signed up on Discord. Invite + groups uses them too.

## 1.9.4
- **Raid seats: a tentative core raider's seat is held until 24 hours before the raid** (optional, with the Discord sign-up bot connected to a raid audit page). The Discord post shows them in their role with a star and "held", and says until when.
  - If they haven't signed up by then, the seat goes to the next in line. A tentative core raider who signs up after that waits in line and doesn't push anyone out.
  - Invite + groups gives out the seats by the same rules and marks a held seat.
  - For this, paste the new `DiscordPoster/worker.js` into Cloudflare and restart the Discord poster on your PC. Without raid teams nothing changes.

## 1.9.3
- **Invite + groups knows the seats of your raid teams** (optional, with the Discord sign-up bot connected to a raid audit page). It ticks everyone who has a seat, by the same rules as the Discord post: core raiders first, then the tanks and healers still needed, then damage.
  - Core raiders have a star, everyone without a seat shows their place on the waitlist, and the line beside Invite says how many seats are taken and what is still open.
  - Take the tick off someone who isn't coming and the next in line gets the seat. Tick someone on the waitlist to invite them anyway.
  - The Who to tick dropdown can fill open seats with tentative and standby, or tick everyone going like before.
  - For this, paste the new `DiscordPoster/worker.js` into Cloudflare and restart the Discord poster on your PC. It works on the PC that runs the poster. Without raid teams nothing changes.

## 1.9.2
- **Discord sign-up bot: seats for raid teams** (optional). Connected to a raid audit page (`TEAMS_URL`), the post gives out the seats of a raid: core raiders of the team first, then the tanks and healers still needed, then damage. Everyone else is on a waitlist, and the post says what is still open.
  - The bot tells you after a click whether you have a seat or where you are on the waitlist. Changing your role keeps your place in line.
  - Put "team 2" or "25 man" in the event's title for another team or size. Without core raiders the post looks as before.
  - The raid planner on the audit page can read the sign-ups from the bot.
  - Paste the new `DiscordPoster/worker.js` into Cloudflare and deploy it: updating the addon doesn't update the bot.

## 1.9.1
- **Shopping list prices** now also come from Auctionator or TradeSkillMaster, whichever you have. The line at the bottom says where they are from.

## 1.9.0
- **New My Crafts tab** for your own characters. Guild Hall reads each one when you play it (professions, cooldowns, materials in bags and bank), so log in on each alt once.
  - **Cooldowns**: Mooncloth, transmutes and the Salt Shaker for every character, ready ones first, with the time left on the rest.
  - **Can I make it?**: a checklist of crafts to cover yourself (Mooncloth, Arcanite, Refined Deeprock Salt, flasks, potions, Mongoose, bandages). It shows which of your characters makes each one. If none does, it says how close your best one is, where the recipe comes from, and how many guildmates can help. Search any craft to add it, or take one off the list.
  - **Materials**: pick a craft and see what every character and the guild bank hold. **Add to shopping list** adds only what is still short after counting all of them.
  - **My characters**: professions, skill and cooldowns of each one. Hide the ones you don't play.
- Home: cooldowns that are ready show under **For you**.
- **Tell the guild when my cooldowns are ready** (a switch on My Crafts, off until you turn it on): the Crafting page then shows guildmates whether your Mooncloth or transmute is ready. Only the timers are shared.
- `/guildhall mycrafts` opens the new tab.
- **New Invite + groups page** for officers and raid leaders (Raids > Show, or the button on an event). `/guildhall invite` opens it too.
  - **One invite list** with everyone who signed up in Guild Hall, in the game's calendar or on Discord. Pick whether tentative and standby count, and click a name to leave someone out. It shows who is here, offline, in another group, declined, or online on another character.
  - **Invite** sends the invites and turns the group into a raid when it needs to. Anyone who doesn't answer can be invited again with one click.
  - **Suggest groups** spreads tanks and healers, and puts melee and ranged together. Change it by clicking or dragging names. **Sort the raid** then moves everyone to their group, out of combat.
  - Names typed in on Discord that nobody in the guild has are marked, never guessed. If someone gave a different answer on Discord than in the calendar, a **!** shows on their name.
- **Tell the guild about new events**: one line in guild chat when an event lands on the guild calendar, whether you add it in Guild Hall or in the game's own calendar. With the switch on, officers also announce events from people without Guild Hall. Only one of you says it. Off until you turn it on, in the New event form or on Options.
- Guildmates who run Guild Hall get a pop-up for a new event; click it to open the event.
- **New History page for officers** (Members > Show > History, or `/guildhall history`).
  - Who joined, left, was removed or came back, promotions, level-ups (every one, every 10, only 60 or none) and note changes, with the date and who did it when the game tells. It compares the roster with your last visit, so it also finds what happened while you were offline, and says so at login.
  - **One card per person**: join date (you can correct it), ranks with their dates, a note for officers, and **Do not invite** with a reason. The member card on the Members page shows the join date and since when they have their rank.
  - **Shared between officers** who run Guild Hall, over the officer channel: join dates you set, notes and the do not invite list. The log is your own.
  - A warning when someone on the do not invite list joins. Cys's Guild Recruiter doesn't whisper them.
  - **Copy its data** takes over what Guild Roster Manager saved: join dates, ranks, custom notes, bans, former members, alts and its log. Turn it on once, copy, then you can remove it. Copying twice changes nothing.
  - **Export member list** as text for a spreadsheet.
- **Promote or remove a whole list at once** (Members > Show > Officer tools, `/guildhall promote`, `/guildhall kick`).
  - **Promote all** takes everyone your rules say should move up, for example Initiate to Member from level 25. **Remove all** takes everyone away for the days you set, on their main and every alt.
  - You see the list first and can click names to skip them. Then press the gold button or **Ctrl+Shift+K**. The game wants a real press, and one press fits about seven names; the gold rows show who goes next. The key only works while the window is open.
  - The game promotes one rank at a time, so a rule that skips a rank (Initiate, Alt, Member) sends one promotion for every rank on the way. Keep the two ranks next to each other in Guild Settings for a single one. Rules follow a rank when you move it.
  - Everyone is checked again at each press, so someone who just came back online is left alone. A name says Removed or Promoted once the guild roster shows it, or Didn't work when nothing changed.
  - Right-click a name on the Remove list to **always keep** that player, for example someone on a break.
  - Alts always count with their main for this, also with alt grouping off on the Members page. Ranks at or above your own are never listed.
- **Main's name in guild chat**: an alt's name shows who it belongs to, like "Bobalt (Bob)". Only you see it; there's a switch on Options.
- Discord poster: it now saves the time of the last check, so Invite + groups can say how old the Discord sign-ups are. Close and start it again after updating.
- New files: exit and restart the game after updating, a /reload is not enough.

## 1.8.0
- **New Bank page**, laid out like Crafting:
  - Items sit under a header per type (Consumable, Recipe, Trade Goods...) with their count. Click a header to open or close it; it stays that way. A dropdown switches to By tab, A-Z or Most first.
  - The right side opens on the **summary**: gold, every tab with how full it is and who read it last, and what changed recently. Click a tab there to list only that tab.
  - Pick an item to see which tabs it's in, who can craft it, and **Request this craft**. **Bank summary** takes you back.
  - Recipes someone in the guild could still learn say **Learnable**, or **Unlearned** when nobody has the profession.
  - The bank log scrolls, so you can read all of it.
  - Refresh only shows while you're at the guild bank.
- **New Members page**:
  - The list is just the name, level, and where they are or when they were last on.
  - The card on the right has their rank, notes and professions. **Alts are one line each** with their profession icons; click one to see its skills. It scrolls, so a player with a lot of alts no longer runs off the bottom.
  - Pick who to list: Everyone, Online now or Run Guild Hall.
  - Officer tools moved to the dropdown at the top of the page.
- **New Raid prep page** (Raids > Show):
  - Targets sit under the day they're due, with that day's raid beside it. Overdue is on top, Finished folds away at the bottom. Search finds materials too, and a dropdown shows only what **still needs help** or only **your parts**.
  - The right side shows the progress, then **what it takes**: the item and every material, each with how much is still open. Click one to see who's on it. Long lists scroll.
  - **Your part** is always at the bottom: type how many you'll make or gather and click **Claim**. It says what you have, what the guild bank has and who to send it to. After that it's one button, **All handed in**, or **Drop claim** if you can't do it after all.
  - Officers: **New target** and **Edit** open a form on the right. It shows the item it found before you add it, and the due dates show your guild's raids beside their day.
- Raids and Home: if you're signed up **on another of your characters, or on the Discord post**, it now says so ("Signed up as Cys") and the calendar shows the raid in green, whichever character you're on. The 15-minute reminder works for those too.
- Fixed: Cancel on your own craft request was the big gold button. It's an ordinary button now.
- Fixed: searching the bank didn't find items under a closed header.

## 1.7.1
- Raids: names in **Who is coming** are no longer cut off. The columns show first names ("Cys V." when two people share one); hover a name for the full name.
- Fixed: a gap between a long event title and its time on the calendar.

## 1.7.0
- **New Crafting page**: pick a profession and its items are right there under folding categories (Plate Chest, Two-Handed Axes...), with the first one already open on the right. Click a category to open or close it, and the line at the top of the list to go back. Profession and Type are dropdowns at the top too. **Up to my level** in the search box leaves only what you can use, best first, in every category. Rows are bigger, with one fact each: how many people can make it, and a green dot when one of them is online.
- **Specializations**: Guild Hall now knows who is an Armorsmith, Weaponsmith, Axesmith, Hammersmith, Swordsmith, Gnomish or Goblin engineer, or Dragonscale, Elemental or Tribal leatherworker.
  - It shows in blue next to the crafter's name on Crafting and Members, and in crafter tooltips.
  - Items only one specialization can make say so ("Armorsmith only").
  - With Blacksmithing, Engineering or Leatherworking picked, a **specialization dropdown** shows just those items. Under Crafters it shows just those people.
  - Each player's addon reads their own, so a guildmate shows up once they run 1.7.0 and log in.
- **New Raids page**: a real **month calendar** with your guild's events on their days, and the picked one on the right.
  - The bar beside an event is green when you're in, yellow for tentative, tan when you haven't signed up. Past raids stay on the calendar, dimmed, so you can look back at who came. The dropdown on top shows last month, this month or next month.
  - **Who is coming** is now a column per role: Tanks, Healers, Melee and Ranged. Flex, No role picked, Tentative and Not coming each get a line below. Hover a name for level and status.
  - **Sign up** is the gold button, with your role right beside it.
  - Officers: the form is out of the way until you click **New event** or a day on the calendar. While it's open, click any day to pick it.
- The item page: **Who can make it** has a Whisper button for everyone online and "3 d ago" for the rest, and **Request this craft** is always in the same spot.
- Recipes nobody has: opens on a profession's missing recipes, with the same dropdowns. The profession dropdown shows how many each one is missing.
- Typing in the search box still searches the whole guild. Your dropdowns come back when you clear it.
- Long dropdown lists scroll with the mouse wheel.
- Fixed: crafter counts on Crafting counted every alt, so they didn't match the Home page. Both count people now.

## 1.6.0
- **Five tabs instead of nine**: Home, Crafting, Raids, Bank and Members, with Options behind the gear icon. Crafting has a **Show** dropdown (Items we can make, Crafters, Requests, Recipes nobody has) and so does Raids (Calendar, Raid prep). Each page has one line saying what to do there.
- New **Home** page, where the window now opens:
  - One **search box** for items, players and professions. Results show as you type; Enter opens the first one.
  - **Browse by profession**: a tile per crafting profession with its number of crafters. Click one to see its crafts. Cooking, First Aid, Fishing and gathering sit on a line below.
  - **For you**: craft requests waiting on you and raid prep you claimed but haven't handed in, each with Open.
  - **Next raid**: date, time, how many of each role are going, and Sign up.
- **New look**: cooler dark panels with thin quiet lines, white names, and gold only for headings and the main button.
- Calendar: the New event form has **Your role** and **Post to Discord**. Both are remembered, so a new raid gets your role and is marked for Discord when you add it (it goes out at your next /reload or logout, as before).
- New **Flex** role for players who fill whatever the raid needs, like a Paladin who heals or DPSes. Pick it in game or with the Flex button on the Discord post, where it has its own section. The Discord side needs the new `DiscordPoster/worker.js` pasted into Cloudflare.
- Calendar: **Post to Discord shows where it stands**. After you mark an event the button stays on "Reload to send" until you do, and a note beside it says Not sent yet, Sent (with the time) or On Discord.
- Fixed: an event marked for Discord right after it was made could be left out of the next send.
- Calendar: events you made or signed up for use the role you picked last time, so you don't have to pick it again.
- The minimap button opens Home; right-click still opens Requests.
- New chat commands: `/guildhall home`, `crafting`, `crafters` and `raids`. The old ones still work.
- Fixed: typed text ran under the magnifier in the Crafting search box.
- Needs a full game restart once (new file `HomePanel.lua`).

## 1.5.1
- Fixed: the **Discord post** could show an event a few minutes late (7:02 PM for a 7:00 PM raid). It now shows the exact time set in the calendar.
- Fixed: **class icons** on the Discord post. Someone who signed up before the bot had them in the guild roster kept a "?" for good; their class now fills in by itself the next time the roster is sent or they click a button.

## 1.5.0
- New **Post to Discord** button on the Calendar tab (officers, upcoming events, next to Edit / Delete). It marks the event for Discord; click it again within 5 seconds to /reload and send it right away. Shift-click stops updating that event.
- Marked events are posted to your Discord by the new **Guild Hall sign-up bot** (`DiscordPoster` folder on GitHub, not in the CurseForge download): a Cloudflare Worker (free) plus a small script on your PC. The post is Raid-Helper style: event, leader, date and countdown, a class count ("2 Warriors, 3 Paladins"), Tanks / Healers / Melee / Ranged columns with numbered sign-ups and class icons, a "No role picked" list, and Tentative / Standby / Not coming lists.
- **Sign up from Discord**: the post has Tank, Healer, Melee, Ranged, Tentative, Can't come, Remove me and Change character buttons, and works even when your PC is off. The first click asks for your character name (class comes from the guild roster) and remembers it.
- Discord and in-game sign-ups are merged into one post; the newer answer wins for someone in both.
- Discord sign-ups show in Guild Hall's "Who is coming" list (status "Discord", "Discord: tentative", "Discord: can't come"), with their role. They're fetched by the PC script into `DiscordSignups.lua` and show after your next /reload or login.
- The post updates when WoW saves (/reload, logout, exit). Every 5 minutes Guild Hall quietly re-reads the marked events (only while no calendar is open and out of combat), so the post is current even if nobody opened the Calendar tab.
- Deleting a marked event from Guild Hall turns its Discord post into "Cancelled" and turns off its buttons.
- The saved data now also carries the guild roster (name and class) for the bot.
- Calendar roles: **DPS is split into Melee and Ranged** (Pick role dropdown, the role count strip and the Discord post). A DPS pick from before, or from guildmates on an older version, counts as Melee.
- Needs a full game restart once (new file `DiscordSignups.lua`).

## 1.4.1
- Fixed: a new character (or any character with a different last name) saw no crafters the first time. Guild data was saved per last name, because WoW Forever puts the last name where a realm would be. It's now saved once per guild and shared by all your characters; the separate copies from before are merged into one at the next login.
- Fixed: when the guild name loaded late after login, the crafter list could stay empty until something else changed. It now fills in as soon as the guild is known.

## 1.4.0
- New **Crafters** tab (next to Crafting): every profession in the guild with its crafters and their skill ("245 / 300"), highest first. Maxed skill shows green. Alts fold under their main like on the Crafting tab ("+2 alts").
- **Profession** dropdown next to the search box: All professions or just one. The search box finds a crafter or a profession by name.
- Pick a crafter to see all their characters' professions with skill and how many recipes each knows, whether they're online, and a **Whisper** button. Click a profession there to browse it on the Crafting tab.
- Crafters tab: click a profession header to fold or unfold it (remembered); shift-click folds or unfolds them all, or use the **Expand all** / **Collapse all** buttons under the list. Headers sit on a gold band, and each crafter has a thin skill bar under the line.
- The guild name moved from the title bar (the tabs covered it) to under the list.

## 1.3.3
- Bank tab: **Type** dropdown (All types, Trade Goods, Recipe, Consumable...) next to the Tab dropdown; the Sort dropdown adds **Type**.
- Bank list: the third column shows the tab only when several tabs are in view (All tabs and more than one tab); otherwise it shows the item's type (Cloth, Leather, Food & Drink...). Item icons get a quality-colored edge (green and up).
- Bank summary: each tab shows its slots used ("5/98 slots", orange at 80% full, red at 95%), and a new **Recent changes** list shows what went in or out ("+12 Undermine Clam Chowder · Tab 1 · 2 h ago"), up to 8 lines, newest first. Changes are collected from the next read on.
- Shared tabs now carry the slots used (added at the end of message K; older versions ignore it).
- Bank <-> crafting: list lines get a small tag. Recipe items show **Known** (someone in the guild knows it), **Learnable** (a member with that profession hasn't learned it) or **Unlearned** (nobody has that profession); items used by recipes the guild knows (or recipes on the shared lists nobody has learned yet) show **Reagent**.
- Bank item detail: recipe items show what they teach, who already knows it, and who could learn it (with their skill). Reagents show "Used in N guild recipes" and, separately, the recipes nobody has learned yet that use them.
- Bank item detail: **Request a craft** button for anything a guildmate can make. It opens the item on the Crafting tab, where you pick the amount and delivery.
- Bank tab: Sort dropdown adds **Type groups**: the list folds under one header per item type (Trade Goods, Recipe, Consumable...) with its item count and total. Click a header to fold or unfold it; folded groups are remembered.
- Bank tab: **Bank log**. With no item picked, a dropdown on the right switches between Summary and the game's own guild bank log: deposits, withdrawals, moves and gold (repairs, loot share, tab purchases), newest first, with who and when. Follows the Tab dropdown (gold shows under All tabs). Read when someone opens the guild bank, for the tabs they can see.
- Bank log is **shared** with the guild like the stock (new message J, hello "*L=1"; older versions ignore it). Each tab's log keeps its own read, newest wins; a read that changed nothing isn't re-sent.
- Bank summary: **Recent changes** shows the net change per item and tab, so something taken out and put back (-1 then +1) drops out.
- Bank tab: **Export** button (bottom of the summary, with no item picked) opens a copy box with the stock in view (follows the Tab, Type and search), formatted for Discord. Layout dropdown: By tab / One list (totals). Shows the character count and warns past Discord's 2000 per message.
- Fixed: the officer "Alt of" row on the Roster never showed on WoW Forever (the game moved its officer-note check); the Guild Master always counts as an officer.
- Officer alt links now name the officer who set them, and other members drop a link unless that player's guild rank can edit officer notes (older versions' links, which carry no name, are still taken).

## 1.3.2
- Bank tab: **Refresh** button next to the Sort dropdown. While you're at the guild bank it reads every tab again and shares it; away from the bank it's greyed out.

## 1.3.1
- Fixed: the guild bank was never read on WoW Forever, so the Bank tab stayed empty and nothing was shared. Guild Hall now detects the guild bank the way Forever's client opens it, and loads every tab you can see (not just the one on screen) before reading.
- `/guildhall bank` while standing at the guild bank re-reads it right away.

## 1.3.0
- **Guild bank stock**: new **Bank** tab (between Gaps and Raid Prep). Every item in the guild bank with its count and tab, the bank's gold, a Tab dropdown (All tabs or one), a Sort dropdown (Name / Count / Tab) and search. The detail side shows the gold and every tab (who read it and when); pick an item to see it per tab, how many you have, and the guild's crafters. Shift-click links the item.
- Shared automatically: opening the guild bank reads the tabs you can see and sends them to the guild (new message K, hello "*=1"; older versions ignore it). Each tab keeps its own read, so a member who sees fewer tabs never wipes the others.
- Crafting reagents show the guild bank count (**GB N**) beside yours; the status line adds "The guild bank has enough of N."
- Item tooltips: "Guild bank: N" line (follows the tooltip switch); adds "(N days ago)" once the read is a day old.
- How old the data is: a line under the Bank list ("Bank data updated 20 min ago by Name", plus the oldest tab when tabs differ by an hour or more, and "open the guild bank to refresh" after a day). Ages turn orange after a day and red after a week, also on the tab summary and the item detail ("as of ...").
- `/guildhall bank`.
- **Update pop-up**: when a guildmate runs a newer version, a box shows "your version > new version" with how to update (CurseForge app, then restart WoW). Also checked at login from versions seen before; once per session, waits until combat ends.

## 1.2.0
- **Visual overhaul**: darker, crisper windows with a soft drop shadow, a black outer edge and a fine gold inner edge; title bars carry the Guild Hall seal and a gold hairline that fades at both ends.
- **Tabs** are text tabs with a gold underline on the active one (Options sits apart after a divider). The Requests count shows in gold next to the name.
- **Clean font** (Arial Narrow) by default for sharper small text; titles keep Friz Quadrata. Options > Text font switches back to Classic (applies after /reload).
- Selected rows get a gold bar on the left; list rows have faint stripes; section headings have a gold tick; search boxes have a magnifier.
- Buttons have a soft sheen, gold hover edge and a pressed nudge; close buttons are a thin X that turns red on hover.
- Dropdown arrows point down; menus get the window look with a gold marker on the current pick.
- Checkboxes show a gold check mark with a gold edge on hover; scroll bars are slimmer.
- Empty detail panels show a faint Guild Hall seal.
- Pop-ups (guild news toasts with a gold edge stripe, materials, shopping list, welcome, What's new) share the new look.
- **Bigger window**: wider (800 px) and shown at 110% by default. Drag the grip in the bottom-right corner to size it (80-150%), or pick Options > Window size. The top-left corner stays put while resizing.
- Roster: wider member list, so long names fit.
- Roster: column headers (Name, Lvl, Rank, Professions, Status); click Name, Lvl, Rank or Status to sort (the Sort dropdown follows). Online members show their zone instead of "Online"; the row tooltip says who is on and where. The detail side uses gold-tick **Professions** and **Alts** headings, one alt per line.
- Crafting detail: Reagents sit right under the last crafter line (or the "where to learn it" text), so there is no empty gap when few people can make it.
- Can make it: online crafters first; hover the dot for online / last seen with the zone; hovering a row highlights it and shows Whisper, click to whisper (the online character of that player).
- Crafting lists: "1/4 online" instead of "1 on / 4"; the recipe tooltip adds "N crafters in the guild, M online now".
- Requests: **Show** dropdown next to the search box (All / Open / Claimed / Mine; Mine = asked for or claimed by any of your characters). The Reagents heading says who brings the mats (the requester, or the crafter when their shared counts cover everything); the list tooltip spells it out.
- The faint Guild Hall seal behind detail panels is softer.
- Roster detail: **Whisper** button (top right) when the player is online; it whispers the character they're on.
- **Officers: alt links** for members who don't run the addon. The Roster detail of such a member shows "Alt of [name] Set / Clear" to officers; the link is shared with everyone running Cys's Guild Hall (same A message). A player's own main & alts always win over an officer link.
- Roster: the Professions column header reads "Profs" (it was cut off); the gold tick on detail headings lines up with the text.
- Fixed: the hint on the right of Crafting, Requests and Gaps was drawn behind the detail panel and never showed.

## 1.1.1
- **Main & alts in the welcome**: setup is now 3 steps. After Initialize, pick your main and add your alts by name (or click Next if you have none). Asked once per account and guild, so your other characters skip it.

## 1.1.0
- **New recipe pop-ups name the recipes**: "Jarvik Ironfang learned a new Engineering recipe: Goblin Sapper Charge." Up to three names, then "and N more"; with a single recipe, hover shows the item it makes.
- **Level dropdown** on the Crafting tab (next to the search box): A-Z, By level (level needed to use or equip, shown on each line, lowest first) or Up to my level (only what you can use now, highest first). Works on search results and item types.
- **Craft from the Guild Hall**: when this character knows the recipe and the reagents are in your bags, the bottom button says Open (profession) and then Craft Nx (the Make amount, capped at what your bags make).
- **Shopping list**: the Shopping list button next to Reagents adds the reagents you are missing for the Make amount. The list opens beside the auction house (Options switch); click a line to search for it, right-click removes it. Lines tick off as the items reach your bags or bank. Prices from Cys's Auction House when installed. `/guildhall shop`.
- **Officer tools** (Roster tab > View dropdown, or `/guildhall officer`): **Auto-promote** rules (up to 5: Level N+ in rank A moves to rank B) list who is due, A-Z by name. **Inactive members**: every character of players whose main and alts have all been offline 7-90+ days (dropdown), with a Skip "rank and up" dropdown and notes on hover. Find opens Blizzard's guild window (offline shown) with a chat line saying who to click and what to set: the game blocks addons from promoting or removing. Login chat line with the counts (checkbox). Find greys out when your rank can't promote or remove. Saved per guild.
- **Guild bank recipes**: opening the guild bank checks the tabs you can see for recipes nobody in the guild has learned: one chat line and a pop-up for new ones (again after a week), and the Gaps detail of that recipe says "In the guild bank". Options switch to post them in guild chat (off by default).
- **Your main & alts** page (button on the Options tab, or `/guildhall alts`): pick your main, see every character with level and where it came from, add an alt by name or remove one. Every character on your account that runs the addon joins by itself; type a name to add one that doesn't. Shared with the guild (new message A; older versions ignore it), so everyone's lists group your characters without relying on guild ranks.
- **Better alt detection**: a note that says "alt" and names a member (e.g. "Bob's alt") now counts in any rank, not just the alt rank. Someone marked as a main is never made an alt by a note, and alt-of-an-alt goes up to the real main.
- **Versions list** (Options): one line per player under the main's name (alts fold in), yours on top.
- **Craft requests your alts can make**: the chat line and pop-up say which of your characters can make it ("your alt Bob Smith can make it - log over to craft", or "you can make it on this alt / on your main"); the request detail says the same.
- Options: your characters' professions list scrolls (mouse wheel or bar).
- **Requests at login**: craft requests placed while you were offline arrive a few seconds after login, together, instead of trickling in one by one. Several at once give one chat line and one pop-up. (New message B packs several requests in one; older versions still get them one by one.)
- **Can make it** is a scroll list (mouse wheel or the thin bar) showing every crafter; the heading shows the count.
- **Roster tab**: the seal legend counts how many players run Cys's Guild Hall (one per main; alts named in the alt rank's notes don't count on their own, even with alt grouping off).
- Fixed: the Options versions list ran past the bottom border (it scrolls now).
- Fixed: recipe loot pop-up text overflowed the box.

## 1.0.1
- **Recipe loot pop-ups** say what was found: the recipe in its quality color, a second line with the profession and what it makes, and the full item tooltip on hover.

## 1.0.0
- **Roster tab**: every member (alts folded under their main) with class, level, rank, professions and last online; Cys's Guild Hall users carry its seal. Detail shows notes, alts, every character's professions with skill and recipe count, and addon version. Search by name, rank or profession; online only; sort by last online, name, level or rank. `/guildhall roster`.
- **Calendar**: Edit and Delete for the event's creator or a moderator (Delete needs a second click).
- **Calendar**: Raid Prep targets due on the event's day show on the event (click to open Raid Prep).
- **Calendar**: a pop-up 15 minutes before events you signed up for or said maybe to (Options switch).
- **Calendar**: hover a role or class count above Who is coming to see who is going in it.
- The **Cys's Guild Hall seal** on the minimap button and in the addon list.

## 0.4.0
- **Calendar tab**: the guild's events for the next 30 days, read from the game's calendar. Pick one to sign up, go tentative or remove yourself (or accept / tentative / decline an invite), and see who is coming grouped by answer with class colors.
- Officers can **add events** from the tab: title, sign-up event or announcement, type, day, start time (realm time), description. They are real guild calendar events, so guildmates without the addon see them in the game's calendar.
- **Roles**: pick Tank / Healer / DPS on an event. Who is coming shows class + role icons per person, and a makeup line counts roles and classes of everyone going. Your last pick is used when you sign up. Shared with guildmates who run the addon (new messages E / F; older versions ignore them).
- `/guildhall calendar` opens it.

## 0.3.19
- **Tidier Can make it**: when a guildmate's main can make the item, the line shows only the main (with the main's own skill). An alt's name shows only when just that alt can make it ("alt of Main Name"). Hover still lists every character.
- Item tooltips drop the "+1 alt" tag the same way.

## 0.3.18
- **Raid Prep due dates**: officers can set an optional due date when adding a target or on an existing one. Targets due soonest sort first; the list shows "due Nov 24", yellow the day before, red once overdue.
- Officers can **change the hand-in and due date** of an existing target (dropdowns on the Parts row): the officer who set it, the guild bank, themselves or a named raider.
- **Raid target** button on the Crafting tab item detail (officers): opens Raid Prep with that item in the New target box.
- **Mail your raid prep**: the Send Mail panel also lists your claimed target items that go to a person, and gathered materials when a single crafter is on that target. Mail it fills in the name, subject and items; after you press Send, your Handed in goes up by what you mailed.
- Due dates sync with a new message that older versions ignore: they still see the targets, just without the date.

## 0.3.17
- **Alts under their main**: in Can make it, a guildmate's alt shares one line with their main ("Main Name + Alt Name"), with the best skill of the two and online if either is. Hover the line for every character, its skill and online state. An alt whose main can't make the item shows "alt of Main Name".
- Alts come from the guild roster: a member with an Alt rank (any rank named Alt / Alts, or one rank picked on the Options tab) whose public or officer note names another member. Options switch "Group alts under their main".
- Item tooltips list crafters with their alts folded in ("+1 alt").
- **Raid Prep**: a Claim button takes whatever is still open on the picked part in one click. Each claim has Claim / Made / Handed in: crafting a target item raises Made by itself (up to your claim); the target is complete when enough is handed in. Officers pick the hand-in when adding a target (themselves, the guild bank or a named raider).
- The Options tab lists up to 5 other Guild Hall versions (was 6) to make room.

## 0.3.16
- **Raid Prep tab** (`/guildhall prep`): officers set guild targets, an item and how many the guild needs (shift-click an item or type its name), change the count or remove a target. Only officer ranks can set targets.
- **Parts**: each target lists the item itself plus the materials from its recipe, with how many the whole target takes.
- **Claims**: crafters claim how many they will make, gatherers claim an amount of a material; everyone keeps their own Delivered number up to date (or presses All in). Progress bar with made / claimed / needed.
- **Who is on it**: each part lists who claimed how much and what they delivered; gatherers see which crafters to send materials to.
- Pop-up + chat note when an officer sets a new target, a pop-up when a target is done; item tooltips show raid prep progress on target items and their materials.
- A long guild name in the window title no longer runs under the tabs.

## 0.3.15
- **Not learned in the guild**: recipe items (Pattern, Plans, Recipe, Formula, Schematic...) show this line on their tooltip when nobody in the guild has learned that recipe yet.
- **Looted recipe pop-up**: loot a recipe nobody in the guild knows and every guildmate with the Guild Hall gets a pop-up; click it to open the Gaps tab. Options switch "Tell the guild when you loot a recipe nobody knows".
- **Request pop-up**: a new craft request pops up for the guildmates who can make it (only them); click it to open the Requests tab.
- **Gaps source filter**: a dropdown at the end of the search box on the Gaps tab shows only recipes learned from a Trainer, Vendor, Drop, Quest or Other. Profession counts follow the filter.
- **Change delivery**: on your own active request, a delivery dropdown switches between mail and trade. The crafter gets a chat note.
- New requests pick mail or trade from a dropdown (was a click-to-switch button).

## 0.3.14
- Guild news pop-ups: smaller text that wraps onto a second line, so the whole note shows instead of being cut off.

## 0.3.13
- **Gaps tab covers the whole guild**: each profession's full recipe list is shared with guildmates, so you see recipes nobody knows for every profession anyone in the guild has, not only your own characters' professions.
- **Where to learn it, from the guild**: opening a recipe nobody knows asks guildmates, and one who has read it sends the game's source text and the trainers / vendors they visited.
- **What's New window**: opens once after an update with everything that changed since the version you last saw (out of combat, never on a fresh install). Reopen with `/guildhall news` or What's new on the Options tab.
- Changelog added (this file).

## 0.3.12
- **Version check**: each copy shares its version with the guild; a chat note when a guildmate runs a newer Guild Hall.
- Options: Guild Hall versions list (who runs what); `/guildhall versions`.
- **Mail it**: at a mailbox, the Send Mail tab lists your claimed requests that asked for mail. One click fills in the name and subject and attaches the items; the request is marked done once you send it.

## 0.3.11
- **Materials pop-up** when a crafter claims your request: each reagent as needed (yours), what the crafter has, and what is still short; Mats ready button. Crafters share bags + bank counts for requests they claimed. Reopen with "Crafter's counts" or `/guildhall mats`.
- Requests: choose Mail it to me or Meet to trade (remembered); shown to the crafter.
- **Guild news pop-ups** when a guildmate adds a profession or learns new recipes; click to browse it, drag to move, Options switch.
- Recipes that make Bind on Pickup items are hidden everywhere (search, lists, tooltips, Gaps).

## 0.3.10
- Guildmates' real first and last names: each member's last name now comes from the guild roster (by character ID, or the only member with that first name). Names saved wrong are repaired when the roster loads; names show as "First Last".

## 0.3.9
- **Welcome window** on first login per character: Initialize loads the guild roster and asks guildmates for their crafting data, then a checklist ticks off each crafting profession as it is read and shared. `/guildhall welcome` shows it again.

## 0.3.8
- **Where to learn recipes**: visiting a profession trainer marks the recipes it teaches (trainer, place, skill needed); visiting a vendor marks the recipe items it sells (Waylaid supply quartermasters included).
- Boss drops, trash drops and dungeon quest rewards from the Forever Dungeon Journal addon when it is loaded.
- Gaps list shows Trainer / Vendor / Drop / Quest per recipe.

## 0.3.7
- **Gaps tab**: professions nobody in the guild has, and recipes nobody knows yet, sorted into item types.
- **Options tab**: tooltip names, chat notes, minimap button, how long done requests stay listed, sync now, your characters' professions with a Remove button.
- Dropped professions are removed from the guild list by themselves at login.
- Item names keep their quality color while item data reloads.

## 0.3.6
- Fixed: opening the window for the first time in combat caused a blocked-action error.

## 0.3.5
- Fixed: guild roster names ("Name Realm" with a space) now match, so online dots and cleanup work for everyone.

## 0.3.4
- Fixed: guildmates' crafts were removed a few minutes after syncing. Players now share their character ID and cleanup only removes members it can check.

## 0.3.3
- Minimap left-click opens or closes Crafting, right-click Requests. Escape closes the window.

## 0.3.2
- Fixed: the minimap icon was squashed by a round crop.

## 0.3.0
- Minimap button (drag to move, works on square minimaps, count of requests waiting on you). Button on the profession window that opens the Guild Hall on that profession. New addon list icon.

## 0.2.1
- Professions list on the start page; a profession shows its item types, a type shows its items. Typing searches the whole guild from anywhere.

## 0.2.0
- Browse by item type. **Craft requests**: request an item, crafters claim it, mark mats ready, done or cancel; Requests tab, synced with the guild. Shift-click an item into the search box.

## 0.1.1
- First release: search any item to see who in the guild can craft it, with reagents and have / need counts.

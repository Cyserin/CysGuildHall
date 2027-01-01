--------------------------------------------------------------------------------
-- Cys's Guild Hall - What's New
-- After an update, a window lists what changed in every version newer than the
-- one you last saw (once, out of combat). New installs skip it. Reopen it with
-- /guildhall news or the What's new button on the Options tab.
-- Older history lives in CHANGELOG.md. Keep entries plain strings, newest first.
--------------------------------------------------------------------------------
local GH = CysGuildHall
local S = GH.Style
local WN = {}
GH.WhatsNew = WN

WN.ENTRIES = {
    { version = "1.12.0",
        added = {
            "New event for a raid: pick Barrow Deeps, Hyjal Summit or Onyxia's Lair, and the title and the number of seats fill in by themselves.",
            "Raid teams: pick Team 1 to 4 for a raid. The team goes at the end of the title, and the calendar and the raid itself show it in the team's color.",
            "Seats: pick how many tanks, healers, melee and ranged a raid needs. The Raids page shows how many of each you have, like Melee 3/8.",
            "With the Discord bot and a raid audit page: melee and ranged seats are kept for melee and ranged until 24 hours before the raid, then any damage in line can take them. Core raiders are still seated first, and a tentative one's seat is still held until that same moment.",
        },
        fixed = {
            "Pressing Edit before an event had loaded opened the form without its description. Now it loads the event first.",
        },
    },
    { version = "1.11.0",
        added = {
            "Summons, portals and food (Members, then Show, or Need a ride? on Home): ask the guild's Warlocks for a summon and its Mages for a portal or food and water.",
            "Warlocks and Mages: tick what you help with on that page. When a guildmate asks you get a pop-up with I'll do it, and then an Invite button. Never in a fight, a dungeon or a raid.",
            "The page shows which guild Warlocks and Mages are online, where they are, and who said they help. Click one to whisper.",
            "Ask in guild chat too (a tick on the page, off until you turn it on): one line for guildmates who don't run Guild Hall.",
        },
    },
    { version = "1.10.3",
        fixed = {
            "No more Lua error from the guild history when a system message comes in during a dungeon or raid fight.",
        },
    },
    { version = "1.10.2",
        added = {
            "Craft requests you claimed are marked done by themselves when you trade the item, or put the enchant on their item in the trade window. If you hand over only part of it, the request stays open until the rest is traded.",
            "Trading with someone whose request you claimed: the finished items go into the trade window by themselves, also the ones you craft while it is open. You still press Trade. Off switch in Options.",
        },
    },
    { version = "1.10.1",
        added = {
            "A pop-up when a guildmate adds their birthday (part of the Guild news pop-ups in Options). Click it for the Birthdays page.",
        },
    },
    { version = "1.10.0",
        added = {
            "Birthdays (Members, then Show): set yours, day and month only, and see whose is next. Officers can fill in members who don't run Guild Hall.",
            "Birthdays show on the Raids calendar, on the Home page and on the member card, with a pop-up on the day.",
            "Tell guild chat about birthdays (on the Birthdays page, off until you turn it on): one happy birthday line on the day.",
            "The Discord sign-up bot can post birthdays in a channel you choose (see the README in the DiscordPoster folder).",
        },
    },
    { version = "1.9.8",
        added = {
            "Open recipe, a button on Crafting and Requests for recipes you know: it opens your profession window on that recipe. On a request you claimed it turns into Craft once the materials are in your bags.",
            "Requests show how many of the materials the person asking has, and what they still need. If yours are on an alt, press I have the materials on your open request.",
        },
    },
    { version = "1.9.7",
        added = {
            "Tell guild chat when I claim or finish a craft request (Options, off until you turn it on): one line with what was asked for and by whom.",
        },
        fixed = {
            "The shopping list closes together with the Guild Hall window. At the auction house it stays open.",
        },
    },
    { version = "1.9.6",
        improved = {
            "Members page: professions have a skill bar that turns gold at 300, main professions come first, and alts are sorted by level. Hover the seal beside a name for their Guild Hall version.",
            "Crafters page: the same skill bars and icons, and the card scrolls to show every profession of every alt.",
            "The shopping list opens beside the Guild Hall window, no longer behind it.",
        },
    },
    { version = "1.9.5",
        improved = {
            "Raids page: with raid teams set up, it shows who has a seat. Core raiders have a star, held seats are marked, and the rest are on a Waitlist line. Under your own answer you see if you have a seat or your place on the waitlist.",
            "Sign-ups from Discord and the seats now show for everyone in the guild who has this version, not only on the PC with the Discord poster.",
        },
    },
    { version = "1.9.4",
        improved = {
            "Raid teams: when a core raider says tentative, their seat is held until 24 hours before the raid. After that it goes to the next in line. The Discord post and Invite + groups both show held seats.",
        },
    },
    { version = "1.9.3",
        improved = {
            "Invite + groups: with raid teams set up, everyone with a seat is ticked, core raiders first (they have a star). The rest show their place on the waitlist. Untick someone who isn't coming and the next in line gets the seat.",
        },
    },
    { version = "1.9.2",
        improved = {
            "Discord sign-up bot: with raid teams set up, the post gives core raiders their seat first, then the tanks and healers still needed, then damage. Everyone else is on a waitlist.",
        },
    },
    { version = "1.9.1",
        improved = {
            "The shopping list shows auction prices if you have Auctionator or TradeSkillMaster, per item and for the whole list.",
        },
    },
    { version = "1.9.0",
        added = {
            "My Crafts, a new tab for your own characters. Play each one once and Guild Hall remembers its professions, cooldowns and materials.",
            "Cooldowns: Mooncloth, transmutes and the Salt Shaker on every character, with the time left. Ready ones also show on Home under For you.",
            "Can I make it? A checklist of crafts to cover yourself: Mooncloth, Arcanite, flasks, potions and more. It says who of yours can make each one, or how close your best character is. Search any craft to add it, or take one off.",
            "Pick a craft to see its materials on every character and in the guild bank. Add to shopping list only adds what you're short on after counting all of them.",
            "Tell the guild when my cooldowns are ready (off until you turn it on, on My Crafts): guildmates see on the Crafting page whose Mooncloth or transmute is ready.",
            "Invite + groups, for officers and raid leaders (Raids, Show, or the button on an event): one list of everyone who signed up in Guild Hall, the game's calendar or Discord. Invite them all with one button and see who is still missing.",
            "Suggest groups spreads the tanks and healers and keeps melee and ranged together. Click or drag names to change it, then Sort the raid moves everyone.",
            "Tell the guild about new events: one line in guild chat when an event is added, here or in the game's calendar. Off until you turn it on, in the New event form or on Options. Guildmates with Guild Hall also get a pop-up.",
            "History, for officers (Members, Show, History): who joined, left or was removed, promotions, level-ups and note changes, with dates and who did it. It also finds what happened while you were offline and tells you at login.",
            "Join dates, a note for officers and a do not invite list with the reason. Officers who run Guild Hall share them, and you get a warning when someone on the list joins. The member card shows the join date and how long they've had their rank.",
            "Coming from Guild Roster Manager? Copy its data on the History page takes over its join dates, ranks, notes, bans, former members, alts and log. Export member list gives you everyone as text for a spreadsheet.",
            "Promote or remove a whole list (Members, Show, Officer tools): Promote all lists everyone your rules say should move up, like Initiates at level 25. Remove all lists everyone who has been away too long on every character. Tick who goes, then press the button or Ctrl+Shift+K, about seven names per press.",
            "Right-click a name on the Remove list to always keep that player. Anyone who came back online is left alone, and a name only says Removed or Promoted once the guild roster shows it.",
            "Guild chat shows the main's name next to an alt's name, like Bobalt (Bob). There's a switch on Options.",
        },
    },
    { version = "1.8.0",
        improved = {
            "New Bank page: items sit under headers by type that you can open and close, and the right side opens on a summary of the gold, how full each tab is, and what changed recently.",
            "New Members page: a simple list of names, and a card with each player's rank, notes and professions. Alts are one line each; click one to see its professions.",
            "New Raid prep page: targets sit under the day they're due, every material shows how much is still open, and your own part is always at the bottom with one button to claim it or hand it in.",
            "Raid prep for officers: New target and Edit open a form that shows the item it found, and the due dates show your raids beside their day.",
            "Signed up on another character or on the Discord post? Raids and Home now say so (Signed up as ...), and the raid shows green on the calendar.",
            "Members: list Everyone, Online now or Run Guild Hall. Officer tools are in the dropdown at the top of the page.",
            "The bank log scrolls, so you can read all of it.",
        },
        fixed = {
            "Members: a player with a lot of alts no longer runs off the bottom of the card.",
            "Bank: searching now finds items under a closed header.",
            "Cancel on your own craft request is an ordinary button now, not the big gold one.",
        },
    },
    { version = "1.7.1",
        fixed = {
            "Raids: names in Who is coming are no longer cut off. Columns show first names; hover one for the full name.",
            "Raids: no more gap between a long event title and its time on the calendar.",
        },
    },
    { version = "1.7.0",
        added = {
            "Specializations: see who is an Armorsmith, Weaponsmith, Gnomish engineer, Dragonscale leatherworker and so on, in blue next to their name. Items only one of them can make say so.",
            "With Blacksmithing, Engineering or Leatherworking picked, a specialization dropdown shows just those items, or just those crafters. Guildmates show up once they run 1.7.0.",
        },
        improved = {
            "New Raids page: a month calendar with the guild's events on their days. Click one to sign up and see who is coming, in columns for Tanks, Healers, Melee and Ranged.",
            "Officers: click New event, or any day on the calendar, to plan a raid. The form stays out of the way until then.",
            "New Crafting page: pick a profession and its items sit under folding categories (Plate Chest, Two-Handed Axes...). Up to my level leaves only what you can use.",
            "Who can make it has a Whisper button for everyone online, and Request this craft is always in the same spot.",
            "Recipes nobody has uses the same dropdowns and shows how many recipes each profession is missing.",
            "Long dropdown lists scroll with the mouse wheel.",
        },
        fixed = {
            "Crafter counts on Crafting counted every alt. They now count people, like the Home page.",
        },
    },
    { version = "1.6.0",
        added = {
            "Home page: one search box for items, players and professions, a tile for each profession, what is waiting on you, and the next raid with its role counts.",
            "Calendar: the New event form has Your role and Post to Discord. Both are remembered, so you set them once and just click Add.",
        },
        improved = {
            "New Flex role for players who fill whatever the raid needs. Pick it in game or on the Discord post.",
            "Five tabs instead of nine: Home, Crafting, Raids, Bank and Members. Crafters, Requests and Gaps are in the Show dropdown on Crafting; Raid Prep is in the one on Raids. Options is the gear icon.",
            "A cleaner look: darker panels, white names, and gold only for headings and the main button.",
            "Post to Discord shows where it stands: Not sent yet, Sent (with the time) or On Discord. The button stays on Reload to send until you do.",
            "Events you made or signed up for use the role you picked last time.",
        },
        fixed = {
            "An event marked for Discord right after it was made could be left out of the next send.",
            "Typed text no longer runs under the magnifier in the Crafting search box.",
        },
    },
    { version = "1.5.1",
        fixed = {
            "Discord post: events show the exact time set in the calendar (a 7:00 PM raid could show as 7:02 PM).",
            "Discord post: a guildmate who showed a ? instead of a class icon now gets their class filled in automatically.",
        },
    },
    { version = "1.5.0",
        added = {
            "Calendar: officers get a Post to Discord button on upcoming events. It posts the event to your Discord like a Raid-Helper sign-up, with everyone's class and role, and keeps it up to date each time you /reload or log out. Needs the Guild Hall sign-up bot from GitHub.",
            "Guildmates can sign up right from that Discord post (Tank, Healer, Melee, Ranged, Tentative, Can't come). Those sign-ups show in Who is coming after your next /reload or login.",
        },
    },
    { version = "1.4.1",
        fixed = {
            "A new character (or one with a different last name) now sees the guild's crafters right away. Guild data used to be saved per last name; it's now one copy per guild for all your characters, and older copies are merged at login.",
            "The crafter list no longer stays empty when the guild name loads a little late after login.",
        },
    },
    { version = "1.3.3",
        added = {
            "Bank tab: a Type dropdown (Trade Goods, Recipe, Consumable...) to filter the list, and Type in the Sort dropdown.",
            "Bank summary: Recent changes shows what went in or out of the guild bank (\"+12 Undermine Clam Chowder\"), newest first. It fills in from the next time the bank is read.",
            "Bank tab: recipe items are tagged Known, Learnable or Unlearned, and crafting reagents are tagged Reagent. Pick a recipe item to see who knows it and who in the guild could learn it.",
            "Bank tab: pick a reagent to see which guild recipes use it (and which recipes nobody has learned yet), or pick something a guildmate can make and click Request a craft.",
            "Bank tab: Sort > Type groups folds the list under one header per item type. Click a header to fold or unfold it.",
            "Bank tab: the Bank log. Switch the right side from Summary to Bank log to see who put in or took out what (items and gold), newest first. It's shared with the guild whenever someone opens the guild bank.",
            "Bank tab: an Export button under the summary opens a copy box with the bank stock, ready to paste into Discord (by tab or as one list).",
        },
        improved = {
            "Bank summary: Recent changes shows the net change, so an item taken out and put back no longer shows twice.",
            "Officer alt links are only accepted from members whose rank can edit officer notes.",
            "Bank list: with one tab in view, the last column shows the item's type (Cloth, Leather...) instead of the tab name on every line. Item icons have a quality-colored edge.",
            "Bank summary: each tab shows how many of its slots are used, orange when nearly full and red when full.",
        },
    },
    { version = "1.3.2",
        added = {
            "Bank tab: a Refresh button next to Sort. Click it while you're at the guild bank to read every tab again and share it with the guild.",
        },
    },
    { version = "1.3.1",
        fixed = {
            "Guild bank: opening the guild bank now reads it on WoW Forever (it was never picked up before, so the Bank tab stayed empty). Every tab you can see is loaded and shared, not just the one on screen.",
            "/guildhall bank while you're at the guild bank re-reads it right away.",
        },
    },
    { version = "1.3.0",
        added = {
            "Guild bank stock: a new Bank tab lists everything in the guild bank, with counts, the tab each item is in, and the bank's gold. Tab and Sort dropdowns, plus search. Pick an item to see it per tab and who in the guild can craft it.",
            "Whenever someone running Guild Hall opens the guild bank, the tabs they can see are shared with the whole guild, so you never have to visit the bank to check. Tabs they can't see keep the last read.",
            "Reagents on the Crafting tab show the guild bank count (GB) next to yours, and the status line says when the bank has enough of what you are missing.",
            "Update reminder: when a guildmate runs a newer Guild Hall, a box pops up showing your version > the new one and how to update.",
            "You can always see how fresh it is: a line under the Bank list says when the bank was last read and by whom. Ages turn orange after a day and red after a week.",
            "Item tooltips show \"Guild bank: N\" when the bank holds some (with how many days old once it's a day or more). /guildhall bank opens the tab.",
        },
    },
    { version = "1.2.0",
        improved = {
            "A fresh look: darker, crisper windows with a soft shadow, a fine gold edge and the Guild Hall seal in every title bar.",
            "Tabs are now clean text tabs with a gold underline on the one you are on.",
            "Sharper text: the new Clean font reads better at small sizes. Prefer the old look? Options > Text font > Classic, then /reload.",
            "Picked rows get a gold marker on the left, lists have faint stripes, and search boxes have a magnifier.",
            "Dropdown arrows point down, checkboxes show a real check mark, and scroll bars are slimmer.",
            "Pop-ups (guild news, materials, shopping list, welcome, What's new) share the same look.",
            "A bigger window: wider, and a little larger by default. Drag the grip in the bottom-right corner to size it, or pick Options > Window size (80% to 150%).",
            "The Roster has room for longer names.",
            "Roster: column headers (Name, Lvl, Rank, Status): click one to sort, the Sort dropdown follows. Online members show the zone they are in. The detail side has gold Professions and Alts headings.",
            "Crafting: Reagents move up under the last crafter, so there is no empty gap when few people can make it.",
            "Can make it: online crafters first. Hover the dot for online / last seen (and the zone); click a crafter to whisper them.",
            "Crafting lists read \"1/4 online\", and hovering a recipe adds how many crafters the guild has and how many are on now.",
            "Requests: a Show dropdown next to the search box (All, Open, Claimed, Mine). The request shows who brings the mats (\"Reagents from ...\"), and hovering one in the list says it too.",
            "The faint seal behind the detail panels is a little softer.",
            "Roster: a Whisper button on the member detail when they're online (it finds the character they're on).",
            "Officers can now group members who don't run Cys's Guild Hall under their main: pick the member on the Roster tab and use Alt of ... Set. Everyone with the addon sees it. A player's own main & alts setting always wins.",
        },
        fixed = {
            "The hint on the right side of Crafting, Requests and Gaps (what to pick) was hidden behind the panel. It shows now, under the seal.",
            "The Professions column header on the Roster was cut off.",
        },
    },
    { version = "1.1.1",
        improved = {
            "Setup now asks for your main and alts right after Initialize. Pick your main, add alts by name, or click Next if you have none. You only see it once per account.",
        },
    },
    { version = "1.1.0",
        added = {
            "Your main & alts page (button on the Options tab, or /guildhall alts): pick which character is your main, add an alt by name or remove one. Characters on your account that run Cys's Guild Hall join by themselves. Your guildmates see your alts grouped under your main, no guild rank or note needed.",
            "Craft requests: if one of your other characters can make it, the chat line and pop-up say which one (for example: your alt Bob Smith can make it - log over to craft). On the right character it says whether you're on your main or an alt.",
            "Crafting tab: a Level dropdown next to the search box. By level sorts by the level needed to use or equip it (shown on each line); Up to my level shows only what you can use now, highest first.",
            "Craft it from the Guild Hall: when you know the recipe and your bags hold the reagents, the bottom button opens your profession window, then crafts the Make amount.",
            "Shopping list: the Shopping list button next to Reagents adds what you are missing. It opens next to the auction house; click a line to search for it. Lines tick off as you buy. /guildhall shop opens it any time; with Cys's Auction House it also shows prices.",
            "Officer tools (Roster tab, View dropdown, or /guildhall officer): auto-promote rules (for example Level 25+ in Initiate goes to Member) list who is due. Inactive members lists everyone whose main and alts have all been offline for the days you pick, with notes on hover. Find opens the guild window and tells you who to click (the game only lets its own guild window promote or remove). Skip your officer ranks with the dropdown. A chat line at login says how many are due or inactive.",
            "Guild bank: when you open it, recipes in it that nobody in the guild has learned get a chat line and a pop-up, and their Gaps detail says In the guild bank. An Options switch (off by default) also posts them in guild chat.",
        },
        improved = {
            "Alts are found better: a note that says alt and names a member (like Bob's alt) counts in any rank now, not just the alt rank.",
            "Options: the Guild Hall versions list shows one line per player under their main's name; alts no longer get their own line.",
            "Craft requests placed while you were offline show up a few seconds after you log in, all together, instead of trickling in one by one. Several at once give one chat line and one pop-up instead of one each.",
            "Can make it is a scroll list: every crafter, not just the first five. Scroll with the mouse wheel or the thin bar on the right; the heading shows how many there are.",
            "Roster tab: the seal legend counts how many players run Cys's Guild Hall (one per player: alts are not counted on their own).",
        },
        fixed = {
            "Options: the Guild Hall versions list stays inside the window (it scrolls now).",
            "Recipe loot pop-ups no longer spill text past the bottom of the box.",
        },
    },
    { version = "1.0.1",
        improved = {
            "Recipe loot pop-ups now say what was found: the recipe in its quality color, plus a line with the profession and what it makes (for example Tailoring - makes Red Linen Robe). Hover the pop-up to see the full item tooltip.",
        },
    },
    { version = "1.0.0",
        added = {
            "Roster tab: every member with alts folded under their main, level, rank, professions and when they were last on. Members who run Cys's Guild Hall carry its seal. Pick one to see their notes, alts and every character's professions and skill. Search by name, rank or profession, or show online only.",
            "Calendar: the event's creator (or a moderator) can Edit or Delete it right from the tab. Edit fills in the form on the left; Delete asks for a second click.",
            "Calendar: Raid Prep targets due on the event's day show on the event. Click the line to open Raid Prep.",
            "Calendar: a pop-up 15 minutes before an event you signed up for (or said maybe to). Click it to open the event. Turn it off on the Options tab.",
            "Calendar: hover a role or class count above Who is coming to see exactly who is going in it.",
        },
        improved = {
            "New look: the Cys's Guild Hall seal on the minimap button and in the addon list.",
        },
    },
    { version = "0.4.0",
        added = {
            "Calendar tab: the guild's events for the next 30 days, straight from the game's calendar. Pick one to sign up, say tentative or remove yourself (or accept / decline an invite) and see who is coming, grouped by answer with class colors.",
            "Officers can add events from the Calendar tab: title, sign-up event or announcement, type, day, start time (realm time) and a description. They land in the game's calendar, so guildmates without the addon see them too.",
            "Roles: pick Tank, Healer or DPS on an event (top right). Who is coming shows each person's class and role icons, and the top line counts the roles and classes of everyone going. Your last pick fills in by itself when you sign up. Roles are shared with guildmates who run Cys's Guild Hall.",
            "Open it with /guildhall calendar.",
        },
    },
    { version = "0.3.19",
        improved = {
            "Can make it is tidier: when a guildmate's main can make the item, the line shows only the main with the main's own skill. Alt names show only when just an alt can make it (alt of Main Name). Hover a line to see every character.",
            "Item tooltips follow the same rule: no more +1 alt after a main's name.",
        },
    },
    { version = "0.3.18",
        added = {
            "Raid Prep due dates: officers can give a target a due date (optional). Targets due soonest sort first, the list shows due Nov 24, and it turns yellow the day before and red once overdue.",
            "Officers can change the hand-in and the due date of an existing target from the dropdowns above its parts: the officer who set it, the guild bank, you, or a raider by name.",
            "Raid target button: officers see it on an item in the Crafting tab. It opens Raid Prep with that item ready in the New target box.",
            "Mail your raid prep: at a mailbox, the Send Mail panel also lists your claimed target items that go to a person, and gathered materials when one crafter is on that target. Mail it fills in the name, subject and items; once you press Send, your Handed in goes up by what you mailed.",
        },
    },
    { version = "0.3.17",
        added = {
            "Alts under their main: in Can make it, a guildmate's alt shares one line with their main, with the best skill of the two and a green dot if either is online. Hover the line to see every character.",
            "Alts are found from the guild roster: a member with an Alt rank whose public or officer note names another member (for example Alt of First Last). Turn it off or pick which rank means alt on the Options tab.",
            "Item tooltips show crafters with their alts folded in.",
            "Claim button: one click claims whatever is still open on the part you picked. Or type any amount in the Claim box.",
            "Made counts by itself: craft a target item while you have a claim on it and your Made number goes up (up to your claim). Handed in is still yours to set, or press All in.",
            "Hand-in: when adding a target, officers pick where finished items go: themselves, the guild bank or a named raider. Crafters see it on the target.",
        },
    },
    { version = "0.3.16",
        added = {
            "Raid Prep tab: officers set guild targets, an item and how many the guild needs (shift-click an item or type its name). Officers can change the count or remove a target.",
            "Each target lists its parts: the item itself, plus the materials from its recipe with how many the whole target takes.",
            "Claim a part: crafters claim how many they will make, gatherers claim an amount of a material. Keep your Delivered number up to date (or press All in) and the whole guild sees the progress.",
            "Who is on it: every part shows who claimed how much and what they delivered. Gatherers see which crafters to send their materials to.",
            "A pop-up and a chat note when an officer sets a new target, and one when a target is done. Item tooltips show raid prep progress for target items and their materials.",
        },
        improved = {
            "A long guild name in the window title no longer runs under the tabs.",
        },
    },
    { version = "0.3.15",
        added = {
            "Recipe items show Not learned in the guild on their tooltip when nobody in the guild has learned that recipe yet (bags, loot, the Auction House and chat links).",
            "Loot a recipe nobody in the guild knows and the guild gets a pop-up about it. Switch on the Options tab.",
            "Request pop-up: when a guildmate asks for something you can make, a pop-up shows who asked and what. Only crafters who know that recipe see it. Click it to open the Requests tab.",
            "Gaps tab source filter: a dropdown at the end of the search box shows only recipes learned from a Trainer, Vendor, Drop, Quest or Other.",
            "Change delivery on your own open request with the delivery dropdown next to the request details. The crafter gets a chat note about the change.",
        },
        improved = {
            "Picking mail or trade for a new request is now a dropdown instead of a button you click to switch.",
        },
    },
    { version = "0.3.14",
        fixed = {
            "Guild news pop-ups: the text is a bit smaller and wraps onto a second line, so the whole note shows instead of being cut off.",
        },
    },
    { version = "0.3.13",
        added = {
            "Gaps tab covers the whole guild: each profession's full recipe list is shared, so you see recipes nobody knows for every profession anyone in the guild has, not only your own.",
            "Where to learn it, from the guild: opening a recipe nobody knows asks guildmates, and one who has read it sends the source and the trainers and vendors they visited.",
            "This What's New window (after updates, /guildhall news, or What's new on the Options tab).",
        },
    },
    { version = "0.3.12",
        added = {
            "Version check: a chat note when a guildmate runs a newer Guild Hall, and who runs which version on the Options tab (/guildhall versions).",
            "Mail it: at a mailbox, the Send Mail tab lists your claimed requests that asked for mail. One click fills in the name and subject and attaches the items; the request is marked done once you send it.",
        },
    },
    { version = "0.3.11",
        added = {
            "Materials pop-up when a crafter claims your request: each reagent as needed, what you have and what the crafter has, plus what is still short (/guildhall mats).",
            "Requests: choose Mail it to me or Meet to trade.",
            "Guild news pop-ups when a guildmate adds a profession or learns new recipes.",
        },
        improved = {
            "Recipes that make Bind on Pickup items are hidden everywhere, since a guildmate can't hand them over.",
        },
    },
    { version = "0.3.10",
        fixed = {
            "Guildmates now show with their real first and last names (the last name comes from the guild roster). Names saved wrong are repaired by themselves.",
        },
    },
}

local SOFT = { 0.84, 0.77, 0.62, 1 }
local WIDTH, MAXH = 440, 440
local frame

local function Hex(c) return ("%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255) end

-- Text for every entry newer than since (nil = all entries)
local function Body(since)
    local T = S.T()
    local gold, soft, text = Hex(T.brand), Hex(SOFT), Hex(T.text)
    local out = {}
    for _, e in ipairs(WN.ENTRIES) do
        if not since or GH.VersionNewer(e.version, since) then
            out[#out + 1] = ("|cff%s%s|r"):format(gold, e.version)
            for _, sec in ipairs({ { "added", "Added" }, { "improved", "Improved" }, { "fixed", "Fixed" } }) do
                local list = e[sec[1]]
                if list and #list > 0 then
                    out[#out + 1] = ("|cff%s%s|r"):format(soft, sec[2])
                    for _, l in ipairs(list) do out[#out + 1] = ("|cff%s-  %s|r"):format(text, l) end
                end
            end
            out[#out + 1] = " "
        end
    end
    out[#out + 1] = ("|cff%sOlder versions: CHANGELOG.md on GitHub (Cyserin/CysGuildHall).|r"):format(soft)
    return table.concat(out, "\n")
end

local function Build()
    local T = S.T()
    frame = CreateFrame("Frame", "CysGuildHallWhatsNew", UIParent)
    frame:SetWidth(WIDTH)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetPoint("CENTER", 0, 60)
    S.Chrome(frame)

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(30)
    S.HeaderBg(header)
    local icon = header:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(S.LOGO)
    icon:SetSize(22, 22)
    icon:SetPoint("LEFT", 9, 0)
    frame.title = S.Text(header, 14, T.brand)
    frame.title:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    local x = S.Close(header)
    x:SetPoint("RIGHT", -4, 0)
    x:SetScript("OnClick", function() frame:Hide() end)

    -- scrolling text box (mouse wheel)
    local box = S.Panel(frame, T.field)
    box:SetPoint("TOPLEFT", 14, -42)
    box:SetPoint("BOTTOMRIGHT", -14, 52)
    local sf = CreateFrame("ScrollFrame", nil, box)
    sf:SetPoint("TOPLEFT", 12, -10)
    sf:SetPoint("BOTTOMRIGHT", -12, 10)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(WIDTH - 52, 10)
    sf:SetScrollChild(child)
    frame.text = S.Text(child, 12, T.text)
    frame.text:SetPoint("TOPLEFT")
    frame.text:SetWidth(WIDTH - 52)
    frame.text:SetJustifyV("TOP")
    frame.text:SetSpacing(3)
    frame.child, frame.sf = child, sf
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, frame.child:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)

    local note = S.Text(frame, 11, SOFT)
    note:SetPoint("BOTTOMLEFT", 20, 22)
    note:SetText("Reopen with /guildhall news")
    local close = S.Button(frame, 100, 26, "Close")
    close:SetPoint("BOTTOMRIGHT", -14, 14)
    close:SetScript("OnClick", function() frame:Hide() end)
end

-- since = only versions newer than this one (nil = everything in the list)
function WN.Show(since)
    if not frame then Build() end
    frame.title:SetText("What's new in Cys's Guild Hall " .. tostring(GH.version))
    frame.text:SetText(Body(since))
    local h = frame.text:GetStringHeight() or 200
    frame.child:SetHeight(h + 4)
    frame:SetHeight(math.min(MAXH, math.max(200, h + 42 + 52 + 24)))
    frame.sf:SetVerticalScroll(0)
    frame:Show()
end

-- Players updating from 0.3.12 (before this window) have data but no lastSeen yet
GH.Listen("LOADED", function()
    local db = GH.db
    if not db.lastSeen and (next(db.init) or next(db.recipes) or next(db.allRecipes)) then db.lastSeen = "0.3.12" end
end)

-- Login: once per update, out of combat, never on a fresh install or over the welcome window
local function MaybeShow()
    local db = GH.db
    if not db then return end
    local last = db.lastSeen
    if last == GH.version then return end
    if not last or not GH.VersionNewer(GH.version, last) then
        db.lastSeen = GH.version
        return
    end
    if GH.Welcome and _G.CysGuildHallWelcome and _G.CysGuildHallWelcome:IsShown() then
        db.lastSeen = GH.version
        return
    end
    if InCombatLockdown() then
        local w = CreateFrame("Frame")
        w:RegisterEvent("PLAYER_REGEN_ENABLED")
        w:SetScript("OnEvent", function(f) f:UnregisterAllEvents(); C_Timer.After(2, MaybeShow) end)
        return
    end
    db.lastSeen = GH.version
    WN.Show(last)
end

-- after the welcome window's own check (6 s)
GH.On("PLAYER_LOGIN", function() C_Timer.After(9, MaybeShow) end)

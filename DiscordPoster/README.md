# Cys's Guild Hall - Discord sign-up bot

Posts Guild Hall calendar events to Discord, Raid-Helper style, with sign-up buttons. Sign-ups from Discord and from the game end up in one post, and Discord sign-ups show in Guild Hall's calendar.

Two parts:

- **The bot** (`worker.js`) runs free on Cloudflare Workers, so the buttons work 24/7, even with your PC off.
- **The PC script** (`Start Discord Poster.bat`, Windows) sends the game's side to the bot when WoW saves, and brings Discord sign-ups back for Guild Hall.

## 1. Make the Discord bot

1. Go to https://discord.com/developers/applications > **New Application**. Name it (e.g. "Guild Hall"); that's the name people see on the post.
2. **General Information**: copy the **Application ID** and the **Public Key**. Keep this tab open.
3. **Bot**: click **Reset Token** and copy the token. Treat it like a password.
4. Invite it to your server. Open this link with your Application ID in place of `APP_ID`:
   `https://discord.com/oauth2/authorize?client_id=APP_ID&scope=bot&permissions=216064`
   (View channel, send messages, embed links, read message history, mention roles.)
5. In Discord, turn on Developer Mode (User Settings > Advanced). Right-click your raid channel > **Copy Channel ID**. If you want a ping on new events, right-click the role in Server Settings > Roles > **Copy Role ID**.

## 2. Put the bot on Cloudflare

1. Cloudflare dashboard > **Storage and Databases > D1** > **Create database**. Name it `guildhall`.
2. **Workers and Pages > Create > Start with Hello World**. Name it `guildhall-bot` and deploy.
3. Click **Edit code**, delete everything, paste all of `worker.js`, and click **Deploy**.
4. Worker > **Settings > Bindings > Add > D1 database**. Variable name `DB`, database `guildhall`.
5. Worker > **Settings > Variables and Secrets > Add**:
   - `DISCORD_PUBLIC_KEY` (Text): the Public Key
   - `DISCORD_BOT_TOKEN` (Secret): the bot token
   - `CHANNEL_ID` (Text): the raid channel ID
   - `SYNC_KEY` (Secret): make up a long password (20+ letters and numbers). The PC script needs the same one.
   - `PING_ROLE_ID` (Text, optional): the role to ping on new events
   - `TEAMS_URL` (Text, optional): see Raid teams and seats below
   - `BIRTHDAY_CHANNEL` (Text, optional): see Birthdays below
6. Copy the Worker's address from its overview page, like `https://guildhall-bot.yourname.workers.dev`. Open it in a browser: it should say "Cys's Guild Hall sign-up bot is running."

## 3. Connect Discord to the bot

Back in the Developer Portal > **General Information** > **Interactions Endpoint URL**, put your Worker address plus `/interactions`:
`https://guildhall-bot.yourname.workers.dev/interactions`
and click **Save Changes**. Discord tests it right away; if it saves, the buttons are connected.

## 4. Start the PC script

Double-click **Start Discord Poster.bat**. It asks for the Worker address and the `SYNC_KEY`. Leave the window open while you play (or run it after you log out).

Settings live in `%APPDATA%\CysGuildHall\discord-config.json`. Run `Start Discord Poster.bat -Setup` to change them.

## Using it

- **Post an event:** in game, Guild Hall > Raids > pick the event > **Post to Discord** (officers). Click it again within 5 seconds to reload and send it now.
- **Sign up in Discord:** Tank / Healer / Melee / Ranged / Flex signs you up with that role; Tentative, Can't come and Remove me do what they say. The first click asks for your character name; it's matched to the guild roster for the class icon and remembered. **Change character** fixes it.
- **Who wins:** someone who answers both in game and in Discord gets whichever answer is newer.
- **In game:** Discord sign-ups show in "Who is coming" as "Discord" (or "Discord: tentative" / "Discord: can't come") after your next /reload or login. They don't go into the game's own calendar. Raids > Invite + groups shows when the poster last checked.
- **Cancel:** deleting the event in Guild Hall marks the post Cancelled and turns off its buttons.

## Birthdays (optional)

Needs Guild Hall 1.10.0. Add a Text variable `BIRTHDAY_CHANNEL` with the channel's name (like `announcements`) or ID, in the same server. In that channel's permissions, the bot needs View Channel, Send Messages and Embed Links.

- On the day, from 9:00 realm time, the bot posts who has a birthday, once, without pinging anyone. The names come from Guild Hall > Members > Birthdays.
- The list goes to the bot when WoW saves (/reload or logout). The post goes out while the PC script is running. To post with your PC off too, add a Cron Trigger: Worker > **Settings > Triggers > Add > Cron Trigger**, `0 * * * *` (every hour).
- If Discord refuses the post, the PC script's window says why after the next /reload.

## Raid teams and seats (optional)

This part works together with a raid audit page (a separate GitHub Pages site with a `roster.json`). Add a Text variable `TEAMS_URL` with the address of that file, like `https://yourname.github.io/your-audit-page/roster.json`.

- Posts of raids then give out seats: core raiders of the team first, then the tanks and healers still needed, then damage. Earlier sign-ups go first within each step. Everyone else is on the waitlist.
- A core raider who says Tentative keeps a held seat until 24 hours before the raid. If they sign up after that, they wait in line. Answers given in the game's calendar count from the moment the PC script sends them.
- When the 24 hours start, the post updates itself while the PC script runs, or at the next button click. To have it on time without the PC, add a Cron Trigger to the Worker (Settings > Trigger events), for example every 15 minutes.
- The team comes from the event's title ("team 2" or the team's name), else the first team. Guild Hall's New event form (1.12.0+) puts it there.
- The seats come from that form too: how many tanks, healers, melee and ranged. Melee and ranged seats nobody fits stay open until 24 hours before the raid, then any damage in line takes them. Without numbers from the form: "25 man" in the title, else the raid's own size (Barrow Deeps, Hyjal Summit, Onyxia's Lair), else the team's.
- A team without core raiders gets the normal post.
- Guild Hall's Raids and Invite + groups pages show the seats by the same rules. An officer who runs the poster passes them on to the guild in the background after a login or /reload.
- The audit page's raid planner reads the sign-ups from the bot's address plus `/raids`. That list is public and holds character names, never Discord accounts.

## Your own class and role icons

Default class icons are hearts in each class color. To use your server's emoji, add a Text variable `EMOJI` on the Worker:

```json
{"class":{"WARRIOR":"<:warrior:123456789012345678>"},"role":{"T":"<:tank:...>","H":"<:healer:...>","D":"<:dps:...>"}}
```

To get that text for an emoji, type `\:warrior:` in Discord and send it.

## Free plan limits

Cloudflare's free plan allows 100,000 requests a day and D1's free daily row limits, far more than one guild's sign-ups use.

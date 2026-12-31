# Free Guild — changelog

Newest first. Each release's notes come from `CHANGELOG.md` at the time it was published.

## Free Guild 1.9.4

- **New icon**: the whole Free suite has new icons, one object per addon in the same colours, easier to tell apart in the AddOns list and in Free Hub.

## Free Guild 1.9.3

- **Raid attendance**: in a party of five, members are recognised by first name and surname, so they are no longer marked absent.
- **Invites**: you and the members already in your party are left out of the invites, by full name.
- **Shared rosters**: your own messages, which the game sends back to you, are ignored as they should be.
- **Invite by whisper**: a player with the same first name as you is no longer ignored.

## Free Guild 1.9.2

- **Drop-down lists in Free Hub**: clicking a line of an open list works again.

## Free Guild 1.9.1

- **Narrower options**: rows, tabs and the side list are tighter, so the options fit in a much smaller Free Hub window.

## Free Guild 1.9.0

- **Invite by whisper**: optional (Rules > Options). Whispering the keyword you set, from a player who is not in your guild, opens a window with an invite button, if you can invite; requests wait during combat, and an optional automatic reply can be sent.
- **Guild tab**: installed one frame after the game's Communities frame loads, outside its loading event.
- **Roster**: a class token the game hides is ignored instead of breaking rule checks.

## Free Guild 1.8.0

- **Communities tab**: the tab is placed and shown only out of combat, so a fight no longer leaves it in a wrong state.
- **Window in combat**: it hides without calls the game would refuse, and an action refused in a fight says so more clearly.

## Free Guild 1.6.0

- **Raid rosters shared with the whole guild**: every member who uses Free Guild sees the same rosters, roles, bench, excuses and attendance. Each player keeps a copy, so the rosters are there even when nobody else is online, and copies catch up as soon as two players are online together (live changes, plus a short check at login and every 10 minutes: only what differs is sent).
- **Only officers edit**: the guild master and the ranks he chooses ("Editors" list in the Raids tab, rank 1 by default) can change the rosters; everybody else reads them. Data is only accepted from a player who holds such a rank at that moment, so a member who changes his own saved files cannot change anybody else's rosters, and his copy is put back in line at his next check.
- **Raids tab: sort by any column, or several**: click a column title to sort by it (again: reverse); Shift-click other titles to add them as the next sorts (up to 3, e.g. Spot, then Role, then Level), Shift-click a sorted one to reverse it, right-click to remove it. Orange arrows show the direction, small numbers the order, and "Reset sort" goes back to names. The choice is kept, and rows no longer jump when you change a role unless you sort by role.

## Free Guild 1.5.2

- **Message of the day**: when the game refuses the change from the addon, the "Set with /gmotd" button now replaces "Set message" at once (it needed a tab change). Same for "Copy for the game" on the guild information.
- **Member notes**: the Save buttons follow the note boxes when the window is made wider.
- **Roster**: an **Officer note** column next to the note, shown only when your rank can read officer notes. The Guild tab says notes cannot be saved by addons on WoW Forever (Copy, then paste in the game's guild window).
- **Member notes on WoW Forever**: notes are saved with the client's current guild function. If the game keeps notes to its own guild window, the button becomes "Copy": the text is selected in a copy box, ready to paste on the member in the game's guild window.
- **Secure buttons** (Set with /gmotd, Invite next): they now act on the mouse release even with "cast on key down" turned on.

## Free Guild 1.5.1

- **Profiles under your full name**: names have a space on this server and the game gave the first name only, so two characters with the same first name (Decard Exe, Decard Cainn) shared their profile. Each character is now known by its full name and takes over the profile it had (its own copy when it was its old personal profile).
- **Windows in combat**: the options window closes when a fight starts and opens again when it ends (open in a fight, it could not be closed and Escape only emptied it).

## Free Guild 1.5.0

- **Alts tab** (mains and alts): on each alt, write the name of your main and press Declare; officers who use Free Guild get the declaration and accept it in one click, which writes "Main: First Last" in the officer note (the rest of the note kept when it fits, else saved in the log). Members without the addon are linked by hand (member + main).
- **Families**: each main with its alts and their levels, read from the notes ("Main: Name" in the officer or public note).

## Free Guild 1.4.4

- **Rules tab**: a side list (rules and their editor, protected ranks, options and queue); the rule editor has one condition per row.
- Profiles: a character whose realm the game never gives (seen on this server) keeps its own profile.

## Free Guild 1.5.0

- **Alts tab** (mains and alts): on each alt, write the name of your main and press Declare; officers who use Free Guild get the declaration and accept it in one click, which writes "Main: First Last" in the officer note (the rest of the note kept when it fits, else saved in the log). Members without the addon are linked by hand (member + main).
- **Families**: each main with its alts and their levels, read from the notes ("Main: Name" in the officer or public note).

## Free Guild 1.4.4

- **Rules tab**: a side list (rules and their editor, protected ranks, options and queue); the rule editor has one condition per row.
- Profiles: a character whose realm the game never gives (seen on this server) keeps its own profile.

## Free Guild 1.4.4

- **Rules tab**: a side list (rules and their editor, protected ranks, options and queue); the rule editor has one condition per row.
- Profiles: a character whose realm the game never gives (seen on this server) keeps its own profile.

## Free Guild 1.4.3

- Add a side tab to the Guild & Communities window that opens Free Guild.
- Match the native tab's size and position, and use dedicated side-tab artwork.

## Free Guild 1.4.2

- Raids tab: clicking the last raid status after **Bench** now goes back to **Present** (it used to get stuck on an empty status).
- Shared interface library updated (scroll bar and check boxes in drop-down lists).
- The description now covers the Stats tab, raid rosters and attendance, invitations and the **To change** filter.

## Free Guild 1.4.1

- Packaging update: the CurseForge project ID is now in the TOC (no change in game).
- Includes everything from 1.4.0: new **Stats** tab, **To change** filter, guild invitations, **Raids** tab, and a fix for the online status.

## Free Guild 1.4.0

- New **Stats** tab, **To change** filter, guild invitations, **Raids** tab, fix for the online status.

Older versions: see the file list on CurseForge.

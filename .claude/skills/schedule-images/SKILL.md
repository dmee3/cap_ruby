---
name: schedule-images
description: Make the branded Cap City Percussion rehearsal or camp schedule images (one PNG per day plus an overview) from a staff schedule Google Sheet. Use when Dan asks for schedule images, schedule graphics, or the schedule for an upcoming rehearsal, weekend or camp.
---

# Schedule images

Turns the staff schedule sheet into one PNG per day for members, plus an overview of all the days,
in the app's design language (Figtree, the colours in `tokens.css`, the white logo).

## Steps

1. **Read every tab of the sheet** with the Google Sheets connector: times, sections, locations, notes
   and merges. The linked `gid` is only one tab. Staff edit it up to the last minute, so read it fresh.
2. **Ask about reminders.** Ask the user whether any reminders need to go on the images, such as a dues
   weekend, every time, even if the sheet mentions none. Ask early and keep working while you wait.
3. **Write the data** to `tmp/schedules/<first-date>.json`, for example `2026-12-27.json`. Copy the
   shape of `example.json` beside this file. Take the venue, showers and housing from the latest JSON in
   `tmp/schedules/`; on a computer without one, read them off the last posted images or ask Dan.
4. **Render**, from the repo root:
   `node .claude/skills/schedule-images/scripts/render.mjs tmp/schedules/<first-date>.json tmp/schedules/<first-date>`
5. **Look at every PNG** and check each block's time and place against the sheet.
6. **Send the images** with the folder path, and list the gaps and guesses (below). Never post them
   to Slack unless Dan asks. Dan wants them in one Slack message: upload each file without a channel,
   then attach all the file ids to one scheduled message.

Needs Firefox (set `FIREFOX` if it isn't in /Applications) and `yarn install` for the font.

## Sheet to image

The sheet is for staff; the image is for members. Keep it simple:

- **Columns:** `batve` is CCW SD, TD, BD, CYM and VE together, `fe` is CCW FE, `cc2` is all of CC2.
  When `batve` and `fe` are in the same place, use `world`, which draws one wide block. Set
  `"split": false` when that is true for the whole day.
- **Locations are buildings, not rooms.** Calumet Gym, 160, 144, OBRB, BRB, BRD, Front Office, Main
  Hallway and Front Hallway are all `Calumet Center`. Exhibit Hall, its vestibule and Exhibit Sides are
  `Exhibit Hall`. Ask about a room not listed here. If a group uses both, join them with ` & `.
  Each building has its own colour, set in `BUILDINGS` in `render.mjs`; a new venue needs its buildings added there.
- **Block names** come from the time of day: Morning, Afternoon, Evening Block.
- **Meals** fill the gaps between blocks: Lunch, then Dinner. They have no location.
  When a meal is at the same time for everyone, use `"where": { "all": "" }`, which draws one box across
  the full width. Split it into `world` and `cc2` only when their times differ.
- **Building opens** 30 minutes before the first block. **Dismiss** is the end of the last block, and
  is `Clean / Dismiss` on the final day.
- **Leave out staff notes** (staff names, OTM, subs, production).
- **Title:** `Weekend Rehearsal Schedule`, or for a holiday camp `Holiday Camp #N Schedule`.
- **Reminders** go on the first day's image only, in that day's `reminder` field. Use `<b>` for the key words,
  as in `example.json`. Keep it to one line. Leave the field out when there are none.
- `start` is the hour the grid begins: `8:00` on a full day, or the building-open time on an evening-only day.
- The venue address, showers and housing go on the overview, not the daily images. A one-day schedule has no
  overview, so they go at the bottom of that day's image.

## Gaps

Blank cells are common. If only the first battery row has a location, it covers all of battery and VE.
If a whole group is blank, write `Location TBA`. Don't guess quietly: tell Dan about each one, and about
any time that conflicts with something staff said elsewhere.

The repo is public, so keep real schedules, the sheet link and housing details in `tmp/`, not here.

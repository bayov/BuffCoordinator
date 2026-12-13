# Changelog

## 0.2.7

### New

- Click a card on Assignments to pick who gives it, or drag a player onto it. A change that moved other assignments says what moved, and Undo puts those back too.
- The raid pane lists what's missing and why, and an "+ Add player" row adds someone by hand.
- "Whisper now" on a missing buff whispers its giver right away.
- The HUD's LOW RANK word is red, on a dark plate so it reads on any icon.
- Shamans who run ShamanPower show up with the totems they know and their spec. When the Assignments Leader is the leader or an assistant, their ShamanPower gets the totems the assignments give them, and they get no whispers.
- When a leader or assistant sets totems in ShamanPower, the assignments show those for ShamanPower shamans and stop sending their own.
- Shamans: "Load into Call" on the You page puts your assigned totems into Call of the Elements, at your best rank. Settings, Keep Call of the Elements does it whenever they change.
- Dark Inspiration is a party buff: each Shadow priest is assigned to their party, and the suggested group moves count it.

### Changed

- The coverage strip is gone. Group buffs shows the same buffs.
- The window has its tabs in the header and a status chip that says whether all is covered. Unsaved changes show an Unsaved chip.
- The You page lists what you give in rows, and pages read more plainly throughout.
- The HUD's glow lines are thicker and longer, so they show on busy icon art.
- The countdown sits in the middle of the icon by default. Settings, Countdown position puts it back on the top edge.
- "Say what's next" is on by default, and the Next buff button shows its key.
- Settings are grouped more plainly.
- Blood Pact is on by default. Affliction and Destruction warlocks give it, Demonology ones don't.

### Fixed

- A death no longer reshuffles the assignments.
- Main tank and Main assist in a player's menu work again. The game blocked them with an error.
- Group buffs hides in battlegrounds, where the game doesn't let addons see buffs. They used to say 0/39 there.
- A buff nobody's been checked for yet says ?, not 0/40.
- Group buffs and Target debuffs keep their left or right edge when a buff comes or goes, so a row lined up with your party frames stays lined up.
- No more DOWNRANK at level 60 for ranks only a book teaches, like Blessing of Wisdom 6 and Might 7, Battle Shout 7 or Prayer of Fortitude. Nobody is expected to have those unless they learned them.

## 0.2.6

### New

- Greater Blessings are back. When 2 or more of a class miss your blessing, one click blesses the whole class. Players who get another blessing from you get it as a single one after. Needs a Symbol of Kings, and it's under Settings, Buffing.
- A paladin who hasn't learned a Greater Blessing yet gives single ones.
- Amplify Magic for tanks, off until you turn it on.

### Fixed

- A Greater Blessing counts as its blessing, and no longer says DOWNRANK.
- No "no Sacred Candle" note before you've learned the group version of a buff.

## 0.2.5

### Changed

- A buffer under half mana isn't whispered for at least a minute, so they can drink after a wipe. Clicking a buff to whisper its buffer still works.

## 0.2.4

### Changed

- Whispers go out only inside a dungeon or raid, and only to buffers in there with you.
- A "missing on" whisper names only players inside. A buffer who comes in later hears their assignments then.

### Fixed

- Hovering a target debuff in combat no longer throws a Lua error.

## 0.2.3

### Changed

- A buff that stays missing is whispered again every 5 minutes, until it's back up.

### Fixed

- Reading a hidden buff no longer logs a Lua warning.

## 0.2.2

### New

- In a party, the raid pane shows one wide box with bigger rows.
- A buffer without the addon is whispered when a buff has been missing for a minute.

### Changed

- "Runs out" whispers come in the last twentieth of the buff: 3 minutes before a 1-hour buff ends, 30 seconds before Thorns. In parties too.
- Whispers use short buff names and no counts.
- Group buffs and target debuffs follow the Flush look.

### Fixed

- Whispers no longer go to buffers across the zone. Only those within range of you get them.
- In a party, Kings no longer says DOWNRANK when someone has a low-rank Might or Wisdom in its place.

## 0.2.1

### New

- Screenshots for WowUp's Hub.

### Changed

- First full release, no longer beta.

## 0.2.0

### New

- Set your own blessing priority on the You page. Drag the three blessings left to right. Anyone can set their own, not only the leader and assistants.
- Needs shows players who set their own blessing priority, marked green.
- The You card shows your spec's art and your blessing priority.

### Changed

- Less memory churn and work in combat.

### Fixed

- Overrides no longer pile up on players who join while a plan is in use. Old empty ones are cleaned up on login.

## 0.1.0

### New

- First release on CurseForge.

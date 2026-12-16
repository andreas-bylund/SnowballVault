# Snowball Vault

> **Probably patched.** Snowballs no longer seem to give mana from Judgement of Wisdom in World of Warcraft:
> Forever, so there is no reason to stock up on them. The download on the website is turned off. The addon
> still buys, mails and counts snowballs; the code is left here for anyone who wants to read it.

Buy snowballs in bulk during Winter Veil, mail them to a storage alt, and get warned before the mail runs out.
Snowball Vault is made for **World of Warcraft: Forever**. A mailbox holds far more than your bags and bank, so
the storage alt's mailbox becomes the vault. The only cost is the postage.

Slash command: `/snowball` (or `/snowballvault`, `/sbv`). The minimap button opens the same window.

Screenshots, a diagram of the loop and a demo video: <https://bylundgg.com/addons/snowball-vault>

## Install

1. Download this repository as a zip from GitHub (**Code**, then **Download ZIP**).
2. Unzip it and put the folder in `World of Warcraft\_forever_\Interface\AddOns`. The folder must be named
   `SnowballVault` and have `SnowballVault.toc` directly inside it. The zip from GitHub gives a folder named
   `SnowballVault-main`: rename it.
3. Restart the game, or type `/reload` if it is running. Snowball Vault is then in the addon list at the
   character screen.

## Use two alts, not your main

Use two characters made for this: one alt that buys and mails, and one alt that stores. Do not buy and mail
from your main.

Every letter comes back to the character that sent it. A few thousand snowballs are many letters, and a
mailbox shows at most 50 at a time. On your main they would fill the mailbox and push the mail you care about
out of sight, such as auction house sales. On an alt that does nothing else, a full mailbox does no harm.

## How it works

A letter with items stays in a mailbox for **30 days**. What happens then depends on the letter:

- A normal letter that runs out goes **back to the sender**, with 30 new days.
- A **returned** letter that runs out is **deleted**, with everything in it.

So the snowballs travel in a loop: the buying alt mails them to the storage alt, 30 days later they come back, and
the buyer has 30 days to take them out and mail them again. The returned letters in the buyer's mailbox are the
ones that can be lost, and they are what Snowball Vault warns about.

The clock runs without logging in to the storage alt. Every letter is written down with its 30 days when it is
sent, and corrected against the real mailbox the next time that mailbox is opened. A letter you send by hand is
counted too.

## Using it

1. **Set the storage alt.** Open the window and type the character's whole name under Settings: first name and
   surname, as in `Snowballs Bank`. `Snowballs-Bank` works too.
2. **Buy**: open a vendor that sells snowballs and press **Buy snowballs**. It fills your bags, limited by your
   money, and asks first with the amount and the price.
3. **Mail**: open a mailbox and press **Mail to storage**. Every snowball in your bags is mailed, 12 stacks per
   letter, one letter after the other.
4. Repeat 2 and 3 for as many snowballs as you want.
5. **When the warning comes**: log in to the buyer, open a mailbox and press **Renew**. It takes the snowballs
   out of the returned letters and mails them to the storage alt again, round after round until the mailbox is
   empty. They have 30 new days.

Two more buttons:

- **Return all** (on the storage alt): sends every letter with snowballs back to its sender now, instead of
  waiting for the time to run out. It is free and needs no bag space.
- **Take from mail**: takes the snowballs out of the letters in this mailbox until your bags are full, for when
  you want to use them.

**Stop** in the status bar stops a running job. A job also stops when the mailbox or the vendor is closed.

## On the storage alt

You do not set the storage alt again when you log in to it. Settings are saved per WoW account, not per
character, so the name you typed on the buyer is already there.

Snowball Vault sees that the character you are on is the storage alt:

- **Mail to storage** and **Renew** are off, since it cannot mail to itself.
- **Return all** works at a mailbox. It is optional: the letters go back by themselves when their time runs out.
- **Take from mail** and **Buy snowballs** work as on any character.
- The counter, the list, the value and the graph show the same as on the buyer.

When you open the mailbox there, the real letters replace the estimate: the exact amount and days left. Until
then they are listed as "not seen in the mailbox yet". You do not have to do this; the clock runs from when the
letters were sent.

The warning can show on the storage alt too, for letters with few days left. There it only means that they go
back to the buyer soon, not that anything is lost.

**On another WoW account**: nothing is shared, so the addon has its own settings there. You still do not need to
set a name: Return all and Take from mail work without one. The buyer does not learn what the storage alt did,
such as returning the letters early, until the buyer opens its own mailbox.

## The warning

A window in the same style as the rested warning in Bylund Forever. It shows:

- Returned letters, always, from the moment they come back and whatever the days left: they are the ones that
  can be deleted, so they have to be taken out and mailed again. The *Warn at* setting does not apply to them.
  With few days left they are marked **URGENT**.
- Stored letters with at most *Warn at* days left (default 5): they go back to the sender soon.

**OK** or closing the window marks it as seen until your next login. **Remind me...** hides it for 15 minutes to
2 hours. It comes back at every login until the letters are mailed again, and never opens in combat. A sound and
a chat line at login can be turned on or off under Settings. `/snowball alert` shows it at any time.

## Window

| Part | What it shows |
|---|---|
| Counter | Total snowballs, what they are worth, how many are in bags and in the mail, what runs out next, and what they have cost with the return. |
| Settings | Storage alt, warning days, bag slots to keep free, warning window, sound, chat line, minimap button. |
| Buttons | Buy snowballs, Mail to storage, Take from mail, Renew, Return all. Each is on only where it can be used. |
| Where the snowballs are | One row per group of letters (where they are, days left, value), what runs out first at the top, then the bags per character. |
| Value over time | A graph of the total value for 7, 30 or 90 days or everything, with the change over the period. Hover it for the value at a time. |

## Value

- The value is the number of snowballs times the price of one.
- Price: Auctionator's latest price. Without Auctionator, or before it has seen a snowball, the price a vendor
  pays is used and the window says "vendor price".
- Auctionator's price changes when you scan the auction house. The window shows how old it is.
- The graph gets a point when the amount or the price changes (at most one per hour) and at least one every six
  hours while you are logged in. It starts empty.
- The value is the whole stock at the lowest auction house price. Selling thousands at once will not get that
  price for all of them.

## Cost and return

- **Bought**: every snowball bought from a vendor and what it cost, also when you buy by hand.
- **Postage**: what you paid to mail letters with snowballs, also letters sent by hand and every time you renew.
  Returning letters is free.
- **Return**: what the snowballs you have now are worth, minus purchases and postage, in gold and in percent of
  what you paid. The auction house cut is not included, and snowballs you have thrown or sold count as gone.
- Counting starts when you install this version. `/snowball resetcost` starts again from zero.

## Good to know

- **Not confirmed in Forever**: the 30 days, and that a returned letter is deleted when it runs out, are how the
  mail works in other versions of the game. Check your first round before you trust it with a large stock.
- **Other WoW accounts**: the saved data is shared within one account. If the storage alt is on another account,
  the buyer still sees the letters it sent and gets the warning, but not what the storage alt did with them.
- **A mailbox shows at most 50 letters.** With more than that, open the mailbox again to see and handle the rest.
- A letter marked "not seen in the mailbox yet" is counted from when it was sent and has not been read in the
  real mailbox.
- "Lost?" means the time ran out for a returned letter according to the saved data. Open that mailbox to check.

## Requirements

- World of Warcraft: Forever (Interface 16001).
- Two characters that can mail each other.
- Optional: Auctionator, for the value in gold.
- Optional: Naowh Forever or EllesmereUI. The windows then take that suite's look, as Bylund Forever does. Naowh
  Forever comes first if both are installed; a theme or font changed there shows after a `/reload`.

## For developers

- Built on the BylundUI component library, embedded under `Libs\BylundUI`.
- Tests: `python Tools/tests/run.py` (Python with `lupa`, a mocked WoW API with bags, a vendor and mailboxes,
  and a second run with a mocked Naowh Forever for the look).
- `Store.lua` holds the model of where the letters are and when they run out, without any game API.

## License

GPL-3.0-or-later, see `LICENSE`.

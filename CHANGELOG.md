# Changelog

## 0.4.2 - 2026-12-16
- The warning window is now titled **Snowball mail needs attention**, and says that returned letters are always
  shown, whatever the days left. It looked like a bug when a letter with 30 days left was listed.
- The tooltip on **Warn at** says that the setting applies to letters still in storage.
## 0.4.1 - 2026-12-16
- The warning window is drawn a layer above the main window. Both used the same layer, so with **Show warning** the
  two were drawn into each other when they were in the same place.
- Settings: a **Minimap button** check box. It follows the button when you hide it with a right-click or
  `/snowball minimap`.
- The check box "Chat line at login" is now called "Chat line", to make room.

## 0.4.0 - 2026-12-16
- The same look as Bylund Forever: with Naowh Forever installed, the window and the warning window use its dark
  panels, title bar (with the snowball as the logo), buttons, check boxes, edit boxes and fonts, and follow the
  theme you picked there. With EllesmereUI and no Naowh Forever, its look is used when you have turned on skinning
  for third-party addons. Without either, the window looks as before.
- The rows of the window follow the width of the content, so everything lines up in all three looks.

## 0.3.0 - 2026-12-16
- Cost and return: a new line under the counter shows how many snowballs you have bought, what they cost, the
  postage you have paid, and the return: what the snowballs you have now are worth minus all of that, in gold and
  in percent. Purchases and letters made by hand are counted too. `/snowball resetcost` starts from zero.
- Character names the Forever way: a character is "First name Surname" and there are no realms. The storage alt is
  written with its whole name ("Snowballs Bank"; "Snowballs-Bank" works too), and characters are stored under their
  whole name. Before, the space was removed and a realm was added, so a name with a surname could not be mailed
  to.
- The saved character and mail data from earlier versions is cleared once, since it was stored under the wrong
  names. Settings are kept.

## 0.2.1 - 2026-12-16
- **Show warning** and `/snowball alert` now always open the warning window. With nothing to warn about they used
  to print only a chat line, which looked like the button did nothing. The window then says that nothing needs
  attention, what runs out next, and when it opens by itself.

## 0.2.0 - 2026-12-16
- Value in gold: the counter shows what all the snowballs are worth, with the price of one and how old that price
  is. Each row in the list and the minimap tooltip show their value too.
- Price from Auctionator's latest scan. Without Auctionator, or before it has seen a snowball, the price a vendor
  pays is used.
- New view **Value over time**: a graph of the total value for 7, 30 or 90 days or everything, with the change
  over the period. Two buttons above the list switch between it and **Where the snowballs are**.
- The value is saved when the amount or the price changes (at most one point per hour) and at least every six
  hours while you are logged in.

## 0.1.0 - 2026-12-16
- First version.
- **Buy snowballs**: fills your bags at a vendor that sells snowballs, after a confirmation with the amount and
  the price.
- **Mail to storage**: mails every snowball in your bags to the storage alt, 12 stacks per letter.
- **Renew**: takes the snowballs out of returned letters and mails them again, round after round until the
  mailbox is empty.
- **Return all**: on the storage alt, sends every letter with snowballs back to its sender.
- **Take from mail**: takes the snowballs out of the letters until your bags are full.
- Counter: total snowballs, in bags and in the mail, and what runs out next. A list of where they are, with what
  runs out first at the top.
- Every sent letter is tracked with its 30 days from the moment it is sent, also letters sent by hand, and
  corrected when the mailbox is opened.
- Warning window when letters have to be mailed again: returned letters always, stored letters with at most 5 days
  left (adjustable). OK, Remind me... (15 minutes to 2 hours) and Open, with a sound and a chat line at login.
- Settings: storage alt, warning days, bag slots to keep free.
- Minimap button and `/snowball`.

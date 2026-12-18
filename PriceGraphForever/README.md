# PriceGraphForever

Adds an **Auction Price History** card to item tooltips, built from the prices Auctionator records when you scan the auction house.

- Line of each day's lowest buyout, with dots on scanned days and a shaded area under it
- Dashed line for the average over the shown days
- Optional low-to-high band and listed-quantity bars
- Footer: average, min, max, current price with a Rising / Falling / Stable trend, and how many were listed on the latest scan

## Settings
Type `/pgf` (or `/pricegraph`) to open the settings window, also listed under Esc > Options > AddOns. It has a live preview of the graph.

- **General:** show the graph always, only while holding Shift, or only while holding Alt; put it at the bottom of the tooltip or near the top (best effort); cyan or gold line
- **History:** 3, 7, 14 or 30 days; how many days with data are needed before the graph shows
- **Graph:** turn each part on or off (line, area, dots, average, grid, band, quantity bars)
- **Footer:** turn each footer line on or off, or reset everything to defaults

## Price history window
**Alt+click** any item (bags, chat links, loot) or type `/pgf item <item>` to open a large, resizable graph of that item's prices.

- Ranges: 7, 14, 30 days or everything Auctionator kept
- Hover the graph to see a day's lowest price, highest low, how many were listed and how it compares to the average
- Header shows Auctionator's current price and how long ago it was scanned

## Commands
- `/pgf` opens or closes the settings window
- `/pgf item <item>` opens an item's price history (shift-click the item into the command, or give its item ID)
- `/pgf toggle` turns the tooltip graph on or off
- `/pgf reset` restores the default settings

## Requirements
- [Auctionator](https://www.curseforge.com/wow/addons/auctionator), with a few days of full scans

## Notes
Auctionator has no public API for price history, so this addon reads it through Auctionator's internal database object. If a future Auctionator update changes that, the graph simply stops showing instead of causing errors. Auctionator also only keeps as many days as its own price history setting allows.

The window's look follows the "Halo" style of the Polestar add-on; the code is this add-on's own.

## Credits
Uses the Inter typeface by The Inter Project Authors, licensed under the SIL Open Font License 1.1 (`Media/Fonts/Inter-OFL.txt`).

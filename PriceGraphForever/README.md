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

## Prices per scan
Auctionator keeps one price per day, so several scans on the same day merge. PriceGraphForever also saves the price at every Auctionator scan, with its time, for watched items, items you craft and their reagents, and items you looked at in the last 3 days.

- The price history window's **24h** and **48h** ranges plot each scan, with hours on the axis
- **By time of day** under the price graph compares each scan with that day's average, in 4-hour blocks, and names when the item is usually cheapest and priciest. It needs scans on 5 different days
- Every scan is kept for 48 hours, then one point per hour for 14 days

## Watchlist
Press **Watch** in an item's price history window, or type `/pgf watch <item>`, to add it to your watchlist. `/pgf watch` opens the watchlist panel.

- Each row shows the item, Auctionator's current price and how far that is from the item's 7-day average (green below average, orange above)
- Sort by biggest drop or by name; scroll with the mouse wheel
- Click a row to open its price history, right-click to stop watching; hover a row for the item's tooltip and graph
- Watched items say "Watched" on their tooltip graph (can be turned off)
- The panel refreshes every 30 seconds and right after you close the auction house, and reopens at login if you left it open

## Deal alerts
Prices are compared with the item's 7-day average. Below it by your deal threshold (10â€“40%, default 20%) is a **deal**; above it by your sell threshold is **high**.

- The tooltip graph shows "Deal -27%" (green) or "High +24%" (orange) in its corner
- In the auction house's search results, deal and high rows are tinted and tagged with their % (the lowest price per item)
- A chat alert, with an optional sound, fires once per item per auction house visit when a deal shows up in a search or on an item's price list: for watched items only, or for all items
- Everything is set on the Deals page of `/pgf`

Auctionator's own shopping tab is not changed.

## Crafting margins
Open each of your profession windows once and its recipes are remembered (Enchanting too, for recipes that make an item).

- Tooltips of items you can craft get a line: craft cost on the left, profit on the right. Profit is the auction price minus the 5% auction house cut minus the reagent cost; each reagent uses the cheaper of its auction price and what a merchant sells it for
- An optional small margin graph in the tooltip shows AH price vs craft cost (Crafting page of `/pgf`, off by default)
- The price history window has a **Margin** tab: AH price and craft cost per day, profit bars (green above zero, orange below), and a hover tooltip per day. Days where a reagent had no scan use its last earlier price and are drawn hollow
- Under it, a weekday chart averages craft cost and AH price per day of the week and names the best day to buy reagents and the best day to sell. It needs at least 2 scans on every weekday first
- On the left, **Your recipes** lists everything you can craft, sorted by profit now or by 7-day average profit. `/pgf craft` opens it

The add-on keeps its own daily copy of prices (up to 90 days) for watched items, the items you craft and their reagents, so the graphs can go back further than Auctionator's own price history setting.

## Searching the auction house
With the auction house open, these search through Auctionator:
- **Search AH** in the price history window searches the item; on the Margin tab it becomes **Buy reagents** and searches every reagent of the recipe
- Shift+click a watchlist row to search that item
- Shift+click a recipe in the craft list to search its reagents

## Add-on menu
PriceGraphForever is in the game's add-on menu by the minimap: click for settings, right-click for the watchlist, Shift+click for what to craft.

## Auctionator's own graph
Newer Auctionator builds draw a small price graph under item tooltips, which shows the same prices. PriceGraphForever hides it; turn this off on the General page of `/pgf` ("Hide Auctionator's graph") to see both.

## Data
- Graphs, the watchlist and the add-on's price archive refresh a few seconds after each Auctionator scan
- The add-on's own price archive is kept separately for Alliance and Horde, since their auction houses have different prices. Merchant prices are shared

## Commands
- `/pgf` opens or closes the settings window
- `/pgf craft` opens the craft margins
- `/pgf watch` opens or closes the watchlist; `/pgf watch <item>` watches or unwatches an item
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

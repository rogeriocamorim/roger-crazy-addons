# PriceGraphForever

Adds an **Auction Price History (7 Days)** box to item tooltips, built from the prices Auctionator records when you scan the auction house.

- Cyan line of each day's lowest buyout, with dots on scanned days and a shaded area under it
- Dashed line for the 7-day average
- Footer: 7-day average, min, max, current price with a Rising / Falling / Stable trend, and how many were listed on the latest scan
- Shown when an item has at least 2 scanned days in the last week

## Requirements
- [Auctionator](https://www.curseforge.com/wow/addons/auctionator), with a few days of full scans

## Commands
- `/pgf` turns the graph on or off

## Notes
Auctionator has no public API for price history, so this addon reads it through Auctionator's internal database object. If a future Auctionator update changes that, the graph simply stops showing instead of causing errors.

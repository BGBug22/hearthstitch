# Hearthstitch

**One shared 32×32 cloth, stitched one cell at a time by everyone at the fire, and drawn by the chain itself.**

Hearthstitch is a realm for the Gnome Tavern Hackathon. Any wallet can colour one cell of a shared canvas per minute. The realm stores the canvas, draws it as an SVG, ranks the contributors, counts the colours and freezes a snapshot of the cloth every UTC day. There is no backend, no indexer and no frontend to host: the whole app is the realm's `Render()` output.

![The live cloth on Onyx](docs/cloth-preview.png)

_The cloth on-chain: a hearth fire. As of 9 Dec 2026 (18:54 UTC) the realm counts 244 stitches by 20 wallets and 6 daily snapshots; the live page always shows the current numbers._

- **Live realm (Onyx testnet, `onyx-1`):** https://onyx.testnets.gno.land/r/g1ehtav8lrn8aw8fg2dcwr93ey4ulawvd5akf4mk/hearthstitch
- Leaderboard: https://onyx.testnets.gno.land/r/g1ehtav8lrn8aw8fg2dcwr93ey4ulawvd5akf4mk/hearthstitch:board
- Stats: https://onyx.testnets.gno.land/r/g1ehtav8lrn8aw8fg2dcwr93ey4ulawvd5akf4mk/hearthstitch:stats
- Daily archive: https://onyx.testnets.gno.land/r/g1ehtav8lrn8aw8fg2dcwr93ey4ulawvd5akf4mk/hearthstitch:archive
- Realm path: `gno.land/r/g1ehtav8lrn8aw8fg2dcwr93ey4ulawvd5akf4mk/hearthstitch`
- Demo video (narrated, 1:52): [Hearthstitch demo on YouTube](https://youtu.be/ueK6d_SlUGM)

> **About the opening picture.** To give the cloth something to gather around, the author seeded the fire with ten testnet wallets of his own, one stitch per wallet per minute, obeying the same cooldown as everyone else. Those ten wallets are the first entries on the leaderboard. The seeding script is in [`tools/seed/`](tools/seed). Everything after that is yours: stitch over it.

> **Who has stitched so far.** Ten of the 20 wallets belong to the author (the deployer plus nine seed wallets). On 7 Dec 2026 the first stitch from outside arrived: a friend of the author placed linen at (0, 16) in block 1687059. Another wallet the author does not know stitched honey at (21, 7) the same day. Since then more wallets have joined; the four newest (8–9 Dec 2026) were not invited by the author and their owners are unknown to him. Most of the cloth is still the author's own seeding, and this README says so on purpose.

## What you can do

| Action | Where |
|---|---|
| See the live cloth, with rulers and the latest stitch outlined | realm home page |
| Place a stitch (x, y, colour) | the form on the home page, or `gnokey` |
| See the 10 most active hands, their streak and favourite colour | `:board` |
| See colour statistics as bar charts | `:stats` |
| Look up the 16 colours and their indexes | `:palette` |
| Browse every past day of the cloth, newest first, paged | `:archive`, `:archive/2`, … |
| Open one archived day, with links to the previous and next day | `:day/2026-12-01` |
| Open one contributor's page | `:stitcher/g1…` |

## How it works

### Rules (constants, nobody can change them after deployment)

- The cloth is 32×32 cells. `x` grows to the right, `y` grows downward, both `0..31`.
- A cell holds one of 16 palette colours, `0..15`. Colour `0` (soot) is the background, so stitching `0` erases.
- One stitch per wallet every 60 seconds (block time).
- Stitching a cell with the colour it already shows is refused, so every accepted stitch changes the picture.
- There is no admin, no owner and no fee. The realm never holds coins.

### Storage: 4 bits of information per cell

The canvas is 32 strings of 32 hex digits. A stitch rewrites exactly one 32-byte row; the transaction never re-saves the whole cloth. A daily snapshot is one 1024-character string.

### Drawing: SVG built by hand

`Render()` produces the picture with no library: one `<path>` per colour made of horizontal runs, plus a ruler and an outline around the latest stitch. The worst possible cloth (no two neighbours alike) stays under 16 kB; a typical one is 1–3 kB. The SVG is embedded as a `data:image/svg+xml;base64` markdown image, the one image form gnoweb accepts inline.

### Daily snapshots

The first stitch after 00:00 UTC (or anyone calling `Checkpoint`) freezes the cloth exactly as it stood when the previous day ended, with that day's stitch count, number of hands and the all-time total. Snapshots are never rewritten. A day in which nobody stitched gets no snapshot, because the cloth did not change.

### Leaderboard and stats

Each wallet has a record: stitch count, first and latest stitch, a day streak, and a per-colour tally. The top 10 is kept sorted on every stitch (a tie does not unseat the earlier holder). Stats track all-time stitches per colour, the most used colour, how many stitches reworked a cell someone had already coloured, and how many cells show each colour right now.

## Key functions

Transactions:

| Function | What it does |
|---|---|
| `Place(cur realm, x, y, color int) int` | Stitches one cell for the caller. Panics on out-of-range coordinates, unknown colour, same colour as the cell, or an active cooldown. Returns the caller's stitch count. Emits a `Stitch` event. |
| `Checkpoint(cur realm) bool` | Cuts the pending daily snapshot if a UTC day has ended. Anyone may call it. Returns whether a snapshot was written. |

Read-only (use with `gnokey query vm/qeval`):

| Function | Returns |
|---|---|
| `ColorAt(x, y int) int` | palette index shown at a cell |
| `TotalStitches() int` | all-time stitches |
| `Stitchers() int` | distinct wallets |
| `StitchesOf(addr address) int` | stitches by one wallet |
| `CooldownLeft(addr address) int64` | seconds until that wallet may stitch again |
| `TopColor() (int, int)` | most used colour and its count |
| `Leaderboard() []address` | top 10, best first |
| `SnapshotCount() int` | archived days |
| `SnapshotCells(day string) string` | the 1024 hex digits of an archived day (`YYYY-MM-DD`) |
| `Render(path string) string` | every page of the UI |

## Files

```
r/hearthstitch/
  gnomod.toml            module path
  canvas.gno             geometry, the 16-colour palette, row storage, pack/unpack
  hearthstitch.gno       Place, Checkpoint, cooldown, leaderboard, stats, snapshots, read-only API
  svg.gno                the hand-built SVG: cloth, colour chips, bar charts
  render.gno             all gnoweb pages and the stitch form
  hearthstitch_test.gno  tests
tools/seed/              the script and pixel map used to stitch the opening picture
```

Dependency: `gno.land/p/nt/avl/v0` only (tests also use `gno.land/p/nt/uassert/v0`).

## Using it

### In the browser (gnoweb)

Open the realm page, read the cell you want from the rulers, fill `x`, `y` and a colour in the **Place a stitch** form, and sign with a Gno wallet such as Adena. Testnet coins for gas are free at [faucet.gno.land](https://faucet.gno.land).

### From a terminal (gnokey)

```sh
REALM=gno.land/r/g1ehtav8lrn8aw8fg2dcwr93ey4ulawvd5akf4mk/hearthstitch
RPC=https://rpc.onyx.testnets.gno.land:443

# stitch ember (6) at x=12, y=7
gnokey maketx call -pkgpath $REALM -func Place -args 12 -args 7 -args 6 \
  -gas-fee 1000000ugnot -gas-wanted 5000000 -broadcast -chainid onyx-1 -remote $RPC YOUR_KEY

# read a cell, and the whole home page
gnokey query vm/qeval -data "$REALM.ColorAt(12,7)" -remote $RPC
gnokey query vm/qrender -data "$REALM:" -remote $RPC
```

## Tests

```sh
cd r/hearthstitch
gno test -v .
```

12 tests, all passing on the toolchain the Onyx testnet runs (`v1.8.0-rc.1`):

- `TestPlaceStitch`: placing, corners, x/y orientation, counters, row width
- `TestOverwrite`: reworking a cell, refusing a same-colour stitch, erasing
- `TestCooldown`: refusal at 0 s and 55 s with the exact wait, acceptance at 60 s, wallets are independent
- `TestInvalidInput`: out-of-range coordinates and colours; nothing recorded, no cooldown started
- `TestLeaderboard`: ordering, ties, copy-safety, more wallets than seats
- `TestStats`: colour counters, most used colour, tie rule, live census, stats rows on the pages
- `TestDailySnapshots`: cut at the first stitch after midnight, `Checkpoint`, skipped days, immutability, streaks, archive and day pages
- `TestArchivePaging`: 13 days across 3 pages, newer/older links, out-of-range page
- `TestRenderSVG`: every image on every page is well-formed SVG, and the picture decodes back to exactly the on-chain cells (empty, busy, worst case, archived)
- `TestRenderHomeForm`: the stitch form and navigation links
- `TestStitcherPageAndSanitize`: contributor page, cooldown display, hostile paths cannot inject markdown or HTML
- `TestPackUnpack`: snapshot encoding round-trip, palette integrity

## For judges: where to look

- **Technical quality (40%).** Five small files, one dependency (`avl`), no admin, no coins held. The rules in this README are constants in the code, and the 12 tests listed above cover them. See `r/hearthstitch/` and the "Tests" section.
- **User appeal (20%).** One free testnet transaction is enough to take part; the page outlines the latest stitch at once. See the live realm home page.
- **Creativity (20%).** The realm draws its own SVG, charts and colour chips, and keeps a day-by-day archive of the cloth. See `:archive` and `:stats`.
- **Docs and demo (20%).** This README, the narrated 1:52 video, and the seeding script kept in the repo for transparency. See the links at the top and `tools/seed/`.

Known limits, stated plainly: the browser form needs a Gno wallet extension such as Adena; and the realm code cannot be upgraded in place.

## Why it is original

- **The chain is the artist.** Other on-chain canvases store pixels and leave drawing to a website. Here the realm draws the image, the charts and the colour chips itself, so the page you open in gnoweb is the product.
- **A canvas with a memory.** The daily archive turns a pixel board into a time-lapse that lives on-chain: any past day can be opened, compared and linked.
- **A different kind of tavern app.** The hackathon gallery is full of escrows, bounty boards, tabs and savings circles. Hearthstitch is the thing on the tavern wall that everybody adds to: no money moves, nothing can be lost, and a first-time user can take part with one free testnet transaction.
- **Built to be cheap.** Four bits of information per cell, one row rewritten per stitch, run-length SVG paths.

## License

MIT

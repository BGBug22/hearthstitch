package hearthstitch

import (
	"encoding/base64"
	"strconv"
	"strings"
	"testing"
	"time"

	"gno.land/p/nt/avl/v0"
	"gno.land/p/nt/uassert/v0"
)

var (
	alice = testing.NewUserRealm(address("g1v9kxjcm9ta047h6lta047h6lta047h6lzd40gh")).Address()
	bob   = testing.NewUserRealm(address("g1vfhkyh6lta047h6lta047h6lta047h6l03vdhu")).Address()
	carol = testing.NewUserRealm(address("g1vdshymmvta047h6lta047h6lta047h6l34mf00")).Address()
)

// reset wipes the realm so that every test starts from an empty cloth.
func reset() {
	blank := strings.Repeat("0", Size)
	rows = make([]string, Size)
	for i := range rows {
		rows[i] = blank
	}
	stitchers = avl.NewTree()
	snapshots = avl.NewTree()
	top = nil
	total, overwrites, dayCount, dayHands = 0, 0, 0, 0
	colorUsed = [PaletteSize]int{}
	curDay = today()
	lastX, lastY, lastColor = -1, -1, 0
}

// wait moves the chain clock forward by at least sec seconds (5s per block).
func wait(sec int64) { testing.SkipHeights((sec + 4) / 5) }

// nextDay moves the clock just past the next UTC midnight.
func nextDay() {
	now := time.Now().Unix()
	wait(secondsPerDay - now%secondsPerDay + 5)
}

// place stitches as user a after the cooldown has passed.
func place(cur realm, a address, x, y, c int) int {
	wait(CooldownSeconds)
	testing.SetRealm(testing.NewUserRealm(a))
	return Place(cross(cur), x, y, c)
}

func TestPlaceStitch(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	n := Place(cross(cur), 3, 5, 6)
	uassert.Equal(t, 1, n)
	uassert.Equal(t, 6, ColorAt(3, 5))
	uassert.Equal(t, 0, ColorAt(5, 3), "x and y must not be swapped")
	uassert.Equal(t, 1, TotalStitches())
	uassert.Equal(t, 1, Stitchers())
	uassert.Equal(t, 1, StitchesOf(alice))
	uassert.Equal(t, 0, StitchesOf(bob))

	// corners
	uassert.Equal(t, 2, place(cur, alice, 0, 0, 15))
	uassert.Equal(t, 3, place(cur, alice, 31, 31, 1))
	uassert.Equal(t, 15, ColorAt(0, 0))
	uassert.Equal(t, 1, ColorAt(31, 31))
	uassert.Equal(t, "f"+strings.Repeat("0", 31), rows[0])
	uassert.Equal(t, strings.Repeat("0", 31)+"1", rows[31])

	// every row keeps its width
	for y := 0; y < Size; y++ {
		uassert.Equal(t, Size, len(rows[y]))
	}
}

func TestOverwrite(cur realm, t *testing.T) {
	reset()
	place(cur, alice, 10, 10, 8)
	place(cur, bob, 10, 10, 12)
	uassert.Equal(t, 12, ColorAt(10, 10))
	uassert.Equal(t, 1, overwrites)
	uassert.Equal(t, 2, TotalStitches())

	// repainting a cell with the colour it already has is refused
	wait(CooldownSeconds)
	testing.SetRealm(testing.NewUserRealm(carol))
	uassert.AbortsWithMessage(t, cur, "that cell already has this color", func() { Place(cross(cur), 10, 10, 12) })
	// including the untouched background
	uassert.AbortsWithMessage(t, cur, "that cell already has this color", func() { Place(cross(cur), 1, 1, 0) })
	uassert.Equal(t, 2, TotalStitches())
	uassert.Equal(t, 2, Stitchers(), "a refused stitch must not register the wallet")

	// erasing back to the background is a real stitch
	place(cur, carol, 10, 10, 0)
	uassert.Equal(t, 0, ColorAt(10, 10))
	uassert.Equal(t, 2, overwrites)
}

func TestCooldown(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	Place(cross(cur), 1, 1, 1)
	uassert.Equal(t, int64(CooldownSeconds), CooldownLeft(alice))

	// immediately again: refused
	uassert.AbortsWithMessage(t, cur, "needle still cooling: wait 60s", func() { Place(cross(cur), 2, 2, 2) })

	// 55 seconds later: still refused, with the exact remaining time
	wait(55)
	testing.SetRealm(testing.NewUserRealm(alice))
	uassert.Equal(t, int64(5), CooldownLeft(alice))
	uassert.AbortsWithMessage(t, cur, "needle still cooling: wait 5s", func() { Place(cross(cur), 2, 2, 2) })
	uassert.Equal(t, 0, ColorAt(2, 2))

	// another wallet is not affected by alice's cooldown
	testing.SetRealm(testing.NewUserRealm(bob))
	Place(cross(cur), 2, 2, 3)
	uassert.Equal(t, int64(0), CooldownLeft(carol))

	// exactly at 60 seconds alice may stitch again
	wait(5)
	testing.SetRealm(testing.NewUserRealm(alice))
	uassert.Equal(t, int64(0), CooldownLeft(alice))
	uassert.Equal(t, 2, Place(cross(cur), 4, 4, 4))
	uassert.Equal(t, 3, TotalStitches())
}

func TestInvalidInput(cur realm, t *testing.T) {
	reset()
	testing.SetRealm(testing.NewUserRealm(alice))
	oob := "out of bounds: x and y must be between 0 and 31"
	for _, p := range [][2]int{{-1, 0}, {0, -1}, {32, 0}, {0, 32}, {1000, 1000}, {-5, -5}} {
		x, y := p[0], p[1]
		uassert.AbortsWithMessage(t, cur, oob, func() { Place(cross(cur), x, y, 1) })
	}
	bad := "unknown color: use a palette index between 0 and 15"
	for _, c := range []int{-1, 16, 255} {
		c := c
		uassert.AbortsWithMessage(t, cur, bad, func() { Place(cross(cur), 0, 0, c) })
	}
	uassert.PanicsWithMessage(t, cur, oob, func() { ColorAt(32, 0) })
	uassert.PanicsWithMessage(t, cur, oob, func() { ColorAt(0, -1) })

	// nothing was recorded
	uassert.Equal(t, 0, TotalStitches())
	uassert.Equal(t, 0, Stitchers())
	uassert.Equal(t, strings.Repeat("0", Size*Size), pack())
	// a refused stitch does not start a cooldown
	uassert.Equal(t, 1, Place(cross(cur), 0, 0, 1))
}

func TestLeaderboard(cur realm, t *testing.T) {
	reset()
	uassert.Equal(t, 0, len(Leaderboard()))

	place(cur, alice, 0, 0, 1)
	place(cur, bob, 1, 0, 1)
	place(cur, bob, 2, 0, 1)
	place(cur, carol, 3, 0, 1)
	place(cur, carol, 4, 0, 1)
	place(cur, carol, 5, 0, 1)

	lb := Leaderboard()
	uassert.Equal(t, 3, len(lb))
	uassert.Equal(t, carol.String(), lb[0].String())
	uassert.Equal(t, bob.String(), lb[1].String())
	uassert.Equal(t, alice.String(), lb[2].String())

	// a tie does not unseat the earlier holder; one more stitch does
	place(cur, bob, 6, 0, 1)
	uassert.Equal(t, carol.String(), Leaderboard()[0].String())
	place(cur, bob, 7, 0, 1)
	uassert.Equal(t, bob.String(), Leaderboard()[0].String())

	// the returned slice is a copy
	lb = Leaderboard()
	lb[0] = alice
	uassert.Equal(t, bob.String(), Leaderboard()[0].String())

	// more wallets than seats: only TopSize stay, the weakest is replaced
	reset()
	var crowd []address
	for i := 0; i < TopSize+2; i++ {
		crowd = append(crowd, testing.NewUserRealm(address("g1crowd"+strconv.Itoa(i))).Address())
	}
	wait(CooldownSeconds)
	for i, a := range crowd {
		testing.SetRealm(testing.NewUserRealm(a))
		Place(cross(cur), i, 1, 2)
	}
	uassert.Equal(t, TopSize, len(Leaderboard()))
	late := crowd[TopSize+1]
	place(cur, late, 20, 20, 3) // second stitch: 2 > 1, takes a seat at the top
	uassert.Equal(t, late.String(), Leaderboard()[0].String())
	uassert.Equal(t, TopSize, len(Leaderboard()))
	for i := 1; i < TopSize; i++ {
		uassert.True(t, countOf(Leaderboard()[i-1]) >= countOf(Leaderboard()[i]), "leaderboard must stay sorted")
	}
	uassert.Equal(t, TopSize+2, Stitchers())

	out := Render("board")
	uassert.True(t, strings.Contains(out, "| 1 | ["+short(late)+"]"))
}

func TestStats(cur realm, t *testing.T) {
	reset()
	c, n := TopColor()
	uassert.Equal(t, -1, c)
	uassert.Equal(t, 0, n)

	place(cur, alice, 0, 0, 6)
	place(cur, bob, 1, 0, 6)
	place(cur, alice, 2, 0, 9)
	place(cur, bob, 2, 0, 6) // overwrites alice's candle with ember
	c, n = TopColor()
	uassert.Equal(t, 6, c)
	uassert.Equal(t, 3, n)
	uassert.Equal(t, 1, colorUsed[9])
	uassert.Equal(t, 4, TotalStitches())

	// the census reflects what is visible now, not history
	now := census(rows)
	uassert.Equal(t, 3, now[6])
	uassert.Equal(t, 0, now[9])
	uassert.Equal(t, Size*Size-3, now[0])

	// ties go to the lower palette index
	place(cur, alice, 5, 5, 2)
	place(cur, bob, 6, 5, 2)
	place(cur, alice, 7, 5, 2)
	c, _ = TopColor()
	uassert.Equal(t, 2, c)

	home := Render("")
	uassert.True(t, strings.Contains(home, "| 7 | 2 | 7 | 1 | 0 |"), "stats row: stitches, hands, today, reworked, snapshots")
	uassert.True(t, strings.Contains(home, "**ash** (3 stitches)"))
	uassert.True(t, strings.Contains(Render("stats"), "**7** stitches by **2** hands; **1** of them"))
}

func TestDailySnapshots(cur realm, t *testing.T) {
	reset()
	uassert.Equal(t, 0, SnapshotCount())
	uassert.True(t, strings.Contains(Render("archive"), "No day has closed yet"))

	// day 1: alice and bob stitch
	day1 := dayLabel(today())
	place(cur, alice, 0, 0, 7)
	place(cur, bob, 1, 0, 8)
	place(cur, alice, 2, 0, 9)
	clothDay1 := pack()
	uassert.False(t, Checkpoint(cross(cur)), "no snapshot before midnight")
	uassert.Equal(t, 0, SnapshotCount())
	uassert.Equal(t, "", SnapshotCells(day1))

	// day 2: the first stitch after midnight freezes day 1 as it ended
	nextDay()
	day2 := dayLabel(today())
	uassert.NotEqual(t, day1, day2)
	testing.SetRealm(testing.NewUserRealm(carol))
	Place(cross(cur), 31, 31, 10)
	uassert.Equal(t, 1, SnapshotCount())
	uassert.Equal(t, clothDay1, SnapshotCells(day1))
	uassert.Equal(t, 1024, len(SnapshotCells(day1)))
	uassert.Equal(t, "", SnapshotCells(day2), "today is still open")
	s := snapshots.Get(dayKey(curDay - 1)).(*Snapshot)
	uassert.Equal(t, 3, s.Stitches)
	uassert.Equal(t, 2, s.Hands)
	uassert.Equal(t, 3, s.Total)
	uassert.Equal(t, 1, dayCount, "today's counter restarted")

	// day 3 is skipped entirely; day 2 is closed on day 4 through Checkpoint
	clothDay2 := pack()
	nextDay()
	day3 := dayLabel(today())
	nextDay()
	testing.SetRealm(testing.NewUserRealm(bob))
	uassert.True(t, Checkpoint(cross(cur)))
	uassert.False(t, Checkpoint(cross(cur)), "a day is cut only once")
	uassert.Equal(t, 2, SnapshotCount())
	uassert.Equal(t, clothDay2, SnapshotCells(day2))
	uassert.Equal(t, "", SnapshotCells(day3), "a day without stitches has no snapshot")

	// the old snapshot is immutable: later stitches do not change it
	place(cur, alice, 0, 0, 1)
	uassert.Equal(t, clothDay1, SnapshotCells(day1))
	uassert.Equal(t, byte('7'), SnapshotCells(day1)[0])

	// streaks: alice stitched day 1 and day 4 (not consecutive) -> 1
	uassert.Equal(t, 1, stitchers.Get(alice.String()).(*Stitcher).Streak)
	nextDay()
	testing.SetRealm(testing.NewUserRealm(alice))
	Place(cross(cur), 9, 9, 4) // day 5, consecutive with day 4
	uassert.Equal(t, 2, stitchers.Get(alice.String()).(*Stitcher).Streak)
	uassert.Equal(t, 3, SnapshotCount())

	// bad input to the lookup helper
	uassert.Equal(t, "", SnapshotCells("not-a-day"))
	uassert.Equal(t, "", SnapshotCells("1999-01-01"))

	// gnoweb pages
	arch := Render("archive")
	uassert.True(t, strings.Contains(arch, "Page 1 of 1"))
	uassert.True(t, strings.Index(arch, day2) < strings.Index(arch, day1), "newest first")
	uassert.True(t, strings.Contains(arch, ":day/"+day1+")"))
	d1 := Render("day/" + day1)
	uassert.True(t, strings.Contains(d1, "| 3 | 2 | 3 |"))
	uassert.True(t, strings.Contains(d1, day2+" →"), "link to the next archived day")
	uassert.False(t, strings.Contains(d1, "← "), "day 1 has no earlier day")
	uassert.True(t, strings.Contains(Render("day/"+day2), "← "+day1))
	uassert.True(t, strings.Contains(Render("day/"+day3), "No snapshot for this day"))
	uassert.True(t, strings.Contains(Render("day/garbage"), "Nothing is stitched at"))
	uassert.True(t, strings.Contains(Render("archive/2"), "Nothing is stitched at"))
	uassert.True(t, strings.Contains(Render("archive/0"), "Nothing is stitched at"))
}

func TestArchivePaging(cur realm, t *testing.T) {
	reset()
	days := archivePageSize*2 + 1
	for i := 0; i < days; i++ {
		testing.SetRealm(testing.NewUserRealm(alice))
		Place(cross(cur), i, 0, 5)
		nextDay()
	}
	testing.SetRealm(testing.NewUserRealm(alice))
	uassert.True(t, Checkpoint(cross(cur)))
	uassert.Equal(t, days, SnapshotCount())
	p1, p2, p3 := Render("archive"), Render("archive/2"), Render("archive/3")
	uassert.True(t, strings.Contains(p1, "Page 1 of 3"))
	uassert.Equal(t, archivePageSize, strings.Count(p1, ":day/"))
	uassert.Equal(t, archivePageSize, strings.Count(p2, ":day/"))
	uassert.Equal(t, 1, strings.Count(p3, ":day/"))
	uassert.True(t, strings.Contains(p1, "Older →") && !strings.Contains(p1, "← Newer"))
	uassert.True(t, strings.Contains(p2, "Older →") && strings.Contains(p2, "← Newer"))
	uassert.True(t, !strings.Contains(p3, "Older →") && strings.Contains(p3, "← Newer"))
	uassert.True(t, strings.Contains(Render("archive/4"), "Nothing is stitched at"))
}

// ---- SVG validity ----

// images extracts and decodes every data-URI SVG of a rendered page.
func images(t *testing.T, md string) []string {
	const pre = "(data:image/svg+xml;base64,"
	var out []string
	for {
		i := strings.Index(md, pre)
		if i < 0 {
			return out
		}
		md = md[i+len(pre):]
		j := strings.Index(md, ")")
		raw, err := base64.StdEncoding.DecodeString(md[:j])
		if err != nil {
			t.Fatalf("image is not valid base64: %v", err)
		}
		out = append(out, string(raw))
		md = md[j:]
	}
}

// checkSVG is a small well-formedness checker: one root <svg> with the SVG
// namespace, balanced tags, quoted attributes, and nothing but known elements.
func checkSVG(t *testing.T, s string) {
	if !strings.HasPrefix(s, `<svg xmlns="http://www.w3.org/2000/svg" `) || !strings.HasSuffix(s, "</svg>") {
		t.Fatalf("svg root is wrong: %.60s", s)
	}
	allowed := map[string]bool{"svg": true, "rect": true, "path": true, "g": true, "text": true}
	var stack []string
	i := 0
	for i < len(s) {
		if s[i] != '<' {
			if s[i] == '>' || s[i] == '&' || s[i] == '"' {
				t.Fatalf("stray %q in text at %d", s[i], i)
			}
			i++
			continue
		}
		j := strings.IndexByte(s[i:], '>')
		if j < 0 {
			t.Fatalf("unclosed tag at %d", i)
		}
		tag := s[i+1 : i+j]
		i += j + 1
		if strings.HasPrefix(tag, "/") {
			if len(stack) == 0 || stack[len(stack)-1] != tag[1:] {
				t.Fatalf("unbalanced closing tag </%s>", tag[1:])
			}
			stack = stack[:len(stack)-1]
			continue
		}
		self := strings.HasSuffix(tag, "/")
		if self {
			tag = tag[:len(tag)-1]
		}
		if strings.Count(tag, `"`)%2 != 0 || strings.Contains(tag, "<") {
			t.Fatalf("bad attribute quoting in <%s>", tag)
		}
		name := tag
		if k := strings.IndexByte(tag, ' '); k >= 0 {
			name = tag[:k]
		}
		if !allowed[name] {
			t.Fatalf("unexpected element <%s>", name)
		}
		if !self {
			stack = append(stack, name)
		}
	}
	if len(stack) != 0 {
		t.Fatalf("unclosed elements: %v", stack)
	}
}

// decode rebuilds the cloth from the picture's paths, so the test proves the
// SVG shows exactly the on-chain cells and not merely "some valid SVG".
func decode(t *testing.T, svg string) string {
	cells := []byte(strings.Repeat("0", Size*Size))
	rest := svg
	for {
		i := strings.Index(rest, `<path fill="`)
		if i < 0 {
			break
		}
		rest = rest[i+len(`<path fill="`):]
		hex := rest[:7]
		color := -1
		for k, p := range palette {
			if p == hex {
				color = k
			}
		}
		if color < 1 {
			t.Fatalf("path uses a colour outside the palette: %s", hex)
		}
		ds := strings.Index(rest, `d="`) + 3
		d := rest[ds : ds+strings.IndexByte(rest[ds:], '"')]
		for _, seg := range strings.Split(d, "z") {
			if seg == "" {
				continue
			}
			// "M<x> <y>h<w>v1h-<w>"
			sp := strings.IndexByte(seg, ' ')
			h := strings.IndexByte(seg, 'h')
			v := strings.IndexByte(seg, 'v')
			x, e1 := strconv.Atoi(seg[1:sp])
			y, e2 := strconv.Atoi(seg[sp+1 : h])
			w, e3 := strconv.Atoi(seg[h+1 : v])
			if e1 != nil || e2 != nil || e3 != nil || seg[v:] != "v1h-"+strconv.Itoa(w) {
				t.Fatalf("malformed path segment %q", seg)
			}
			x, y = x-ruler, y-ruler
			if x < 0 || y < 0 || w < 1 || x+w > Size || y >= Size {
				t.Fatalf("segment %q leaves the cloth", seg)
			}
			for k := 0; k < w; k++ {
				if cells[y*Size+x+k] != '0' {
					t.Fatalf("cell (%d,%d) is drawn twice", x+k, y)
				}
				cells[y*Size+x+k] = hexDigits[color]
			}
		}
	}
	return string(cells)
}

func TestRenderSVG(cur realm, t *testing.T) {
	reset()

	// empty cloth
	home := Render("")
	imgs := images(t, home)
	uassert.Equal(t, 1, len(imgs))
	checkSVG(t, imgs[0])
	uassert.Equal(t, strings.Repeat("0", Size*Size), decode(t, imgs[0]))
	uassert.True(t, strings.Contains(imgs[0], `viewBox="0 0 34 34"`))
	uassert.True(t, strings.Contains(imgs[0], `shape-rendering="crispEdges"`))
	uassert.False(t, strings.Contains(imgs[0], "stroke=\"#ffffff\""), "no highlight on an empty cloth")
	uassert.True(t, strings.Contains(home, "The cloth is empty"))

	// a busy cloth: a deterministic pattern using all 16 colours and long runs
	for y := 0; y < Size; y++ {
		var b strings.Builder
		for x := 0; x < Size; x++ {
			b.WriteByte(hexDigits[(x/3+y*5)%PaletteSize])
		}
		rows[y] = b.String()
	}
	place(cur, alice, 31, 0, 6)
	place(cur, bob, 0, 31, 13)
	home = Render("")
	imgs = images(t, home)
	for _, im := range imgs {
		checkSVG(t, im)
	}
	uassert.Equal(t, pack(), decode(t, imgs[0]), "the picture must equal the on-chain cells")
	uassert.True(t, strings.Contains(imgs[0], `<rect x="2" y="33" width="1" height="1" fill="none" stroke="#ffffff"`), "latest stitch is outlined")
	uassert.True(t, len(imgs[0]) < 16000, "svg stays small: "+strconv.Itoa(len(imgs[0])))
	uassert.True(t, strings.Contains(home, "**frost** at (0, 31)"))

	// worst case for size: a checkerboard has no runs at all
	for y := 0; y < Size; y++ {
		var b strings.Builder
		for x := 0; x < Size; x++ {
			b.WriteByte(hexDigits[1+(x+y)%15])
		}
		rows[y] = b.String()
	}
	worst := clothSVG(rows, 544, -1, -1)
	checkSVG(t, worst)
	uassert.Equal(t, pack(), decode(t, worst))
	uassert.True(t, len(worst) < 16000, "worst-case svg: "+strconv.Itoa(len(worst)))

	// every page renders, and every image on every page is well-formed
	nextDay()
	place(cur, carol, 5, 5, 3)
	pages := []string{"", "board", "stats", "palette", "archive", "archive/1",
		"day/" + dayLabel(curDay-1), "stitcher/" + alice.String(), "stitcher/nobody", "no/such/page"}
	for _, p := range pages {
		out := Render(p)
		uassert.True(t, strings.HasPrefix(out, "# Hearthstitch"), "page "+p)
		for _, im := range images(t, out) {
			checkSVG(t, im)
		}
	}
	uassert.Equal(t, PaletteSize, len(images(t, Render("palette"))))
	uassert.Equal(t, 2, len(images(t, Render("stats"))))

	// the archived picture equals the archived cells
	dayImgs := images(t, Render("day/"+dayLabel(curDay-1)))
	uassert.Equal(t, SnapshotCells(dayLabel(curDay-1)), decode(t, dayImgs[0]))
}

func TestRenderHomeForm(cur realm, t *testing.T) {
	reset()
	home := Render("")
	uassert.Equal(t, "gno.land/r/g1ehtav8lrn8aw8fg2dcwr93ey4ulawvd5akf4mk/hearthstitch", pkgPath)
	uassert.True(t, strings.Contains(home, "[Leaderboard](/r/g1ehtav8lrn8aw8fg2dcwr93ey4ulawvd5akf4mk/hearthstitch:board)"))
	uassert.True(t, strings.Contains(home, "[Cloth](/r/g1ehtav8lrn8aw8fg2dcwr93ey4ulawvd5akf4mk/hearthstitch)"))
	uassert.True(t, strings.Contains(home, "-pkgpath gno.land/r/g1ehtav8lrn8aw8fg2dcwr93ey4ulawvd5akf4mk/hearthstitch -func Place"))
	uassert.True(t, strings.Contains(home, `<gno-form exec="Place">`))
	uassert.True(t, strings.Contains(home, `<gno-input name="x" type="number"`))
	uassert.True(t, strings.Contains(home, `<gno-input name="y" type="number"`))
	uassert.Equal(t, PaletteSize, strings.Count(home, `<gno-select name="color"`))
	uassert.True(t, strings.Contains(home, "</gno-form>"))
	for _, p := range []string{":board)", ":stats)", ":palette)", ":archive)"} {
		uassert.True(t, strings.Contains(home, p), "home links to "+p)
	}
}

func TestStitcherPageAndSanitize(cur realm, t *testing.T) {
	reset()
	place(cur, alice, 1, 2, 14)
	page := Render("stitcher/" + alice.String())
	uassert.True(t, strings.Contains(page, "`"+alice.String()+"`"))
	uassert.True(t, strings.Contains(page, "| 1 | 1 d |"))
	uassert.True(t, strings.Contains(page, "cooling, 60s"))
	wait(CooldownSeconds)
	uassert.True(t, strings.Contains(Render("stitcher/"+alice.String()), "| ready |"))

	// hostile paths cannot inject markdown or html into the page
	evil := Render("stitcher/<script>alert(1)</script>](http://x)")
	uassert.False(t, strings.Contains(evil, "<script>"))
	uassert.False(t, strings.Contains(evil, "]("+"http"))
	evil = Render("x\n# pwned [a](b)")
	uassert.False(t, strings.Contains(evil, "# pwned"))
}

func TestPackUnpack(t *testing.T) {
	reset()
	setCell(0, 0, 15)
	setCell(31, 0, 1)
	setCell(0, 31, 2)
	setCell(17, 9, 10)
	p := pack()
	uassert.Equal(t, Size*Size, len(p))
	u := unpack(p)
	for y := 0; y < Size; y++ {
		uassert.Equal(t, rows[y], u[y])
	}
	uassert.Equal(t, 10, colorAt(u, 17, 9))
	for i := 0; i < PaletteSize; i++ {
		uassert.Equal(t, i, hexVal(hexDigits[i]))
		uassert.Equal(t, 7, len(palette[i]))
		uassert.True(t, paletteNames[i] != "")
	}
}

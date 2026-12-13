extends RefCounted
## Writes a TrueType font file from an embedded SWF font (SWFFile.get_font: DefineFont2 / DefineFont3), for the mod
## converter (FlashSwfMod): Flash's glyph outlines are quadratic curves like TrueType's, so they go over as they are
## (y flipped, scaled to 1024 units per em). Ascent, descent and advances come from the font's layout, so lines and
## words take the room they took in Flash. Only what Godot (FreeType) needs to draw text: no hinting, kerning or
## glyph names.

const UPM := 1024
## The most SWF glyphs written: with .notdef, 65535, the most a font can count.
const MAX_GLYPHS := 65534


## The font file, or empty when the font has no glyphs.
static func build(font: Dictionary) -> PackedByteArray:
	var codes: PackedInt32Array = font.get("codes", PackedInt32Array())
	var glyphs: Array = font.get("glyphs", [])
	if codes.is_empty() or glyphs.size() != codes.size():
		return PackedByteArray()
	if glyphs.size() > MAX_GLYPHS:   # (the glyph count is 16 bits, .notdef included)
		codes = codes.slice(0, MAX_GLYPHS)
		glyphs = glyphs.slice(0, MAX_GLYPHS)
	var k: float = UPM / float(font.get("em", 1024.0))
	var advances: PackedFloat32Array = font.get("advances", PackedFloat32Array())
	var bold: bool = font.get("bold", false)
	var italic: bool = font.get("italic", false)

	# glyph 0 is .notdef (empty); glyph i + 1 is the SWF's glyph i
	var glyf := StreamPeerBuffer.new()
	glyf.big_endian = true
	var loca := PackedInt32Array([0, 0])   # (.notdef: empty)
	var metrics: Array = [[UPM / 2, 0]]   # [advance, left side bearing] per glyph
	var lo := Vector2i(32767, 32767)
	var hi := Vector2i(-32768, -32768)
	var max_points := 0
	var max_contours := 0
	for i in glyphs.size():
		var contours := _contours(glyphs[i], k)
		var b := _bounds(contours)
		var adv := roundi(advances[i] * k) if i < advances.size() else (b.end.x + UPM / 10 if not contours.is_empty() else UPM / 3)
		metrics.append([maxi(0, adv), b.position.x if not contours.is_empty() else 0])
		if not contours.is_empty():
			lo = Vector2i(mini(lo.x, b.position.x), mini(lo.y, b.position.y))
			hi = Vector2i(maxi(hi.x, b.end.x), maxi(hi.y, b.end.y))
			var points := 0
			for c in contours:
				points += c.size()
			max_points = maxi(max_points, points)
			max_contours = maxi(max_contours, contours.size())
			_write_glyph(glyf, contours, b)
		loca.append(glyf.get_position())
	if hi.x < lo.x:
		lo = Vector2i.ZERO
		hi = Vector2i.ZERO
	var n := glyphs.size() + 1
	var ascent := roundi(float(font["ascent"]) * k) if font.has("ascent") else hi.y
	var descent := roundi(float(font["descent"]) * k) if font.has("descent") else -lo.y
	var leading := roundi(float(font.get("leading", 0.0)) * k)
	var adv_max := 0
	for m in metrics:
		adv_max = maxi(adv_max, m[0])

	var tables := {}
	tables["glyf"] = glyf.data_array
	var lb := _buf()
	for off in loca:
		lb.put_u32(off)
	tables["loca"] = lb.data_array
	var hm := _buf()
	for m in metrics:
		hm.put_u16(m[0])
		hm.put_16(m[1])
	tables["hmtx"] = hm.data_array
	tables["head"] = _head(lo, hi, bold, italic)
	tables["hhea"] = _hhea(ascent, descent, leading, adv_max, lo, hi, n)
	tables["maxp"] = _maxp(n, max_points, max_contours)
	tables["OS/2"] = _os2(ascent, descent, leading, bold, italic, codes, adv_max)
	tables["cmap"] = _cmap(codes)
	tables["name"] = _name(str(font.get("name", "")), bold, italic)
	tables["post"] = _post()
	return _assemble(tables)


## The glyph's records (SWFFile.get_font) as contours of [x, y, on curve] in font units, y up.
static func _contours(recs: PackedFloat32Array, k: float) -> Array:
	var out: Array = []
	var cur: Array = []
	var pen := Vector2i.ZERO
	var i := 0
	var pt := func(x: float, y: float) -> Vector2i: return Vector2i(roundi(x * k), roundi(-y * k))
	while i < recs.size():
		var kind := int(recs[i])
		if kind == 0:
			if cur.size() >= 3:
				out.append(cur)
			pen = pt.call(recs[i + 1], recs[i + 2])
			cur = [[pen, true]]
			i += 3
		elif kind == 1:
			if cur.is_empty():
				cur = [[pen, true]]
			pen = pt.call(recs[i + 1], recs[i + 2])
			cur.append([pen, true])
			i += 3
		else:
			if cur.is_empty():
				cur = [[pen, true]]
			cur.append([pt.call(recs[i + 1], recs[i + 2]), false])
			pen = pt.call(recs[i + 3], recs[i + 4])
			cur.append([pen, true])
			i += 5
	if cur.size() >= 3:
		out.append(cur)
	for c in out:   # (TrueType closes a contour itself)
		if c.size() > 1 and c[-1][1] and c[-1][0] == c[0][0]:
			c.pop_back()
	return out.filter(func(c): return c.size() >= 3)


static func _bounds(contours: Array) -> Rect2i:
	var lo := Vector2i(32767, 32767)
	var hi := Vector2i(-32768, -32768)
	for c in contours:
		for p in c:
			lo = Vector2i(mini(lo.x, p[0].x), mini(lo.y, p[0].y))
			hi = Vector2i(maxi(hi.x, p[0].x), maxi(hi.y, p[0].y))
	return Rect2i(lo, hi - lo) if not contours.is_empty() else Rect2i()


## A simple glyph: every coordinate a 16-bit delta, no flag repeats (larger, but plain).
static func _write_glyph(b: StreamPeerBuffer, contours: Array, r: Rect2i) -> void:
	b.put_16(contours.size())
	b.put_16(r.position.x)
	b.put_16(r.position.y)
	b.put_16(r.end.x)
	b.put_16(r.end.y)
	var end := -1
	for c in contours:
		end += c.size()
		b.put_u16(end)
	b.put_u16(0)   # no instructions
	for c in contours:
		for p in c:
			b.put_u8(1 if p[1] else 0)
	var prev := 0
	for c in contours:
		for p in c:
			b.put_16(p[0].x - prev)
			prev = p[0].x
	prev = 0
	for c in contours:
		for p in c:
			b.put_16(p[0].y - prev)
			prev = p[0].y
	while b.get_position() % 4 != 0:
		b.put_u8(0)


static func _buf() -> StreamPeerBuffer:
	var b := StreamPeerBuffer.new()
	b.big_endian = true
	return b


static func _head(lo: Vector2i, hi: Vector2i, bold: bool, italic: bool) -> PackedByteArray:
	var b := _buf()
	b.put_u32(0x00010000)
	b.put_u32(0x00010000)   # font revision
	b.put_u32(0)            # checksum adjustment (set by _assemble)
	b.put_u32(0x5F0F3CF5)
	b.put_u16(0x0003)       # baseline at y 0, left side bearing at x 0
	b.put_u16(UPM)
	b.put_u64(0)
	b.put_u64(0)
	b.put_16(lo.x)
	b.put_16(lo.y)
	b.put_16(hi.x)
	b.put_16(hi.y)
	b.put_u16((1 if bold else 0) | (2 if italic else 0))
	b.put_u16(8)
	b.put_16(2)
	b.put_16(1)   # long loca offsets
	b.put_16(0)
	return b.data_array


static func _hhea(ascent: int, descent: int, leading: int, adv_max: int, lo: Vector2i, hi: Vector2i, n: int) -> PackedByteArray:
	var b := _buf()
	b.put_u32(0x00010000)
	b.put_16(ascent)
	b.put_16(-descent)
	b.put_16(leading)
	b.put_u16(adv_max)
	b.put_16(lo.x)
	b.put_16(0)
	b.put_16(hi.x)
	b.put_16(1)
	b.put_16(0)
	b.put_16(0)
	for i in 4:
		b.put_16(0)
	b.put_16(0)
	b.put_u16(n)
	return b.data_array


static func _maxp(n: int, points: int, contours: int) -> PackedByteArray:
	var b := _buf()
	b.put_u32(0x00010000)
	b.put_u16(n)
	b.put_u16(points)
	b.put_u16(contours)
	b.put_u16(0)
	b.put_u16(0)
	b.put_u16(2)
	for i in 8:
		b.put_u16(0)
	return b.data_array


static func _os2(ascent: int, descent: int, leading: int, bold: bool, italic: bool, codes: PackedInt32Array, adv_max: int) -> PackedByteArray:
	var b := _buf()
	b.put_u16(4)
	b.put_16(adv_max / 2)
	b.put_u16(700 if bold else 400)
	b.put_u16(5)
	b.put_u16(0)   # installable embedding
	for v in [UPM / 2, UPM / 2, 0, UPM / 10, UPM / 2, UPM / 2, 0, UPM / 3, UPM / 20, UPM / 4]:
		b.put_16(v)   # sub- / superscript sizes and offsets, strikeout size and position
	b.put_16(0)
	for i in 10:
		b.put_u8(0)   # panose
	for i in 4:
		b.put_u32(0)
	b.put_data("SDTG".to_ascii_buffer())
	b.put_u16((1 if italic else 0) | (0x20 if bold else 0) | (0x40 if not bold and not italic else 0))
	var first := 0xFFFF
	var last := 0
	for c in codes:
		first = mini(first, c)
		last = maxi(last, c)
	b.put_u16(first)
	b.put_u16(mini(last, 0xFFFF))
	b.put_16(ascent)
	b.put_16(-descent)
	b.put_16(leading)
	b.put_u16(maxi(0, ascent))
	b.put_u16(maxi(0, descent))
	b.put_u32(1)
	b.put_u32(0)
	b.put_16(ascent / 2)
	b.put_16(ascent * 7 / 10)
	b.put_u16(0)
	b.put_u16(32)
	b.put_u16(0)
	return b.data_array


## Format 4 (the codes are 16-bit): a segment per run of codes whose glyphs follow each other (SWF fonts list their
## codes in order, so a big font is a few runs), the glyph reached by the run's delta. (A segment per code would
## overflow the table's 16-bit length past ~8190 codes, a CJK font's.)
static func _cmap(codes: PackedInt32Array) -> PackedByteArray:
	var map := {}
	for i in codes.size():
		if codes[i] < 0xFFFF and not map.has(codes[i]):
			map[codes[i]] = i + 1
	var keys := map.keys()
	keys.sort()
	var runs: Array = []   # [first code, last code, delta]
	for c in keys:
		var d: int = (map[c] - c) & 0xFFFF
		if not runs.is_empty() and runs[-1][1] == c - 1 and runs[-1][2] == d:
			runs[-1][1] = c
		else:
			runs.append([c, c, d])
	var seg := runs.size() + 1
	var p := 1
	var sel := 0
	while p * 2 <= seg:
		p *= 2
		sel += 1
	var sub := _buf()
	sub.put_u16(4)
	sub.put_u16(16 + seg * 8)
	sub.put_u16(0)
	sub.put_u16(seg * 2)
	sub.put_u16(p * 2)
	sub.put_u16(sel)
	sub.put_u16(seg * 2 - p * 2)
	for r in runs:
		sub.put_u16(r[1])   # end codes
	sub.put_u16(0xFFFF)
	sub.put_u16(0)
	for r in runs:
		sub.put_u16(r[0])   # start codes
	sub.put_u16(0xFFFF)
	for r in runs:
		sub.put_u16(r[2])
	sub.put_u16(1)
	for i in seg:
		sub.put_u16(0)
	var b := _buf()
	b.put_u16(0)
	b.put_u16(2)
	for plat in [[0, 3], [3, 1]]:   # Unicode BMP, Windows BMP: the same table
		b.put_u16(plat[0])
		b.put_u16(plat[1])
		b.put_u32(20)
	b.put_data(sub.data_array)
	return b.data_array


static func _name(family: String, bold: bool, italic: bool) -> PackedByteArray:
	if family.strip_edges() == "":
		family = "SWF font"
	var style := "Bold Italic" if bold and italic else "Bold" if bold else "Italic" if italic else "Regular"
	var ps := ""
	for ch in (family + "-" + style):
		if ch.unicode_at(0) > 32 and ch.unicode_at(0) < 127 and not ch in "[](){}<>/%":
			ps += ch
	var entries := [[1, family], [2, style], [4, family + " " + style], [6, ps]]
	var strings := PackedByteArray()
	var b := _buf()
	b.put_u16(0)
	b.put_u16(entries.size())
	b.put_u16(6 + 12 * entries.size())
	for e in entries:
		var s := _utf16be(e[1])
		b.put_u16(3)
		b.put_u16(1)
		b.put_u16(0x409)
		b.put_u16(e[0])
		b.put_u16(s.size())
		b.put_u16(strings.size())
		strings.append_array(s)
	b.put_data(strings)
	return b.data_array


static func _utf16be(s: String) -> PackedByteArray:
	var out := PackedByteArray()
	var le := s.to_utf16_buffer()
	for i in range(0, le.size() - 1, 2):
		out.append(le[i + 1])
		out.append(le[i])
	return out


static func _post() -> PackedByteArray:
	var b := _buf()
	b.put_u32(0x00030000)
	b.put_u32(0)
	b.put_16(-UPM / 10)
	b.put_16(UPM / 20)
	for i in 5:
		b.put_u32(0)
	return b.data_array


## The table directory and the tables (each padded to 4 bytes), with the checksums.
static func _assemble(tables: Dictionary) -> PackedByteArray:
	var tags := tables.keys()
	tags.sort()
	var n := tags.size()
	var p := 1
	var sel := 0
	while p * 2 <= n:
		p *= 2
		sel += 1
	var out := _buf()
	out.put_u32(0x00010000)
	out.put_u16(n)
	out.put_u16(p * 16)
	out.put_u16(sel)
	out.put_u16(n * 16 - p * 16)
	var offset := 12 + 16 * n
	var head_at := 0
	for t in tags:
		var data: PackedByteArray = tables[t]
		out.put_data((t as String).to_ascii_buffer())
		out.put_u32(_checksum(data))
		out.put_u32(offset)
		out.put_u32(data.size())
		if t == "head":
			head_at = offset
		offset += (data.size() + 3) / 4 * 4
	for t in tags:
		var data: PackedByteArray = tables[t]
		out.put_data(data)
		while out.get_position() % 4 != 0:
			out.put_u8(0)
	var bytes := out.data_array
	var adj := (0xB1B0AFBA - _checksum(bytes)) & 0xFFFFFFFF
	bytes[head_at + 8] = (adj >> 24) & 0xFF
	bytes[head_at + 9] = (adj >> 16) & 0xFF
	bytes[head_at + 10] = (adj >> 8) & 0xFF
	bytes[head_at + 11] = adj & 0xFF
	return bytes


static func _checksum(data: PackedByteArray) -> int:
	var sum := 0
	var i := 0
	while i < data.size():
		var w := 0
		for j in 4:
			w = (w << 8) | (data[i + j] if i + j < data.size() else 0)
		sum = (sum + w) & 0xFFFFFFFF
		i += 4
	return sum

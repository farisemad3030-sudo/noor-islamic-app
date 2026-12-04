#!/usr/bin/env python3
"""
Extracts pixel-exact normalized [0..1] Ayah line bounding boxes directly from
the bundled KFGQPC 1441H Mushaf PNG pages (`assets/mushaf/p001.png .. p604.png`)
by detecting every green Ayah-end medallion (6,236 / 6,236) and Surah header
banner directly from the PNG pixels, and writes them into the `mushaf_ayah_box`
table in `assets/data/mushaf_layout.db`.
"""

import sqlite3
import time
from collections import deque
from PIL import Image

STD_FRAME_LEFT = 0.0762
STD_FRAME_RIGHT = 0.9238
STD_FRAME_TOP = 0.0890
STD_FRAME_BOTTOM = 0.9188
STD_ROW_HEIGHT = (STD_FRAME_BOTTOM - STD_FRAME_TOP) / 15.0

# Opening medallion calibrated bands for pages 1 and 2 (583x800)
PAGE1_BANDS = {
    2: (0.313, 0.028, 0.278, 0.722),
    3: (0.372, 0.029, 0.212, 0.788),
    4: (0.439, 0.030, 0.144, 0.856),
    5: (0.505, 0.030, 0.144, 0.856),
    6: (0.568, 0.030, 0.158, 0.842),
    7: (0.639, 0.030, 0.220, 0.780),
    8: (0.706, 0.028, 0.329, 0.671),
}

PAGE2_BANDS = {
    3: (0.366, 0.030, 0.212, 0.788),
    4: (0.433, 0.030, 0.144, 0.856),
    5: (0.501, 0.030, 0.144, 0.856),
    6: (0.568, 0.030, 0.158, 0.842),
    7: (0.634, 0.030, 0.220, 0.780),
    8: (0.709, 0.028, 0.310, 0.690),
}


def extract_masks(im):
    W, H = im.size
    pal = list(im.getpalette()) + [0] * (768 - len(im.getpalette()))
    trns = im.info.get("transparency", b"")
    if isinstance(trns, int):
        trns_list = [255] * 256
        trns_list[trns] = 0
    else:
        trns_list = list(trns) + [255] * (256 - len(trns))

    is_green_tbl = bytes(
        1
        if (
            trns_list[i] > 100
            and (pal[i * 3 + 1] - pal[i * 3]) > 15
            and (pal[i * 3 + 1] - pal[i * 3 + 2]) > 5
        )
        else 0
        for i in range(256)
    )
    is_ink_tbl = bytes(
        1
        if (
            trns_list[i] > 100
            and pal[i * 3] < 80
            and pal[i * 3 + 1] < 80
            and pal[i * 3 + 2] < 80
        )
        else 0
        for i in range(256)
    )
    raw = im.tobytes()
    return raw.translate(is_green_tbl), raw.translate(is_ink_tbl)


def find_green_components(green_mask, W, H, x0, x1, y0, y1):
    visited = bytearray(W * H)
    medallions = []
    headers = []
    for y in range(y0, y1):
        row_off = y * W
        for x in range(x0, x1):
            idx = row_off + x
            if not green_mask[idx] or visited[idx]:
                continue
            q = deque([idx])
            visited[idx] = 1
            minx = maxx = x
            miny = maxy = y
            cnt = 0
            while q:
                ci = q.popleft()
                cnt += 1
                cy, cx = divmod(ci, W)
                if cx < minx:
                    minx = cx
                if cx > maxx:
                    maxx = cx
                if cy < miny:
                    miny = cy
                if cy > maxy:
                    maxy = cy
                if cx + 1 < x1 and green_mask[ci + 1] and not visited[ci + 1]:
                    visited[ci + 1] = 1
                    q.append(ci + 1)
                if cx - 1 >= x0 and green_mask[ci - 1] and not visited[ci - 1]:
                    visited[ci - 1] = 1
                    q.append(ci - 1)
                if cy + 1 < y1 and green_mask[ci + W] and not visited[ci + W]:
                    visited[ci + W] = 1
                    q.append(ci + W)
                if cy - 1 >= y0 and green_mask[ci - W] and not visited[ci - W]:
                    visited[ci - W] = 1
                    q.append(ci - W)
            bw = maxx - minx + 1
            bh = maxy - miny + 1
            if bw > W * 0.35 and 20 <= bh <= 110:
                headers.append((minx, miny, maxx, maxy))
            elif 15 <= bw <= 65 and 20 <= bh <= 75 and cnt >= 200:
                medallions.append((minx, miny, maxx, maxy))
    return medallions, headers


def row_ink_bounds(ink_mask, green_mask, W, H, y_top_px, y_bot_px, x_min_px, x_max_px):
    """Returns (min_x, max_x, ink_pixel_count) inside [y_top_px..y_bot_px, x_min_px..x_max_px]."""
    pad_y = max(2, int((y_bot_px - y_top_px) * 0.12))
    ys = max(0, y_top_px + pad_y)
    ye = min(H, y_bot_px - pad_y)
    minx = x_max_px
    maxx = x_min_px
    ink_cnt = 0
    for y in range(ys, ye):
        off = y * W
        for x in range(x_min_px, x_max_px):
            i = off + x
            if ink_mask[i] or green_mask[i]:
                if x < minx:
                    minx = x
                if x > maxx:
                    maxx = x
                if ink_mask[i]:
                    ink_cnt += 1
    if minx > maxx:
        return x_min_px, x_max_px, 0
    return minx, maxx, ink_cnt


def count_ink_left_of(ink_mask, W, H, y_top_px, y_bot_px, x_min_px, x_limit_px):
    if x_limit_px <= x_min_px + 4:
        return 0
    pad_y = max(2, int((y_bot_px - y_top_px) * 0.14))
    ys = max(0, y_top_px + pad_y)
    ye = min(H, y_bot_px - pad_y)
    cnt = 0
    for y in range(ys, ye):
        off = y * W
        for x in range(x_min_px, x_limit_px):
            if ink_mask[off + x]:
                cnt += 1
                if cnt >= 30:
                    return cnt
    return cnt


def build_page_boxes(page, im, ending_ayahs, trailing_ayah, prev_page_ended_with_header):
    W, H = im.size
    green_mask, ink_mask = extract_masks(im)

    if page <= 2:
        bands = PAGE1_BANDS if page == 1 else PAGE2_BANDS
        x0, x1 = int(W * 0.12), int(W * 0.88)
        y0, y1 = int(H * 0.25), int(H * 0.78)
        meds, _ = find_green_components(green_mask, W, H, x0, x1, y0, y1)
        assert len(meds) == len(ending_ayahs), f"p{page}: {len(meds)} != {len(ending_ayahs)}"

        band_rows = sorted(bands.keys())

        def snap_band(med):
            cy = (med[1] + med[3]) * 0.5 / H
            return min(band_rows, key=lambda r: abs(cy - bands[r][0]))

        med_records = []
        for m in meds:
            r = snap_band(m)
            cx = (m[0] + m[2]) * 0.5
            med_records.append((r, -cx, m))
        med_records.sort()

        boxes = []
        cur_row_idx = 0
        cur_row = band_rows[cur_row_idx]
        cur_right = bands[cur_row][3]

        for (sura, aya), (med_row, _, m) in zip(ending_ayahs, med_records):
            med_minx_n = max(bands[med_row][2], (m[0] - 2) / W)
            while cur_row < med_row:
                yc, hh, xl, xr = bands[cur_row]
                v_in = hh * 0.06
                boxes.append((page, cur_row, sura, aya, xl, yc - hh + v_in, cur_right, yc + hh - v_in))
                cur_row_idx += 1
                cur_row = band_rows[cur_row_idx]
                cur_right = bands[cur_row][3]
            yc, hh, xl, xr = bands[med_row]
            v_in = hh * 0.06
            boxes.append((page, med_row, sura, aya, med_minx_n, yc - hh + v_in, cur_right, yc + hh - v_in))
            # Check if more ink exists to the left of medallion on med_row
            left_ink = count_ink_left_of(
                ink_mask, W, H,
                int((yc - hh) * H), int((yc + hh) * H),
                int(xl * W), m[0] - 4
            )
            if left_ink >= 25:
                cur_right = med_minx_n
            else:
                if cur_row_idx + 1 < len(band_rows):
                    cur_row_idx += 1
                    cur_row = band_rows[cur_row_idx]
                    cur_right = bands[cur_row][3]
        return boxes, False

    # Standard 15-line pages 3..604
    x0, x1 = int(W * 0.068), int(W * 0.932)
    y0, y1 = int(H * 0.084), int(H * 0.922)
    meds, headers = find_green_components(green_mask, W, H, x0, x1, y0, y1)
    assert len(meds) == len(ending_ayahs), f"p{page}: {len(meds)} != {len(ending_ayahs)}"

    def row_y_px(r):
        yt = STD_FRAME_TOP + (r - 1) * STD_ROW_HEIGHT
        yb = yt + STD_ROW_HEIGHT
        return int(yt * H), int(yb * H), yt, yb

    def snap_row(y_center_px):
        yn = y_center_px / H
        r = int(round((yn - STD_FRAME_TOP) / STD_ROW_HEIGHT - 0.5)) + 1
        return max(1, min(15, r))

    header_rows = sorted({snap_row((h[1] + h[3]) * 0.5) for h in headers})
    ends_with_header = 15 in header_rows

    # Compute ink bounds for every row 1..15
    row_bounds = {}
    for r in range(1, 16):
        yt_px, yb_px, yt_n, yb_n = row_y_px(r)
        ix0, ix1, icnt = row_ink_bounds(
            ink_mask, green_mask, W, H,
            yt_px, yb_px,
            int(STD_FRAME_LEFT * W), int(STD_FRAME_RIGHT * W)
        )
        xl_n = max(STD_FRAME_LEFT, (ix0 - 4) / W)
        xr_n = min(STD_FRAME_RIGHT, (ix1 + 4) / W)
        row_bounds[r] = (xl_n, xr_n, yt_n, yb_n, yt_px, yb_px, icnt)

    # Identify Basmala rows: row right after a header row (except Surah 9 At-Tawbah)
    # Also if previous page ended with a header on line 15, line 1 of this page is Basmala (unless sura==9)
    first_new_sura_by_header_order = [
        s for (s, a) in (ending_ayahs + ([trailing_ayah] if trailing_ayah else [])) if a == 1
    ]
    # Deduplicate preserving order
    seen_s = set()
    new_suras = []
    for s in first_new_sura_by_header_order:
        if s not in seen_s:
            seen_s.add(s)
            new_suras.append(s)

    basmala_rows = set()
    hdr_sura_idx = 0
    if prev_page_ended_with_header:
        # First new sura on this page had its header on line 15 of previous page
        if new_suras and new_suras[0] != 9:
            basmala_rows.add(1)
        hdr_sura_idx = 1

    # Match remaining header rows on this page (excluding row 15 which belongs to next page)
    for hr in header_rows:
        if hr == 15:
            continue
        sura_for_hdr = new_suras[hdr_sura_idx] if hdr_sura_idx < len(new_suras) else -1
        hdr_sura_idx += 1
        if sura_for_hdr != 9 and hr + 1 <= 15:
            basmala_rows.add(hr + 1)

    skip_rows = set(header_rows) | basmala_rows

    def next_text_row(r):
        nr = r
        while nr <= 15 and (nr in skip_rows or row_bounds[nr][6] < 20):
            nr += 1
        return nr

    # Sort medallions top-to-bottom by row, then right-to-left by center X
    med_records = []
    for m in meds:
        r = snap_row((m[1] + m[3]) * 0.5)
        cx = (m[0] + m[2]) * 0.5
        med_records.append((r, -cx, m))
    med_records.sort()

    boxes = []
    cur_row = next_text_row(1)
    cur_right = row_bounds[cur_row][1] if cur_row <= 15 else STD_FRAME_RIGHT

    v_pad_frac = 0.045

    for idx_a, ((sura, aya), (med_row, _, m)) in enumerate(zip(ending_ayahs, med_records)):
        # If starting a new surah (aya == 1) and cur_row is before its header/basmala, advance past them
        if cur_row in skip_rows:
            cur_row = next_text_row(cur_row)
            if cur_row <= 15:
                cur_right = row_bounds[cur_row][1]

        med_minx_n = max(row_bounds[med_row][0], (m[0] - 3) / W)

        # Guard: if cur_row somehow jumped past med_row (should never happen), clamp
        if cur_row > med_row:
            cur_row = med_row
            cur_right = row_bounds[med_row][1]

        while cur_row < med_row:
            if cur_row not in skip_rows and row_bounds[cur_row][6] >= 20:
                xl, xr, yt, yb, _, _, _ = row_bounds[cur_row]
                vi = (yb - yt) * v_pad_frac
                boxes.append((page, cur_row, sura, aya, xl, yt + vi, cur_right, yb - vi))
            cur_row += 1
            while cur_row < med_row and (cur_row in skip_rows or row_bounds[cur_row][6] < 20):
                cur_row += 1
            cur_right = row_bounds[cur_row][1]

        xl, xr, yt, yb, yt_px, yb_px, _ = row_bounds[med_row]
        vi = (yb - yt) * v_pad_frac
        # Ensure min_x < max_x cleanly
        left_n = min(med_minx_n, cur_right - 0.015)
        boxes.append((page, med_row, sura, aya, left_n, yt + vi, cur_right, yb - vi))

        # Check if another ayah begins on the SAME row to the left of this medallion
        # Note: if next ayah is aya==1 of a new surah, it CANNOT share this row!
        next_is_new_sura = False
        if idx_a + 1 < len(ending_ayahs):
            next_is_new_sura = (ending_ayahs[idx_a + 1][1] == 1)
        elif trailing_ayah is not None:
            next_is_new_sura = (trailing_ayah[1] == 1)

        left_ink = 0
        if not next_is_new_sura:
            left_ink = count_ink_left_of(
                ink_mask, W, H, yt_px, yb_px,
                int(STD_FRAME_LEFT * W), m[0] - 4
            )
        if left_ink >= 25:
            cur_right = left_n
        else:
            cur_row = next_text_row(med_row + 1)
            if cur_row <= 15:
                cur_right = row_bounds[cur_row][1]

    # Handle trailing partial ayah continuing to page+1
    if trailing_ayah is not None:
        tsura, taya = trailing_ayah
        while cur_row <= 15:
            if cur_row not in skip_rows and row_bounds[cur_row][6] >= 20:
                xl, xr, yt, yb, _, _, _ = row_bounds[cur_row]
                vi = (yb - yt) * v_pad_frac
                boxes.append((page, cur_row, tsura, taya, xl, yt + vi, cur_right, yb - vi))
            cur_row += 1
            if cur_row <= 15:
                cur_right = row_bounds[cur_row][1]

    return boxes, ends_with_header


def main():
    t0 = time.time()
    conn = sqlite3.connect("assets/data/mushaf_layout.db")

    # Build per-page ending ayahs and trailing partial ayahs from mushaf_token
    ending_by_page = {}
    for p, s, a in conn.execute(
        "SELECT page_number, sura, aya FROM mushaf_token WHERE char_type='end' ORDER BY page_number, sura, aya"
    ):
        ending_by_page.setdefault(p, []).append((s, a))

    distinct_by_page = {}
    for p, s, a in conn.execute(
        "SELECT DISTINCT page_number, sura, aya FROM mushaf_token ORDER BY page_number, sura, aya"
    ):
        distinct_by_page.setdefault(p, []).append((s, a))

    all_boxes = []
    prev_ended_hdr = False
    for p in range(1, 605):
        im = Image.open(f"assets/mushaf/p{p:03d}.png")
        ends = ending_by_page.get(p, [])
        all_ayahs = distinct_by_page.get(p, [])
        trailing = None
        if all_ayahs and (not ends or all_ayahs[-1] != ends[-1]):
            trailing = all_ayahs[-1]
        page_boxes, ended_hdr = build_page_boxes(p, im, ends, trailing, prev_ended_hdr)
        all_boxes.extend(page_boxes)
        prev_ended_hdr = ended_hdr

    # Verify EVERY SINGLE ONE of the 6,236 ayahs has at least 1 valid box!
    covered_ayahs = {(s, a) for (_, _, s, a, *_) in all_boxes}
    bad_boxes = [b for b in all_boxes if not (0.0 <= b[4] < b[6] <= 1.0 and 0.0 <= b[5] < b[7] <= 1.0)]
    print(f"Generated {len(all_boxes)} pixel-exact ayah boxes across 604 pages in {time.time()-t0:.1f}s")
    print(f"Unique ayahs covered: {len(covered_ayahs)} / 6236")
    print(f"Invalid geometry boxes: {len(bad_boxes)}")
    assert len(covered_ayahs) == 6236, f"Missing ayahs: {6236 - len(covered_ayahs)}"
    assert len(bad_boxes) == 0, f"Bad boxes: {bad_boxes[:5]}"

    # Write into mushaf_layout.db
    conn.execute("DROP TABLE IF EXISTS mushaf_ayah_box")
    conn.execute("""
        CREATE TABLE mushaf_ayah_box (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            page_number INTEGER NOT NULL,
            line_number INTEGER NOT NULL,
            sura INTEGER NOT NULL,
            aya INTEGER NOT NULL,
            min_x REAL NOT NULL,
            min_y REAL NOT NULL,
            max_x REAL NOT NULL,
            max_y REAL NOT NULL
        )
    """)
    conn.executemany(
        "INSERT INTO mushaf_ayah_box (page_number, line_number, sura, aya, min_x, min_y, max_x, max_y) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
        all_boxes,
    )
    conn.execute("CREATE INDEX idx_ayah_box_page ON mushaf_ayah_box(page_number)")
    conn.commit()
    conn.close()
    print("Successfully wrote mushaf_ayah_box table to assets/data/mushaf_layout.db!")


if __name__ == "__main__":
    main()

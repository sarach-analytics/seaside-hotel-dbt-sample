"""Generate the raw seed CSVs for Seaside Boutique Hotel, a made-up 30-room hotel in Krabi.

The hotel's daily reports (rooms sold and revenue per night by channel, room
type and guest market) come from the NorthBear sample workbook, the same data
behind the story on my portfolio site. This script turns those daily totals
back into what a hotel actually exports: a booking-level PMS file, messy on
purpose. Every daily total survives the round trip, so the dbt project lands
on the same numbers the site shows.

    python scripts/generate_seeds.py --source path/to/seaside_hotel.xlsx

Deterministic: same workbook + same SEED -> byte-identical CSVs.

What it writes (into seeds/):
  raw_pms_bookings.csv   the booking export the project cleans
  raw_room_inventory.csv rooms per room type per night, minus out-of-order rooms
  raw_night_audit.csv    the front office's nightly room revenue report

The export is messy the way real ones are:
  - dates in three formats (2025-01-03, 03/01/2025, 03 Jan 2025)
  - prices saved as text (THB 12,450.00 / 12,450.00 / 12450.00 THB)
  - channel names spelled four ways, sometimes with stray spaces
  - countries as names or ISO codes, status spelled several ways
  - cancelled bookings with no room assigned
  - bookings exported twice after an amendment (same booking_id, later
    exported_at, corrected price)
  - stay extensions keyed as a NEW booking_id that repeats the last night of
    the original stay in the same room. De-duplicating by booking_id does not
    catch these: the night is counted twice.
"""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import random
from collections import Counter, defaultdict
from pathlib import Path

import openpyxl

SEED = 20240601
SEEDS = Path(__file__).resolve().parent.parent / "seeds"
EXPORTED_AT = "2026-06-01 02:00:00"
AMENDED_AT = "2026-06-01 02:15:00"

ROOM_TYPES = {  # workbook name -> code, room numbers
    "Standard": ("STD", [101 + i for i in range(13)]),
    "Deluxe": ("DLX", [201 + i for i in range(10)]),
    "Deluxe Sea View": ("DSV", [301 + i for i in range(4)]),
    "Suite": ("STE", [401 + i for i in range(3)]),
}
CHANNEL_SPELLINGS = {
    "Booking.com": ["Booking.com", "booking.com", "BOOKING.COM", "Booking"],
    "Direct": ["Direct", "direct", "Website", "Hotel website"],
    "Agoda": ["Agoda", "agoda", "AGODA", "Agoda.com"],
    "Expedia": ["Expedia", "expedia", "EXPEDIA", "Expedia.com"],
    "Walk-in": ["Walk-in", "Walk in", "walkin", "WALK-IN"],
}
COUNTRY_SPELLINGS = {  # workbook market -> how guests' countries appear
    "Thailand": ["Thailand", "TH", "thailand"],
    "China": ["China", "CN", "PRC"],
    "Europe": ["Germany", "DE", "France", "FR", "UK", "United Kingdom", "GB", "Sweden", "SE"],
    "Other Asia": ["Japan", "JP", "South Korea", "KR", "Singapore", "SG", "Malaysia", "MY"],
    "USA / Australia": ["USA", "US", "United States", "Australia", "AU"],
}
STAY_LENGTHS = [1, 2, 3, 4, 5, 6, 7]
STAY_WEIGHTS = [24, 30, 22, 12, 6, 4, 2]
CONFIRMED_SPELLINGS = ["Confirmed", "CONFIRMED", "confirmed", "Checked out"]
CANCELLED_SPELLINGS = ["Cancelled", "cancelled", "CXL"]
N_AMENDED = 12
N_SPLIT = 10
CANCEL_RATE = 0.06


def load(source: Path):
    wb = openpyxl.load_workbook(source, read_only=True, data_only=True)
    sheets = {ws.title: list(ws.iter_rows(min_row=2, values_only=True)) for ws in wb.worksheets}
    day = lambda v: v if isinstance(v, dt.date) else dt.date.fromisoformat(str(v)[:10])
    ch, rt, mk, rate, avail = (defaultdict(dict) for _ in range(5))
    for d, name, sold, rev, _pct in sheets["channel_performance"]:
        ch[day(d)][name] = (int(sold), round(float(rev), 2))
    for d, name, sold, av, _rev, avg in sheets["room_type_performance"]:
        rt[day(d)][name] = int(sold)
        avail[day(d)][name] = int(av)
        rate[day(d)][name] = float(avg or 0)
    for d, name, sold, _rev in sheets["market_performance"]:
        mk[day(d)][name] = int(sold)
    return sorted(ch), ch, rt, mk, rate, avail


def split_cents(total: float, weights: list[float]) -> list[int]:
    """Split total (THB) into integer satang shares by weight, summing exactly."""
    cents = round(total * 100)
    wsum = sum(weights)
    shares = [int(cents * w // wsum) for w in weights]
    for i in range(cents - sum(shares)):
        shares[i % len(shares)] += 1
    return shares


def build(source: Path):
    rnd = random.Random(SEED)
    dates, ch, rt, mk, rate, avail = load(source)
    bookings, active = [], []  # booking: dict(room, rt, ch, mk, nights=[(date, satang)])

    for d in dates:
        need_rt = Counter({k: v for k, v in rt[d].items() if v})
        need_ch = Counter({k: v[0] for k, v in ch[d].items() if v[0]})
        need_mk = Counter({k: v for k, v in mk[d].items() if v})
        tonight = []

        # 1. Guests already in house stay on if tonight's totals still have room for them.
        rnd.shuffle(active)
        still = []
        for b in active:
            first = b["nights"][0][0]
            if (len(b["nights"]) < b["target"] and first.month == d.month and first.year == d.year
                    and need_rt[b["rt"]] and need_ch[b["ch"]] and need_mk[b["mk"]]):
                need_rt[b["rt"]] -= 1; need_ch[b["ch"]] -= 1; need_mk[b["mk"]] -= 1
                tonight.append(b); still.append(b)
        active = still

        # 2. New arrivals fill what is left, each in a free room of its type.
        slots = lambda c: [k for k, v in sorted(c.items()) for _ in range(v)]
        r_s, c_s, m_s = slots(need_rt), slots(need_ch), slots(need_mk)
        rnd.shuffle(r_s); rnd.shuffle(c_s); rnd.shuffle(m_s)
        busy = {b["room"] for b in active}
        for r_name, c_name, m_name in zip(r_s, c_s, m_s):
            free = [n for n in ROOM_TYPES[r_name][1] if n not in busy]
            room = rnd.choice(free)
            busy.add(room)
            b = {"room": room, "rt": r_name, "ch": c_name, "mk": m_name, "nights": [],
                 "target": rnd.choices(STAY_LENGTHS, STAY_WEIGHTS)[0]}
            bookings.append(b); active.append(b); tonight.append(b)

        # 3. Each channel's revenue tonight is shared across its room nights by room-type rate.
        by_ch = defaultdict(list)
        for b in tonight:
            by_ch[b["ch"]].append(b)
        for c_name, group in by_ch.items():
            group.sort(key=lambda b: b["room"])
            shares = split_cents(ch[d][c_name][1], [rate[d][b["rt"]] or 1 for b in group])
            for b, s in zip(group, shares):
                b["nights"].append((d, s))

    return dates, bookings, avail


def fmt_date(d: dt.date, style: int) -> str:
    return [d.isoformat(), d.strftime("%d/%m/%Y"), d.strftime("%d %b %Y")][style]


def fmt_price(satang: int, style: int) -> str:
    baht = satang / 100
    return [f"THB {baht:,.2f}", f"{baht:,.2f}", f"{baht:.2f} THB", f"{baht:.2f}"][style]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", required=True, type=Path, help="seaside_hotel.xlsx")
    args = ap.parse_args()
    rnd = random.Random(SEED + 1)
    dates, bookings, avail = build(args.source)

    # Stays in check-in order, each with when it was booked and by whom.
    bookings.sort(key=lambda b: (b["nights"][0][0], b["room"]))
    for b in bookings:
        lead = 0 if b["ch"] == "Walk-in" else rnd.choice([1, 3, 7, 14, 21, 30, 45, 60, 90, 120])
        b["booked_on"] = b["nights"][0][0] - dt.timedelta(days=lead)
        b["guest"] = f"G{rnd.randint(10000, 99999)}"
        b["country"] = rnd.choice(COUNTRY_SPELLINGS[b["mk"]])

    # Split bookings: the last night of a stay re-keyed as an "extension" that
    # repeats the night before it in the same room, priced so its even split is right.
    rows = []
    for b in bookings:
        rows.append({"b": b, "nights": b["nights"], "booked_on": b["booked_on"]})
    split = rnd.sample([r for r in rows if len(r["nights"]) >= 3], N_SPLIT)
    for r in split:
        last = r["nights"][-1]
        r["nights"] = r["nights"][:-1]
        dup_night = r["nights"][-1][0]
        rows.append({"b": r["b"], "nights": [(dup_night, last[1]), last], "extension": True,
                     "booked_on": max(dup_night - dt.timedelta(days=1), r["booked_on"] + dt.timedelta(days=1))})

    # Cancelled bookings: never stayed, no room.
    for _ in range(round(len(bookings) * CANCEL_RATE)):
        d = rnd.choice(dates[:-7])
        n = rnd.choices(STAY_LENGTHS, STAY_WEIGHTS)[0]
        price = round(rnd.uniform(2400, 5200), 0) * 100 * n
        rows.append({"b": {"rt": rnd.choice(list(ROOM_TYPES)), "ch": rnd.choice(list(CHANNEL_SPELLINGS)),
                           "mk": rnd.choice(list(COUNTRY_SPELLINGS)), "room": None,
                           "guest": f"G{rnd.randint(10000, 99999)}"},
                     "nights": [(d + dt.timedelta(days=i), int(price // n)) for i in range(n)],
                     "booked_on": d - dt.timedelta(days=rnd.choice([3, 14, 30, 60])), "cancelled": True})
        rows[-1]["b"]["country"] = rnd.choice(COUNTRY_SPELLINGS[rows[-1]["b"]["mk"]])

    # Night audit: the PMS posts each stay's price evenly across its nights (last
    # night takes the rounding), once per room per night. An extension's first
    # night is the repeated one, so it is not posted twice.
    audit = defaultdict(lambda: [0, 0])
    for r in rows:
        if r.get("cancelled"):
            continue
        n, total = len(r["nights"]), sum(s for _, s in r["nights"])
        even = (total + n // 2) // n  # integer satang, half up: matches int_booking_nights
        for k, (d, _) in enumerate(r["nights"]):
            if r.get("extension") and k == 0:
                continue
            audit[d][0] += 1
            audit[d][1] += total - even * (n - 1) if k == n - 1 else even

    rows.sort(key=lambda r: (r["nights"][0][0], r["booked_on"], r["b"]["room"] or 0))
    out = []
    for i, r in enumerate(rows, 1):
        b = r["b"]
        style = rnd.choices([0, 1, 2], [60, 26, 14])[0]
        check_in = r["nights"][0][0]
        check_out = r["nights"][-1][0] + dt.timedelta(days=1)
        total = sum(s for _, s in r["nights"])
        if r.get("cancelled"):
            status, room = rnd.choice(CANCELLED_SPELLINGS), ""
        else:
            status, room = rnd.choice(CONFIRMED_SPELLINGS), str(b["room"])
        spelling = rnd.choice(CHANNEL_SPELLINGS[b["ch"]])
        if rnd.random() < 0.05:
            spelling = f" {spelling} "
        out.append({
            "booking_id": f"SBH{i:06d}", "exported_at": EXPORTED_AT, "guest_id": b["guest"],
            "booked_on": fmt_date(r["booked_on"], style), "check_in": fmt_date(check_in, style),
            "check_out": fmt_date(check_out, style), "room_number": room,
            "room_type": ROOM_TYPES[b["rt"]][0], "channel": spelling, "guest_country": b["country"],
            "status": status, "total_price": fmt_price(total, rnd.choice([0, 1, 2]) if total % 100 else rnd.choice([0, 1, 2, 3])),
        })

    # Amendments: the export carries the old copy too, with the price before the change.
    for row in rnd.sample([o for o in out if o["room_number"]], N_AMENDED):
        old = dict(row)
        old["total_price"] = fmt_price(round(float(row["total_price"].replace("THB", "").replace(",", "")) * 100) + 50000, 1)
        row["exported_at"] = AMENDED_AT
        out.append(old)
    out.sort(key=lambda o: (o["booking_id"], o["exported_at"]))

    SEEDS.mkdir(exist_ok=True)
    with open(SEEDS / "raw_pms_bookings.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(out[0]), lineterminator="\n")
        w.writeheader(); w.writerows(out)
    with open(SEEDS / "raw_room_inventory.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["stay_date", "room_type", "rooms_in_type", "rooms_out_of_order"])
        for d in dates:
            for name, (code, rooms) in ROOM_TYPES.items():
                w.writerow([d.isoformat(), code, len(rooms), len(rooms) - avail[d][name]])
    with open(SEEDS / "raw_night_audit.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["business_date", "rooms_occupied", "room_revenue"])
        for d in dates:
            w.writerow([d.isoformat(), audit[d][0], f"{audit[d][1] / 100:.2f}"])
    print(f"{len(bookings)} stays, {len(out)} export rows, {sum(a[0] for a in audit.values())} room nights")


if __name__ == "__main__":
    main()

# Seaside Boutique Hotel: a dbt project for one owner's question

[![dbt build](https://github.com/sarach-analytics/seaside-hotel-dbt-sample/actions/workflows/dbt-build.yml/badge.svg)](https://github.com/sarach-analytics/seaside-hotel-dbt-sample/actions/workflows/dbt-build.yml)

**[Browse the model docs and lineage graph](https://sarach-analytics.github.io/seaside-hotel-dbt-sample/)** ·
**[Read the data story it powers](https://sarach-analytics.github.io/sarach-portfolio-website/)**

Seaside Boutique Hotel is a 30-room hotel in Krabi, Thailand. The hotel and
its data are made up, but built to behave like a real one: high season,
weekends, five booking channels, rooms out of order for maintenance, and a
booking export as messy as the ones real hotels send.

This repo is the modelling behind the data story on my portfolio site. Every
number in that story comes out of `mart_kpis_yearly` here. It runs on DuckDB,
so you can build it on a laptop in under a minute with no cloud account.

## The question

> "We sold more rooms this year. So why isn't more money left over?"

Room revenue alone can't answer that, because it hides what each booking cost
to win. The metric that can is **Net RevPAR**: room revenue after booking
commission, per room the hotel could have sold.

`mart_kpis_yearly`, hotel year June to May:

| | FY2025 | FY2026 | Change |
|---|---:|---:|---:|
| Rooms sold | 6,997 | 7,169 | +2.5% |
| Occupancy | 65.3% | 66.8% | +1.4 pts |
| ADR (THB) | 3,447 | 3,513 | +1.9% |
| RevPAR (THB) | 2,251 | 2,345 | +4.2% |
| Commission paid (THB) | 2.58M | 2.69M | +4.4% |
| **Net RevPAR (THB)** | **2,011** | **2,095** | **+4.2%** |

The answer: the year was good, and the leak is steady, not growing. Booking
sites took THB 2.69M in FY2026, 10.7% of room revenue, the same share as the
year before, because they brought about 69% of rooms in both years. The rest
of the owner's gap sits in costs this data does not cover (staff, utilities).
Inside the data, the lever is the channel mix: `mart_channel_monthly` shows
which channel each baht went through, and Booking.com takes the most
(THB 1.17M in FY2026).

## The model

```mermaid
flowchart LR
    subgraph seeds["seeds (raw, as exported)"]
        rb[raw_pms_bookings]
        ri[raw_room_inventory]
        rn[raw_night_audit]
        rf["ref_* lookups<br/>channels, aliases, commission rates,<br/>room types, countries, markets"]
    end
    subgraph staging
        sb[stg_pms__bookings]
        si[stg_pms__room_inventory]
        sn[stg_pms__night_audit]
        sr["stg_ref__*"]
    end
    subgraph intermediate
        ib[int_bookings]
        inn[int_booking_nights]
    end
    subgraph marts
        f1[[fct_room_nights]]
        f2[[fct_room_availability]]
        d["dim_date, dim_channel,<br/>dim_market, dim_room_type"]
        dc[dim_channel_commission]
        m1[mart_channel_monthly]
        m2[mart_kpis_monthly]
        m3[mart_kpis_yearly]
    end
    rb --> sb --> ib --> inn --> f1
    ri --> si --> f2
    rn --> sn
    rf --> sr --> ib
    sr --> d
    sr --> dc
    f1 --> m1
    dc --> m1
    m1 --> m2
    f2 --> m2
    m2 --> m3
    sn -. reconciled by test .-> f1
```

**Layers.** Staging types and renames, one model per seed, no business logic.
Intermediate resolves the messy labels and turns bookings into nights. Marts
hold two facts with shared dimensions, then the metrics.

**Grain.** `fct_room_nights` is one row per booking per night stayed: one
room, one night, one booking. Every row carries its date, channel, guest
market and room type, so each slice of the owner's story is a group-by on one
table. A coarser grain such as "one row per night per channel" can't carry
market or room type without double counting.

`fct_room_availability` is one row per night per room type. It is the
denominator for occupancy and RevPAR, and it already excludes rooms out of
order.

**Commission is not on the fact.** It is a contract term that can change, so
it lives in `dim_channel_commission` with `valid_from` and `valid_to` dates,
and `mart_channel_monthly` prices each night at the rate in force that night.
A future rate change is one new row, and past years keep their old rate.

**One definition of each KPI.** Occupancy, ADR, RevPAR and Net RevPAR are
defined once in `macros/hotel_kpis.sql` and used by the monthly and yearly
marts, as summed revenue over summed rooms (never an average of nightly
ratios), so the two marts can't disagree.

## What the tests caught

The export is messy on purpose: dates in three formats, prices saved as text,
channel names spelled four ways, countries as names or ISO codes. Staging
handles those. Two kinds of duplicate needed more than clean-up.

**1. Amendments exported twice.** Twelve bookings appear twice with the same
`booking_id`. The later copy (by `exported_at`) carries the corrected price.
`stg_pms__bookings` keeps the latest copy, and a `unique` test on
`booking_id` guards it.

**2. A night split across two booking IDs.** This one gets past a first
clean-up. When a guest extends a stay, the front desk sometimes keys the
extension as a new booking that starts on the original's last night instead
of the morning after:

| booking_id | room | check_in | check_out | price |
|---|---|---|---|---|
| SBH000072 | 304 | 8 Jun 2024 | 11 Jun 2024 | THB 11,602.69 (3 nights) |
| SBH000092 | 304 | 10 Jun 2024 | 12 Jun 2024 | THB 3,485.42 (2 nights) |

Both bookings claim room 304 on the night of 10 June. The guest paid for it
once, and the night audit posted it once. De-duplicating by `booking_id`
can't see this, because the IDs differ. Across the export, 10 room nights and
THB 28,896 were counted twice.

Two tests catch it, each from a different side:

- `fct_room_nights_one_sale_per_room_per_night`: a room can only be sold once
  a night. Fails on 10 room nights.
- `assert_room_revenue_reconciles_to_night_audit`: rooms and revenue per night
  must match the front office's report. Fails on 10 nights.

The fix is in `int_booking_nights`: when two bookings claim the same room on
the same night, the booking made first keeps it, and the later copy is
flagged `is_duplicate_night` and dropped from the fact. After the fix, the
fact table matches the night audit on every night to the satang.

To watch the tests catch it, turn the fix off:

```bash
dbt build --vars "{fix_split_bookings: false}"
```

CI runs this too, and fails if the build *passes* with the fix off, so nobody
can weaken the tests without CI noticing.

## The tests

139 nodes build and pass (seeds, models and tests together).

| Kind | Tests |
|---|---|
| Built-in generic | `unique` and `not_null` on every key; `relationships` from both facts to every dimension; `accepted_values` on status, channel, market and channel type |
| Custom generic (`tests/generic/`) | `unique_combination_of_columns` (one sale per room per night; one rate per channel per start date); `expression_is_true` (check-out after check-in, prices positive, occupancy between 0 and 1, rooms available within physical rooms) |
| Singular (`tests/`) | rooms sold ≤ rooms available, per night and per room type; room revenue reconciles to the night audit; every room night finds exactly one commission rate; monthly KPIs equal summed revenue over summed rooms from the facts |

## How to run it

You need Python 3.11 and git.

```bash
git clone https://github.com/sarach-analytics/seaside-hotel-dbt-sample.git
cd seaside-hotel-dbt-sample
python -m venv .venv
```

Activate the environment (`source .venv/bin/activate` on macOS or Linux,
`.venv\Scripts\activate` on Windows), then:

```bash
pip install -r requirements.txt
dbt build
dbt show --select mart_kpis_yearly
```

`profiles.yml` sits in the repo, so there's nothing to set up in `~/.dbt`.
For the docs and lineage graph locally: `dbt docs generate && dbt docs serve`.

## Where the data comes from

The seeds are synthetic. `scripts/generate_seeds.py` takes the hotel's daily
reports from the NorthBear sample workbook (rooms and revenue per night by
channel, room type and market) and turns them back into a booking-level
export, adding the mess described above. Every daily total survives the round
trip. The workbook isn't in this repo; the generated CSVs are, and the script
is deterministic.

One honest gap: the workbook has THB 1,223.79 of walk-in revenue on
20 August 2024, a night with no walk-in rooms sold. A booking-level model
can't hold revenue without a room night, so FY2025 room revenue here is
THB 1,223 lower than the workbook. None of the figures above change at the
precision shown.

## Who did what

I work alongside AI and say which part was whose.

- **Me:** the question and the metric (Net RevPAR, not revenue), the grain,
  keeping commission off the fact, the rules for "clean" written as tests, and
  the reconciliation to the night audit. I check every total.
- **AI:** drafted SQL, YAML and the seed generator from my specs. I reviewed
  every model; the tests above are how I check its work, not just the data.

## Want the full version?

This is a free sample. The complete build, from raw sources through an
Airflow pipeline, a medallion warehouse and an AI data agent that answers the
owner's next questions, is what I teach in my Thai course,
**NorthBear AI Data Analyst**. See the
[Learn page](https://sarach-analytics.github.io/sarach-portfolio-website/courses.html)
or [message me on LinkedIn](https://www.linkedin.com/in/sarach-sriklab-b1669715a/).

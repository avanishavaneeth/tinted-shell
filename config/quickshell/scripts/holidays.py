#!/usr/bin/env python3
"""Which holidays are on today? Standard library only.

  holidays.py                    JSON for today
  holidays.py --date 2027-12-27  JSON for another day
  holidays.py --year 2028        list the moving dates for a year
"""
import json, math, sys
from functools import lru_cache
from datetime import date, datetime, timedelta

D = timedelta
sin = lambda deg: math.sin(math.radians(deg))


# --- small astronomy (accurate to a fraction of a degree) ---------------------
def days_since_j2000(d, ist_hour=6.5):      # about sunrise in India
    return (d - date(2000, 1, 1)).days - 0.5 + (ist_hour - 5.5) / 24

def sun(n):
    g = 357.529 + 0.98560028 * n
    return (280.459 + 0.98564736 * n + 1.915 * sin(g) + 0.020 * sin(2 * g)) % 360

def moon(n):
    l = 218.316 + 13.176396 * n
    m = 134.963 + 13.064993 * n            # moon anomaly
    ms = 357.529 + 0.985600 * n            # sun anomaly
    el = 297.850 + 12.190749 * n           # elongation
    f = 93.272 + 13.229350 * n
    return (l + 6.289 * sin(m) + 1.274 * sin(2 * el - m) + 0.658 * sin(2 * el)
            + 0.214 * sin(2 * m) - 0.186 * sin(ms) - 0.114 * sin(2 * f)) % 360

def sidereal(lon, n):                       # Lahiri ayanamsa
    return (lon - (23.853 + 0.0000382 * n)) % 360

def phase(d, hour):                         # 0 = new moon, 180 = full
    n = days_since_j2000(d, hour)
    return (moon(n) - sun(n)) % 360

def span(start, end):
    while start <= end:
        yield start
        start += D(1)


# --- moving festivals ----------------------------------------------------------
def easter(y):
    a, b, c = y % 19, y // 100, y % 100
    h = (19 * a + b - b // 4 - (b - (b + 8) // 25 + 1) // 3 + 15) % 30
    l = (32 + 2 * (b % 4) + 2 * (c // 4) - h - c % 4) % 7
    m = (a + 11 * h + 22 * l) // 451
    month, day = divmod(h + l - 7 * m + 114, 31)
    return date(y, month, day + 1)

def rosh_hashanah(hy):                      # exact Hebrew calendar arithmetic
    def elapsed(y):
        months = (235 * y - 234) // 19
        parts = 12084 + 13753 * months
        d = 29 * months + parts // 25920
        return d + 1 if (3 * (d + 1)) % 7 < 3 else d
    a, b, c = elapsed(hy - 1), elapsed(hy), elapsed(hy + 1)
    fix = 2 if c - b == 356 else (1 if b - a == 382 else 0)
    return date.fromordinal(b + fix - 1373427)

def hanukkah(y):                            # first day, 25 Kislev
    start = rosh_hashanah(y + 3761)
    length = (rosh_hashanah(y + 3762) - start).days
    return start + D(30 + (30 if length % 10 == 5 else 29) + 24)

def islamic(y, month, day):                 # arithmetic calendar, can be a day off
    out = []
    base = int((y - 622) * 1.0307)
    for hy in range(base - 2, base + 3):
        jdn = day + math.ceil(29.5 * (month - 1)) + (hy - 1) * 354 + (3 + 11 * hy) // 30 + 1948439
        g = date.fromordinal(jdn - 1721425)
        if g.year == y:
            out.append(g)
    return out

def new_moon_day(a, b, hour):
    """First day in [a, b] on which a new moon happens (local time via hour)."""
    for d in span(a, b):
        if phase(d, hour - 24) > 300 and phase(d, hour) < 60:
            return d

def lunar_new_year(y):                      # China: day of new moon, UTC+8
    return new_moon_day(date(y, 1, 21), date(y, 2, 20), 21.5)

def diwali(y):                              # new-moon evening, late Oct / Nov
    for d in span(date(y, 10, 15), date(y, 11, 14)):
        if phase(d, 18.5) > 300 and phase(d + D(1), 18.5) < 60:
            return d

def holi(y):                                # day after the Phalguna full moon
    for d in span(date(y, 2, 24), date(y, 3, 27)):
        if phase(d, 18.5) < 180 <= phase(d + D(1), 18.5):
            return d + D(1)

def vishu(y):                               # sun has entered sidereal Aries
    for d in span(date(y, 4, 12), date(y, 4, 18)):
        n = days_since_j2000(d)
        if sidereal(sun(n), n) < 30:
            return d

def thiruvonam(y):                          # moon in Shravana during Chingam
    found = None
    for d in span(date(y, 8, 15), date(y, 9, 20)):
        n = days_since_j2000(d, 8)
        if 120 <= sidereal(sun(n), n) < 150 and 280 <= sidereal(moon(n), n) < 293.34:
            found = d
    return found


@lru_cache(maxsize=None)
def moving(y):
    """id -> list of (first day, last day)."""
    one = lambda d, extra=0: [(d, d + D(extra))] if d else []
    onam = thiruvonam(y)
    return {
        "lunar": one(lunar_new_year(y), 2),
        "holi": one(holi(y), 1),
        "easter": one(easter(y)),
        "vishu": one(vishu(y)),
        "eidfitr": [(d, d + D(1)) for d in islamic(y, 10, 1)],
        "eidadha": [(d, d + D(1)) for d in islamic(y, 12, 10)],
        "onam": [(onam - D(1), onam + D(2))] if onam else [],
        "diwali": one(diwali(y)),
        "hanukkah": one(hanukkah(y), 7),
    }

FIXED = {"christmas": ("12-20", "12-30"), "newyear": ("12-31", "01-02"),
         "republic": ("01-26", "01-26"), "valentine": ("02-14", "02-14"),
         "independence": ("08-15", "08-15"), "halloween": ("10-31", "10-31")}

def today_info(d):
    md = d.strftime("%m-%d")
    ids = [k for k, (a, b) in FIXED.items()
           if (a <= md <= b if a <= b else md >= a or md <= b)]
    night = 0
    for y in (d.year - 1, d.year):          # Hanukkah can cross New Year
        for key, ranges in moving(y).items():
            for first, last in ranges:
                if first <= d <= last and key not in ids:
                    ids.append(key)
                    if key == "hanukkah":
                        night = (d - first).days + 1
    return {"ids": ids, "night": night}


def upcoming(d):
    """The next holiday that is not already on today: {"id", "days"}."""
    now = set(today_info(d)["ids"])
    for days in range(1, 400):
        ids = today_info(d + D(days))["ids"]
        now &= set(today_info(d + D(days - 1))["ids"])     # over once it has had a day off
        fresh = [i for i in ids if i not in now]
        if fresh:
            return {"id": fresh[0], "days": days}
    return None


if __name__ == "__main__":
    args = sys.argv[1:]
    if args[:1] == ["--year"]:
        for key, ranges in moving(int(args[1])).items():
            print(f"{key:9}", ", ".join(f"{a} to {b}" for a, b in ranges))
    else:
        d = datetime.strptime(args[1], "%Y-%m-%d").date() if args[:1] == ["--date"] else date.today()
        print(json.dumps(dict(today_info(d), next=upcoming(d))))

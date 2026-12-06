"""Fetch TCMB monthly average deposit rates from EVDS into data/deposit_rates.json.

Runs in GitHub Actions with the EVDS_API_KEY secret, so the key never goes
into the app. The app reads the JSON from the repo's raw URL.

  EVDS_API_KEY=... python3 tool/fetch_deposit_rates.py [SERIES]
"""
import datetime as dt
import json
import os
import re
import sys
import urllib.error
import urllib.request

BASE = "https://evds3.tcmb.gov.tr/igmevdsms-dis/"
START_YEAR = 2015
OUT = os.path.join(os.path.dirname(__file__), "..", "data", "deposit_rates.json")


def fetch(series: str, key: str, y0: int, y1: int) -> list:
    url = (
        f"{BASE}series={series}&startDate=01-01-{y0}&endDate=31-12-{y1}"
        "&type=json&frequency=5&aggregationTypes=avg"
    )
    req = urllib.request.Request(url, headers={"key": key, "User-Agent": "diecast-garage"})
    with urllib.request.urlopen(req, timeout=60) as r:
        body = r.read().decode("utf-8")
    try:
        return json.loads(body).get("items", [])
    except json.JSONDecodeError:
        sys.exit(f"EVDS did not return JSON (check the key / series):\n{body[:500]}")


def get(path: str, key: str):
    req = urllib.request.Request(BASE + path, headers={"key": key, "User-Agent": "diecast-garage"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode("utf-8"))


def list_deposit_series(key: str) -> None:
    """Prints EVDS deposit-rate series codes, to check the codes in use."""
    cats = get("categories/type=json", key)
    print("categories:", str(cats)[:1500])
    for c in cats if isinstance(cats, list) else []:
        name = str(c.get("TOPIC_TITLE_TR") or c.get("TOPIC_TITLE_ENG") or "")
        if "faiz" not in name.lower() and "interest" not in name.lower():
            continue
        cid = c.get("CATEGORY_ID")
        print(f"# category {cid}: {name}")
        for g in get(f"datagroups/mode=2&code={cid}&type=json", key):
            gname = str(g.get("DATAGROUP_NAME") or "")
            gcode = g.get("DATAGROUP_CODE")
            print(f"## {gcode}: {gname} ({g.get('FREQUENCY_STR', '')})")
            if "mevduat" not in gname.lower():
                continue
            for sr in get(f"serieList/type=json&code={gcode}", key):
                print(f"   {sr.get('SERIE_CODE')}: {sr.get('SERIE_NAME')}")


def month_key(tarih: str) -> str | None:
    m = re.match(r"^(\d{4})-(\d{1,2})$", tarih) or None
    if m:
        return f"{m[1]}-{int(m[2]):02d}"
    m = re.match(r"^(\d{1,2})-(\d{4})$", tarih)
    if m:
        return f"{m[2]}-{int(m[1]):02d}"
    m = re.match(r"^\d{1,2}-(\d{1,2})-(\d{4})$", tarih)
    if m:
        return f"{m[2]}-{int(m[1]):02d}"
    return None


def series_months(series: str, key: str) -> dict[str, float]:
    col = series.replace(".", "_")
    months: dict[str, float] = {}
    this_year = dt.date.today().year
    for y0 in range(START_YEAR, this_year + 1, 5):
        for it in fetch(series, key, y0, min(y0 + 4, this_year)):
            k = month_key(str(it.get("Tarih", "")))
            v = it.get(col)
            if k and v not in (None, ""):
                months[k] = round(float(v), 4)
    return dict(sorted(months.items()))


def main() -> None:
    tl = os.environ.get("SERIES") or "TP.TRY.MT02"
    usd = os.environ.get("SERIES_USD") or "TP.USD.MT02"
    key = os.environ.get("EVDS_API_KEY", "").strip()
    if not key:
        sys.exit("EVDS_API_KEY is not set")
    if "--list" in sys.argv:
        try:
            return list_deposit_series(key)
        except urllib.error.HTTPError as e:
            sys.exit(f"list failed: HTTP {e.code} {e.read()[:300]!r}")
    out = {"source": "TCMB EVDS, monthly average, % per year", "series": tl}
    try:
        out["months"] = series_months(tl, key)
    except urllib.error.HTTPError as e:
        sys.exit(f"{tl} failed: HTTP {e.code} {e.read()[:300]!r}")
    if not out["months"]:
        sys.exit(f"No data returned for {tl}")
    try:
        um = series_months(usd, key)
    except (SystemExit, Exception) as e:  # keep TL even if the USD code is wrong
        print(f"::warning::USD series {usd} failed: {e}")
        um = {}
    if um:
        out["usd"] = {"series": usd, "months": um}
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, indent=1)
        f.write("\n")
    for name, m in ((tl, out["months"]), (usd, um)):
        if m:
            last = max(m)
            print(f"{name}: {len(m)} months, latest {last} = {m[last]}%")


if __name__ == "__main__":
    main()

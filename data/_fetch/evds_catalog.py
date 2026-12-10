"""List the EVDS catalog: main categories, all data groups, and the series of
the data groups that match the keywords below.

Run once from the course folder (PowerShell). The key EVDS_KEY is read
from my R environment file by _keys.py (never written to a file here):

    uv run python data/_fetch/evds_catalog.py

Writes:
    data/evds_groups.csv                     all data groups (used in week 9)
    data/_fetch/catalog/evds_categories.csv  main categories
    data/_fetch/catalog/evds_series.csv      series of the matching data groups
"""
import os
import time
from pathlib import Path

import polars as pl
from evds import evdsAPI

from _keys import get_key

KEYWORDS = [
    # price indices (week 10)
    "price ind", "fiyat endeks", "tüfe", "üfe", "consumer price", "producer price",
    # foreign trade (week 11)
    "foreign trade", "dış ticaret", "export", "ihracat", "import", "ithalat",
    # electricity (week 12)
    "electric", "elektrik", "energy", "enerji",
    # provinces / regions
    "province", "il bazında", "illere göre", "region", "bölge",
]

OUT = Path("data/_fetch/catalog")
OUT.mkdir(parents=True, exist_ok=True)


def to_frame(rows):
    """List of dicts from the API -> polars DataFrame, every column as text."""
    return pl.DataFrame(
        [{k: (None if v is None else str(v)) for k, v in r.items()} for r in rows],
        infer_schema_length=None,
    ).with_columns(pl.all().cast(pl.String))     # all-empty columns are Null otherwise


evds = evdsAPI(get_key("EVDS_KEY"), lang="ENG")

cats = pl.from_pandas(evds.main_categories)
cats.write_csv(OUT / "evds_categories.csv")
print("main categories:", cats.height)

groups = to_frame(evds.get_sub_categories(raw=True))     # all data groups
groups.write_csv("data/evds_groups.csv")
print("data groups:", groups.height)

name_cols = [c for c in groups.columns if "NAME" in c]
text = pl.concat_str([pl.col(c).fill_null("") for c in name_cols], separator=" | ").str.to_lowercase()
hits = groups.filter(pl.any_horizontal([text.str.contains(k, literal=True) for k in KEYWORDS]))
print("matching data groups:", hits.height)

series = []
for code in hits["DATAGROUP_CODE"].to_list():
    try:
        rows = evds.get_series(code, detail=True, raw=True)
        series.append(to_frame(rows).with_columns(DATAGROUP_CODE=pl.lit(code)))
    except Exception as e:                      # keep going; report the group
        print("failed:", code, e)
    time.sleep(0.3)

pl.concat(series, how="diagonal").write_csv(OUT / "evds_series.csv")
print("series:", sum(s.height for s in series))

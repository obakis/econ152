"""Download the EVDS series used in weeks 9-12 and save them as delivered.

Run once from the course folder (PowerShell). The key EVDS_KEY is read
from my R environment file by _keys.py (never written to a file here):

    uv run python data/_fetch/evds_download.py

The API returns at most 1000 observations per request: every file below
stays under that limit.

The data are saved as text, exactly as the API returns them (dates and
values as strings, column names = series codes with "_" instead of ".").
Cleaning them is part of the course.

Writes (in data/):
    evds_fx_monthly.csv       USD and EUR buying rates, monthly averages   (week 9)
    evds_cpi.csv              CPI (2025=100), general index and 13 groups  (week 10)
    evds_cpi2003.csv          CPI (2003=100), general index                (week 10)
    evds_cpi_weights.csv      CPI weights of the 13 groups, annual         (week 10)
    evds_ppi.csv              domestic PPI, general index and sections     (week 10)
    evds_card.csv             card spending, weekly (nominal TL)           (week 10)
    evds_trade_bec.csv        exports and imports by BEC (thousand US$)    (week 11)
    evds_trade_index.csv      export/import unit value and volume indices  (week 11)
    evds_electricity_weekly.csv  electricity production, consumption,
                              trade, weekly totals (MWh)                   (week 12)
    evds_ipi.csv              industrial production index, s.a.            (week 12)
    evds_meta.csv             code, name, unit, frequency of every series
"""
import os
import time
from datetime import date
from pathlib import Path

import polars as pl
from evds import evdsAPI

from _keys import get_key

OUT = Path("data")
TODAY = date.today().strftime("%d-%m-%Y")

evds = evdsAPI(get_key("EVDS_KEY"), lang="ENG")
meta = []


def to_frame(rows):
    """List of dicts from the API -> polars DataFrame, every column as text."""
    return pl.DataFrame(
        [{k: (None if v is None else str(v)) for k, v in r.items()} for r in rows],
        infer_schema_length=None,
    ).with_columns(pl.all().cast(pl.String))


def group_series(group):
    """Series list of a data group (code, name, unit, frequency, dates)."""
    s = to_frame(evds.get_series(group, detail=True, raw=True))
    return s.with_columns(DATAGROUP_CODE=pl.lit(group))


def fetch(codes, start, end=TODAY, frequency="", aggregation="", chunk=20):
    """Download the series in chunks and join them on the date column."""
    parts = []
    for i in range(0, len(codes), chunk):
        rows = evds.get_data(codes[i:i + chunk], startdate=start, enddate=end,
                             frequency=frequency, aggregation_types=aggregation, raw=True)
        parts.append(to_frame(rows))
        time.sleep(0.3)
    df = parts[0]
    for p in parts[1:]:
        key = [c for c in df.columns if c in p.columns and not c.startswith("TP_")]
        df = df.join(p, on=key, how="full", coalesce=True)
    return df


def save(df, name, series):
    df.write_csv(OUT / name)
    meta.append(series.with_columns(FILE=pl.lit(name)))
    print(f"{name:26s} {df.height:6d} rows {df.width:3d} columns")


# --- week 9: exchange rates --------------------------------------------------
fx = group_series("bie_dkdovytl")
want = ["TP.DK.USD.A.YTL", "TP.DK.EUR.A.YTL"]
fx = fx.filter(pl.col("SERIE_CODE").is_in(want))
if fx.height < len(want):
    print("exchange-rate codes not found; series of bie_dkdovytl containing 'dollar':")
    print(group_series("bie_dkdovytl").filter(
        pl.col("SERIE_NAME_ENG").str.to_lowercase().str.contains("dollar")).select("SERIE_CODE", "SERIE_NAME_ENG"))
else:
    save(fetch(want, "01-01-2000", frequency=5, aggregation="avg"), "evds_fx_monthly.csv", fx)

# --- week 10: price indices ----------------------------------------------------
cpi = group_series("bie_tukfiy2025").filter(
    pl.col("SERIE_CODE").str.contains(r"^TP\.TUKFIY2025\.(GENEL|\d\d)$"))
save(fetch(cpi["SERIE_CODE"].to_list(), "01-01-2005"), "evds_cpi.csv", cpi)

cpi03 = group_series("bie_tukfiy2003")
save(fetch(cpi03["SERIE_CODE"].to_list(), "01-01-2003"), "evds_cpi2003.csv", cpi03)

w = group_series("bie_tukfiyagrlk")
save(fetch(w["SERIE_CODE"].to_list(), "01-01-2016"), "evds_cpi_weights.csv", w)

# EVDS renamed this group (seen 25 Dec 2026). evds_ppi.csv of 12 Dec 2026 has the old names,
# in the same order: TP.TUFE1YI.T1, .T2, .T15, .T118, .T123. After a new download, lecture 10 and
# lab 9 (both languages) need the new column names.
want = ["TP.YURTICIUFE.BE36",     # general index
        "TP.YURTICIUFE.B",        # mining and quarrying
        "TP.YURTICIUFE.C",        # manufacturing
        "TP.YURTICIUFE.D",        # electricity, gas, steam
        "TP.YURTICIUFE.E"]        # water supply
ppi = group_series("bie_yuiufe").filter(pl.col("SERIE_CODE").is_in(want))
save(fetch(want, "01-01-2003"), "evds_ppi.csv", ppi)

card = group_series("bie_kkhartut")
save(fetch(card["SERIE_CODE"].to_list(), "01-01-2014"), "evds_card.csv", card)

# --- week 11: foreign trade ----------------------------------------------------
trade = pl.concat([group_series("bie_ihracatbec"), group_series("bie_ithalatbec")], how="diagonal")
save(fetch(trade["SERIE_CODE"].to_list(), "01-01-2013"), "evds_trade_bec.csv", trade)

idx = pl.concat([group_series(g) for g in ["bie_dtihfb10", "bie_dtihmb10",
                                            "bie_dtitfb10", "bie_dtitmb10"]], how="diagonal")
save(fetch(idx["SERIE_CODE"].to_list(), "01-01-2013"), "evds_trade_index.csv", idx)

# --- week 12: electricity --------------------------------------------------------
el = group_series("bie_elektuketim")
# weekly totals (the default aggregation of these series is the mean)
save(fetch(el["SERIE_CODE"].to_list(), "01-01-2016", frequency=3, aggregation="sum"),
     "evds_electricity_weekly.csv", el)

ipi = group_series("bie_tsanaymt2021")
save(fetch(ipi["SERIE_CODE"].to_list(), "01-01-2005"), "evds_ipi.csv", ipi)

# --- metadata ----------------------------------------------------------------------
keep = ["FILE", "DATAGROUP_CODE", "SERIE_CODE", "SERIE_NAME", "SERIE_NAME_ENG",
        "FREQUENCY_STR", "DEFAULT_AGG_METHOD_STR", "START_DATE", "END_DATE"]
m = pl.concat(meta, how="diagonal")
m.select([c for c in keep if c in m.columns]).write_csv(OUT / "evds_meta.csv")
print("evds_meta.csv", m.height, "series")

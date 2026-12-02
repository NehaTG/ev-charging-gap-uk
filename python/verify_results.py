"""
Independent check of the Power BI numbers using pandas.

Re-builds the same table as the Power Query (chargers + plug-in vehicles,
joined on ONS council code and snapshot date) and recomputes the headline
measures. If these match the dashboard, the M and DAX logic is doing what
it claims.

Run from the repo root:  python python/verify_results.py
"""
from pathlib import Path
import pandas as pd

DATA = Path(__file__).resolve().parent.parent / "data"
SNAPSHOTS = ["2026-01-01", "2026-04-01", "2026-07-01", "2026-10-01"]
QUARTER_TO_SNAPSHOT = {"2025 Q4": "2026-01-01", "2026 Q1": "2026-04-01", "2026 Q2": "2026-07-01"}


def load_chargers(file_name: str, value_name: str) -> pd.DataFrame:
    df = pd.read_csv(DATA / file_name, skiprows=2, dtype=str)
    df.columns = ["LA Code", "Local Authority"] + SNAPSHOTS
    df = df[df["LA Code"].str.len() == 9]                      # real councils only
    long = df.melt(["LA Code", "Local Authority"], var_name="Snapshot Date", value_name=value_name)
    long[value_name] = pd.to_numeric(long[value_name].str.replace(",", ""), errors="coerce")
    return long


def load_vehicles() -> pd.DataFrame:
    v = pd.read_csv(DATA / "VEH0142_plugin_vehicles_by_LA.csv", skiprows=4, dtype=str)
    v = v[(v["BodyType"] == "Total") & (v["Fuel"] == "Total")]
    v = v[["Keepership", "ONS Code", *QUARTER_TO_SNAPSHOT]].drop_duplicates(["Keepership", "ONS Code"])
    long = v.melt(["Keepership", "ONS Code"], var_name="Quarter", value_name="Vehicles")
    long["Snapshot Date"] = long["Quarter"].map(QUARTER_TO_SNAPSHOT)
    long["Vehicles"] = pd.to_numeric(long["Vehicles"].str.replace(",", ""), errors="coerce")
    wide = long.pivot_table(index=["ONS Code", "Snapshot Date"], columns="Keepership",
                            values="Vehicles", aggfunc="sum").reset_index()
    return wide.rename(columns={"Company": "Company EVs", "Private": "Private EVs", "Total": "Plug-in Vehicles"})


chargers = load_chargers("EVCI0102a_chargers_by_LA.csv", "Chargers")
rapid = load_chargers("EVCI0102b_rapid_chargers_by_LA.csv", "Rapid Chargers")
ev = (chargers.merge(rapid.drop(columns="Local Authority"), on=["LA Code", "Snapshot Date"], how="left")
              .merge(load_vehicles(), left_on=["LA Code", "Snapshot Date"],
                     right_on=["ONS Code", "Snapshot Date"], how="left"))
matched = ev[ev["Plug-in Vehicles"].notna()]

def per_charger(df, col):
    return df[col].sum() / df["Chargers"].sum()

uk = {d: g for d, g in matched.groupby("Snapshot Date")}
print(f"Private EVs per charger, UK:  Jan {per_charger(uk['2026-01-01'], 'Private EVs'):.2f}"
      f"  ->  Jul {per_charger(uk['2026-07-01'], 'Private EVs'):.2f}")
print(f"All EVs per charger, UK, Jul: {per_charger(uk['2026-07-01'], 'Plug-in Vehicles'):.2f}")

jul = uk["2026-07-01"].copy()
jul["All per charger"] = jul["Plug-in Vehicles"] / jul["Chargers"]
jul["Private per charger"] = jul["Private EVs"] / jul["Chargers"]
jul["Company share"] = jul["Company EVs"] / jul["Plug-in Vehicles"]
print(f"Councils over 50 EVs per charger (all EVs):     {(jul['All per charger'] > 50).sum()}")
print(f"Councils over 50 EVs per charger (private EVs): {(jul['Private per charger'] > 50).sum()}")

jan = uk["2026-01-01"].set_index("LA Code")
change = jul.set_index("LA Code")["Private per charger"] - jan["Private EVs"] / jan["Chargers"]
print(f"Councils where the gap got worse, Jan -> Jul: {(change > 0).sum()} of {change.notna().sum()}")

unmatched = ev[(ev["Snapshot Date"] != "2026-10-01") & ev["Plug-in Vehicles"].isna()]["Local Authority"].unique()
print(f"Councils with no vehicle match (code changes): {', '.join(sorted(unmatched))}")

print("\nThe company-car effect (Jul 2026, sorted by all EVs per charger):")
cols = ["Local Authority", "Plug-in Vehicles", "Company share", "All per charger", "Private per charger"]
print(jul.sort_values("All per charger", ascending=False)[cols].head(5)
         .to_string(index=False, formatters={"Company share": "{:.0%}".format, "Plug-in Vehicles": "{:,.0f}".format,
                                             "All per charger": "{:.1f}".format,
                                             "Private per charger": "{:.1f}".format}))

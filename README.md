# EV Charging Gap: where are UK drivers short of public chargers?

**Power Query + Power BI analysis of plug-in vehicles per public charger across 359 UK councils, January to July 2026, using Department for Transport data.**

![EV Charging Gap dashboard](images/EV_Charging_Gap_dashboard.png)

## The question

The UK is moving to electric cars faster than public charging is being built. A council-level view should show where drivers are most likely to struggle to find a public charger. When I joined the two official datasets, though, the first answer was misleading. Most of this project is about finding that problem and fixing it.

## Key findings (July 2026)

| Metric | Result |
|---|---|
| Privately owned plug-in vehicles per public charger, UK | **13.0**, up from 11.2 in January |
| All plug-in vehicles per public charger, UK | **26.1** |
| Councils with more than 50 EVs per charger, counting all EVs | **36** |
| Councils with more than 50 EVs per charger, counting private EVs only | **5** |
| Councils where the gap got worse between January and July | **321 of 359** |
| Rapid chargers per 1,000 privately owned EVs, UK | **18.3** |

- **Charger building is not keeping pace.** In nine out of ten councils, the number of private EVs per public charger rose in just six months.
- **The real hotspots are not where the raw data points.** On private EVs, the most stretched council is **North East Derbyshire, at about 78 EVs per charger**, followed by Castle Point, Melton and Fareham. Mostly these are suburban and rural districts, not big cities.

## The company-car effect: a data-quality problem hiding in plain sight

![Company-car effect table](images/EV_company_car_effect_table.png)

Measured on all plug-in vehicles, **Windsor and Maidenhead looks like the worst council in the UK, with 1,125 EVs per public charger.** That isn't real. **98% of its plug-in vehicles are company-registered.** DVLA records a fleet vehicle at the keeper's registered address, so large leasing and fleet companies put hundreds of thousands of cars on the books of the councils where their head offices sit. Peterborough (96% company), Slough (93%) and Stockport (92%) show the same pattern.

Counting **privately kept vehicles only**, Windsor drops to **25 per charger**, close to the national figure. The number of councils above 50 per charger falls from 36 to 5.

**Decision:** the dashboard uses *private EVs per charger* as its headline measure. All-vehicle figures stay alongside it so the distortion is visible rather than hidden.

## How it's built

```
DfT EVCI0102 (chargers by council, quarterly)  ──┐
DfT EVCI0102b (rapid chargers by council)      ──┼──► Power Query (M) ──► 'EV Gap' table ──► DAX measures ──► Power BI report
DfT VEH0142 (plug-in vehicles by council,        │      reshape, join,
             keepership, quarter)              ──┘      flag data issues
```

**Power Query** ([`powerquery/ev_gap.m`](powerquery/ev_gap.m))
- A reusable custom function loads both charger tables. It skips title rows, standardises headers and unpivots the snapshot columns into rows.
- In the vehicle table, keeps all body and fuel types and removes the **duplicate rows for unitary councils**, which DfT lists under both upper and lower tier. Without this, those councils' vehicle numbers would be double counted.
- Maps end-of-quarter vehicle counts to the next day's charger snapshot (2026 Q2 → 1 July 2026), then pivots keepership into Company, Private and Total columns.
- Joins on **ONS council code + snapshot date**, not council name.
- Adds a `Data Status` flag. October 2026 vehicle data isn't published yet, and **Barnsley and Sheffield** don't match because of a council code change. Both cases are flagged and excluded from the ratios, not silently dropped.

**DAX** ([`dax/measures.dax`](dax/measures.dax)): 21 measures, including:
- `Matched Chargers`, so every ratio compares chargers and vehicles for the same councils
- `Private EVs per Charger`, `Company EV Share`, `Rapid Chargers per 1,000 Private EVs`
- Snapshot measures (`... Jul 2026`) and a January-to-July `Gap Change`
- Council-level counts built with `COUNTROWS(FILTER(VALUES(...)))` for the KPI cards

**Independent check** ([`python/verify_results.py`](python/verify_results.py))
- Rebuilds the same pipeline in pandas and recomputes every headline number. The results match the Power BI measures exactly.

## Repository contents

| Path | What it is |
|---|---|
| `powerquery/ev_gap.m` | Full Power Query (M) script for the `EV Gap` table |
| `dax/measures.dax` | All DAX measures, ready to paste into DAX query view |
| `python/verify_results.py` | pandas reproduction of the headline results |
| `data/` | The three DfT tables as CSV (exported from the original ODS files) |
| `images/` | Dashboard screenshots |

## Reproduce it

1. Clone the repo.
2. In Power BI Desktop: **Get data → Blank query → Advanced editor**. Paste `powerquery/ev_gap.m` and change `Folder` to your local `data\` path. Name the query `EV Gap`.
3. Open **DAX query view**, paste `dax/measures.dax`, and click **Update model with changes**.
4. Optional: `pip install pandas` and run `python python/verify_results.py` from the repo root.

## Limitations

- Charger counts are DfT *official statistics in development*, sourced from Zapmap. Public chargers only; home and workplace charging isn't included.
- Vehicle counts are licensed vehicles at the end of each quarter. Even private vehicles are recorded at the keeper's address, which is a good but imperfect proxy for where charging is needed.
- A high EVs-per-charger ratio doesn't automatically mean a shortage. Areas where most homes have driveways need fewer public chargers. A useful next step would be to add the share of households without off-street parking.

## Data sources

- Department for Transport: [Electric vehicle charging infrastructure statistics data tables (EVCI)](https://www.gov.uk/government/statistical-data-sets/electric-vehicle-charging-infrastructure-statistics-data-tables-evci), table EVCI0102, release of 1 October 2026
- Department for Transport: [Vehicle licensing statistics data tables](https://www.gov.uk/government/statistical-data-sets/vehicle-licensing-statistics-data-tables), table VEH0142

Contains public sector information licensed under the [Open Government Licence v3.0](https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/).

## About

Built by **Neha TG**, data analyst (MSc Business Analytics, University of Surrey). This project follows on from my earlier analysis of the UK ZEV mandate.

[LinkedIn](https://www.linkedin.com/in/neha05analyst/) · [GitHub](https://github.com/NehaTG)

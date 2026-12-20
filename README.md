# WMS KPI & Data Integrity Analysis

**Domain:** Warehouse Operations Analytics · **Tools:** SQL (SQLite), DBeaver, Tableau Public, Excel
**Data:** Simulated multi-site warehouse dataset — not an actual customer engagement, no employer or client data.

## Problem
On-hand inventory reporting alone does not explain fulfillment readiness: stock can be quality-held, expired, reserved, or otherwise allocation-ineligible. This project measures warehouse KPIs consistently across five distribution centers, checks data integrity before reporting, and identifies why order lines hit allocation exceptions.

## Dataset
2025 simulated operations across 5 warehouses: 60,000 orders · 145,000 order lines · 145,000 inventory allocation records · 105,000 pick tasks · 49,202 shipments · 40,000 inventory snapshots · 500 products. Monthly KPIs paired at warehouse × month grain (60 observations).

## Key findings
| KPI | Result |
|---|---|
| Order fulfillment rate | 82.00% |
| Inventory accuracy | 96.88% |
| Average pick time | 11.43 min |
| On-time shipment rate | 86.19% |
| Allocation fill rate | 91.71% |
| Allocation-eligible inventory | 72.33% of on-hand (27.67% ineligible: quality hold, expired, reserved) |
| Allocation exception lines | 10,194 of 122,244 confirmed lines (8.34%); 45,558 unallocated units |

- Warehouse comparison: WH004 led inventory accuracy (98.08%) and on-time shipping (86.49%); WH003 lagged fulfillment (81.11%) and allocation fill (90.77%). Descriptive comparisons, not causal proof.
- Inventory accuracy vs fulfillment (Pearson r by warehouse): WH001 +0.28, WH002 +0.42, WH003 −0.75, WH004 +0.36, WH005 −0.23. The relationship differs by site — accuracy alone does not consistently explain fulfillment; no causation or significance claimed.
- Data-integrity checks caught defects before reporting, including duplicate-loaded records and transactions posted against the wrong order type; KPIs were reconciled to control totals (unit vs line fill rate reported separately).

## What's in this repo
- `wms_kpi_sql_scripts.sql` — SQLite/DBeaver SQL: validation, KPI definitions, warehouse-month trends, allocation exception analysis by reason and warehouse.
- `wms_kpi_analysis_workbook.xlsx` — analysis workbook with KPI tables.
- `wms_kpi_project_report.docx` — full project report: methods, findings, limitations, improvement roadmap.

## Skills demonstrated
SQL (joins, CTEs, conditional aggregation, reconciliation) · KPI framework design · Data validation & integrity checks · Inventory accuracy & allocation analysis · Exception root-cause analysis · Tableau dashboarding · Translating findings into WMS/process requirements

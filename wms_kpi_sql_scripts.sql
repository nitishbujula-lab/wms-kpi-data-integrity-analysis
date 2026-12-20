/*
WMS KPI & Data Integrity Analysis
Warehouse Operations Analytics — SQL Reference Pack
Dialect: SQLite | Editor: DBeaver

PROVENANCE
- Queries in Sections 01–10 are reconstructed from the archived CSV schemas and
  documented KPI outputs. They were tested against the archived CSVs loaded into
  SQLite for this package. Your DBeaver table names must match the names below.
- Section 11 is the Assignment 3B query. It was tested against the archived
  inventory_allocations.csv and reproduces the documented example rows.
- Section 12 is an optional Assignment 3C extension; it is a draft, not confirmed
  as executed by the user.
- Lot-level inventory SQL is not fabricated because the corresponding
  inventory_lots / inventory_holds raw CSVs were not present in the accessible
  project files. Their documented results are included in the report.

TABLE NAME ASSUMPTIONS
orders
order_lines
inventory_snapshots  -- import inventory_snapshots_corrected(1).csv under this name
pick_tasks
shipments
inventory_allocations
products
warehouses
*/

-- ============================================================
-- 00. BASIC DATA VALIDATION
-- ============================================================

SELECT
    COUNT(*) AS row_count,
    COUNT(DISTINCT order_id) AS distinct_orders
FROM orders;

SELECT
    COUNT(*) AS row_count,
    COUNT(DISTINCT snapshot_id) AS distinct_snapshots,
    SUM(CASE WHEN is_match = 1 THEN 1 ELSE 0 END) AS matching_snapshots
FROM inventory_snapshots;

SELECT
    COUNT(*) AS row_count,
    COUNT(DISTINCT order_line_id) AS distinct_order_lines
FROM inventory_allocations;

-- Confirm allocation statuses and exception reasons before filtering.
SELECT allocation_status, COUNT(*) AS record_count
FROM inventory_allocations
GROUP BY allocation_status
ORDER BY record_count DESC;

SELECT exception_reason, COUNT(*) AS exception_records
FROM inventory_allocations
WHERE allocation_status = 'Exception'
GROUP BY exception_reason
ORDER BY exception_records DESC;


-- ============================================================
-- 01. ORDER FULFILLMENT RATE BY WAREHOUSE
-- Business definition used in this project:
-- Shipped distinct orders / all distinct orders × 100.
-- ============================================================

SELECT
    warehouse_id,
    COUNT(DISTINCT CASE
        WHEN order_status = 'Shipped' THEN order_id
    END) AS completed_orders,
    COUNT(DISTINCT order_id) AS total_orders,
    ROUND(
        100.0 * COUNT(DISTINCT CASE
            WHEN order_status = 'Shipped' THEN order_id
        END) / NULLIF(COUNT(DISTINCT order_id), 0),
        2
    ) AS fulfillment_rate_pct
FROM orders
GROUP BY warehouse_id
ORDER BY warehouse_id;


-- ============================================================
-- 02. MONTHLY ORDER FULFILLMENT RATE
-- Reporting grain: one warehouse × one month.
-- ============================================================

SELECT
    warehouse_id,
    strftime('%Y-%m', order_date) AS reporting_month,
    COUNT(DISTINCT CASE
        WHEN order_status = 'Shipped' THEN order_id
    END) AS completed_orders,
    COUNT(DISTINCT order_id) AS total_orders,
    ROUND(
        100.0 * COUNT(DISTINCT CASE
            WHEN order_status = 'Shipped' THEN order_id
        END) / NULLIF(COUNT(DISTINCT order_id), 0),
        2
    ) AS fulfillment_rate_pct
FROM orders
GROUP BY warehouse_id, strftime('%Y-%m', order_date)
ORDER BY warehouse_id, reporting_month;


-- ============================================================
-- 03. INVENTORY ACCURACY BY WAREHOUSE
-- Matching snapshot records / all snapshot records × 100.
-- ============================================================

SELECT
    warehouse_id,
    COUNT(DISTINCT CASE
        WHEN is_match = 1 THEN snapshot_id
    END) AS matching_records,
    COUNT(DISTINCT snapshot_id) AS total_inventory_records,
    SUM(CASE WHEN is_match = 0 THEN 1 ELSE 0 END) AS mismatch_count,
    ROUND(
        100.0 * COUNT(DISTINCT CASE
            WHEN is_match = 1 THEN snapshot_id
        END) / NULLIF(COUNT(DISTINCT snapshot_id), 0),
        2
    ) AS inventory_accuracy_pct
FROM inventory_snapshots
GROUP BY warehouse_id
ORDER BY warehouse_id;


-- ============================================================
-- 04. MONTHLY INVENTORY ACCURACY
-- ============================================================

SELECT
    warehouse_id,
    strftime('%Y-%m', snapshot_date) AS reporting_month,
    COUNT(DISTINCT CASE
        WHEN is_match = 1 THEN snapshot_id
    END) AS matching_records,
    COUNT(DISTINCT snapshot_id) AS total_inventory_records,
    ROUND(
        100.0 * COUNT(DISTINCT CASE
            WHEN is_match = 1 THEN snapshot_id
        END) / NULLIF(COUNT(DISTINCT snapshot_id), 0),
        4
    ) AS inventory_accuracy_pct
FROM inventory_snapshots
GROUP BY warehouse_id, strftime('%Y-%m', snapshot_date)
ORDER BY warehouse_id, reporting_month;


-- ============================================================
-- 05. AVERAGE PICK TIME BY WAREHOUSE
-- Completed pick tasks only. Unit: minutes per completed task.
-- ============================================================

SELECT
    warehouse_id,
    COUNT(DISTINCT pick_task_id) AS completed_task_count,
    ROUND(AVG(pick_duration_minutes), 2) AS avg_pick_time_minutes
FROM pick_tasks
WHERE task_status = 'Completed'
GROUP BY warehouse_id
ORDER BY warehouse_id;


-- ============================================================
-- 06. ON-TIME SHIPMENT RATE BY WAREHOUSE
-- On-time shipment records / all shipment records × 100.
-- ============================================================

SELECT
    warehouse_id,
    COUNT(DISTINCT shipment_id) AS total_shipments,
    COUNT(DISTINCT CASE
        WHEN on_time_flag = 1 THEN shipment_id
    END) AS on_time_shipments,
    ROUND(
        100.0 * COUNT(DISTINCT CASE
            WHEN on_time_flag = 1 THEN shipment_id
        END) / NULLIF(COUNT(DISTINCT shipment_id), 0),
        2
    ) AS on_time_shipment_rate_pct
FROM shipments
GROUP BY warehouse_id
ORDER BY warehouse_id;


-- ============================================================
-- 07. PEARSON CORRELATION: INVENTORY ACCURACY VS FULFILLMENT
-- Uses unrounded warehouse-month percentages and pairs on
-- warehouse_id + reporting_month. 12 monthly pairs per warehouse.
-- ============================================================

WITH fulfillment AS (
    SELECT
        warehouse_id,
        strftime('%Y-%m', order_date) AS reporting_month,
        100.0 * COUNT(DISTINCT CASE
            WHEN order_status = 'Shipped' THEN order_id
        END) / NULLIF(COUNT(DISTINCT order_id), 0) AS x_fulfillment_rate
    FROM orders
    GROUP BY warehouse_id, strftime('%Y-%m', order_date)
),
accuracy AS (
    SELECT
        warehouse_id,
        strftime('%Y-%m', snapshot_date) AS reporting_month,
        100.0 * COUNT(DISTINCT CASE
            WHEN is_match = 1 THEN snapshot_id
        END) / NULLIF(COUNT(DISTINCT snapshot_id), 0) AS y_inventory_accuracy
    FROM inventory_snapshots
    GROUP BY warehouse_id, strftime('%Y-%m', snapshot_date)
),
paired AS (
    SELECT
        f.warehouse_id,
        f.reporting_month,
        f.x_fulfillment_rate,
        a.y_inventory_accuracy
    FROM fulfillment f
    INNER JOIN accuracy a
        ON f.warehouse_id = a.warehouse_id
       AND f.reporting_month = a.reporting_month
),
means AS (
    SELECT
        warehouse_id,
        AVG(x_fulfillment_rate) AS mean_x,
        AVG(y_inventory_accuracy) AS mean_y
    FROM paired
    GROUP BY warehouse_id
),
deviations AS (
    SELECT
        p.warehouse_id,
        p.x_fulfillment_rate - m.mean_x AS dx,
        p.y_inventory_accuracy - m.mean_y AS dy
    FROM paired p
    INNER JOIN means m
        ON p.warehouse_id = m.warehouse_id
)
SELECT
    warehouse_id,
    ROUND(
        SUM(dx * dy) /
        NULLIF(SQRT(SUM(dx * dx) * SUM(dy * dy)), 0),
        4
    ) AS pearson_correlation
FROM deviations
GROUP BY warehouse_id
ORDER BY warehouse_id;


-- ============================================================
-- 08. ALLOCATION FILL RATE BY WAREHOUSE
-- Confirmed statuses only: Allocated + Exception.
-- Fill rate = allocated units / requested units × 100.
-- ============================================================

SELECT
    warehouse_id,
    SUM(quantity_requested) AS total_requested_units,
    SUM(quantity_allocated) AS total_allocated_units,
    SUM(quantity_requested - quantity_allocated) AS total_shortage_units,
    ROUND(
        100.0 * SUM(quantity_allocated) /
        NULLIF(SUM(quantity_requested), 0),
        2
    ) AS allocation_fill_rate_pct
FROM inventory_allocations
WHERE allocation_status IN ('Allocated', 'Exception')
  AND quantity_requested > 0
  AND quantity_allocated >= 0
  AND quantity_allocated <= quantity_requested
GROUP BY warehouse_id
ORDER BY warehouse_id;


-- ============================================================
-- 09. CONFIRMED ALLOCATION ORDER-LINE RATE BY WAREHOUSE
-- Denominator includes Allocated + Exception order lines only.
-- ============================================================

SELECT
    warehouse_id,
    COUNT(DISTINCT CASE
        WHEN allocation_status = 'Allocated' THEN order_line_id
    END) AS allocated_order_lines,
    COUNT(DISTINCT CASE
        WHEN allocation_status = 'Exception' THEN order_line_id
    END) AS exception_order_lines,
    COUNT(DISTINCT order_line_id) AS confirmed_order_lines,
    ROUND(
        100.0 * COUNT(DISTINCT CASE
            WHEN allocation_status = 'Allocated' THEN order_line_id
        END) / NULLIF(COUNT(DISTINCT order_line_id), 0),
        2
    ) AS allocated_order_line_rate_pct,
    ROUND(
        100.0 * COUNT(DISTINCT CASE
            WHEN allocation_status = 'Exception' THEN order_line_id
        END) / NULLIF(COUNT(DISTINCT order_line_id), 0),
        2
    ) AS exception_order_line_rate_pct
FROM inventory_allocations
WHERE allocation_status IN ('Allocated', 'Exception')
GROUP BY warehouse_id
ORDER BY warehouse_id;


-- ============================================================
-- 10. NETWORK-LEVEL EXCEPTION REASON SUMMARY
-- One row per exception reason across all warehouses.
-- ============================================================

WITH exception_summary AS (
    SELECT
        exception_reason,
        COUNT(DISTINCT order_line_id) AS exception_order_lines,
        SUM(quantity_requested) AS total_requested_units,
        SUM(quantity_allocated) AS total_allocated_units,
        SUM(quantity_requested - quantity_allocated) AS total_unallocated_units
    FROM inventory_allocations
    WHERE allocation_status = 'Exception'
      AND quantity_requested > 0
      AND quantity_allocated >= 0
      AND quantity_allocated <= quantity_requested
    GROUP BY exception_reason
)
SELECT
    *,
    ROUND(
        100.0 * exception_order_lines /
        NULLIF(SUM(exception_order_lines) OVER (), 0),
        2
    ) AS exception_frequency_pct,
    ROUND(
        100.0 * total_unallocated_units /
        NULLIF(SUM(total_unallocated_units) OVER (), 0),
        2
    ) AS unallocated_impact_pct,
    ROUND(
        1.0 * total_unallocated_units /
        NULLIF(exception_order_lines, 0),
        2
    ) AS avg_unallocated_units_per_line
FROM exception_summary
ORDER BY total_unallocated_units DESC;


-- ============================================================
-- 11. ASSIGNMENT 3B — REASON-SPECIFIC EXCEPTION RATES
-- Required output:
-- Warehouse | Exception reason | Exception lines |
-- Confirmed lines | Reason-specific rate
--
-- Step 1: total confirmed allocation lines per warehouse.
-- Step 2: exception lines and unallocated units per warehouse/reason.
-- Step 3: join on warehouse_id and calculate the rate.
-- ============================================================

WITH total_line AS (
    SELECT
        warehouse_id,
        COUNT(DISTINCT CASE
            WHEN allocation_status = 'Allocated' THEN order_line_id
        END) AS allocated_order_lines,
        COUNT(DISTINCT CASE
            WHEN allocation_status = 'Exception' THEN order_line_id
        END) AS warehouse_exception_lines,
        COUNT(DISTINCT order_line_id) AS confirmed_lines
    FROM inventory_allocations
    WHERE allocation_status IN ('Allocated', 'Exception')
    GROUP BY warehouse_id
),
exception_summary AS (
    SELECT
        ia.warehouse_id,
        ia.exception_reason,
        COUNT(DISTINCT ia.order_line_id) AS exception_lines,
        SUM(ia.quantity_requested) AS total_requested_units,
        SUM(ia.quantity_allocated) AS total_allocated_units,
        SUM(ia.quantity_requested - ia.quantity_allocated) AS total_unallocated_units
    FROM inventory_allocations ia
    WHERE ia.allocation_status = 'Exception'
      AND ia.quantity_requested > 0
      AND ia.quantity_allocated >= 0
      AND ia.quantity_allocated <= ia.quantity_requested
    GROUP BY ia.warehouse_id, ia.exception_reason
)
SELECT
    es.warehouse_id,
    es.exception_reason,
    es.exception_lines,
    tl.confirmed_lines,
    ROUND(
        100.0 * es.exception_lines /
        NULLIF(tl.confirmed_lines, 0),
        2
    ) AS reason_specific_rate_pct,
    ROUND(
        100.0 * es.exception_lines /
        NULLIF(SUM(es.exception_lines) OVER (), 0),
        2
    ) AS network_exception_share_pct,
    ROUND(
        100.0 * es.total_unallocated_units /
        NULLIF(SUM(es.total_unallocated_units) OVER (), 0),
        2
    ) AS network_unallocated_impact_pct,
    ROUND(
        1.0 * es.total_unallocated_units /
        NULLIF(es.exception_lines, 0),
        2
    ) AS avg_unallocated_units_per_line
FROM exception_summary es
INNER JOIN total_line tl
    ON es.warehouse_id = tl.warehouse_id
ORDER BY es.warehouse_id, reason_specific_rate_pct DESC;


-- ============================================================
-- 12. ASSIGNMENT 3C — OPTIONAL DRAFT, NOT CONFIRMED EXECUTED
-- Contribution of each reason to all exception lines / unallocated
-- units inside its own warehouse. Use after reviewing Assignment 3B.
-- ============================================================

WITH total_line AS (
    SELECT
        warehouse_id,
        COUNT(DISTINCT CASE
            WHEN allocation_status = 'Exception' THEN order_line_id
        END) AS warehouse_exception_lines,
        SUM(CASE
            WHEN allocation_status = 'Exception'
            THEN quantity_requested - quantity_allocated
            ELSE 0
        END) AS warehouse_unallocated_units
    FROM inventory_allocations
    WHERE allocation_status IN ('Allocated', 'Exception')
    GROUP BY warehouse_id
),
exception_summary AS (
    SELECT
        warehouse_id,
        exception_reason,
        COUNT(DISTINCT order_line_id) AS exception_lines,
        SUM(quantity_requested - quantity_allocated) AS reason_unallocated_units
    FROM inventory_allocations
    WHERE allocation_status = 'Exception'
      AND quantity_requested > 0
      AND quantity_allocated >= 0
      AND quantity_allocated <= quantity_requested
    GROUP BY warehouse_id, exception_reason
)
SELECT
    es.warehouse_id,
    es.exception_reason,
    es.exception_lines,
    tl.warehouse_exception_lines,
    ROUND(
        100.0 * es.exception_lines /
        NULLIF(tl.warehouse_exception_lines, 0),
        2
    ) AS warehouse_exception_contribution_pct,
    es.reason_unallocated_units,
    tl.warehouse_unallocated_units,
    ROUND(
        100.0 * es.reason_unallocated_units /
        NULLIF(tl.warehouse_unallocated_units, 0),
        2
    ) AS warehouse_unallocated_impact_pct
FROM exception_summary es
INNER JOIN total_line tl
    ON es.warehouse_id = tl.warehouse_id
ORDER BY es.warehouse_id, warehouse_exception_contribution_pct DESC;


/*
IMPORTANT INTERPRETATION NOTE
In the archived data, every row with allocation_status='Exception' has
quantity_allocated=0. Therefore, an allocation_rate_pct calculated only
inside the Exception subset will equal 0% for every reason. Do not interpret
that as the warehouse's overall allocation fill rate. Use Section 08 for
the fill rate across Allocated + Exception records.

LOT-LEVEL INVENTORY KPI SQL
The archived project notes report on-hand, quality-hold, expired, reserved,
and eligible inventory. The corresponding raw inventory_lots / inventory_holds
tables and their exact schemas were not present in the accessible file bundle.
No guessed query is provided for those measures.
*/

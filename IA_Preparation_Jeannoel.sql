
-- ============================================================
-- STEP 1: Drop staging/clean tables if re-running
-- ============================================================

DROP TABLE IF EXISTS stg_transactions;
DROP TABLE IF EXISTS transactions_clean;
DROP TABLE IF EXISTS products_clean;
DROP TABLE IF EXISTS stores_clean;
DROP TABLE IF EXISTS analysis_ready;


-- ============================================================
-- STEP 2: Clean TRANSACTIONS
--   • Deduplicate: keep first occurrence per transaction_id
--   • Normalize mixed date formats to YYYY-MM-DD
--     (3 formats found: M/D/YYYY, YYYY-MM-DD, Mon DD YYYY)
--   • Impute NULL/blank units: units = ROUND(total_amount / unit_price, 0)
--   • Impute NULL total_amount: total_amount = units * unit_price
--   • Cast numeric columns to REAL
--   • TRIM whitespace from all text columns
-- ============================================================

CREATE TABLE transactions_clean AS
WITH deduped AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY transaction_id ORDER BY rowid) AS rn
    FROM raw_transactions
),
date_normalized AS (
    SELECT
        TRIM(transaction_id) AS "Transaction Id",
        -- Normalize to YYYY-MM-DD across all three formats
        CASE
            -- Already ISO 8601: 2025-09-18
            WHEN TRIM(date) LIKE '____-__-__'
                THEN TRIM(date)
            -- US slash format M/D/YYYY or MM/DD/YYYY: 2/2/2025, 10/3/2025
            WHEN TRIM(date) LIKE '%/%/%'
                THEN printf('%04d-%02d-%02d',
                    CAST(substr(TRIM(date), instr(TRIM(date), '/', 1, 2) + 1) AS INTEGER),
                    CAST(substr(TRIM(date), 1, instr(TRIM(date), '/') - 1) AS INTEGER),
                    CAST(substr(TRIM(date), instr(TRIM(date), '/') + 1,
                         instr(TRIM(date), '/', 1, 2) - instr(TRIM(date), '/') - 1) AS INTEGER))
            -- Month-name format: Jan 01 2025, Aug 24 2025
            WHEN TRIM(date) LIKE 'Jan %' THEN printf('2025-01-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            WHEN TRIM(date) LIKE 'Feb %' THEN printf('2025-02-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            WHEN TRIM(date) LIKE 'Mar %' THEN printf('2025-03-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            WHEN TRIM(date) LIKE 'Apr %' THEN printf('2025-04-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            WHEN TRIM(date) LIKE 'May %' THEN printf('2025-05-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            WHEN TRIM(date) LIKE 'Jun %' THEN printf('2025-06-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            WHEN TRIM(date) LIKE 'Jul %' THEN printf('2025-07-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            WHEN TRIM(date) LIKE 'Aug %' THEN printf('2025-08-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            WHEN TRIM(date) LIKE 'Sep %' THEN printf('2025-09-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            WHEN TRIM(date) LIKE 'Oct %' THEN printf('2025-10-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            WHEN TRIM(date) LIKE 'Nov %' THEN printf('2025-11-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            WHEN TRIM(date) LIKE 'Dec %' THEN printf('2025-12-%02d', CAST(substr(TRIM(date), 5, 2) AS INTEGER))
            ELSE TRIM(date)
        END AS "Date",
        TRIM(store_id)   AS "Store Id",
        TRIM(product_id) AS "Product Id",
        CAST(unit_price  AS REAL) AS "Unit Price",
        -- Impute NULL units using total_amount / unit_price
        CASE
            WHEN units IS NULL OR CAST(units AS TEXT) = ''
                THEN ROUND(CAST(total_amount AS REAL) / CAST(unit_price AS REAL), 0)
            ELSE CAST(units AS REAL)
        END AS "Units",
        -- Impute NULL total_amount using units * unit_price
        CASE
            WHEN total_amount IS NULL OR CAST(total_amount AS TEXT) = ''
                THEN ROUND(
                    CASE WHEN units IS NULL OR CAST(units AS TEXT) = ''
                         THEN ROUND(CAST(total_amount AS REAL) / CAST(unit_price AS REAL), 0)
                         ELSE CAST(units AS REAL)
                    END * CAST(unit_price AS REAL), 2)
            ELSE CAST(total_amount AS REAL)
        END AS "Total Amount"
    FROM deduped
    WHERE rn = 1
)
SELECT * FROM date_normalized;

-- Verify deduplication (expect 205 rows)
SELECT 'Transactions after dedup & clean:' AS step, COUNT(*) AS row_count
FROM transactions_clean;


-- ============================================================
-- STEP 3: Clean PRODUCTS
--   • TRIM all text columns
--   • Standardize category to Title Case
--     (handles: 'BEVERAGES', 'beverages', 'Beverages ' → 'Beverages')
-- ============================================================

CREATE TABLE products_clean AS
SELECT
    TRIM(product_id)   AS "Product Id",
    TRIM(product_name) AS "Product Name",
    UPPER(SUBSTR(TRIM(LOWER(category)), 1, 1)) ||
        SUBSTR(TRIM(LOWER(category)), 2)       AS "Category",
    CAST(unit_cost AS REAL)                    AS "Unit Cost"
FROM raw_products;

-- Verify: expect 4 distinct categories
SELECT DISTINCT "Category" FROM products_clean ORDER BY "Category";


-- ============================================================
-- STEP 4: Clean STORES
--   • TRIM all text columns
--   • Impute NULL region with the correct geographic value
--     (S005 = Bahaghari Iloilo → 'Visayas', not generic 'Unknown')
-- ============================================================

CREATE TABLE stores_clean AS
SELECT
    TRIM(store_id)   AS "Store Id",
    TRIM(store_name) AS "Store Name",
    CASE
        WHEN TRIM(region) IS NULL OR TRIM(region) = ''
            THEN 'Visayas'   -- S005 Bahaghari Iloilo is in Western Visayas
        ELSE TRIM(region)
    END AS "Region"
FROM raw_stores;

-- Verify: no NULL regions
SELECT "Store Name", "Region" FROM stores_clean ORDER BY "Store Id";


-- ============================================================
-- STEP 5: Filter to most recent full year (2025)
-- ============================================================

CREATE TABLE stg_transactions AS
SELECT *
FROM transactions_clean
WHERE "Date" LIKE '2025%';

-- Verify row count (expect 205)
SELECT 'Transactions filtered to 2025:' AS step, COUNT(*) AS row_count
FROM stg_transactions;


-- ============================================================
-- STEP 6: JOIN — Build analysis-ready dataset (star schema)
--   Fact  : stg_transactions
--   Dim 1 : products_clean  (joined on Product Id)
--   Dim 2 : stores_clean    (joined on Store Id)
--   Derived column: Gross Profit = (Unit Price − Unit Cost) × Units
-- ============================================================

CREATE TABLE analysis_ready AS
SELECT
    t."Transaction Id",
    t."Date",
    t."Store Id",
    s."Store Name",
    s."Region",
    t."Product Id",
    p."Product Name",
    p."Category",
    CAST(t."Units" AS INTEGER)     AS "Units",
    t."Unit Price",
    t."Total Amount",
    p."Unit Cost",
    ROUND((t."Unit Price" - p."Unit Cost") * t."Units", 2) AS "Gross Profit"
FROM stg_transactions    t
LEFT JOIN products_clean p ON t."Product Id" = p."Product Id"
LEFT JOIN stores_clean   s ON t."Store Id"   = s."Store Id";


-- ============================================================
-- STEP 7: Validation queries
-- ============================================================

-- Row count (expect 205 rows × 13 columns)
SELECT 'Final analysis-ready rows:' AS step, COUNT(*) AS row_count
FROM analysis_ready;

-- Check for any NULL joins (expect 0)
SELECT 'NULL product joins:' AS check_type, COUNT(*) AS null_count
FROM analysis_ready WHERE "Product Name" IS NULL
UNION ALL
SELECT 'NULL store joins:', COUNT(*)
FROM analysis_ready WHERE "Store Name" IS NULL;

-- Total Revenue (expect ₱56,680)
SELECT 'Total Revenue (₱):' AS metric,
       ROUND(SUM("Total Amount"), 2) AS value
FROM analysis_ready;

-- Sales summary by Region
SELECT
    "Region",
    COUNT(*)                              AS "Transactions",
    ROUND(SUM("Total Amount"), 2)         AS "Total Sales",
    ROUND(AVG("Total Amount"), 2)         AS "Average Order Value",
    ROUND(SUM("Gross Profit"), 2)         AS "Gross Profit"
FROM analysis_ready
GROUP BY "Region"
ORDER BY "Total Sales" DESC;

-- Sales summary by Category
SELECT
    "Category",
    ROUND(SUM("Total Amount"), 2)         AS "Total Sales",
    ROUND(SUM("Total Amount") * 100.0
          / (SELECT SUM("Total Amount") FROM analysis_ready), 2) AS "% of Total",
    ROUND(AVG("Total Amount"), 2)         AS "Average Order Value"
FROM analysis_ready
GROUP BY "Category"
ORDER BY "Total Sales" DESC;

-- Top 5 products by revenue
SELECT
    "Product Name",
    "Category",
    COUNT(*)                              AS "Transactions",
    ROUND(SUM("Total Amount"), 2)         AS "Total Sales"
FROM analysis_ready
GROUP BY "Product Id", "Product Name", "Category"
ORDER BY "Total Sales" DESC
LIMIT 5;

-- ============================================================
-- END OF SCRIPT
-- ============================================================

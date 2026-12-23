 -- ============================================================================
-- File:     02_data_cleaning.sql
-- Project:  Retail Sales Analytics (T-SQL / SQL Server)
-- Purpose:  Data-quality audit, staging-to-warehouse cleaning/loading,
--           calculated sales metrics, and reporting view creation
-- Runner:   Audit block starts with "-- name: dq_audit" for pipeline logging;
--           remaining blocks load warehouse tables and create vw_sales_report
-- Fixes:    1. Duplicate order rows         -> ROW_NUMBER() de-duplication
--           2. Region typos ('west',' West ') -> LTRIM/RTRIM + proper-case
--           3. NULL discounts in order_items -> COALESCE(..., 0)
-- Concepts: T-SQL CTEs/subqueries, ROW_NUMBER() window function,
--           LTRIM/RTRIM/SUBSTRING/UPPER/LOWER, COALESCE, ROUND,
--           YEAR/FORMAT/CONVERT date formatting, multi-table JOINs, CREATE VIEW
-- ============================================================================

-- Data-quality audit (run BEFORE cleaning; results are logged by the pipeline)
-- name: dq_audit
SELECT 'duplicate_orders' AS issue,
       COUNT(*) - COUNT(DISTINCT order_id) AS rows_affected
FROM stg_orders
UNION ALL
SELECT 'messy_region_text',
       COUNT(*)
FROM stg_customers
WHERE region <> LTRIM(RTRIM(region))
   OR region <> UPPER(SUBSTRING(LTRIM(RTRIM(region)), 1, 1))
                + LOWER(SUBSTRING(LTRIM(RTRIM(region)), 2, LEN(LTRIM(RTRIM(region)))))
UNION ALL
SELECT 'null_discount',
       COUNT(*)
FROM stg_order_items
WHERE discount IS NULL;

-- Customers: standardise region and city text
INSERT INTO dim_customer (customer_id, customer_name, segment, region, city, signup_date)
SELECT customer_id,
       LTRIM(RTRIM(customer_name)) AS customer_name,
       LTRIM(RTRIM(segment))       AS segment,
       CASE
           WHEN LTRIM(RTRIM(region)) = '' THEN NULL
           ELSE UPPER(SUBSTRING(LTRIM(RTRIM(region)), 1, 1))
                + LOWER(SUBSTRING(LTRIM(RTRIM(region)), 2, LEN(LTRIM(RTRIM(region)))))
       END                         AS region,
       LTRIM(RTRIM(city))          AS city,
       signup_date
FROM stg_customers;

-- Products: load product dimension
INSERT INTO dim_product (product_id, product_name, category, sub_category, unit_cost, unit_price)
SELECT product_id,
       product_name,
       category,
       sub_category,
       unit_cost,
       unit_price
FROM stg_products;

-- Orders: keep exactly one row per order_id
INSERT INTO fact_orders (order_id, order_date, customer_id, ship_mode)
SELECT order_id,
       order_date,
       customer_id,
       ship_mode
FROM (
    SELECT o.*,
           ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_date) AS rn
    FROM stg_orders o
) AS ranked_orders
WHERE rn = 1;

-- Sales lines: derive revenue / cost / profit once here so every report agrees
INSERT INTO fact_sales (order_item_id, order_id, product_id, quantity, discount, revenue, cost, profit)
SELECT oi.order_item_id,
       oi.order_id,
       oi.product_id,
       oi.quantity,
       COALESCE(oi.discount, 0)                                                     AS discount,
       ROUND(oi.quantity * p.unit_price * (1 - COALESCE(oi.discount, 0)), 2)       AS revenue,
       ROUND(oi.quantity * p.unit_cost, 2)                                          AS cost,
       ROUND(oi.quantity * p.unit_price * (1 - COALESCE(oi.discount, 0))
             - oi.quantity * p.unit_cost, 2)                                        AS profit
FROM stg_order_items oi
JOIN dim_product p
  ON p.product_id = oi.product_id;

-- Reporting view = one wide, Power BI-friendly table
IF OBJECT_ID('dbo.vw_sales_report', 'V') IS NOT NULL
    DROP VIEW dbo.vw_sales_report;
GO

CREATE VIEW dbo.vw_sales_report AS
SELECT s.order_item_id,
       s.order_id,
       o.order_date,
       YEAR(o.order_date)               AS order_year,
       CONVERT(VARCHAR(7), o.order_date, 120) AS order_month,
       o.ship_mode,
       c.customer_id,
       c.segment,
       c.region,
       c.city,
       p.product_id,
       p.product_name,
       p.category,
       p.sub_category,
       s.quantity,
       s.discount,
       s.revenue,
       s.cost,
       s.profit
FROM fact_sales s
JOIN fact_orders o
  ON o.order_id = s.order_id
JOIN dim_customer c
  ON c.customer_id = o.customer_id
JOIN dim_product p
  ON p.product_id = s.product_id;
GO

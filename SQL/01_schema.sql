 -- ============================================================================
-- File:     01_schema.sql
-- Project:  Retail Sales Analytics (T-SQL / SQL Server)
-- Purpose:  Star-schema dimension and fact tables plus supporting indexes for
--           cleaned retail sales data (staging tables loaded via Python)
-- Runner:   Executed before 02_data_cleaning.sql and 03_business_analysis.sql;
--           staging tables (stg_orders, stg_order_items, stg_customers,
--           stg_products) are loaded separately by python/run_pipeline.py
-- Concepts: T-SQL DDL, CREATE TABLE, PRIMARY KEY, FOREIGN KEY, CHECK
--           constraints, NOT NULL, DECIMAL/INT/DATE/VARCHAR types,
--           IF OBJECT_ID drops, CREATE INDEX
-- ============================================================================

-- Staging tables (stg_orders, stg_order_items, stg_customers, stg_products)
-- are loaded raw by python/run_pipeline.py without warehouse constraints.

IF OBJECT_ID('dbo.fact_sales', 'U') IS NOT NULL
    DROP TABLE dbo.fact_sales;
GO

IF OBJECT_ID('dbo.fact_orders', 'U') IS NOT NULL
    DROP TABLE dbo.fact_orders;
GO

IF OBJECT_ID('dbo.dim_product', 'U') IS NOT NULL
    DROP TABLE dbo.dim_product;
GO

IF OBJECT_ID('dbo.dim_customer', 'U') IS NOT NULL
    DROP TABLE dbo.dim_customer;
GO

CREATE TABLE dbo.dim_customer (
    customer_id   VARCHAR(50)  NOT NULL PRIMARY KEY,
    customer_name VARCHAR(150) NOT NULL,
    segment       VARCHAR(50)  NOT NULL,
    region        VARCHAR(50)  NOT NULL,
    city          VARCHAR(100) NOT NULL,
    signup_date   DATE         NULL
);

CREATE TABLE dbo.dim_product (
    product_id   VARCHAR(50)    NOT NULL PRIMARY KEY,
    product_name VARCHAR(200)   NOT NULL,
    category     VARCHAR(100)   NOT NULL,
    sub_category VARCHAR(100)   NOT NULL,
    unit_cost    DECIMAL(18, 2) NOT NULL CHECK (unit_cost >= 0),
    unit_price   DECIMAL(18, 2) NOT NULL CHECK (unit_price >= 0)
);

CREATE TABLE dbo.fact_orders (
    order_id    VARCHAR(50) NOT NULL PRIMARY KEY,
    order_date  DATE        NOT NULL,
    customer_id VARCHAR(50) NOT NULL REFERENCES dbo.dim_customer(customer_id),
    ship_mode   VARCHAR(50) NOT NULL
);

CREATE TABLE dbo.fact_sales (
    order_item_id INT            NOT NULL PRIMARY KEY,
    order_id      VARCHAR(50)    NOT NULL REFERENCES dbo.fact_orders(order_id),
    product_id    VARCHAR(50)    NOT NULL REFERENCES dbo.dim_product(product_id),
    quantity      INT            NOT NULL CHECK (quantity > 0),
    discount      DECIMAL(5, 4)  NOT NULL CHECK (discount BETWEEN 0 AND 1),
    revenue       DECIMAL(18, 2) NOT NULL, -- qty * unit_price * (1 - discount)
    cost          DECIMAL(18, 2) NOT NULL, -- qty * unit_cost
    profit        DECIMAL(18, 2) NOT NULL  -- revenue - cost
);

CREATE INDEX idx_orders_date     ON dbo.fact_orders(order_date);
CREATE INDEX idx_orders_customer ON dbo.fact_orders(customer_id);
CREATE INDEX idx_sales_order     ON dbo.fact_sales(order_id);
CREATE INDEX idx_sales_product   ON dbo.fact_sales(product_id);
GO


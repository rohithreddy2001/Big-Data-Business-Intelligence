-- 1. Create the 4 Medallion Schemas (Slide 22 & Slide 56)
CREATE DATABASE IF NOT EXISTS bronze_raw CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE DATABASE IF NOT EXISTS quarantine_errors CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE DATABASE IF NOT EXISTS silver_clean CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE DATABASE IF NOT EXISTS gold_bi CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- 2. BRONZE TABLES (Raw, append-only, GDPR-pseudonymized at ingestion)
USE bronze_raw;

DROP TABLE IF EXISTS bronze_departments;
CREATE TABLE bronze_departments (
    department_id INT,
    department VARCHAR(100),
    ingested_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

DROP TABLE IF EXISTS bronze_aisles;
CREATE TABLE bronze_aisles (
    aisle_id INT,
    aisle VARCHAR(150),
    ingested_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

DROP TABLE IF EXISTS bronze_products;
CREATE TABLE bronze_products (
    product_id INT,
    product_name VARCHAR(255),
    aisle_id INT,
    department_id INT,
    ingested_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

DROP TABLE IF EXISTS bronze_orders;
CREATE TABLE bronze_orders (
    order_id INT,
    user_id_hash VARCHAR(64), -- GDPR Art. 5(1)(c): SHA-256 pseudonymized instead of raw user_id
    eval_set VARCHAR(20),
    order_number INT,
    order_dow INT,
    order_hour_of_day INT,
    days_since_prior_order DOUBLE,
    ingested_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

DROP TABLE IF EXISTS bronze_order_products;
CREATE TABLE bronze_order_products (
    order_id INT,
    product_id INT,
    add_to_cart_order INT,
    reordered INT,
    ingested_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

DROP TABLE IF EXISTS bronze_eurostat_food_waste;
CREATE TABLE bronze_eurostat_food_waste (
    freq VARCHAR(20),
    unit VARCHAR(50),
    nace_r2 VARCHAR(50),
    waste VARCHAR(50),
    geo VARCHAR(20),
    time_period VARCHAR(20),
    obs_value DOUBLE,
    ingested_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

DROP TABLE IF EXISTS bronze_german_holidays;
CREATE TABLE bronze_german_holidays (
    holiday_date VARCHAR(20),
    local_name VARCHAR(150),
    english_name VARCHAR(150),
    country_code VARCHAR(10),
    holiday_type VARCHAR(50),
    ingested_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- 3. QUARANTINE TABLES (Isolates failed rows with audit reason - Slide 56)
USE quarantine_errors;

DROP TABLE IF EXISTS quarantine_orders;
CREATE TABLE quarantine_orders (
    order_id INT,
    user_id_hash VARCHAR(64),
    eval_set VARCHAR(20),
    order_number INT,
    order_dow INT,
    order_hour_of_day INT,
    days_since_prior_order DOUBLE,
    failed_rule VARCHAR(100),
    quarantined_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

DROP TABLE IF EXISTS quarantine_order_products;
CREATE TABLE quarantine_order_products (
    order_id INT,
    product_id INT,
    add_to_cart_order INT,
    reordered INT,
    failed_rule VARCHAR(100),
    quarantined_at DATETIME DEFAULT CURRENT_TIMESTAMP
);



SELECT 'bronze_departments' AS table_name, COUNT(*) AS row_count FROM bronze_raw.bronze_departments
UNION ALL SELECT 'bronze_aisles', COUNT(*) FROM bronze_raw.bronze_aisles
UNION ALL SELECT 'bronze_products', COUNT(*) FROM bronze_raw.bronze_products
UNION ALL SELECT 'bronze_orders', COUNT(*) FROM bronze_raw.bronze_orders
UNION ALL SELECT 'bronze_order_products', COUNT(*) FROM bronze_raw.bronze_order_products
UNION ALL SELECT 'bronze_eurostat_food_waste', COUNT(*) FROM bronze_raw.bronze_eurostat_food_waste
UNION ALL SELECT 'bronze_german_holidays', COUNT(*) FROM bronze_raw.bronze_german_holidays;



USE gold_bi;

-- Temporarily disable safe update mode for this session
SET SQL_SAFE_UPDATES = 0;

-- 1. Update sector_name mapping in fact_eu_waste_benchmark to match exact Eurostat codes
UPDATE fact_eu_waste_benchmark
SET sector_name = CASE sector_code
    WHEN 'G46_G47_FOOD' THEN 'Wholesale & Retail Food Distribution'
    WHEN 'I55_I56_N-S_FOOD' THEN 'Restaurants & Food Services'
    WHEN 'C10_C11' THEN 'Food & Beverage Manufacturing'
    WHEN 'HH' THEN 'Households'
    WHEN 'A01_A03_FOOD' THEN 'Primary Production (Agriculture/Fishing)'
    WHEN 'TOT' THEN 'All Sectors Total'
    ELSE sector_code
END;

-- Re-enable safe update mode
SET SQL_SAFE_UPDATES = 1;

-- 2. Create dim_department for clean 1:* Star Schema relationship in Power BI
DROP TABLE IF EXISTS dim_department;
CREATE TABLE dim_department AS
SELECT DISTINCT department_id, department, perishability_tier, avg_shelf_life_days
FROM dim_product;

ALTER TABLE dim_department ADD PRIMARY KEY (department_id);
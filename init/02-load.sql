-- Batna Shop 360: load CSV data into the existing star schema
--
-- Instruction on how to run this file (must follow):
--   1. Execute ONLY "STEP 1" first to create staging_sales.
--   2. In pgAdmin, right-click staging_sales > Import/Export Data.
--      Import final-clean.csv, enable Header, choose CSV format.
--      Map the 13 CSV columns in their original order to staging_sales.
--   3. After the import succeeds, execute this file from "STEP 2" onward.
--
-- The staging table is intentionally persistent (not TEMP), because the
-- pgAdmin import and this script run in separate database sessions.


-- PgAdmin DB credentials:
-- Name:	Batna Shop 360
-- Host:	postgres
-- Port:	5432
-- Maintenance DB:	batna_shop_360
-- Username:	batna
-- Password:	batna_local_password

-- STEP 1 - Creating the staging table ( very important:run this before importing the CSV)
CREATE TABLE IF NOT EXISTS staging_sales (
    customer_id  VARCHAR(5),
    name         VARCHAR(50),
    city         VARCHAR(40),
    country      VARCHAR(30),
    segment      VARCHAR(30),
    product_id   VARCHAR(4),
    product_name VARCHAR(50),
    category     VARCHAR(30),
    price        INTEGER,
    sale_id      VARCHAR(6),
    raw_date     TEXT,
    quantity     INTEGER,
    amount       INTEGER
);


-- STEP2 - Validate the imported staging data
-- Run this block only AFTER importing the CSV into staging_sales.

BEGIN;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM staging_sales) THEN
        RAISE EXCEPTION 'staging_sales is empty. Import final-clean.csv first.';
    END IF;

-- check for any row with a null column value 
    IF EXISTS (
        SELECT 1
        FROM staging_sales
        WHERE customer_id IS NULL OR name IS NULL
           OR city IS NULL OR country IS NULL OR segment IS NULL
           OR product_id IS NULL OR product_name IS NULL
           OR category IS NULL OR price IS NULL
           OR sale_id IS NULL OR raw_date IS NULL
           OR quantity IS NULL OR amount IS NULL
    ) THEN
        RAISE EXCEPTION 'CSV contains NULL values in required columns';
    END IF;

-- check for any row with an empty string column value
    IF EXISTS (
        SELECT 1
        FROM staging_sales
        WHERE btrim(customer_id) = '' OR btrim(name) = ''
           OR btrim(city) = '' OR btrim(country) = ''
           OR btrim(segment) = '' OR btrim(product_id) = ''
           OR btrim(product_name) = '' OR btrim(category) = ''
           OR btrim(sale_id) = '' OR btrim(raw_date) = ''
    ) THEN
        RAISE EXCEPTION 'CSV contains blank values in required text columns';
    END IF;

-- check if any row contains duplicate sale_id value
    IF EXISTS (
        SELECT sale_id
        FROM staging_sales
        GROUP BY sale_id
        HAVING COUNT(*) > 1
    ) THEN
        RAISE EXCEPTION 'CSV contains duplicate sale_id values';
    END IF;


-- check if any row's amount !== price * quantity
    IF EXISTS (
        SELECT 1
        FROM staging_sales
        WHERE amount <> price * quantity
    ) THEN
        RAISE EXCEPTION 'CSV validation failed: amount is not price * quantity';
    END IF;

    -- These checks prevent MIN() below from hiding conflicting source data.
    IF EXISTS (
        SELECT product_id
        FROM staging_sales
        GROUP BY product_id
        HAVING COUNT(DISTINCT product_name) > 1
            OR COUNT(DISTINCT price) > 1
    ) THEN
        RAISE EXCEPTION 'A product_id maps to multiple names or prices';
    END IF;

    IF EXISTS (
        SELECT customer_id
        FROM staging_sales
        GROUP BY customer_id
        HAVING COUNT(DISTINCT name) > 1
    ) THEN
        RAISE EXCEPTION 'A customer_id maps to multiple customer names';
    END IF;
END;
$$;


-- STEP 3 - Populate the dimension tables


-- One row per calendar date. date_id uses YYYYMMDD as an integer key.
INSERT INTO dim_time (date_id, day, month, quarter, year)
SELECT DISTINCT
    TO_CHAR(parsed.sale_date, 'YYYYMMDD')::INTEGER,
    EXTRACT(DAY FROM parsed.sale_date)::SMALLINT,
    EXTRACT(MONTH FROM parsed.sale_date)::SMALLINT,
    EXTRACT(QUARTER FROM parsed.sale_date)::SMALLINT,
    EXTRACT(YEAR FROM parsed.sale_date)::SMALLINT
FROM (
    SELECT TO_DATE(raw_date, 'FMMM/FMDD/YYYY') AS sale_date
    FROM staging_sales
) AS parsed;

-- Product IDs are natural keys in the supplied schema.
INSERT INTO dim_product (product_id, product_name, unit_price)
SELECT product_id, MIN(product_name), MIN(price)
FROM staging_sales
GROUP BY product_id;

-- Generate stable category IDs from alphabetical category order.
INSERT INTO dim_category (category_id, category_name)
SELECT
    ROW_NUMBER() OVER (ORDER BY category_name)::SMALLINT,
    category_name
FROM (
    SELECT DISTINCT category AS category_name
    FROM staging_sales
) AS categories;

-- Customer IDs are natural keys in the supplied schema.
INSERT INTO dim_customer (customer_id, customer_name)
SELECT customer_id, MIN(name)
FROM staging_sales
GROUP BY customer_id;

-- A location is the city/country pair, not city alone.
INSERT INTO dim_location (location_id, city, country)
SELECT
    ROW_NUMBER() OVER (ORDER BY city, country)::SMALLINT,
    city,
    country
FROM (
    SELECT DISTINCT city, country
    FROM staging_sales
) AS locations;

-- Generate segment IDs from alphabetical segment order.
INSERT INTO dim_segment (segment_id, segment_name)
SELECT
    ROW_NUMBER() OVER (ORDER BY segment_name)::SMALLINT,
    segment_name
FROM (
    SELECT DISTINCT segment AS segment_name
    FROM staging_sales
) AS segments;

-- STEP 4 - Populate the fact table using dimension lookups


INSERT INTO fact_sales (
    sale_id, date_id, customer_id, product_id,
    category_id, location_id, segment_id,
    quantity, sales_amount, revenue
)
SELECT
    s.sale_id,
    TO_CHAR(TO_DATE(s.raw_date, 'FMMM/FMDD/YYYY'), 'YYYYMMDD')::INTEGER,
    s.customer_id,
    s.product_id,
    c.category_id,
    l.location_id,
    seg.segment_id,
    s.quantity,
    s.amount,
    s.amount
FROM staging_sales AS s
JOIN dim_category AS c
    ON c.category_name = s.category
JOIN dim_location AS l
    ON l.city = s.city
   AND l.country = s.country
JOIN dim_segment AS seg
    ON seg.segment_name = s.segment;


-- STEP 5 - Verify the load before committing

DO $$
DECLARE
    source_count BIGINT;
    fact_count   BIGINT;
BEGIN
    SELECT COUNT(*) INTO source_count FROM staging_sales;
    SELECT COUNT(*) INTO fact_count FROM fact_sales;

    IF source_count <> fact_count THEN
        RAISE EXCEPTION
            'Load incomplete: staging has % rows, fact_sales has % rows',
            source_count, fact_count;
    END IF;
END;
$$;

COMMIT;

-- NOTE: This is a one-time load into an empty star schema. Do not rerun
-- STEP 2 onward against already populated dimension/fact tables without
-- clearing the existing data first.

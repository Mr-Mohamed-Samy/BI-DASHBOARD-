-- Batna Shop 360 -- Star schema implementation (PostgreSQL)

BEGIN;

-- ------------------------------------------------------------------
-- Dimension tables
-- ------------------------------------------------------------------

CREATE TABLE dim_time (
    date_id     INTEGER     NOT NULL,
    day         SMALLINT    NOT NULL,
    month       SMALLINT    NOT NULL,
    quarter     SMALLINT    NOT NULL,
    year        SMALLINT    NOT NULL,
    CONSTRAINT pk_dim_time PRIMARY KEY (date_id),
    CONSTRAINT chk_dim_time_month   CHECK (month   BETWEEN 1 AND 12),
    CONSTRAINT chk_dim_time_quarter CHECK (quarter BETWEEN 1 AND 4),
    CONSTRAINT chk_dim_time_day     CHECK (day     BETWEEN 1 AND 31)
);

CREATE TABLE dim_product (
    product_id   VARCHAR(4)  NOT NULL,
    product_name VARCHAR(50) NOT NULL,
    unit_price   INTEGER     NOT NULL,
    CONSTRAINT pk_dim_product PRIMARY KEY (product_id),
    CONSTRAINT chk_dim_product_price CHECK (unit_price >= 0)
);

CREATE TABLE dim_category (
    category_id   SMALLINT    NOT NULL,
    category_name VARCHAR(30) NOT NULL,
    CONSTRAINT pk_dim_category PRIMARY KEY (category_id)
);

CREATE TABLE dim_customer (
    customer_id   VARCHAR(5)  NOT NULL,
    customer_name VARCHAR(50) NOT NULL,
    CONSTRAINT pk_dim_customer PRIMARY KEY (customer_id)
);

CREATE TABLE dim_location (
    location_id SMALLINT    NOT NULL,
    city        VARCHAR(40) NOT NULL,
    country     VARCHAR(30) NOT NULL,
    CONSTRAINT pk_dim_location PRIMARY KEY (location_id)
);

CREATE TABLE dim_segment (
    segment_id   SMALLINT    NOT NULL,
    segment_name VARCHAR(30) NOT NULL,
    CONSTRAINT pk_dim_segment PRIMARY KEY (segment_id)
);

-- ------------------------------------------------------------------
-- Fact table
-- ------------------------------------------------------------------

CREATE TABLE fact_sales (
    sale_id       VARCHAR(6) NOT NULL,
    date_id       INTEGER    NOT NULL,
    customer_id   VARCHAR(5) NOT NULL,
    product_id    VARCHAR(4) NOT NULL,
    category_id   SMALLINT   NOT NULL,
    location_id   SMALLINT   NOT NULL,
    segment_id    SMALLINT   NOT NULL,
    quantity      INTEGER    NOT NULL,
    sales_amount  INTEGER    NOT NULL,
    revenue       INTEGER    NOT NULL,
    CONSTRAINT pk_fact_sales PRIMARY KEY (sale_id),
    CONSTRAINT fk_fact_sales_time     FOREIGN KEY (date_id)     REFERENCES dim_time (date_id),
    CONSTRAINT fk_fact_sales_customer FOREIGN KEY (customer_id) REFERENCES dim_customer (customer_id),
    CONSTRAINT fk_fact_sales_product  FOREIGN KEY (product_id)  REFERENCES dim_product (product_id),
    CONSTRAINT fk_fact_sales_category FOREIGN KEY (category_id) REFERENCES dim_category (category_id),
    CONSTRAINT fk_fact_sales_location FOREIGN KEY (location_id) REFERENCES dim_location (location_id),
    CONSTRAINT fk_fact_sales_segment  FOREIGN KEY (segment_id)  REFERENCES dim_segment (segment_id),
    CONSTRAINT chk_fact_sales_qty CHECK (quantity >= 0)
);

COMMIT;


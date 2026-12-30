-- STEP 1. Three schemas: raw files, preparation, warehouse
DROP SCHEMA IF EXISTS src, staging, dw CASCADE;
CREATE SCHEMA src;
CREATE SCHEMA staging;
CREATE SCHEMA dw;

-- Raw tables: same columns as the CSV files, everything as text
CREATE TABLE src.orders (order_id text, customer_id text, order_status text,
    order_purchase_timestamp text, order_approved_at text, order_delivered_carrier_date text,
    order_delivered_customer_date text, order_estimated_delivery_date text);
CREATE TABLE src.items (order_id text, order_item_id text, product_id text, seller_id text,
    shipping_limit_date text, price text, freight_value text);
CREATE TABLE src.payments (order_id text, payment_sequential text, payment_type text,
    payment_installments text, payment_value text);
CREATE TABLE src.reviews (review_id text, order_id text, review_score text, title text,
    message text, review_creation_date text, review_answer_timestamp text);
CREATE TABLE src.customers (customer_id text, customer_unique_id text, zip text, city text, state text);
CREATE TABLE src.sellers (seller_id text, zip text, city text, state text);
CREATE TABLE src.products (product_id text, category text, name_length text, description_length text,
    photos text, weight_g text, length_cm text, height_cm text, width_cm text);
CREATE TABLE src.translation (category text, category_en text);

-- Rejected rows are kept, with the reason
CREATE TABLE staging.rejects (source text, row_key text, reason text);

-- Dimensions: a surrogate key, the business key, then descriptions
CREATE TABLE dw.dim_date (date_key int PRIMARY KEY, day date UNIQUE, year int, month int, year_month text);
CREATE TABLE dw.dim_customer (customer_key int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_unique_id text UNIQUE);
CREATE TABLE dw.dim_seller (seller_key int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    seller_id text UNIQUE, city text, state text);
CREATE TABLE dw.dim_product (product_key int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id text UNIQUE, category_en text);
CREATE TABLE dw.dim_geography (geo_key int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    city text, state text, UNIQUE (city, state));
CREATE TABLE dw.dim_status (status_key int GENERATED ALWAYS AS IDENTITY PRIMARY KEY, status text UNIQUE);

-- Fact table. GRAIN: one row = one item of one order
CREATE TABLE dw.fact_sales (
    order_id text, order_item_id int,
    purchase_date_key  int REFERENCES dw.dim_date,
    delivery_date_key  int REFERENCES dw.dim_date,   -- NULL if not delivered
    estimated_date_key int REFERENCES dw.dim_date,
    customer_key int NOT NULL REFERENCES dw.dim_customer,
    seller_key   int NOT NULL REFERENCES dw.dim_seller,
    product_key  int NOT NULL REFERENCES dw.dim_product,
    geo_key      int NOT NULL REFERENCES dw.dim_geography,
    status_key   int NOT NULL REFERENCES dw.dim_status,
    price numeric(10,2), freight numeric(10,2),
    delivery_days int, late_days int, score int,
    PRIMARY KEY (order_id, order_item_id));

CREATE TABLE dw.score_mecontentement (order_id text PRIMARY KEY,
    probability numeric, predicted_class int, computed_at timestamp);

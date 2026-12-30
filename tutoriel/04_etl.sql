-- STEP 4. Fill the dimensions, then the fact table
INSERT INTO dw.dim_date
SELECT to_char(d, 'YYYYMMDD')::int, d::date, extract(year FROM d), extract(month FROM d), to_char(d, 'YYYY-MM')
FROM generate_series(timestamp '2016-01-01', timestamp '2018-12-31', interval '1 day') d;

INSERT INTO dw.dim_customer (customer_unique_id) SELECT DISTINCT customer_unique_id FROM src.customers;
INSERT INTO dw.dim_seller (seller_id, city, state) SELECT seller_id, city, state FROM src.sellers;
INSERT INTO dw.dim_geography (city, state) SELECT DISTINCT city, state FROM src.customers;
INSERT INTO dw.dim_status (status) SELECT DISTINCT order_status FROM src.orders;

INSERT INTO dw.dim_product (product_id, category_en)
SELECT p.product_id, coalesce(t.category_en, p.category, 'unknown')
FROM src.products p LEFT JOIN src.translation t USING (category);

-- One review per order: number them, the latest answer gets 1
CREATE TABLE staging.reviews AS
SELECT *, row_number() OVER (PARTITION BY order_id
                             ORDER BY review_answer_timestamp DESC, review_id) AS rn
FROM src.reviews;
INSERT INTO staging.rejects
SELECT 'reviews', review_id || '/' || order_id, 'older review' FROM staging.reviews WHERE rn > 1;

-- Give each item a reject reason, or NULL when it is valid
CREATE TABLE staging.items AS
SELECT i.*, CASE WHEN o.order_id   IS NULL THEN 'unknown order'
                 WHEN p.product_id IS NULL THEN 'unknown product'
                 WHEN s.seller_id  IS NULL THEN 'unknown seller'
                 WHEN i.price::numeric <= 0 THEN 'invalid price' END AS reason
FROM src.items i
LEFT JOIN src.orders   o ON o.order_id   = i.order_id
LEFT JOIN src.products p ON p.product_id = i.product_id
LEFT JOIN src.sellers  s ON s.seller_id  = i.seller_id;
INSERT INTO staging.rejects
SELECT 'items', order_id || '/' || order_item_id, reason FROM staging.items WHERE reason IS NOT NULL;
INSERT INTO staging.rejects
SELECT 'orders', order_id, 'order without item' FROM src.orders o
WHERE NOT EXISTS (SELECT 1 FROM src.items i WHERE i.order_id = o.order_id);
ANALYZE;

-- The fact table: join every dimension to replace ids by keys
INSERT INTO dw.fact_sales
SELECT i.order_id, i.order_item_id::int,
       d1.date_key, d2.date_key, d3.date_key,
       cu.customer_key, se.seller_key, pr.product_key, ge.geo_key, st.status_key,
       i.price::numeric, i.freight_value::numeric,
       CASE WHEN o.order_status = 'delivered'
            THEN o.order_delivered_customer_date::date - o.order_purchase_timestamp::date END,
       CASE WHEN o.order_status = 'delivered'
            THEN o.order_delivered_customer_date::date - o.order_estimated_delivery_date::date END,
       r.review_score::int
FROM staging.items i
JOIN src.orders o         ON o.order_id = i.order_id
JOIN src.customers c      ON c.customer_id = o.customer_id
JOIN dw.dim_customer cu   ON cu.customer_unique_id = c.customer_unique_id
JOIN dw.dim_geography ge  ON ge.city = c.city AND ge.state = c.state
JOIN dw.dim_seller se     ON se.seller_id = i.seller_id
JOIN dw.dim_product pr    ON pr.product_id = i.product_id
JOIN dw.dim_status st     ON st.status = o.order_status
JOIN dw.dim_date d1       ON d1.day = o.order_purchase_timestamp::date
LEFT JOIN dw.dim_date d2  ON d2.day = o.order_delivered_customer_date::date
LEFT JOIN dw.dim_date d3  ON d3.day = o.order_estimated_delivery_date::date
LEFT JOIN staging.reviews r ON r.order_id = i.order_id AND r.rn = 1
WHERE i.reason IS NULL;

-- One row per order, for delays and scores
CREATE VIEW dw.v_order AS
SELECT order_id, min(purchase_date_key) AS purchase_date_key, min(geo_key) AS geo_key,
       sum(price) AS price, sum(freight) AS freight, count(*) AS items,
       count(DISTINCT seller_key) AS sellers, min(delivery_days) AS delivery_days,
       min(late_days) AS late_days, min(score) AS score
FROM dw.fact_sales GROUP BY order_id;

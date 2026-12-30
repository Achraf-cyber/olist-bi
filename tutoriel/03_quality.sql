-- STEP 3. Count the problems before fixing them
SELECT count(*) AS no_delivery_date
FROM src.orders WHERE order_delivered_customer_date IS NULL;

SELECT count(*) AS no_category
FROM src.products WHERE category IS NULL;

SELECT count(*) AS several_reviews
FROM (SELECT order_id FROM src.reviews GROUP BY order_id HAVING count(*) > 1) x;

WITH due AS (SELECT order_id, sum(price::numeric + freight_value::numeric) AS total
             FROM src.items GROUP BY order_id),
    paid AS (SELECT order_id, sum(payment_value::numeric) AS total
             FROM src.payments GROUP BY order_id)
SELECT count(*) AS payment_gap
FROM due JOIN paid USING (order_id) WHERE abs(paid.total - due.total) > 0.01;

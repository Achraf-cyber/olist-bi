-- STEP 6. Answer the four questions
-- Sales: revenue per month and change from the previous month
WITH m AS (SELECT d.year_month, sum(f.price) AS revenue, count(DISTINCT f.order_id) AS orders
           FROM dw.fact_sales f JOIN dw.dim_date d ON d.date_key = f.purchase_date_key
           GROUP BY d.year_month)
SELECT year_month, revenue, orders, round(revenue / orders, 2) AS basket,
       round(100 * (revenue / lag(revenue) OVER (ORDER BY year_month) - 1), 1) AS change_pct
FROM m ORDER BY year_month;

-- Sales: top 10 categories and their share of the total
SELECT p.category_en, sum(f.price) AS revenue,
       round(100 * sum(f.price) / sum(sum(f.price)) OVER (), 2) AS share_pct
FROM dw.fact_sales f JOIN dw.dim_product p USING (product_key)
GROUP BY p.category_en ORDER BY revenue DESC LIMIT 10;

-- Sales: state and category, with subtotals
SELECT g.state, p.category_en, sum(f.price) AS revenue
FROM dw.fact_sales f JOIN dw.dim_geography g USING (geo_key) JOIN dw.dim_product p USING (product_key)
GROUP BY ROLLUP (g.state, p.category_en) ORDER BY g.state, revenue DESC;

-- Delivery: the 5 worst states. A rate = a sum divided by a sum
SELECT g.state, count(*) AS delivered, round(avg(o.delivery_days), 1) AS avg_days,
       round(100.0 * count(*) FILTER (WHERE o.late_days > 0) / count(*), 2) AS late_pct
FROM dw.v_order o JOIN dw.dim_geography g USING (geo_key)
WHERE o.late_days IS NOT NULL
GROUP BY g.state ORDER BY late_pct DESC LIMIT 5;

-- Satisfaction: average score by days late
SELECT CASE WHEN late_days <= 0 THEN 'on time' WHEN late_days <= 3 THEN '1 to 3'
            WHEN late_days <= 7 THEN '4 to 7'  ELSE 'more than 7' END AS lateness,
       count(score) AS orders, round(avg(score), 2) AS avg_score
FROM dw.v_order WHERE late_days IS NOT NULL
GROUP BY 1 ORDER BY min(late_days);

-- Sellers: rank inside each state
SELECT s.state, s.seller_id, sum(f.price) AS revenue,
       rank() OVER (PARTITION BY s.state ORDER BY sum(f.price) DESC) AS rank
FROM dw.fact_sales f JOIN dw.dim_seller s USING (seller_key)
GROUP BY s.state, s.seller_id ORDER BY s.state, rank;

-- Sellers: at least 20 orders and an average score below 3
SELECT s.seller_id, count(*) AS orders, round(avg(x.score), 2) AS avg_score
FROM (SELECT DISTINCT seller_key, order_id, score FROM dw.fact_sales) x JOIN dw.dim_seller s USING (seller_key)
GROUP BY s.seller_id HAVING count(*) >= 20 AND avg(x.score) < 3 ORDER BY avg_score;

-- Recommendations: late orders in Rio, high season against the rest
SELECT CASE WHEN d.year_month BETWEEN '2017-11' AND '2018-03' THEN 'Nov to March' ELSE 'other months' END AS season,
       count(*) AS delivered, round(100.0 * count(*) FILTER (WHERE o.late_days > 0) / count(*), 1) AS late_pct
FROM dw.v_order o JOIN dw.dim_geography g USING (geo_key) JOIN dw.dim_date d ON d.date_key = o.purchase_date_key
WHERE g.state = 'RJ' AND o.late_days IS NOT NULL
GROUP BY 1;

-- Recommendations: revenue share of the problem sellers
WITH bad AS (SELECT seller_key FROM (SELECT DISTINCT seller_key, order_id, score FROM dw.fact_sales) x
             GROUP BY seller_key HAVING count(*) >= 20 AND avg(score) < 3)
SELECT count(DISTINCT seller_key) FILTER (WHERE seller_key IN (SELECT seller_key FROM bad)) AS sellers,
       round(100 * sum(price) FILTER (WHERE seller_key IN (SELECT seller_key FROM bad)) / sum(price), 2) AS share_pct
FROM dw.fact_sales;

-- STEP 5. Prove that nothing was lost
SELECT (SELECT count(*) FROM src.items)                               AS rows_read,
       (SELECT count(*) FROM dw.fact_sales)                           AS rows_loaded,
       (SELECT count(*) FROM staging.rejects WHERE source = 'items')  AS rows_rejected;

SELECT (SELECT sum(price::numeric) FROM src.items) AS source_revenue,
       (SELECT sum(price) FROM dw.fact_sales)      AS warehouse_revenue;

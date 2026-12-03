/* ============================================================
   Kestrel & Co. — 03 — profile before you govern
   These queries are the trust baseline. Save the output; it is
   the 'before' half of the value story.
   ============================================================ */

USE KestrelGovernance;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'gov.profile_snapshot', N'U') IS NOT NULL DROP TABLE gov.profile_snapshot;
CREATE TABLE gov.profile_snapshot
(
    metric_name  varchar(80)   NOT NULL,
    metric_value decimal(18,2) NOT NULL,
    unit         varchar(20)   NULL,
    note         nvarchar(300) NULL,
    measured_at  datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

/* 1. Row counts */
SELECT 'landing.invoices' AS object_name, COUNT(*) AS rows_, COUNT(DISTINCT invoice_no) AS business_keys FROM landing.invoices
UNION ALL SELECT 'landing.customers', COUNT(*), COUNT(DISTINCT customer_id) FROM landing.customers
UNION ALL SELECT 'landing.products', COUNT(*), COUNT(DISTINCT stock_code) FROM landing.products
UNION ALL SELECT 'landing.suppliers', COUNT(*), COUNT(DISTINCT supplier_id) FROM landing.suppliers
UNION ALL SELECT 'landing.payments', COUNT(*), COUNT(DISTINCT payment_id) FROM landing.payments
UNION ALL SELECT 'landing.shipments', COUNT(*), COUNT(DISTINCT shipment_id) FROM landing.shipments
UNION ALL SELECT 'landing.reviews', COUNT(*), COUNT(DISTINCT review_id) FROM landing.reviews;
GO

/* 2. Revenue shape: gross, cancellations, returns, net */
WITH lines AS
(
    SELECT
        invoice_no,
        quantity,
        unit_price,
        quantity * unit_price AS line_total,
        CASE WHEN invoice_no LIKE 'C%' THEN 1 ELSE 0 END AS is_cancellation,
        CASE WHEN quantity < 0 AND invoice_no NOT LIKE 'C%' THEN 1 ELSE 0 END AS is_return
    FROM landing.invoices
    /* Revenue profile uses the real feed only. The synthetic_test rows are
       deliberately invalid and would swamp the totals. */
    WHERE record_origin = 'real'
)
SELECT
    CAST(SUM(CASE WHEN line_total > 0 THEN line_total ELSE 0 END) AS decimal(14,2)) AS gross_gbp,
    CAST(SUM(CASE WHEN is_cancellation = 1 THEN line_total ELSE 0 END) AS decimal(14,2)) AS cancellations_gbp,
    CAST(SUM(CASE WHEN is_return = 1 THEN line_total ELSE 0 END) AS decimal(14,2)) AS returns_gbp,
    CAST(SUM(line_total) AS decimal(14,2)) AS net_revenue_gbp,
    COUNT(DISTINCT invoice_no) AS invoices,
    COUNT(*) AS lines
FROM lines;
GO

/* 3. Completeness and distinctness */
SELECT 'customer_id missing' AS check_name, COUNT(*) AS failed_rows, COUNT(DISTINCT invoice_no) AS affected_invoices
FROM landing.invoices WHERE customer_id IS NULL
UNION ALL
SELECT 'description blank', COUNT(*), COUNT(DISTINCT invoice_no) FROM landing.invoices WHERE description IS NULL
UNION ALL
SELECT 'country blank', COUNT(*), COUNT(DISTINCT invoice_no) FROM landing.invoices WHERE country IS NULL
UNION ALL
SELECT 'guest checkout lines', COUNT(*), COUNT(DISTINCT invoice_no) FROM landing.invoices WHERE customer_id IS NULL;
GO

/* 4. Duplicate invoice lines */
SELECT invoice_no, stock_code, COUNT(*) AS copies
FROM landing.invoices
GROUP BY invoice_no, stock_code
HAVING COUNT(*) > 1
ORDER BY copies DESC, invoice_no;
GO

/* 5. Referential integrity */
SELECT
    (SELECT COUNT(*) FROM landing.invoices i
     LEFT JOIN landing.products p ON p.stock_code = i.stock_code
     WHERE p.stock_code IS NULL) AS orphan_product_lines,
    (SELECT COUNT(*) FROM landing.invoices i
     LEFT JOIN landing.customers c ON c.customer_id = i.customer_id
     WHERE i.customer_id IS NOT NULL AND c.customer_id IS NULL) AS orphan_customer_lines,
    (SELECT COUNT(*) FROM landing.payments p
     LEFT JOIN landing.invoices i ON i.invoice_no = p.invoice_no
     WHERE i.invoice_no IS NULL) AS orphan_payments,
    (SELECT COUNT(*) FROM landing.shipments s
     LEFT JOIN landing.invoices i ON i.invoice_no = s.invoice_no
     WHERE i.invoice_no IS NULL) AS orphan_shipments;
GO

/* 6. Payment reconciliation */
WITH invoice_totals AS
(
    SELECT invoice_no, CAST(SUM(quantity * unit_price) AS decimal(14,2)) AS invoice_total
    FROM landing.invoices
    WHERE record_origin = 'real'
    GROUP BY invoice_no
),
payment_totals AS
(
    SELECT invoice_no,
           CAST(SUM(CASE WHEN status = 'pending' THEN 0 ELSE amount_gbp END) AS decimal(14,2)) AS paid_total
    FROM landing.payments GROUP BY invoice_no
)
SELECT
    i.invoice_no, i.invoice_total, ISNULL(p.paid_total, 0) AS paid_total,
    CAST(i.invoice_total - ISNULL(p.paid_total, 0) AS decimal(14,2)) AS variance_gbp
FROM invoice_totals i
LEFT JOIN payment_totals p ON p.invoice_no = i.invoice_no
WHERE ABS(i.invoice_total - ISNULL(p.paid_total, 0)) > 0.01
ORDER BY ABS(i.invoice_total - ISNULL(p.paid_total, 0)) DESC;
GO

/* 7. Delivery performance */
WITH d AS
(
    SELECT shipment_id, invoice_no, carrier, promised_date, delivered_date,
           DATEDIFF(day, promised_date, delivered_date) AS delay_days,
           CASE WHEN delivered_date IS NOT NULL AND delivered_date > promised_date THEN 1 ELSE 0 END AS is_late
    FROM landing.shipments
    WHERE status IN ('delivered', 'delivered_late')
)
SELECT
    COUNT(*) AS delivered_shipments,
    SUM(is_late) AS late_shipments,
    CAST(100.0 * SUM(is_late) / NULLIF(COUNT(*), 0) AS decimal(5,1)) AS late_rate_pct,
    CAST(AVG(CAST(delay_days AS decimal(6,2))) AS decimal(6,2)) AS avg_delay_days
FROM d;
GO

SELECT carrier, COUNT(*) AS delivered, SUM(CASE WHEN delivered_date > promised_date THEN 1 ELSE 0 END) AS late
FROM landing.shipments
WHERE status IN ('delivered', 'delivered_late')
GROUP BY carrier ORDER BY late DESC;
GO

/* 8. Review profile */
SELECT COUNT(*) AS reviews, CAST(AVG(CAST(score AS decimal(4,2))) AS decimal(4,2)) AS avg_score,
       SUM(CASE WHEN score <= 2 THEN 1 ELSE 0 END) AS low_scores,
       SUM(CASE WHEN comment IS NULL OR LTRIM(RTRIM(comment)) = '' THEN 1 ELSE 0 END) AS blank_comments
FROM landing.reviews;
GO

/* 9. Store the baseline */
INSERT gov.profile_snapshot (metric_name, metric_value, unit, note)
SELECT 'net_revenue', CAST(SUM(quantity * unit_price) AS decimal(18,2)), 'GBP', 'Real feed; all lines including cancellations'
FROM landing.invoices WHERE record_origin = 'real'
UNION ALL
SELECT 'gross_revenue', CAST(SUM(CASE WHEN quantity * unit_price > 0 THEN quantity * unit_price ELSE 0 END) AS decimal(18,2)), 'GBP', 'Real feed; positive lines only'
FROM landing.invoices WHERE record_origin = 'real'
UNION ALL
SELECT 'cancellations', CAST(SUM(CASE WHEN invoice_no LIKE 'C%' THEN quantity * unit_price ELSE 0 END) AS decimal(18,2)), 'GBP', 'Real feed; credit notes'
FROM landing.invoices WHERE record_origin = 'real'
UNION ALL
SELECT 'guest_invoice_lines', CAST(COUNT(*) AS decimal(18,2)), 'rows', 'Null customer_id; valid guest checkout'
FROM landing.invoices WHERE customer_id IS NULL AND record_origin = 'real'
UNION ALL
SELECT 'late_delivery_rate', CAST(100.0 * SUM(CASE WHEN delivered_date > promised_date THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) AS decimal(18,2)), 'percent', 'Delivered shipments only'
FROM landing.shipments WHERE status IN ('delivered', 'delivered_late')
UNION ALL
SELECT 'avg_review_score', CAST(AVG(CAST(score AS decimal(18,2))) AS decimal(18,2)), 'stars', '1 to 5'
FROM landing.reviews
UNION ALL
SELECT 'quarantined_rows', CAST(COUNT(*) AS decimal(18,2)), 'rows', 'Structural rejects'
FROM gov.quarantine;
GO

SELECT * FROM gov.profile_snapshot ORDER BY metric_name;
GO

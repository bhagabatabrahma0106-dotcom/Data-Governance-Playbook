/* ============================================================
   Kestrel & Co. — 05 — master data and the golden record
   Match, merge, conform, then build the facts on the gold layer.
   ============================================================ */

USE KestrelGovernance;
GO
SET NOCOUNT ON;
GO

/* ---------- customer candidates ---------- */
CREATE OR ALTER VIEW core.vw_customer_candidates
AS
SELECT
    c.*,
    ROW_NUMBER() OVER (
        PARTITION BY c.customer_id
        ORDER BY
            CASE WHEN NULLIF(LTRIM(RTRIM(c.email)), '') IS NOT NULL THEN 1 ELSE 0 END DESC,
            CASE WHEN c.source_system = 'Shopify' THEN 1 ELSE 0 END DESC,
            c.updated_at DESC,
            c.crm_record_id
    ) AS rn
FROM landing.customers c
WHERE c.customer_id IS NOT NULL;
GO

IF OBJECT_ID(N'core.dim_customer', N'U') IS NOT NULL DROP TABLE core.dim_customer;
SELECT IDENTITY(int, 1, 1) AS customer_sk, *
INTO core.dim_customer
FROM core.vw_customer_candidates
WHERE rn = 1;
ALTER TABLE core.dim_customer ADD PRIMARY KEY (customer_sk);
CREATE UNIQUE INDEX ux_dim_customer_id ON core.dim_customer (customer_id);
GO

IF OBJECT_ID(N'core.customer_merge_log', N'U') IS NOT NULL DROP TABLE core.customer_merge_log;
CREATE TABLE core.customer_merge_log
(
    merge_id       int IDENTITY(1,1) NOT NULL PRIMARY KEY,
    customer_id    int           NOT NULL,
    kept_record    varchar(20)   NOT NULL,
    merged_record  varchar(20)   NOT NULL,
    match_reason   nvarchar(200) NOT NULL,
    merged_at      datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

INSERT core.customer_merge_log (customer_id, kept_record, merged_record, match_reason)
SELECT d.customer_id, d.crm_record_id, c.crm_record_id,
       'Same customer_id; kept the record with the most complete contact data'
FROM core.dim_customer d
JOIN core.vw_customer_candidates c ON c.customer_id = d.customer_id AND c.rn > 1;
GO

/* ---------- product and supplier dimensions ---------- */
CREATE OR ALTER VIEW core.vw_product_candidates
AS
SELECT p.*,
       ROW_NUMBER() OVER (PARTITION BY p.stock_code ORDER BY p.stock_code) AS rn
FROM landing.products p;
GO

IF OBJECT_ID(N'core.dim_product', N'U') IS NOT NULL DROP TABLE core.dim_product;
SELECT IDENTITY(int, 1, 1) AS product_sk, *
INTO core.dim_product
FROM core.vw_product_candidates
WHERE rn = 1;
ALTER TABLE core.dim_product ADD PRIMARY KEY (product_sk);
CREATE UNIQUE INDEX ux_dim_product_code ON core.dim_product (stock_code);
GO

IF OBJECT_ID(N'core.dim_supplier', N'U') IS NOT NULL DROP TABLE core.dim_supplier;
SELECT IDENTITY(int, 1, 1) AS supplier_sk, *
INTO core.dim_supplier
FROM landing.suppliers;
ALTER TABLE core.dim_supplier ADD PRIMARY KEY (supplier_sk);
CREATE UNIQUE INDEX ux_dim_supplier_id ON core.dim_supplier (supplier_id);
GO

IF OBJECT_ID(N'core.dim_date', N'U') IS NOT NULL DROP TABLE core.dim_date;
CREATE TABLE core.dim_date
(
    date_key   int      NOT NULL PRIMARY KEY,
    full_date  date     NOT NULL UNIQUE,
    [year]     smallint NOT NULL,
    [quarter]  tinyint  NOT NULL,
    [month]    tinyint  NOT NULL,
    month_name varchar(12) NOT NULL,
    [week]     tinyint  NOT NULL,
    day_name   varchar(12) NOT NULL,
    is_weekend bit      NOT NULL
);

WITH dates AS
(
    SELECT CAST('2009-01-01' AS date) AS d
    UNION ALL
    SELECT DATEADD(day, 1, d) FROM dates WHERE d < '2012-12-31'
)
INSERT core.dim_date
SELECT CONVERT(int, CONVERT(char(8), d, 112)), d, YEAR(d), DATEPART(quarter, d), MONTH(d),
       DATENAME(month, d), DATEPART(week, d), DATENAME(weekday, d),
       CASE WHEN DATEPART(weekday, d) IN (1, 7) THEN 1 ELSE 0 END
FROM dates
OPTION (MAXRECURSION 0);
GO

/* ---------- facts ---------- */
IF OBJECT_ID(N'core.fact_invoice_line', N'U') IS NOT NULL DROP TABLE core.fact_invoice_line;
SELECT IDENTITY(bigint, 1, 1) AS invoice_line_sk,
       i.invoice_line_id,
       i.invoice_no,
       i.stock_code,
       p.product_sk,
       c.customer_sk,
       CAST(i.invoice_date AS date) AS invoice_date,
       i.quantity,
       i.unit_price,
       CAST(i.quantity * i.unit_price AS decimal(14,2)) AS line_total,
       CASE WHEN i.invoice_no LIKE 'C%' THEN 1 ELSE 0 END AS is_cancellation,
       CASE WHEN i.quantity < 0 AND i.invoice_no NOT LIKE 'C%' THEN 1 ELSE 0 END AS is_return,
       i.country AS invoice_country,
       c.country AS customer_country,
       ISNULL(r.region, 'Other') AS region,
       i.record_origin
INTO core.fact_invoice_line
FROM landing.invoices i
LEFT JOIN core.dim_product  p ON p.stock_code = i.stock_code
LEFT JOIN core.dim_customer c ON c.customer_id = i.customer_id
LEFT JOIN gov.ref_country  r ON r.country_name = i.country
/* The production fact publishes the real feed only. The synthetic_test rows
   exist to exercise the quality engine and must never reach a certified mart. */
WHERE i.record_origin = 'real';
ALTER TABLE core.fact_invoice_line ADD PRIMARY KEY (invoice_line_sk);
CREATE INDEX ix_fact_invoice_date ON core.fact_invoice_line (invoice_date) INCLUDE (invoice_no, line_total, is_cancellation);
CREATE INDEX ix_fact_region ON core.fact_invoice_line (region);
GO

IF OBJECT_ID(N'core.fact_payment', N'U') IS NOT NULL DROP TABLE core.fact_payment;
;WITH payments AS
(
    SELECT p.*,
           ROW_NUMBER() OVER (
               PARTITION BY p.invoice_no, p.amount_gbp, p.method, p.paid_at
               ORDER BY p.payment_id
           ) AS duplicate_seq
    FROM landing.payments p
)
SELECT IDENTITY(bigint, 1, 1) AS payment_sk, *
INTO core.fact_payment
FROM payments;
ALTER TABLE core.fact_payment ADD PRIMARY KEY (payment_sk);
CREATE INDEX ix_fact_payment_invoice ON core.fact_payment (invoice_no);
GO

IF OBJECT_ID(N'core.fact_shipment', N'U') IS NOT NULL DROP TABLE core.fact_shipment;
SELECT IDENTITY(bigint, 1, 1) AS shipment_sk,
       s.*,
       CASE WHEN s.status IN ('delivered', 'delivered_late') THEN DATEDIFF(day, s.promised_date, s.delivered_date) END AS delay_days,
       CASE WHEN s.status IN ('delivered', 'delivered_late') AND s.delivered_date > s.promised_date THEN 1 ELSE 0 END AS is_late,
       CASE WHEN s.status IN ('delivered', 'delivered_late') THEN 1 ELSE 0 END AS is_delivered
INTO core.fact_shipment
FROM landing.shipments s;
ALTER TABLE core.fact_shipment ADD PRIMARY KEY (shipment_sk);
CREATE INDEX ix_fact_shipment_invoice ON core.fact_shipment (invoice_no);
GO

IF OBJECT_ID(N'core.fact_review', N'U') IS NOT NULL DROP TABLE core.fact_review;
;WITH reviews AS
(
    SELECT r.*,
           ROW_NUMBER() OVER (PARTITION BY r.invoice_no ORDER BY r.created_at, r.review_id) AS review_seq
    FROM landing.reviews r
)
SELECT IDENTITY(bigint, 1, 1) AS review_sk, *
INTO core.fact_review
FROM reviews;
ALTER TABLE core.fact_review ADD PRIMARY KEY (review_sk);
GO

/* ---------- reusable customer and product views ---------- */
CREATE OR ALTER VIEW core.vw_customer_360
AS
WITH sales AS
(
    SELECT
        f.customer_sk,
        COUNT(DISTINCT CASE WHEN f.is_cancellation = 0 THEN f.invoice_no END) AS invoices,
        CAST(SUM(f.line_total) AS decimal(14,2)) AS net_revenue_gbp,
        MIN(f.invoice_date) AS first_order,
        MAX(f.invoice_date) AS last_order
    FROM core.fact_invoice_line f
    GROUP BY f.customer_sk
),
reviews AS
(
    SELECT
        customer_id,
        CAST(AVG(CAST(score AS decimal(4,2))) AS decimal(4,2)) AS avg_review_score
    FROM landing.reviews
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id
)
SELECT
    c.customer_id,
    c.customer_name,
    c.country,
    c.segment,
    c.marketing_consent,
    ISNULL(s.invoices, 0) AS invoices,
    ISNULL(s.net_revenue_gbp, 0) AS net_revenue_gbp,
    s.first_order,
    s.last_order,
    r.avg_review_score
FROM core.dim_customer c
LEFT JOIN sales s ON s.customer_sk = c.customer_sk
LEFT JOIN reviews r ON r.customer_id = c.customer_id;
GO

CREATE OR ALTER VIEW core.vw_product_360
AS
SELECT
    p.stock_code, p.description, p.category, p.supplier_id, s.supplier_name, s.risk_tier,
    SUM(CASE WHEN f.is_cancellation = 0 THEN f.quantity ELSE 0 END) AS units_sold,
    CAST(SUM(f.line_total) AS decimal(14,2)) AS net_revenue_gbp,
    CAST(SUM(CASE WHEN f.quantity < 0 THEN -f.quantity ELSE 0 END) AS int) AS returned_units
FROM core.dim_product p
LEFT JOIN core.dim_supplier s ON s.supplier_id = p.supplier_id
LEFT JOIN core.fact_invoice_line f ON f.product_sk = p.product_sk
GROUP BY p.stock_code, p.description, p.category, p.supplier_id, s.supplier_name, s.risk_tier;
GO

/* ---------- Type 2 history for a changing segment ---------- */
IF OBJECT_ID(N'core.dim_customer_history', N'U') IS NOT NULL DROP TABLE core.dim_customer_history;
CREATE TABLE core.dim_customer_history
(
    history_id  int IDENTITY(1,1) NOT NULL PRIMARY KEY,
    customer_id int          NOT NULL,
    segment     nvarchar(40) NOT NULL,
    valid_from  date         NOT NULL,
    valid_to    date         NULL,
    is_current  bit          NOT NULL,
    changed_by  sysname      NOT NULL DEFAULT ORIGINAL_LOGIN()
);
GO

CREATE OR ALTER PROCEDURE core.usp_set_customer_segment
    @customer_id int,
    @new_segment nvarchar(40),
    @effective  date = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @effective = ISNULL(@effective, CAST(GETDATE() AS date));

    IF NOT EXISTS (SELECT 1 FROM core.dim_customer_history WHERE customer_id = @customer_id AND is_current = 1)
    BEGIN
        INSERT core.dim_customer_history (customer_id, segment, valid_from, valid_to, is_current)
        VALUES (@customer_id, @new_segment, @effective, NULL, 1);
        RETURN;
    END;

    IF EXISTS (SELECT 1 FROM core.dim_customer_history
               WHERE customer_id = @customer_id AND is_current = 1 AND segment = @new_segment)
        RETURN;

    UPDATE core.dim_customer_history
    SET valid_to = DATEADD(day, -1, @effective), is_current = 0
    WHERE customer_id = @customer_id AND is_current = 1;

    INSERT core.dim_customer_history (customer_id, segment, valid_from, valid_to, is_current)
    VALUES (@customer_id, @new_segment, @effective, NULL, 1);
END;
GO

SELECT 'golden customers' AS object_name, COUNT(*) AS rows_ FROM core.dim_customer
UNION ALL SELECT 'merge records', COUNT(*) FROM core.customer_merge_log
UNION ALL SELECT 'products', COUNT(*) FROM core.dim_product
UNION ALL SELECT 'invoice lines', COUNT(*) FROM core.fact_invoice_line
UNION ALL SELECT 'payments', COUNT(*) FROM core.fact_payment
UNION ALL SELECT 'shipments', COUNT(*) FROM core.fact_shipment
UNION ALL SELECT 'reviews', COUNT(*) FROM core.fact_review;
GO

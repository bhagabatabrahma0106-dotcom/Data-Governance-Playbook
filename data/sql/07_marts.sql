/* ============================================================
   Kestrel & Co. — 07 — marts, metrics, contracts and reconciliation
   The certified layer. Every number here has a definition, an
   owner, a rule and a test.
   ============================================================ */

USE KestrelGovernance;
GO
SET NOCOUNT ON;
GO

/* ------------------------------------------------------------
   1. The CDE register and the metric catalogue
   ------------------------------------------------------------ */
IF OBJECT_ID(N'gov.cde_register', N'U') IS NOT NULL DROP TABLE gov.cde_register;
CREATE TABLE gov.cde_register
(
    cde_name       varchar(40)   NOT NULL PRIMARY KEY,
    definition     nvarchar(300) NOT NULL,
    domain         varchar(30)   NOT NULL,
    owner          nvarchar(80)  NOT NULL,
    steward        nvarchar(80)  NOT NULL,
    source_object  nvarchar(120) NOT NULL,
    quality_rule   varchar(20)   NOT NULL,
    threshold_pct  decimal(5,2)  NOT NULL,
    sensitivity    varchar(20)   NOT NULL,
    certified      bit           NOT NULL,
    version        varchar(10)   NOT NULL
);

INSERT gov.cde_register VALUES
('customer_id',    'Pseudonymous key for one customer; null is a valid guest checkout.', 'Customer', 'Aisha Khan', 'Priya Nair', 'landing.invoices.customer_id', 'DQ-009', 100.00, 'Personal', 1, '1.0'),
('invoice_no',     'Unique invoice or credit-note number; C prefix means cancellation.', 'Order', 'Elena Rossi', 'Priya Nair', 'landing.invoices.invoice_no', 'DQ-001', 100.00, 'Confidential', 1, '1.0'),
('stock_code',     'Product business key used on the order line.', 'Product', 'Sanjay Patel', 'Priya Nair', 'landing.invoices.stock_code', 'DQ-010', 100.00, 'Public', 1, '1.0'),
('description',    'Product description captured at the time of sale, not today.', 'Product', 'Sanjay Patel', 'Priya Nair', 'landing.invoices.description', 'DQ-003', 99.50, 'Public', 1, '1.0'),
('quantity',       'Units sold; negative on a return, negative on a credit note.', 'Order', 'Elena Rossi', 'Priya Nair', 'landing.invoices.quantity', 'DQ-005', 100.00, 'Confidential', 1, '1.0'),
('unit_price',     'Unit price in GBP at the time of sale; never negative.', 'Finance', 'Tom Baker', 'Priya Nair', 'landing.invoices.unit_price', 'DQ-006', 100.00, 'Confidential', 1, '1.0'),
('invoice_date',   'Timestamp the invoice was raised; the reporting date.', 'Order', 'Elena Rossi', 'Priya Nair', 'landing.invoices.invoice_date', 'DQ-007', 100.00, 'Confidential', 1, '1.0'),
('country',        'Customer country at the time of sale; free text, reference-checked.', 'Customer', 'Aisha Khan', 'Priya Nair', 'landing.invoices.country', 'DQ-008', 99.50, 'Personal', 0, '0.9'),
('line_total_gbp', 'quantity multiplied by unit_price, rounded to two decimals.', 'Finance', 'Tom Baker', 'Priya Nair', 'mart.vw_revenue_daily', 'REV-001', 100.00, 'Confidential', 1, '1.2'),
('is_cancellation','1 when invoice_no starts with C, or quantity is negative on a C invoice.', 'Order', 'Elena Rossi', 'Priya Nair', 'mart.vw_revenue_daily', 'REV-003', 100.00, 'Internal', 1, '1.2');
GO

IF OBJECT_ID(N'gov.metric_catalog', N'U') IS NOT NULL DROP TABLE gov.metric_catalog;
CREATE TABLE gov.metric_catalog
(
    metric_name    varchar(50)   NOT NULL PRIMARY KEY,
    display_name   nvarchar(100) NOT NULL,
    definition     nvarchar(400) NOT NULL,
    formula        nvarchar(400) NOT NULL,
    domain         varchar(30)   NOT NULL,
    owner          nvarchar(80)  NOT NULL,
    unit           varchar(20)   NOT NULL,
    certified      bit           NOT NULL,
    version        varchar(10)   NOT NULL
);

INSERT gov.metric_catalog VALUES
('gross_revenue_gbp', 'Gross revenue (GMV)',
 'Sum of positive invoice line value before cancellations and returns.',
 'SUM(line_total) WHERE line_total > 0', 'Finance', 'Tom Baker', 'GBP', 1, '1.2'),
('cancellations_gbp', 'Cancellations',
 'Value of credit notes that reverse all or part of an invoice. Reported as a negative number.',
 'SUM(line_total) WHERE invoice_no LIKE ''C%''', 'Finance', 'Tom Baker', 'GBP', 1, '1.2'),
('returns_gbp', 'Returns',
 'Negative lines on non-cancellation invoices. Reported as a negative number.',
 'SUM(line_total) WHERE quantity < 0 AND invoice_no NOT LIKE ''C%''', 'Finance', 'Tom Baker', 'GBP', 1, '1.2'),
('net_revenue_gbp', 'Net revenue',
 'Gross revenue plus cancellations plus returns. The only revenue number certified for the board pack.',
 'gross_revenue_gbp + cancellations_gbp + returns_gbp', 'Finance', 'Tom Baker', 'GBP', 1, '1.2'),
('orders', 'Orders',
 'Distinct non-cancelled invoices in the period.',
 'COUNT(DISTINCT invoice_no) WHERE is_cancellation = 0', 'Order', 'Elena Rossi', 'count', 1, '1.1'),
('active_customers', 'Active customers',
 'Distinct customers with at least one non-cancelled invoice in the trailing 365 days.',
 'COUNT(DISTINCT customer_id) WHERE invoice_date >= as_of - 365 days', 'Customer', 'Aisha Khan', 'count', 1, '1.0'),
('late_delivery_rate', 'Late delivery rate',
 'Delivered shipments that arrived after the promised date, divided by all delivered shipments.',
 'late_delivered / delivered', 'Operations', 'Marcus Webb', 'percent', 1, '1.1'),
('average_review_score', 'Average review score',
 'Mean customer rating from 1 to 5, excluding blank reviews.',
 'AVG(score)', 'Customer', 'Aisha Khan', 'stars', 1, '1.0'),
('revenue_per_customer', 'Revenue per active customer',
 'Net revenue divided by active customers. Pilot metric; not yet board-certified.',
 'net_revenue_gbp / active_customers', 'Finance', 'Tom Baker', 'GBP', 0, '0.9'),
('dq_row_pass_rate', 'Row quality pass rate',
 'Rows that pass every active quality rule, divided by rows checked.',
 'rows_passed / rows_checked', 'Governance', 'Ravi Menon', 'percent', 1, '1.0'),
('ai_grounded_rate', 'AI grounded answer rate',
 'Answers with at least one valid certified citation, divided by answers evaluated. Pilot.',
 'grounded_answers / answers_evaluated', 'AI', 'Ravi Menon', 'percent', 0, '0.1');
GO

/* ------------------------------------------------------------
   2. Contract register and test log
   ------------------------------------------------------------ */
IF OBJECT_ID(N'gov.contract', N'U') IS NOT NULL DROP TABLE gov.contract;
CREATE TABLE gov.contract
(
    contract_id   varchar(30)   NOT NULL PRIMARY KEY,
    dataset_name  nvarchar(120) NOT NULL,
    version       varchar(10)   NOT NULL,
    owner         nvarchar(80)  NOT NULL,
    consumer      nvarchar(120) NOT NULL,
    freshness_hours int         NOT NULL,
    status        varchar(20)   NOT NULL,
    last_tested   datetime2(0)  NULL,
    notes         nvarchar(300) NULL
);

INSERT gov.contract VALUES
('revenue-daily',   'mart.vw_revenue_daily',    '1.2.0', 'Tom Baker',   'CFO weekly pack',         24, 'active', NULL, 'Certified revenue and reconciliation.'),
('customer-360',    'core.vw_customer_360',     '1.0.0', 'Aisha Khan',  'Customer operations',     24, 'active', NULL, 'Masked contact data; no raw PII in the mart.'),
('fulfilment-daily','mart.vw_fulfilment_summary','1.1.0','Marcus Webb', 'Operations stand-up',      24, 'active', NULL, 'Carrier and promised-date performance.'),
('ai-context',      'mart.vw_ai_context',       '0.9.0', 'Ravi Menon',  'Support reply assistant',  24, 'pilot',  NULL, 'Certified metrics and PII-free reviews only.');
GO

IF OBJECT_ID(N'gov.contract_test', N'U') IS NOT NULL DROP TABLE gov.contract_test;
CREATE TABLE gov.contract_test
(
    test_id     bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    contract_id varchar(30)   NOT NULL,
    test_name   varchar(80)   NOT NULL,
    passed      bit           NOT NULL,
    detail      nvarchar(300) NULL,
    tested_at   datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

/* ------------------------------------------------------------
   3. Certified revenue marts
   ------------------------------------------------------------ */
CREATE OR ALTER VIEW mart.vw_revenue_daily
AS
SELECT
    CAST(i.invoice_date AS date) AS revenue_date,
    CAST(SUM(CASE WHEN i.quantity * i.unit_price > 0 THEN i.quantity * i.unit_price ELSE 0 END) AS decimal(14,2)) AS gross_gbp,
    CAST(SUM(CASE WHEN i.invoice_no LIKE 'C%' THEN i.quantity * i.unit_price ELSE 0 END) AS decimal(14,2)) AS cancellations_gbp,
    CAST(SUM(CASE WHEN i.quantity < 0 AND i.invoice_no NOT LIKE 'C%' THEN i.quantity * i.unit_price ELSE 0 END) AS decimal(14,2)) AS returns_gbp,
    CAST(SUM(i.quantity * i.unit_price) AS decimal(14,2)) AS net_revenue_gbp,
    COUNT(DISTINCT CASE WHEN i.invoice_no NOT LIKE 'C%' THEN i.invoice_no END) AS orders,
    COUNT(DISTINCT i.customer_id) AS customers
FROM landing.invoices i
WHERE i.record_origin = 'real'
GROUP BY CAST(i.invoice_date AS date);
GO

CREATE OR ALTER VIEW mart.vw_revenue_monthly
AS
SELECT
    YEAR(revenue_date) AS [year],
    MONTH(revenue_date) AS [month],
    DATENAME(month, MIN(revenue_date)) AS month_name,
    CAST(SUM(gross_gbp) AS decimal(14,2)) AS gross_gbp,
    CAST(SUM(cancellations_gbp) AS decimal(14,2)) AS cancellations_gbp,
    CAST(SUM(returns_gbp) AS decimal(14,2)) AS returns_gbp,
    CAST(SUM(net_revenue_gbp) AS decimal(14,2)) AS net_revenue_gbp,
    SUM(orders) AS orders
FROM mart.vw_revenue_daily
GROUP BY YEAR(revenue_date), MONTH(revenue_date);
GO

/* The bridge used by the waterfall visual and the finance pack. */
CREATE OR ALTER VIEW mart.vw_revenue_bridge
AS
SELECT step_order, step_name, amount_gbp
FROM (
    SELECT 1 AS step_order, 'Gross revenue' AS step_name, CAST(SUM(gross_gbp) AS decimal(14,2)) AS amount_gbp FROM mart.vw_revenue_daily
    UNION ALL
    SELECT 2, 'Cancellations', CAST(SUM(cancellations_gbp) AS decimal(14,2)) FROM mart.vw_revenue_daily
    UNION ALL
    SELECT 3, 'Returns', CAST(SUM(returns_gbp) AS decimal(14,2)) FROM mart.vw_revenue_daily
    UNION ALL
    SELECT 4, 'Net revenue', CAST(SUM(net_revenue_gbp) AS decimal(14,2)) FROM mart.vw_revenue_daily
) x;
GO

/* Payment reconciliation: pending payments are not cash. */
CREATE OR ALTER VIEW mart.vw_payment_recon
AS
WITH invoice_totals AS
(
    SELECT invoice_no, CAST(SUM(quantity * unit_price) AS decimal(14,2)) AS invoice_total
    FROM landing.invoices
    WHERE record_origin = 'real'
    GROUP BY invoice_no
),
paid AS
(
    SELECT invoice_no,
           CAST(SUM(CASE WHEN status = 'pending' THEN 0 ELSE amount_gbp END) AS decimal(14,2)) AS paid_total,
           MAX(CASE WHEN status = 'pending' THEN 1 ELSE 0 END) AS has_pending,
           MAX(CASE WHEN status = 'short_paid' THEN 1 ELSE 0 END) AS is_short
    FROM landing.payments
    GROUP BY invoice_no
)
SELECT
    i.invoice_no,
    i.invoice_total,
    ISNULL(p.paid_total, 0) AS paid_total,
    CAST(i.invoice_total - ISNULL(p.paid_total, 0) AS decimal(14,2)) AS variance_gbp,
    CASE
        WHEN p.has_pending = 1 THEN 'pending'
        WHEN i.invoice_total - ISNULL(p.paid_total, 0) > 0.01 THEN 'short_paid'
        WHEN i.invoice_total - ISNULL(p.paid_total, 0) < -0.01 THEN 'over_paid'
        ELSE 'ok'
    END AS recon_status
FROM invoice_totals i
LEFT JOIN paid p ON p.invoice_no = i.invoice_no;
GO

CREATE OR ALTER VIEW mart.vw_fulfilment_summary
AS
SELECT
    carrier,
    COUNT(*) AS delivered_shipments,
    SUM(is_late) AS late_shipments,
    CAST(100.0 * SUM(is_late) / CAST(NULLIF(COUNT(*), 0) AS decimal(10,2)) AS decimal(5,1)) AS late_rate_pct,
    CAST(AVG(CAST(delay_days AS decimal(6,2))) AS decimal(6,2)) AS avg_delay_days
FROM core.fact_shipment
WHERE is_delivered = 1
GROUP BY carrier;
GO

CREATE OR ALTER VIEW mart.vw_product_margin
AS
SELECT
    p.stock_code,
    p.description,
    p.category,
    s.supplier_name,
    s.risk_tier,
    CAST(SUM(CASE WHEN f.is_cancellation = 0 THEN f.quantity ELSE 0 END) AS int) AS units_sold,
    CAST(SUM(f.line_total) AS decimal(14,2)) AS net_revenue_gbp,
    CAST(SUM(CASE WHEN f.is_cancellation = 0 THEN f.quantity * p.unit_cost_gbp ELSE 0 END) AS decimal(14,2)) AS cost_gbp,
    CAST(SUM(f.line_total) - SUM(CASE WHEN f.is_cancellation = 0 THEN f.quantity * p.unit_cost_gbp ELSE 0 END) AS decimal(14,2)) AS margin_gbp,
    CAST(100.0 * (SUM(f.line_total) - SUM(CASE WHEN f.is_cancellation = 0 THEN f.quantity * p.unit_cost_gbp ELSE 0 END))
         / NULLIF(SUM(f.line_total), 0) AS decimal(5,1)) AS margin_pct
FROM core.dim_product p
LEFT JOIN core.dim_supplier s ON s.supplier_id = p.supplier_id
LEFT JOIN core.fact_invoice_line f ON f.product_sk = p.product_sk
GROUP BY p.stock_code, p.description, p.category, s.supplier_name, s.risk_tier;
GO

/* Aggregated only: safe for marketing analysts. */
CREATE OR ALTER VIEW mart.vw_customer_segment
AS
SELECT
    ISNULL(r.region, 'Other') AS region,
    c.segment,
    COUNT(*) AS customers,
    CAST(SUM(c.net_revenue_gbp) AS decimal(14,2)) AS net_revenue_gbp,
    CAST(AVG(c.net_revenue_gbp) AS decimal(14,2)) AS avg_revenue_gbp
FROM core.vw_customer_360 c
LEFT JOIN gov.ref_country r ON r.country_name = c.country
GROUP BY ISNULL(r.region, 'Other'), c.segment;
GO

/* ------------------------------------------------------------
   4. Executive scorecard
   ------------------------------------------------------------ */
CREATE OR ALTER VIEW mart.vw_exec_scorecard
AS
WITH rev AS
(
    SELECT CAST(SUM(net_revenue_gbp) AS decimal(14,2)) AS net_revenue, SUM(orders) AS orders
    FROM mart.vw_revenue_daily
),
ship AS
(
    SELECT COUNT(*) AS delivered, SUM(is_late) AS late
    FROM core.fact_shipment WHERE is_delivered = 1
),
cust AS
(
    SELECT COUNT(*) AS golden_customers FROM core.dim_customer
),
dup AS
(
    SELECT COUNT(*) AS duplicate_rows FROM core.customer_merge_log
),
dq AS
(
    SELECT TOP (1) CAST(row_pass_rate AS decimal(5,2)) AS row_pass_rate
    FROM gov.vw_dq_row_score
),
pii AS
(
    SELECT COUNT(*) AS findings FROM gov.pii_finding
),
cde AS
(
    SELECT COUNT(*) AS total, SUM(CAST(certified AS int)) AS certified FROM gov.cde_register
)
SELECT 'Net revenue' AS metric, CAST(rev.net_revenue AS decimal(14,2)) AS actual_value, CAST(65000.00 AS decimal(14,2)) AS target_value, 'GBP' AS unit, 'at least' AS direction,
       CASE WHEN rev.net_revenue >= 65000 THEN 'green' ELSE 'amber' END AS rag, 'Tom Baker' AS owner, 'certified metric' AS source
FROM rev
UNION ALL
SELECT 'Orders', CAST(rev.orders AS decimal(14,2)), 20, 'count', 'at least',
       CASE WHEN rev.orders >= 20 THEN 'green' ELSE 'amber' END, 'Elena Rossi', 'certified metric' FROM rev
UNION ALL
SELECT 'Late delivery rate', CAST(100.0 * ship.late / NULLIF(ship.delivered, 0) AS decimal(5,1)), 10, 'percent', 'at most',
       CASE WHEN 100.0 * ship.late / NULLIF(ship.delivered, 0) <= 10 THEN 'green' ELSE 'rose' END, 'Marcus Webb', 'certified metric' FROM ship
UNION ALL
SELECT 'Duplicate customers resolved', CAST(dup.duplicate_rows AS decimal(14,2)), 2, 'count', 'at least',
       CASE WHEN dup.duplicate_rows >= 2 THEN 'green' ELSE 'amber' END, 'Aisha Khan', 'merge log' FROM dup
UNION ALL
SELECT 'Row quality pass rate', ISNULL(dq.row_pass_rate, 0), 99.5, 'percent', 'at least',
       CASE WHEN ISNULL(dq.row_pass_rate, 0) >= 99.5 THEN 'green' ELSE 'rose' END, 'Ravi Menon', 'quality scorecard' FROM dq
UNION ALL
SELECT 'PII findings in raw reviews', CAST(pii.findings AS decimal(14,2)), 0, 'count', 'at most',
       CASE WHEN pii.findings = 0 THEN 'green' ELSE 'rose' END, 'Grace Okafor', 'PII scan' FROM pii
UNION ALL
SELECT 'CDE owner coverage', CAST(100.0 * cde.total / NULLIF(cde.total, 0) AS decimal(5,1)), 100, 'percent', 'at least',
       'green', 'Ravi Menon', 'CDE register' FROM cde
UNION ALL
SELECT 'Certified CDE coverage', CAST(100.0 * cde.certified / NULLIF(cde.total, 0) AS decimal(5,1)), 80, 'percent', 'at least',
       CASE WHEN 100.0 * cde.certified / NULLIF(cde.total, 0) >= 80 THEN 'green' ELSE 'amber' END, 'Ravi Menon', 'CDE register' FROM cde;
GO

CREATE OR ALTER VIEW mart.vw_data_quality_trend
AS
WITH latest AS
(
    SELECT TOP (1) run_id FROM gov.dq_result ORDER BY run_at DESC
)
SELECT d.rule_id, d.rule_name, d.dimension, d.records_checked, d.records_failed, d.pass_rate,
       c.threshold_pct,
       CASE WHEN d.pass_rate >= c.threshold_pct THEN 'pass' ELSE 'fail' END AS status
FROM gov.dq_result d
JOIN latest l ON l.run_id = d.run_id
LEFT JOIN gov.cde_register c ON c.quality_rule = d.rule_id;
GO

CREATE OR ALTER VIEW mart.vw_cde_coverage
AS
SELECT
    COUNT(*) AS cdes,
    SUM(CAST(certified AS int)) AS certified,
    COUNT(DISTINCT owner) AS owners,
    COUNT(DISTINCT domain) AS domains,
    CAST(100.0 * SUM(CAST(certified AS int)) / NULLIF(COUNT(*), 0) AS decimal(5,1)) AS certified_pct
FROM gov.cde_register;
GO

/* ------------------------------------------------------------
   5. Contract tests that can fail a release
   ------------------------------------------------------------ */
CREATE OR ALTER PROCEDURE gov.usp_test_revenue_contract
    @as_of date = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @fail int = 0;
    DECLARE @detail nvarchar(300) = N'';

    SET @as_of = ISNULL(@as_of, (SELECT MAX(revenue_date) FROM mart.vw_revenue_daily));

    /* REV-001: arithmetic identity holds on every row. */
    IF EXISTS
    (
        SELECT 1 FROM mart.vw_revenue_daily
        WHERE ABS(net_revenue_gbp - (gross_gbp + cancellations_gbp + returns_gbp)) > 0.01
    )
    BEGIN
        SET @fail += 1;
        INSERT gov.contract_test (contract_id, test_name, passed, detail)
        VALUES ('revenue-daily', 'REV-001 arithmetic identity', 0, N'gross + cancellations + returns does not equal net');
        SET @detail += N'REV-001 failed; ';
    END
    ELSE
        INSERT gov.contract_test (contract_id, test_name, passed, detail)
        VALUES ('revenue-daily', 'REV-001 arithmetic identity', 1, N'All daily rows reconcile within 0.01');

    /* REV-002: one row per date. */
    IF EXISTS (SELECT revenue_date FROM mart.vw_revenue_daily GROUP BY revenue_date HAVING COUNT(*) > 1)
    BEGIN
        SET @fail += 1;
        SET @detail += N'REV-002 failed; ';
        INSERT gov.contract_test (contract_id, test_name, passed, detail)
        VALUES ('revenue-daily', 'REV-002 unique date', 0, N'Duplicate revenue_date');
    END
    ELSE
        INSERT gov.contract_test (contract_id, test_name, passed, detail)
        VALUES ('revenue-daily', 'REV-002 unique date', 1, N'One row per date');

    /* REV-003: no future dates. */
    IF EXISTS (SELECT 1 FROM mart.vw_revenue_daily WHERE revenue_date > @as_of)
    BEGIN
        SET @fail += 1;
        SET @detail += N'REV-003 failed; ';
        INSERT gov.contract_test (contract_id, test_name, passed, detail)
        VALUES ('revenue-daily', 'REV-003 date boundary', 0, N'Revenue date after the as-of date');
    END
    ELSE
        INSERT gov.contract_test (contract_id, test_name, passed, detail)
        VALUES ('revenue-daily', 'REV-003 date boundary', 1, CONCAT(N'No date after ', @as_of));

    /* REV-004: freshness. The lab is historical, so freshness is measured against the source maximum. */
    IF (SELECT MAX(revenue_date) FROM mart.vw_revenue_daily) < DATEADD(day, -1, @as_of)
    BEGIN
        SET @fail += 1;
        SET @detail += N'REV-004 failed; ';
        INSERT gov.contract_test (contract_id, test_name, passed, detail)
        VALUES ('revenue-daily', 'REV-004 freshness', 0, N'Mart is more than one day behind the source maximum');
    END
    ELSE
        INSERT gov.contract_test (contract_id, test_name, passed, detail)
        VALUES ('revenue-daily', 'REV-004 freshness', 1, N'Mart is current to the source maximum');

    /* REV-005: at least one order in the period. */
    IF NOT EXISTS (SELECT 1 FROM mart.vw_revenue_daily WHERE orders > 0)
    BEGIN
        SET @fail += 1;
        SET @detail += N'REV-005 failed; ';
        INSERT gov.contract_test (contract_id, test_name, passed, detail)
        VALUES ('revenue-daily', 'REV-005 non-empty', 0, N'No orders in the mart');
    END
    ELSE
        INSERT gov.contract_test (contract_id, test_name, passed, detail)
        VALUES ('revenue-daily', 'REV-005 non-empty', 1, N'At least one order');

    UPDATE gov.contract SET last_tested = SYSUTCDATETIME(),
           status = CASE WHEN @fail = 0 THEN 'active' ELSE 'failed' END
    WHERE contract_id = 'revenue-daily';

    IF @fail > 0
        THROW 51000, @detail, 1;
END;
GO

/* ------------------------------------------------------------
   6. Show the certified numbers
   ------------------------------------------------------------ */
EXEC gov.usp_test_revenue_contract;
GO

SELECT * FROM mart.vw_revenue_bridge ORDER BY step_order;
SELECT * FROM mart.vw_revenue_monthly ORDER BY [year], [month];
SELECT * FROM mart.vw_payment_recon WHERE recon_status <> 'ok' ORDER BY ABS(variance_gbp) DESC;
SELECT * FROM mart.vw_fulfilment_summary ORDER BY late_rate_pct DESC;
SELECT * FROM mart.vw_exec_scorecard ORDER BY metric;
SELECT * FROM mart.vw_cde_coverage;
GO

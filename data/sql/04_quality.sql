/* ============================================================
   Kestrel & Co. — 04 — quality rules that run in production
   Ten line-level rules, one scorecard, one exception queue.
   ============================================================ */

USE KestrelGovernance;
GO
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'gov.ref_country', N'U') IS NOT NULL DROP TABLE gov.ref_country;
CREATE TABLE gov.ref_country
(
    country_name nvarchar(60) NOT NULL PRIMARY KEY,
    region       varchar(20)  NOT NULL
);

INSERT gov.ref_country (country_name, region) VALUES
(N'United Kingdom', 'UK'), (N'EIRE', 'Europe'), (N'Ireland', 'Europe'),
(N'Spain', 'Europe'), (N'Germany', 'Europe'), (N'Finland', 'Europe'),
(N'France', 'Europe'), (N'Netherlands', 'Europe'), (N'Belgium', 'Europe'),
(N'Norway', 'Europe'), (N'Sweden', 'Europe'), (N'Denmark', 'Europe'),
(N'Italy', 'Europe'), (N'Portugal', 'Europe'), (N'Austria', 'Europe'),
(N'Switzerland', 'Europe'), (N'Channel Islands', 'UK'),
(N'United States', 'Americas'), (N'Canada', 'Americas'),
(N'Australia', 'APAC'), (N'Japan', 'APAC');
GO

CREATE OR ALTER VIEW gov.vw_invoice_quality
AS
WITH base AS
(
    SELECT
        i.invoice_line_id,
        i.invoice_no,
        i.stock_code,
        i.description,
        i.quantity,
        i.unit_price,
        i.invoice_date,
        i.customer_id,
        i.country,
        i.record_origin,
        COUNT(*) OVER (PARTITION BY i.invoice_no, i.stock_code) AS line_copies,
        c.customer_id AS matched_customer,
        p.stock_code  AS matched_product
    FROM landing.invoices i
    OUTER APPLY (SELECT TOP (1) x.customer_id FROM landing.customers x WHERE x.customer_id = i.customer_id) c
    OUTER APPLY (SELECT TOP (1) x.stock_code  FROM landing.products  x WHERE x.stock_code  = i.stock_code) p
)
SELECT
    b.*,
    CASE WHEN NULLIF(LTRIM(RTRIM(b.invoice_no)), '') IS NULL THEN 1 ELSE 0 END AS dq001_fail,
    CASE WHEN NULLIF(LTRIM(RTRIM(b.stock_code)), '') IS NULL THEN 1 ELSE 0 END AS dq002_fail,
    CASE WHEN b.description IS NULL OR LTRIM(RTRIM(b.description)) = '' THEN 1 ELSE 0 END AS dq003_fail,
    CASE WHEN b.line_copies > 1 THEN 1 ELSE 0 END AS dq004_fail,
    CASE WHEN b.quantity = 0 OR ABS(b.quantity) > 100000 THEN 1 ELSE 0 END AS dq005_fail,
    CASE WHEN b.unit_price < 0 THEN 1 ELSE 0 END AS dq006_fail,
    CASE WHEN b.invoice_date < '2009-12-01' OR b.invoice_date > SYSUTCDATETIME() THEN 1 ELSE 0 END AS dq007_fail,
    CASE WHEN NOT EXISTS (SELECT 1 FROM gov.ref_country r WHERE r.country_name = b.country) THEN 1 ELSE 0 END AS dq008_fail,
    CASE WHEN b.customer_id = -1 OR (b.customer_id IS NOT NULL AND b.matched_customer IS NULL) THEN 1 ELSE 0 END AS dq009_fail,
    CASE WHEN b.matched_product IS NULL THEN 1 ELSE 0 END AS dq010_fail
FROM base b;
GO

CREATE OR ALTER VIEW gov.vw_dq_scorecard
AS
SELECT
    v.rule_id,
    v.rule_name,
    v.dimension,
    COUNT(*) AS records_checked,
    SUM(v.failed) AS records_failed,
    CAST(100.0 * (COUNT(*) - SUM(v.failed)) / NULLIF(COUNT(*), 0) AS decimal(5,2)) AS pass_rate
FROM (
    SELECT q.invoice_line_id,
           x.rule_id, x.rule_name, x.dimension, x.failed
    FROM gov.vw_invoice_quality q
    CROSS APPLY (VALUES
        ('DQ-001', 'Invoice number present',      'Completeness', q.dq001_fail),
        ('DQ-002', 'Stock code present',          'Completeness', q.dq002_fail),
        ('DQ-003', 'Description present',         'Completeness', q.dq003_fail),
        ('DQ-004', 'No duplicate invoice line',   'Uniqueness',   q.dq004_fail),
        ('DQ-005', 'Quantity valid',              'Validity',     q.dq005_fail),
        ('DQ-006', 'Unit price non-negative',     'Validity',     q.dq006_fail),
        ('DQ-007', 'Invoice date in range',       'Timeliness',   q.dq007_fail),
        ('DQ-008', 'Country in reference list',   'Validity',     q.dq008_fail),
        ('DQ-009', 'Customer exists or is guest', 'Referential',  q.dq009_fail),
        ('DQ-010', 'Product exists',              'Referential',  q.dq010_fail)
    ) x (rule_id, rule_name, dimension, failed)
) v
GROUP BY v.rule_id, v.rule_name, v.dimension;
GO

CREATE OR ALTER VIEW gov.vw_dq_row_score
AS
SELECT
    COUNT(*) AS rows_checked,
    SUM(CASE WHEN failure_count = 0 THEN 1 ELSE 0 END) AS rows_passed,
    SUM(CASE WHEN failure_count > 0 THEN 1 ELSE 0 END) AS rows_failed,
    CAST(100.0 * SUM(CASE WHEN failure_count = 0 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) AS decimal(5,2)) AS row_pass_rate
FROM (
    SELECT invoice_line_id,
           dq001_fail + dq002_fail + dq003_fail + dq004_fail + dq005_fail
         + dq006_fail + dq007_fail + dq008_fail + dq009_fail + dq010_fail AS failure_count
    FROM gov.vw_invoice_quality
) x;
GO

IF OBJECT_ID(N'gov.dq_result', N'U') IS NOT NULL DROP TABLE gov.dq_result;
CREATE TABLE gov.dq_result
(
    run_id          uniqueidentifier NOT NULL,
    rule_id         varchar(20)      NOT NULL,
    rule_name       nvarchar(120)    NOT NULL,
    dimension       varchar(30)      NOT NULL,
    records_checked int              NOT NULL,
    records_failed  int              NOT NULL,
    pass_rate       decimal(5,2)     NOT NULL,
    run_at          datetime2(0)     NOT NULL DEFAULT SYSUTCDATETIME(),
    PRIMARY KEY (run_id, rule_id)
);
GO

CREATE OR ALTER PROCEDURE gov.usp_run_dq
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @run_id uniqueidentifier = NEWID();

    INSERT gov.dq_result (run_id, rule_id, rule_name, dimension, records_checked, records_failed, pass_rate)
    SELECT @run_id, rule_id, rule_name, dimension, records_checked, records_failed, pass_rate
    FROM gov.vw_dq_scorecard;

    SELECT @run_id AS run_id;
    SELECT * FROM gov.vw_dq_scorecard ORDER BY rule_id;
    SELECT * FROM gov.vw_dq_row_score;
END;
GO

IF OBJECT_ID(N'gov.issue', N'U') IS NOT NULL DROP TABLE gov.issue;
CREATE TABLE gov.issue
(
    issue_id    varchar(20)   NOT NULL PRIMARY KEY,
    rule_id     varchar(20)   NULL,
    severity    varchar(4)    NOT NULL,
    title       nvarchar(200) NOT NULL,
    detail      nvarchar(1000) NULL,
    owner       nvarchar(80)  NOT NULL,
    status      varchar(20)   NOT NULL,
    opened_at   datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME(),
    due_at      datetime2(0)  NULL,
    closed_at   datetime2(0)  NULL,
    evidence    nvarchar(300) NULL
);
GO

INSERT gov.issue (issue_id, rule_id, severity, title, detail, owner, status, due_at, evidence)
VALUES
('ISS-001', 'DQ-004', 'P2', 'Duplicate invoice line in test feed',
 'The same invoice and stock code appears twice. The second row is retained in quarantine, not published.',
 'Order Steward', 'Open', DATEADD(day, 3, SYSUTCDATETIME()), 'TEST-002'),
('ISS-002', 'DQ-006', 'P1', 'Negative unit price on a test invoice',
 'A negative price would reduce revenue without a cancellation reference. Rejected until corrected at source.',
 'Finance Data Owner', 'Open', DATEADD(day, 1, SYSUTCDATETIME()), 'TEST-006');
GO

CREATE OR ALTER VIEW gov.vw_dq_failure_detail
AS
SELECT q.invoice_line_id, q.invoice_no, q.stock_code, q.record_origin,
       x.rule_id, x.rule_name, x.dimension
FROM gov.vw_invoice_quality q
CROSS APPLY (VALUES
    ('DQ-001', 'Invoice number present',      'Completeness', q.dq001_fail),
    ('DQ-002', 'Stock code present',          'Completeness', q.dq002_fail),
    ('DQ-003', 'Description present',         'Completeness', q.dq003_fail),
    ('DQ-004', 'No duplicate invoice line',   'Uniqueness',   q.dq004_fail),
    ('DQ-005', 'Quantity valid',              'Validity',     q.dq005_fail),
    ('DQ-006', 'Unit price non-negative',     'Validity',     q.dq006_fail),
    ('DQ-007', 'Invoice date in range',       'Timeliness',   q.dq007_fail),
    ('DQ-008', 'Country in reference list',   'Validity',     q.dq008_fail),
    ('DQ-009', 'Customer exists or is guest', 'Referential',  q.dq009_fail),
    ('DQ-010', 'Product exists',              'Referential',  q.dq010_fail)
) x (rule_id, rule_name, dimension, failed)
WHERE x.failed = 1;
GO

EXEC gov.usp_run_dq;
GO

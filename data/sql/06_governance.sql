/* ============================================================
   Kestrel & Co. — 06 — classification, access, privacy, retention
   Run after 05_master_data.sql. Everything here is evidence:
   a class, a lawful basis, a grant, a review and a disposition.
   ============================================================ */

USE KestrelGovernance;
GO
SET NOCOUNT ON;
GO

/* ------------------------------------------------------------
   1. Classification and lawful basis
   ------------------------------------------------------------ */
IF OBJECT_ID(N'gov.data_classification', N'U') IS NOT NULL DROP TABLE gov.data_classification;
CREATE TABLE gov.data_classification
(
    object_name      sysname       NOT NULL,
    column_name      sysname       NOT NULL,
    classification   varchar(20)   NOT NULL,
    personal_data    bit           NOT NULL,
    lawful_basis     varchar(40)   NULL,
    purpose          nvarchar(200) NULL,
    retention_class  varchar(30)   NULL,
    PRIMARY KEY (object_name, column_name)
);

INSERT gov.data_classification
(object_name, column_name, classification, personal_data, lawful_basis, purpose, retention_class)
VALUES
('landing.customers', 'customer_name', 'PII',           1, 'contract',            'Fulfil orders and provide support', 'customer'),
('landing.customers', 'email',         'PII',           1, 'contract',            'Order confirmation and service messages', 'customer'),
('landing.customers', 'phone',         'PII',           1, 'contract',            'Delivery and support contact', 'customer'),
('landing.customers', 'postcode',      'PII',           1, 'contract',            'Delivery and tax calculation', 'customer'),
('landing.customers', 'marketing_consent', 'Personal',  1, 'consent',             'Marketing preference only', 'consent'),
('landing.invoices',  'customer_id',   'Personal',      1, 'contract',            'Link an order to an account', 'order'),
('landing.invoices',  'quantity',      'Confidential',  0, NULL,                  'Commercial volume', 'order'),
('landing.invoices',  'unit_price',    'Confidential',  0, NULL,                  'Commercial price', 'order'),
('landing.payments',  'amount_gbp',    'Confidential',  0, 'legal_obligation',    'Take payment and keep tax records', 'payment'),
('landing.payments',  'gateway_ref',   'Restricted',    0, 'legal_obligation',    'Reconcile and dispute a payment', 'payment'),
('landing.reviews',   'comment',       'PII',           1, 'legitimate_interest', 'Service recovery and product insight', 'review'),
('landing.reviews',   'score',         'Internal',      0, NULL,                  'Measure customer experience', 'review'),
('landing.products',  'description',   'Public',        0, NULL,                  'Sell the product', 'product'),
('landing.suppliers', 'supplier_name', 'Internal',      0, NULL,                  'Procure and manage supply', 'supplier');
GO

/* ------------------------------------------------------------
   2. Retention schedule
   ------------------------------------------------------------ */
IF OBJECT_ID(N'gov.retention_schedule', N'U') IS NOT NULL DROP TABLE gov.retention_schedule;
CREATE TABLE gov.retention_schedule
(
    retention_class  varchar(30)   NOT NULL PRIMARY KEY,
    description      nvarchar(200) NOT NULL,
    trigger_event    nvarchar(120) NOT NULL,
    retention_months int           NOT NULL,
    disposition      varchar(30)   NOT NULL,
    legal_basis      varchar(80)   NULL,
    owner            nvarchar(80)  NOT NULL,
    approved_on      date          NOT NULL
);

INSERT gov.retention_schedule VALUES
('order',    'Invoice lines and credit notes',            'invoice date',                 84, 'delete', 'UK tax and accounting records', 'Finance Data Owner', '2026-01-15'),
('payment',  'Payment, refund and settlement records',    'payment date',                 84, 'delete', 'UK tax and accounting records', 'Finance Data Owner', '2026-01-15'),
('customer', 'CRM contact and account record',            'last order or last contact',   84, 'delete', 'Contract and legitimate interest', 'Customer Data Owner', '2026-01-15'),
('review',   'Customer review and free-text comment',     'review date',                  36, 'delete', 'Legitimate interest; minimise', 'Customer Data Owner', '2026-01-15'),
('consent',  'Marketing consent evidence',                'consent withdrawal',           24, 'delete', 'Accountability under UK GDPR', 'Privacy Lead', '2026-01-15'),
('supplier', 'Supplier master and contract metadata',     'contract end',                 84, 'archive', 'Contract and tax', 'Procurement Owner', '2026-01-15'),
('access',   'Access review and entitlement evidence',    'review date',                  36, 'archive', 'Accountability and audit', 'Governance Lead', '2026-01-15'),
('ai',       'AI prompt, retrieval and answer log',       'request date',                  3, 'delete', 'Service improvement; minimise', 'AI Product Owner', '2026-01-15');
GO

IF OBJECT_ID(N'gov.disposition_log', N'U') IS NOT NULL DROP TABLE gov.disposition_log;
CREATE TABLE gov.disposition_log
(
    disposition_id bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    retention_class varchar(30)  NOT NULL,
    object_name     sysname      NOT NULL,
    rows_due        int          NOT NULL,
    rows_deleted    int          NOT NULL,
    dry_run         bit          NOT NULL,
    executed_by     sysname      NOT NULL DEFAULT ORIGINAL_LOGIN(),
    executed_at     datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    evidence        nvarchar(400) NULL
);
GO

/* A review is due when it is older than the schedule allows. */
CREATE OR ALTER VIEW gov.vw_retention_due
AS
SELECT
    r.review_id,
    r.invoice_no,
    r.created_at,
    s.retention_months,
    DATEADD(month, s.retention_months, r.created_at) AS dispose_after,
    DATEDIFF(day, DATEADD(month, s.retention_months, r.created_at), CAST(GETDATE() AS date)) AS days_overdue
FROM landing.reviews r
CROSS JOIN gov.retention_schedule s
WHERE s.retention_class = 'review'
  AND DATEADD(month, s.retention_months, r.created_at) < CAST(GETDATE() AS date);
GO

CREATE OR ALTER PROCEDURE gov.usp_apply_retention
    @dry_run bit = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @due int = (SELECT COUNT(*) FROM gov.vw_retention_due);
    DECLARE @deleted int = 0;

    IF @dry_run = 0
    BEGIN
        DELETE FROM core.fact_review
        WHERE review_id IN (SELECT review_id FROM gov.vw_retention_due);

        DELETE FROM landing.reviews
        WHERE review_id IN (SELECT review_id FROM gov.vw_retention_due);

        SET @deleted = @@ROWCOUNT;
    END

    INSERT gov.disposition_log
    (retention_class, object_name, rows_due, rows_deleted, dry_run, evidence)
    VALUES
    ('review', 'landing.reviews + core.fact_review', @due, @deleted, @dry_run,
     CONCAT(N'Schedule 36 months; run ', IIF(@dry_run = 1, N'DRY RUN', N'LIVE'),
            N'; candidate count ', @due));

    SELECT @dry_run AS dry_run, @due AS rows_due, @deleted AS rows_deleted;
END;
GO

/* ------------------------------------------------------------
   3. Dynamic data masking for support staff
   ------------------------------------------------------------ */
IF OBJECT_ID(N'mart.customer_contact', N'U') IS NOT NULL DROP TABLE mart.customer_contact;
CREATE TABLE mart.customer_contact
(
    customer_id int           NOT NULL PRIMARY KEY,
    full_name   nvarchar(120) MASKED WITH (FUNCTION = 'default()'),
    email       nvarchar(200) MASKED WITH (FUNCTION = 'email()'),
    phone       varchar(40)   MASKED WITH (FUNCTION = 'partial(2,"***",2)'),
    postcode    varchar(20)   MASKED WITH (FUNCTION = 'default()'),
    country     nvarchar(60)  NULL,
    segment     nvarchar(40)  NULL
);

INSERT mart.customer_contact (customer_id, full_name, email, phone, postcode, country, segment)
SELECT customer_id, customer_name, email, phone, postcode, country, segment
FROM core.dim_customer;

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'KestrelSupport' AND type = 'S')
    CREATE USER KestrelSupport WITHOUT LOGIN;
GRANT SELECT ON mart.customer_contact TO KestrelSupport;
GO

/* ------------------------------------------------------------
   4. Row-level security for regional managers
   Drop the policy and the schema-bound function before the table
   they depend on, so the script can run twice.
   ------------------------------------------------------------ */
IF EXISTS (SELECT 1 FROM sys.security_policies WHERE name = N'customer_region_policy')
    DROP SECURITY POLICY gov.customer_region_policy;
GO
IF OBJECT_ID(N'gov.fn_region_filter', N'IF') IS NOT NULL DROP FUNCTION gov.fn_region_filter;
GO
IF OBJECT_ID(N'gov.user_region', N'U') IS NOT NULL DROP TABLE gov.user_region;
CREATE TABLE gov.user_region
(
    user_name sysname     NOT NULL PRIMARY KEY,
    region    varchar(20) NOT NULL
);
GO

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'KestrelUK' AND type = 'S')
    CREATE USER KestrelUK WITHOUT LOGIN;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'KestrelEU' AND type = 'S')
    CREATE USER KestrelEU WITHOUT LOGIN;
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'KestrelAll' AND type = 'S')
    CREATE USER KestrelAll WITHOUT LOGIN;
GO

INSERT gov.user_region (user_name, region) VALUES
(N'KestrelUK', 'UK'),
(N'KestrelEU', 'Europe'),
(N'KestrelAll', 'ALL');
GO

CREATE OR ALTER FUNCTION gov.fn_region_filter (@region varchar(20))
RETURNS TABLE
WITH SCHEMABINDING
AS
RETURN
    SELECT 1 AS allowed
    WHERE IS_MEMBER('db_owner') = 1
       OR EXISTS
          (
              SELECT 1
              FROM gov.user_region ur
              WHERE ur.user_name = USER_NAME()
                AND (ur.region = @region OR ur.region = 'ALL')
          );
GO

IF OBJECT_ID(N'mart.customer_revenue', N'U') IS NOT NULL DROP TABLE mart.customer_revenue;
CREATE TABLE mart.customer_revenue
(
    customer_id     int           NOT NULL PRIMARY KEY,
    customer_name   nvarchar(120) NULL,
    country         nvarchar(60)  NULL,
    region          varchar(20)   NOT NULL,
    segment         nvarchar(40)  NULL,
    invoices        int           NOT NULL,
    net_revenue_gbp decimal(14,2) NOT NULL
);

INSERT mart.customer_revenue (customer_id, customer_name, country, region, segment, invoices, net_revenue_gbp)
SELECT c.customer_id, c.customer_name, c.country, ISNULL(r.region, 'Other'), c.segment,
       c.invoices, c.net_revenue_gbp
FROM core.vw_customer_360 c
LEFT JOIN gov.ref_country r ON r.country_name = c.country;

GO
GRANT SELECT ON mart.customer_revenue TO KestrelUK;
GRANT SELECT ON mart.customer_revenue TO KestrelEU;
GRANT SELECT ON mart.customer_revenue TO KestrelAll;
GO
CREATE SECURITY POLICY gov.customer_region_policy
ADD FILTER PREDICATE gov.fn_region_filter(region) ON mart.customer_revenue
WITH (STATE = ON);
GO

/* ------------------------------------------------------------
   5. PII scan on free text
   ------------------------------------------------------------ */
CREATE OR ALTER VIEW gov.vw_review_pii
AS
SELECT
    review_id,
    invoice_no,
    comment,
    CASE WHEN comment LIKE '%@%.%' THEN 1 ELSE 0 END AS has_email,
    CASE WHEN comment LIKE '%+[0-9]%' OR comment LIKE '%0[0-9][0-9][0-9]%' THEN 1 ELSE 0 END AS has_phone,
    CASE WHEN comment LIKE '%[A-Z][A-Z][0-9][0-9]%' THEN 1 ELSE 0 END AS has_postcode_pattern
FROM landing.reviews
WHERE comment IS NOT NULL AND LTRIM(RTRIM(comment)) <> '';
GO

IF OBJECT_ID(N'gov.pii_finding', N'U') IS NOT NULL DROP TABLE gov.pii_finding;
CREATE TABLE gov.pii_finding
(
    finding_id  bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    review_id   varchar(20) NOT NULL,
    finding     varchar(30) NOT NULL,
    detected_at datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

CREATE OR ALTER PROCEDURE gov.usp_scan_reviews_pii
AS
BEGIN
    SET NOCOUNT ON;
    TRUNCATE TABLE gov.pii_finding;

    INSERT gov.pii_finding (review_id, finding)
    SELECT review_id, 'email' FROM gov.vw_review_pii WHERE has_email = 1
    UNION ALL
    SELECT review_id, 'phone' FROM gov.vw_review_pii WHERE has_phone = 1
    UNION ALL
    SELECT review_id, 'postcode' FROM gov.vw_review_pii WHERE has_postcode_pattern = 1;

    SELECT finding, COUNT(*) AS findings FROM gov.pii_finding GROUP BY finding;
END;
GO

/* Safe review view for AI and analytics: no free text that matches a PII pattern. */
CREATE OR ALTER VIEW mart.review_safe
AS
SELECT review_id, invoice_no, customer_id, score, comment, created_at
FROM landing.reviews
WHERE review_id NOT IN (SELECT review_id FROM gov.pii_finding);
GO

/* ------------------------------------------------------------
   6. Access review evidence
   ------------------------------------------------------------ */
IF OBJECT_ID(N'gov.access_matrix', N'U') IS NOT NULL DROP TABLE gov.access_matrix;
CREATE TABLE gov.access_matrix
(
    entitlement_id  int IDENTITY(1,1) NOT NULL PRIMARY KEY,
    role_name       sysname      NOT NULL,
    object_name     sysname      NOT NULL,
    access_level    varchar(20)  NOT NULL,
    purpose         nvarchar(200) NOT NULL,
    last_reviewed   date         NULL,
    review_frequency_months tinyint NOT NULL DEFAULT 3,
    status          varchar(20)  NOT NULL
);

INSERT gov.access_matrix (role_name, object_name, access_level, purpose, last_reviewed, status) VALUES
('FinanceAnalyst',  'mart.vw_revenue_daily',      'SELECT', 'Certified revenue reporting', '2026-01-15', 'active'),
('FinanceAnalyst',  'mart.vw_payment_recon',      'SELECT', 'Reconcile payments to invoices', '2026-01-15', 'active'),
('CustomerSupport', 'mart.customer_contact',      'SELECT', 'Answer order and delivery queries', '2026-01-15', 'active'),
('CustomerSupport', 'mart.vw_fulfilment_summary', 'SELECT', 'Answer delivery queries', '2026-01-15', 'active'),
('MarketingAnalyst','landing.customers',          'SELECT', 'Campaign segmentation', '2025-06-10', 'revoke'),
('MarketingAnalyst','mart.vw_customer_segment',   'SELECT', 'Aggregated segment counts only', '2026-01-15', 'active'),
('AIservice',       'landing.reviews',            'SELECT', 'Model context', '2025-09-01', 'revoke'),
('AIservice',       'mart.review_safe',           'SELECT', 'Redacted review context', '2026-01-15', 'active'),
('Contractor_BI',   'KestrelGovernance',          'db_datareader', 'Dashboard build', '2025-03-01', 'revoke'),
('DataSteward',     'landing.invoices',           'SELECT', 'Quality investigation', '2026-01-15', 'active'),
('DataSteward',     'gov.vw_dq_scorecard',        'SELECT', 'Quality monitoring', '2026-01-15', 'active'),
('PrivacyLead',     'gov.vw_review_pii',          'SELECT', 'PII investigation', '2026-01-15', 'active');
GO

IF OBJECT_ID(N'gov.access_review', N'U') IS NOT NULL DROP TABLE gov.access_review;
CREATE TABLE gov.access_review
(
    review_id    int IDENTITY(1,1) NOT NULL PRIMARY KEY,
    reviewed_on  date         NOT NULL,
    reviewer     nvarchar(80) NOT NULL,
    role_name    sysname      NOT NULL,
    object_name  sysname      NOT NULL,
    decision     varchar(20)  NOT NULL,
    rationale    nvarchar(300) NOT NULL,
    evidence     nvarchar(200) NULL
);

INSERT gov.access_review (reviewed_on, reviewer, role_name, object_name, decision, rationale, evidence) VALUES
('2026-01-15', 'Grace Okafor', 'MarketingAnalyst', 'landing.customers', 'revoke',
 'Campaign work needs segment and country, not name, email or phone. Replace with an aggregated view.', 'AR-2026-01'),
('2026-01-15', 'Grace Okafor', 'AIservice', 'landing.reviews', 'revoke',
 'Raw comments contain accidental PII. Use mart.review_safe and log retrieval.', 'AR-2026-02'),
('2026-01-15', 'Grace Okafor', 'Contractor_BI', 'KestrelGovernance', 'revoke',
 'Contract ended 2025-12-31; db_datareader exceeded the statement of work.', 'AR-2026-03'),
('2026-01-15', 'Grace Okafor', 'CustomerSupport', 'mart.customer_contact', 'keep',
 'Masked columns are sufficient for order support; unmasked access is not required.', 'AR-2026-04'),
('2026-01-15', 'Grace Okafor', 'FinanceAnalyst', 'mart.vw_revenue_daily', 'keep',
 'Certified revenue view is required for the monthly close and board pack.', 'AR-2026-05');
GO

/* ------------------------------------------------------------
   7. Demo: what each role actually sees
   ------------------------------------------------------------ */
PRINT '--- masked contact record as KestrelSupport ---';
EXECUTE AS USER = 'KestrelSupport';
SELECT TOP (3) customer_id, full_name, email, phone, postcode FROM mart.customer_contact ORDER BY customer_id;
REVERT;
GO

PRINT '--- row-level security as KestrelUK ---';
EXECUTE AS USER = 'KestrelUK';
SELECT region, COUNT(*) AS customers, SUM(net_revenue_gbp) AS revenue FROM mart.customer_revenue GROUP BY region;
REVERT;
GO

PRINT '--- row-level security as KestrelEU ---';
EXECUTE AS USER = 'KestrelEU';
SELECT region, COUNT(*) AS customers, SUM(net_revenue_gbp) AS revenue FROM mart.customer_revenue GROUP BY region;
REVERT;
GO

EXEC gov.usp_scan_reviews_pii;
GO
EXEC gov.usp_apply_retention @dry_run = 1;
GO

SELECT role_name, object_name, access_level, status FROM gov.access_matrix ORDER BY status DESC, role_name;
SELECT * FROM gov.retention_schedule ORDER BY retention_class;
GO

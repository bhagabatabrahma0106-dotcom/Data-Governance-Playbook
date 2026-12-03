/* ============================================================
   Kestrel & Co. — 08 — AI context, data products and mesh health
   The governed layer an assistant is allowed to see, and the
   evidence that it behaves. Run after 07_marts.sql.
   ============================================================ */

USE KestrelGovernance;
GO
SET NOCOUNT ON;
GO

/* ------------------------------------------------------------
   1. AI use-case register
   ------------------------------------------------------------ */
IF OBJECT_ID(N'gov.ai_use_case', N'U') IS NOT NULL DROP TABLE gov.ai_use_case;
CREATE TABLE gov.ai_use_case
(
    use_case_id   varchar(30)   NOT NULL PRIMARY KEY,
    use_case_name nvarchar(120) NOT NULL,
    purpose       nvarchar(300) NOT NULL,
    model_type    nvarchar(120) NOT NULL,
    data_classes  nvarchar(120) NOT NULL,
    risk_tier     varchar(10)   NOT NULL,
    human_review  bit           NOT NULL,
    dpia_done     bit           NOT NULL,
    status        varchar(20)   NOT NULL,
    owner         nvarchar(80)  NOT NULL,
    next_review   date          NULL
);

INSERT gov.ai_use_case VALUES
('AI-001', 'Support reply assistant',
 'Draft a reply to a customer using approved reviews, glossary terms and certified metrics. Never expose personal data.',
 'Retrieval + LLM (pilot)', 'Internal, Personal (redacted)', 'Medium', 1, 1, 'pilot', 'Aisha Khan', '2026-04-15'),
('AI-002', 'Board narrative generator',
 'Turn certified revenue and fulfilment metrics into a draft commentary for the monthly pack. Every number must carry a metric citation.',
 'LLM with certified metric context', 'Confidential', 'Medium', 1, 0, 'approved', 'Tom Baker', '2026-07-15'),
('AI-003', 'Churn propensity model',
 'Rank accounts by likelihood to stop ordering so Customer Ops can intervene.',
 'Gradient boosting', 'Personal, Confidential', 'High', 1, 0, 'proposed', 'Aisha Khan', NULL);
GO

/* ------------------------------------------------------------
   2. Evaluation evidence
   ------------------------------------------------------------ */
IF OBJECT_ID(N'gov.ai_eval', N'U') IS NOT NULL DROP TABLE gov.ai_eval;
CREATE TABLE gov.ai_eval
(
    eval_id     int IDENTITY(1,1) NOT NULL PRIMARY KEY,
    run_id      varchar(30)   NOT NULL,
    metric_name varchar(60)   NOT NULL,
    metric_value decimal(10,3) NOT NULL,
    unit        varchar(20)   NOT NULL,
    threshold   decimal(10,3) NULL,
    status      varchar(10)   NOT NULL,
    measured_at datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

INSERT gov.ai_eval (run_id, metric_name, metric_value, unit, threshold, status) VALUES
('EVAL-2026-01-20', 'retrieval_hit_at_3', 1.000, 'ratio', 0.900, 'pass'),
('EVAL-2026-01-20', 'refusal_accuracy', 1.000, 'ratio', 0.950, 'pass'),
('EVAL-2026-01-20', 'citation_coverage', 1.000, 'ratio', 1.000, 'pass'),
('EVAL-2026-01-20', 'pii_leakage', 0.000, 'count', 0.000, 'pass'),
('EVAL-2026-01-20', 'overall_pass_rate', 1.000, 'ratio', 0.900, 'pass'),
('EVAL-2026-01-20', 'corpus_items', 24.000, 'count', 20.000, 'pass');
GO

/* ------------------------------------------------------------
   3. Data products and consumers
   ------------------------------------------------------------ */
IF OBJECT_ID(N'gov.data_product', N'U') IS NOT NULL DROP TABLE gov.data_product;
CREATE TABLE gov.data_product
(
    product_id    varchar(30)   NOT NULL PRIMARY KEY,
    product_name  nvarchar(120) NOT NULL,
    domain        varchar(30)   NOT NULL,
    owner         nvarchar(80)  NOT NULL,
    steward       nvarchar(80)  NOT NULL,
    sla_hours     int           NOT NULL,
    contract_id   varchar(30)   NULL,
    quality_score decimal(5,2)  NOT NULL,
    status        varchar(20)   NOT NULL,
    version       varchar(10)   NOT NULL
);

INSERT gov.data_product VALUES
('DP-REV-01',  'Revenue Daily',        'Finance',    'Tom Baker',   'Priya Nair', 24, 'revenue-daily',    100.00, 'certified', '1.2.0'),
('DP-CUS-01',  'Customer 360',         'Customer',   'Aisha Khan',  'Priya Nair', 24, 'customer-360',     100.00, 'certified', '1.0.0'),
('DP-OPS-01',  'Fulfilment Performance','Operations','Marcus Webb', 'Priya Nair', 24, 'fulfilment-daily', 100.00, 'certified', '1.1.0'),
('DP-PRD-01',  'Product Margin',       'Product',    'Sanjay Patel','Priya Nair', 24, NULL,                92.00, 'draft',     '0.8.0'),
('DP-SUP-01',  'Support Insights',     'Customer',   'Aisha Khan',  'Priya Nair', 24, 'ai-context',       100.00, 'pilot',     '0.9.0');
GO

IF OBJECT_ID(N'gov.data_product_consumer', N'U') IS NOT NULL DROP TABLE gov.data_product_consumer;
CREATE TABLE gov.data_product_consumer
(
    product_id  varchar(30)  NOT NULL,
    consumer    nvarchar(120) NOT NULL,
    purpose     nvarchar(200) NOT NULL,
    approved_on date         NOT NULL,
    PRIMARY KEY (product_id, consumer)
);

INSERT gov.data_product_consumer VALUES
('DP-REV-01', 'CFO weekly pack', 'One certified revenue number', '2026-01-15'),
('DP-REV-01', 'Finance close', 'Reconcile invoices to payments', '2026-01-15'),
('DP-CUS-01', 'Customer operations', 'One golden customer view', '2026-01-15'),
('DP-OPS-01', 'Operations stand-up', 'Late delivery and carrier performance', '2026-01-15'),
('DP-PRD-01', 'Merchandising weekly', 'Margin by product and supplier', '2026-02-01'),
('DP-SUP-01', 'Support reply assistant', 'Grounded answers with citations', '2026-01-20');
GO

/* ------------------------------------------------------------
   4. The only context the assistant may retrieve
   ------------------------------------------------------------ */
CREATE OR ALTER VIEW mart.vw_ai_context
AS
SELECT
    CONCAT('metric:', m.metric_name) AS context_id,
    'metric' AS context_type,
    m.display_name AS title,
    CONCAT(m.definition, ' Formula: ', m.formula) AS body,
    m.owner,
    m.version,
    'Confidential' AS classification
FROM gov.metric_catalog m
WHERE m.certified = 1
UNION ALL
SELECT
    CONCAT('cde:', c.cde_name),
    'cde',
    c.cde_name,
    CONCAT(c.definition, ' Rule: ', c.quality_rule, '.'),
    c.owner,
    c.version,
    c.sensitivity
FROM gov.cde_register c
WHERE c.certified = 1
UNION ALL
SELECT
    CONCAT('review:', r.review_id),
    'review',
    CONCAT('Customer review ', r.review_id),
    r.comment,
    'Customer Ops',
    '1.0',
    'Internal'
FROM mart.review_safe r
WHERE r.comment IS NOT NULL AND LTRIM(RTRIM(r.comment)) <> '';
GO

CREATE OR ALTER VIEW gov.vw_ai_readiness
AS
SELECT 'Context items' AS check_name, CAST(COUNT(*) AS decimal(10,2)) AS actual_value, 20.00 AS target_value, 'count' AS unit,
       CASE WHEN COUNT(*) >= 20 THEN 'green' ELSE 'amber' END AS rag
FROM mart.vw_ai_context
UNION ALL
SELECT 'Certified metrics in context', CAST(COUNT(*) AS decimal(10,2)), 5.00, 'count',
       CASE WHEN COUNT(*) >= 5 THEN 'green' ELSE 'amber' END
FROM gov.metric_catalog WHERE certified = 1
UNION ALL
SELECT 'PII findings in AI context', CAST(COUNT(*) AS decimal(10,2)), 0.00, 'count',
       CASE WHEN COUNT(*) = 0 THEN 'green' ELSE 'rose' END
FROM gov.pii_finding p
JOIN mart.vw_ai_context c ON c.context_id = CONCAT('review:', p.review_id)
UNION ALL
SELECT 'Evaluation pass rate', CAST(MAX(CASE WHEN metric_name = 'overall_pass_rate' THEN metric_value END) AS decimal(10,2)), 0.90, 'ratio',
       CASE WHEN MAX(CASE WHEN metric_name = 'overall_pass_rate' THEN metric_value END) >= 0.90 THEN 'green' ELSE 'rose' END
FROM gov.ai_eval
UNION ALL
SELECT 'Use cases with human review', CAST(COUNT(*) AS decimal(10,2)), CAST(COUNT(*) AS decimal(10,2)), 'count',
       CASE WHEN COUNT(*) = (SELECT COUNT(*) FROM gov.ai_use_case) THEN 'green' ELSE 'amber' END
FROM gov.ai_use_case WHERE human_review = 1
UNION ALL
SELECT 'Use cases with a DPIA', CAST(COUNT(*) AS decimal(10,2)), CAST(COUNT(*) AS decimal(10,2)), 'count',
       CASE WHEN COUNT(*) = (SELECT COUNT(*) FROM gov.ai_use_case) THEN 'green' ELSE 'amber' END
FROM gov.ai_use_case WHERE dpia_done = 1;
GO

/* ------------------------------------------------------------
   5. Mesh health: a product is only a product if it has an owner,
      a contract, a quality score and a named consumer.
   ------------------------------------------------------------ */
CREATE OR ALTER VIEW mart.vw_data_product_health
AS
SELECT
    p.product_id,
    p.product_name,
    p.domain,
    p.owner,
    p.steward,
    p.version,
    p.status,
    p.quality_score,
    p.sla_hours,
    c.contract_id,
    ISNULL(c.status, 'none') AS contract_status,
    c.last_tested,
    (SELECT COUNT(*) FROM gov.data_product_consumer x WHERE x.product_id = p.product_id) AS consumers,
    CASE
        WHEN p.status = 'certified' AND c.status = 'active' AND p.quality_score >= 99.5 THEN 'healthy'
        WHEN p.status = 'pilot' THEN 'pilot'
        WHEN c.contract_id IS NULL THEN 'no contract'
        ELSE 'attention'
    END AS health
FROM gov.data_product p
LEFT JOIN gov.contract c ON c.contract_id = p.contract_id;
GO

CREATE OR ALTER VIEW gov.vw_mesh_summary
AS
SELECT health, COUNT(*) AS products, SUM(consumers) AS consumer_links
FROM mart.vw_data_product_health
GROUP BY health;
GO

/* ------------------------------------------------------------
   6. Report
   ------------------------------------------------------------ */
SELECT * FROM gov.ai_use_case ORDER BY use_case_id;
SELECT * FROM gov.ai_eval ORDER BY metric_name;
SELECT * FROM gov.vw_ai_readiness ORDER BY check_name;
SELECT context_type, COUNT(*) AS items FROM mart.vw_ai_context GROUP BY context_type;
SELECT * FROM mart.vw_data_product_health ORDER BY product_id;
SELECT * FROM gov.vw_mesh_summary ORDER BY health;
GO

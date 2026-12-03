/* ============================================================
   Kestrel & Co. — 02 — typed landing and structural quarantine
   Structural failures are rejected here. Business-rule failures
   stay in landing so the quality engine can measure them.
   ============================================================ */

USE KestrelGovernance;
GO
SET NOCOUNT ON;
SET DATEFORMAT ymd;
GO

IF OBJECT_ID(N'gov.quarantine', N'U') IS NULL
CREATE TABLE gov.quarantine
(
    quarantine_id bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    source_table  sysname        NOT NULL,
    source_row_id nvarchar(40)   NULL,
    rule_id       varchar(20)    NOT NULL,
    reason        nvarchar(400)  NOT NULL,
    raw_row       nvarchar(2000) NULL,
    detected_at   datetime2(0)   NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

TRUNCATE TABLE gov.quarantine;
GO

IF OBJECT_ID(N'landing.invoices', N'U') IS NOT NULL DROP TABLE landing.invoices;
IF OBJECT_ID(N'landing.customers', N'U') IS NOT NULL DROP TABLE landing.customers;
IF OBJECT_ID(N'landing.products', N'U') IS NOT NULL DROP TABLE landing.products;
IF OBJECT_ID(N'landing.suppliers', N'U') IS NOT NULL DROP TABLE landing.suppliers;
IF OBJECT_ID(N'landing.payments', N'U') IS NOT NULL DROP TABLE landing.payments;
IF OBJECT_ID(N'landing.shipments', N'U') IS NOT NULL DROP TABLE landing.shipments;
IF OBJECT_ID(N'landing.reviews', N'U') IS NOT NULL DROP TABLE landing.reviews;
GO

CREATE TABLE landing.invoices
(
    invoice_line_id  bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    source_row_id    nvarchar(30)  NULL,
    invoice_no       varchar(20)   NOT NULL,
    stock_code       varchar(20)   NOT NULL,
    description      nvarchar(200) NULL,
    quantity         int           NOT NULL,
    invoice_date     datetime2(0)  NOT NULL,
    unit_price       decimal(12,2) NOT NULL,
    customer_id      int           NULL,
    country          nvarchar(60)  NULL,
    record_origin    varchar(20)   NULL,
    test_note        nvarchar(200) NULL,
    load_batch_id    nvarchar(40)  NULL,
    loaded_at        datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE landing.customers
(
    crm_record_id     varchar(20)   NOT NULL PRIMARY KEY,
    customer_id       int           NULL,
    customer_name     nvarchar(120) NULL,
    email             nvarchar(200) NULL,
    phone             nvarchar(40)  NULL,
    city              nvarchar(80)  NULL,
    postcode          nvarchar(20)  NULL,
    country           nvarchar(60)  NULL,
    segment           nvarchar(40)  NULL,
    marketing_consent bit           NULL,
    created_at        date          NULL,
    updated_at        date          NULL,
    source_system     nvarchar(40)  NULL,
    is_synthetic      bit           NOT NULL DEFAULT 1,
    load_batch_id     nvarchar(40)  NULL,
    loaded_at         datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE landing.products
(
    stock_code       varchar(20)   NOT NULL PRIMARY KEY,
    description      nvarchar(200) NULL,
    category         nvarchar(40)  NULL,
    supplier_id      varchar(20)   NULL,
    unit_cost_gbp    decimal(12,2) NULL,
    lifecycle_status nvarchar(30)  NULL,
    launched_on      date          NULL,
    load_batch_id    nvarchar(40)  NULL,
    loaded_at        datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE landing.suppliers
(
    supplier_id   varchar(20)   NOT NULL PRIMARY KEY,
    supplier_name nvarchar(120) NULL,
    country       nvarchar(60)  NULL,
    risk_tier     nvarchar(20)  NULL,
    contract_end  date          NULL,
    category      nvarchar(40)  NULL,
    load_batch_id nvarchar(40)  NULL,
    loaded_at     datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE landing.payments
(
    payment_id   varchar(20)   NOT NULL PRIMARY KEY,
    invoice_no   varchar(20)   NOT NULL,
    paid_at      datetime2(0)  NULL,
    method       varchar(30)   NULL,
    amount_gbp   decimal(12,2) NULL,
    currency     char(3)       NULL,
    status       varchar(30)   NULL,
    gateway_ref  varchar(60)   NULL,
    load_batch_id nvarchar(40) NULL,
    loaded_at    datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE landing.shipments
(
    shipment_id    varchar(20)  NOT NULL PRIMARY KEY,
    invoice_no     varchar(20)  NOT NULL,
    carrier        varchar(40)  NULL,
    promised_date  date         NULL,
    delivered_date date         NULL,
    status         varchar(30)  NULL,
    tracking_no    varchar(40)  NULL,
    load_batch_id  nvarchar(40) NULL,
    loaded_at      datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE landing.reviews
(
    review_id    varchar(20)   NOT NULL PRIMARY KEY,
    invoice_no   varchar(20)   NOT NULL,
    customer_id  int           NULL,
    score        tinyint       NULL,
    comment      nvarchar(1000) NULL,
    created_at   date          NULL,
    is_synthetic bit           NOT NULL DEFAULT 1,
    load_batch_id nvarchar(40) NULL,
    loaded_at    datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

/* ---------- structural rejects ---------- */
INSERT gov.quarantine (source_table, source_row_id, rule_id, reason, raw_row)
SELECT
    'stg.invoices_raw',
    source_row_id,
    'LOAD-STRUCT',
    CONCAT(
        CASE WHEN NULLIF(LTRIM(RTRIM(invoice_no)), N'') IS NULL THEN N'invoice_no missing; ' ELSE N'' END,
        CASE WHEN NULLIF(LTRIM(RTRIM(stock_code)), N'') IS NULL THEN N'stock_code missing; ' ELSE N'' END,
        CASE WHEN TRY_CONVERT(datetime2(0), NULLIF(LTRIM(RTRIM(invoice_date)), '')) IS NULL THEN N'invoice_date not ISO; ' ELSE N'' END
    ),
    LEFT(CONCAT_WS(N' | ', source_row_id, invoice_no, stock_code, description, quantity, invoice_date, unit_price, customer_id, country, test_note), 2000)
FROM stg.invoices_raw
WHERE NULLIF(LTRIM(RTRIM(invoice_no)), N'') IS NULL
   OR NULLIF(LTRIM(RTRIM(stock_code)), N'') IS NULL
   OR TRY_CONVERT(datetime2(0), NULLIF(LTRIM(RTRIM(invoice_date)), '')) IS NULL;
GO

INSERT landing.invoices
(
    source_row_id, invoice_no, stock_code, description, quantity, invoice_date,
    unit_price, customer_id, country, record_origin, test_note, load_batch_id
)
SELECT
    source_row_id,
    LTRIM(RTRIM(invoice_no)),
    LTRIM(RTRIM(stock_code)),
    NULLIF(LTRIM(RTRIM(description)), N''),
    TRY_CONVERT(int, NULLIF(LTRIM(RTRIM(quantity)), '')),
    TRY_CONVERT(datetime2(0), NULLIF(LTRIM(RTRIM(invoice_date)), '')),
    TRY_CONVERT(decimal(12,2), NULLIF(LTRIM(RTRIM(unit_price)), '')),
    TRY_CONVERT(int, NULLIF(LTRIM(RTRIM(customer_id)), '')),
    NULLIF(LTRIM(RTRIM(country)), N''),
    record_origin,
    test_note,
    load_batch_id
FROM stg.invoices_raw
WHERE NULLIF(LTRIM(RTRIM(invoice_no)), N'') IS NOT NULL
  AND NULLIF(LTRIM(RTRIM(stock_code)), N'') IS NOT NULL
  AND TRY_CONVERT(datetime2(0), NULLIF(LTRIM(RTRIM(invoice_date)), '')) IS NOT NULL
  AND TRY_CONVERT(int, NULLIF(LTRIM(RTRIM(quantity)), '')) IS NOT NULL
  AND TRY_CONVERT(decimal(12,2), NULLIF(LTRIM(RTRIM(unit_price)), '')) IS NOT NULL;
GO

/* ---------- other feeds ---------- */
INSERT landing.customers
(crm_record_id, customer_id, customer_name, email, phone, city, postcode, country, segment,
 marketing_consent, created_at, updated_at, source_system, is_synthetic, load_batch_id)
SELECT crm_record_id, TRY_CONVERT(int, NULLIF(LTRIM(RTRIM(customer_id)), '')), customer_name, email, phone, city, postcode,
       country, segment, TRY_CONVERT(bit, marketing_consent), TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(created_at)), '')),
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(updated_at)), '')), source_system, ISNULL(TRY_CONVERT(bit, is_synthetic), 1), load_batch_id
FROM stg.customers_raw
WHERE NULLIF(LTRIM(RTRIM(crm_record_id)), N'') IS NOT NULL;

INSERT landing.products
(stock_code, description, category, supplier_id, unit_cost_gbp, lifecycle_status, launched_on, load_batch_id)
SELECT LTRIM(RTRIM(stock_code)), description, category, supplier_id, TRY_CONVERT(decimal(12,2), NULLIF(LTRIM(RTRIM(unit_cost_gbp)), '')),
       lifecycle_status, TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(launched_on)), '')), load_batch_id
FROM stg.products_raw
WHERE NULLIF(LTRIM(RTRIM(stock_code)), N'') IS NOT NULL;

INSERT landing.suppliers
(supplier_id, supplier_name, country, risk_tier, contract_end, category, load_batch_id)
SELECT supplier_id, supplier_name, country, risk_tier, TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(contract_end)), '')), category, load_batch_id
FROM stg.suppliers_raw
WHERE NULLIF(LTRIM(RTRIM(supplier_id)), N'') IS NOT NULL;

INSERT landing.payments
(payment_id, invoice_no, paid_at, method, amount_gbp, currency, status, gateway_ref, load_batch_id)
SELECT payment_id, invoice_no, TRY_CONVERT(datetime2(0), NULLIF(LTRIM(RTRIM(paid_at)), '')), method,
       TRY_CONVERT(decimal(12,2), NULLIF(LTRIM(RTRIM(amount_gbp)), '')), currency, status, gateway_ref, load_batch_id
FROM stg.payments_raw
WHERE NULLIF(LTRIM(RTRIM(payment_id)), N'') IS NOT NULL;

INSERT landing.shipments
(shipment_id, invoice_no, carrier, promised_date, delivered_date, status, tracking_no, load_batch_id)
SELECT shipment_id, invoice_no, carrier,
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(promised_date)), '')),
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(delivered_date)), '')),
       status, tracking_no, load_batch_id
FROM stg.shipments_raw
WHERE NULLIF(LTRIM(RTRIM(shipment_id)), N'') IS NOT NULL;

INSERT landing.reviews
(review_id, invoice_no, customer_id, score, comment, created_at, is_synthetic, load_batch_id)
SELECT review_id, invoice_no, TRY_CONVERT(int, NULLIF(LTRIM(RTRIM(customer_id)), N'')), TRY_CONVERT(tinyint, NULLIF(LTRIM(RTRIM(score)), N'')), comment,
       TRY_CONVERT(date, NULLIF(LTRIM(RTRIM(created_at)), '')), ISNULL(TRY_CONVERT(bit, is_synthetic), 1), load_batch_id
FROM stg.reviews_raw
WHERE NULLIF(LTRIM(RTRIM(review_id)), N'') IS NOT NULL;
GO

SELECT 'staged' AS stage, COUNT(*) AS rows_ FROM stg.invoices_raw
UNION ALL SELECT 'accepted', COUNT(*) FROM landing.invoices
UNION ALL SELECT 'quarantined', COUNT(*) FROM gov.quarantine
UNION ALL SELECT 'customers', COUNT(*) FROM landing.customers
UNION ALL SELECT 'products', COUNT(*) FROM landing.products
UNION ALL SELECT 'payments', COUNT(*) FROM landing.payments
UNION ALL SELECT 'shipments', COUNT(*) FROM landing.shipments
UNION ALL SELECT 'reviews', COUNT(*) FROM landing.reviews;
GO

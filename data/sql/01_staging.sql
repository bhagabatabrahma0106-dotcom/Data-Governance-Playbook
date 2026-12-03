/* ============================================================
   Kestrel & Co. — 01 — staging tables
   Every column is text. The typed load in 02 does the conversion.
   ============================================================ */

USE KestrelGovernance;
GO

IF OBJECT_ID(N'stg.invoices_raw', N'U') IS NOT NULL DROP TABLE stg.invoices_raw;
IF OBJECT_ID(N'stg.customers_raw', N'U') IS NOT NULL DROP TABLE stg.customers_raw;
IF OBJECT_ID(N'stg.products_raw', N'U') IS NOT NULL DROP TABLE stg.products_raw;
IF OBJECT_ID(N'stg.suppliers_raw', N'U') IS NOT NULL DROP TABLE stg.suppliers_raw;
IF OBJECT_ID(N'stg.payments_raw', N'U') IS NOT NULL DROP TABLE stg.payments_raw;
IF OBJECT_ID(N'stg.shipments_raw', N'U') IS NOT NULL DROP TABLE stg.shipments_raw;
IF OBJECT_ID(N'stg.reviews_raw', N'U') IS NOT NULL DROP TABLE stg.reviews_raw;
GO

CREATE TABLE stg.invoices_raw
(
    load_id          bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    source_row_id    nvarchar(30)  NULL,
    invoice_no       nvarchar(40)  NULL,
    stock_code       nvarchar(40)  NULL,
    description      nvarchar(300) NULL,
    quantity         nvarchar(40)  NULL,
    invoice_date     nvarchar(40)  NULL,
    unit_price       nvarchar(40)  NULL,
    customer_id      nvarchar(40)  NULL,
    country          nvarchar(80)  NULL,
    record_origin    nvarchar(40)  NULL,
    test_note        nvarchar(200) NULL,
    load_batch_id    nvarchar(40)  NULL,
    loaded_at        datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE stg.customers_raw
(
    load_id          bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    crm_record_id    nvarchar(30)  NULL,
    customer_id      nvarchar(40)  NULL,
    customer_name    nvarchar(120) NULL,
    email            nvarchar(200) NULL,
    phone            nvarchar(40)  NULL,
    city             nvarchar(80)  NULL,
    postcode         nvarchar(20)  NULL,
    country          nvarchar(60)  NULL,
    segment          nvarchar(40)  NULL,
    marketing_consent nvarchar(10) NULL,
    created_at       nvarchar(40)  NULL,
    updated_at       nvarchar(40)  NULL,
    source_system    nvarchar(40)  NULL,
    is_synthetic     nvarchar(10)  NULL,
    load_batch_id    nvarchar(40)  NULL,
    loaded_at        datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE stg.products_raw
(
    load_id          bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    stock_code       nvarchar(40)  NULL,
    description      nvarchar(300) NULL,
    category         nvarchar(40)  NULL,
    supplier_id      nvarchar(20)  NULL,
    unit_cost_gbp    nvarchar(40)  NULL,
    lifecycle_status nvarchar(30)  NULL,
    launched_on      nvarchar(40)  NULL,
    load_batch_id    nvarchar(40)  NULL,
    loaded_at        datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE stg.suppliers_raw
(
    load_id          bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    supplier_id      nvarchar(20)  NULL,
    supplier_name    nvarchar(120) NULL,
    country          nvarchar(60)  NULL,
    risk_tier        nvarchar(20)  NULL,
    contract_end     nvarchar(40)  NULL,
    category         nvarchar(40)  NULL,
    load_batch_id    nvarchar(40)  NULL,
    loaded_at        datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE stg.payments_raw
(
    load_id          bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    payment_id       nvarchar(30)  NULL,
    invoice_no       nvarchar(40)  NULL,
    paid_at          nvarchar(40)  NULL,
    method           nvarchar(30)  NULL,
    amount_gbp       nvarchar(40)  NULL,
    currency         nvarchar(10)  NULL,
    status           nvarchar(30)  NULL,
    gateway_ref      nvarchar(60)  NULL,
    load_batch_id    nvarchar(40)  NULL,
    loaded_at        datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE stg.shipments_raw
(
    load_id          bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    shipment_id      nvarchar(30)  NULL,
    invoice_no       nvarchar(40)  NULL,
    carrier          nvarchar(40)  NULL,
    promised_date    nvarchar(40)  NULL,
    delivered_date   nvarchar(40)  NULL,
    status           nvarchar(30)  NULL,
    tracking_no      nvarchar(40)  NULL,
    load_batch_id    nvarchar(40)  NULL,
    loaded_at        datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);

CREATE TABLE stg.reviews_raw
(
    load_id          bigint IDENTITY(1,1) NOT NULL PRIMARY KEY,
    review_id        nvarchar(30)  NULL,
    invoice_no       nvarchar(40)  NULL,
    customer_id      nvarchar(40)  NULL,
    score            nvarchar(10)  NULL,
    comment          nvarchar(1000) NULL,
    created_at       nvarchar(40)  NULL,
    is_synthetic     nvarchar(10)  NULL,
    load_batch_id    nvarchar(40)  NULL,
    loaded_at        datetime2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

PRINT 'Staging tables created. Load the CSVs with python/load_kestrel.py.';

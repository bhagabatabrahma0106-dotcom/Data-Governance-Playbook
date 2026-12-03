/* ============================================================
   Kestrel & Co. — 00 — create the lab database
   SQL Server 2019+ / Azure SQL. Run once.
   ============================================================ */

IF DB_ID(N'KestrelGovernance') IS NULL
BEGIN
    CREATE DATABASE KestrelGovernance;
END;
GO

ALTER DATABASE KestrelGovernance SET RECOVERY SIMPLE;
GO

USE KestrelGovernance;
GO

IF SCHEMA_ID(N'stg') IS NULL EXEC(N'CREATE SCHEMA stg AUTHORIZATION dbo;');
IF SCHEMA_ID(N'landing') IS NULL EXEC(N'CREATE SCHEMA landing AUTHORIZATION dbo;');
IF SCHEMA_ID(N'core') IS NULL EXEC(N'CREATE SCHEMA core AUTHORIZATION dbo;');
IF SCHEMA_ID(N'mart') IS NULL EXEC(N'CREATE SCHEMA mart AUTHORIZATION dbo;');
IF SCHEMA_ID(N'gov') IS NULL EXEC(N'CREATE SCHEMA gov AUTHORIZATION dbo;');
GO

PRINT 'KestrelGovernance ready: stg, landing, core, mart, gov';

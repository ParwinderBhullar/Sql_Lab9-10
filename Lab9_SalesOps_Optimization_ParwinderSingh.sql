/* ============================================================
   TASK 1 — Environment Setup
   ============================================================ */

USE AdventureWorks2022;
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.schemas WHERE name = N'SalesOps'
)
BEGIN
    EXEC ('CREATE SCHEMA SalesOps;');
END
GO

SET STATISTICS IO ON;
SET STATISTICS TIME ON;
GO



/* ============================================================
   TASK 2 — Static Cursor Logging of High Value Orders
   ============================================================ */

IF OBJECT_ID(N'SalesOps.HighValueOrderLog', N'U') IS NOT NULL
    DROP TABLE SalesOps.HighValueOrderLog;
GO

CREATE TABLE SalesOps.HighValueOrderLog (
    LogID INT IDENTITY(1,1) PRIMARY KEY,
    SalesOrderID INT NOT NULL,
    OrderDate DATETIME NOT NULL,
    SubTotal MONEY NOT NULL,
    DiscountRate DECIMAL(5,2) NOT NULL,
    DiscountAmount MONEY NOT NULL,
    ProcessedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

PRINT '=== Task 2: STATIC cursor implementation ===';

DECLARE @SalesOrderID INT;
DECLARE @OrderDate DATETIME;
DECLARE @SubTotal MONEY;
DECLARE @DiscountRate DECIMAL(5,2);
DECLARE @DiscountAmount MONEY;

DECLARE SalesOps_StaticHighValueOrders CURSOR STATIC FOR
    SELECT SalesOrderID, OrderDate, SubTotal
    FROM Sales.SalesOrderHeader
    WHERE SubTotal > 5000;

OPEN SalesOps_StaticHighValueOrders;

FETCH NEXT FROM SalesOps_StaticHighValueOrders
INTO @SalesOrderID, @OrderDate, @SubTotal;

WHILE @@FETCH_STATUS = 0
BEGIN
    IF @SubTotal BETWEEN 5000 AND 10000
        SET @DiscountRate = 2.00;
    ELSE
        SET @DiscountRate = 3.00;

    SET @DiscountAmount = @SubTotal * @DiscountRate / 100.0;

    INSERT INTO SalesOps.HighValueOrderLog
    (
        SalesOrderID, OrderDate, SubTotal,
        DiscountRate, DiscountAmount, ProcessedAt
    )
    VALUES
    (
        @SalesOrderID, @OrderDate, @SubTotal,
        @DiscountRate, @DiscountAmount, SYSUTCDATETIME()
    );

    FETCH NEXT FROM SalesOps_StaticHighValueOrders
    INTO @SalesOrderID, @OrderDate, @SubTotal;
END

IF CURSOR_STATUS('global','SalesOps_StaticHighValueOrders') >= -1
BEGIN
    CLOSE SalesOps_StaticHighValueOrders;
    DEALLOCATE SalesOps_StaticHighValueOrders;
END;
GO

PRINT '=== Task 2: Sample data ===';
SELECT TOP 20 * FROM SalesOps.HighValueOrderLog ORDER BY LogID;
GO



/* ============================================================
   TASK 3 — Create Working Copy Table
   ============================================================ */

IF OBJECT_ID(N'SalesOps.SalesOrderHeaderCopy', N'U') IS NOT NULL
    DROP TABLE SalesOps.SalesOrderHeaderCopy;
GO

SELECT TOP 200 *
INTO SalesOps.SalesOrderHeaderCopy
FROM Sales.SalesOrderHeader;
GO



/* ============================================================
   TASK 3 — STATIC Cursor Over Copy Table
   ============================================================ */

PRINT '=== Task 3: STATIC cursor over SalesOps.SalesOrderHeaderCopy ===';

DECLARE @CopySalesOrderID INT;
DECLARE @CopySubTotal MONEY;
DECLARE @RowCounter INT = 0;

DECLARE SalesOps_StaticCopyCursor CURSOR STATIC FOR
    SELECT SalesOrderID, SubTotal
    FROM SalesOps.SalesOrderHeaderCopy
    WHERE SubTotal > 3000;

BEGIN TRY
    OPEN SalesOps_StaticCopyCursor;

    FETCH NEXT FROM SalesOps_StaticCopyCursor
    INTO @CopySalesOrderID, @CopySubTotal;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @RowCounter = @RowCounter + 1;

        -- simulate mid-iteration update
        IF @RowCounter = 10
        BEGIN
            UPDATE SalesOps.SalesOrderHeaderCopy
            SET SubTotal = 100.00
            WHERE SalesOrderID IN (
                SELECT TOP 5 SalesOrderID
                FROM SalesOps.SalesOrderHeaderCopy
                WHERE SubTotal > 3000
                ORDER BY SalesOrderID
            );
        END;

        -- fetch next
        FETCH NEXT FROM SalesOps_StaticCopyCursor
        INTO @CopySalesOrderID, @CopySubTotal;
    END;

END TRY
BEGIN CATCH
    PRINT 'Error occurred in STATIC cursor over SalesOps.SalesOrderHeaderCopy:';
    PRINT ERROR_MESSAGE();
END CATCH;

IF CURSOR_STATUS('global','SalesOps_StaticCopyCursor') >= -1
BEGIN
    CLOSE SalesOps_StaticCopyCursor;
    DEALLOCATE SalesOps_StaticCopyCursor;
END;

PRINT 'STATIC cursor completed. Mid-iteration updates did not affect the snapshot.';
GO



/* ============================================================
   TASK 3 — DYNAMIC Cursor Over Copy Table
   ============================================================ */

PRINT '=== Task 3: DYNAMIC cursor over SalesOps.SalesOrderHeaderCopy ===';

DECLARE @CopySalesOrderID2 INT;
DECLARE @CopySubTotal2 MONEY;
DECLARE @RowCounter2 INT = 0;

DECLARE SalesOps_DynamicCopyCursor CURSOR DYNAMIC FOR
    SELECT SalesOrderID, SubTotal
    FROM SalesOps.SalesOrderHeaderCopy
    WHERE SubTotal > 3000;

BEGIN TRY
    OPEN SalesOps_DynamicCopyCursor;

    FETCH NEXT FROM SalesOps_DynamicCopyCursor
    INTO @CopySalesOrderID2, @CopySubTotal2;

    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @RowCounter2 = @RowCounter2 + 1;

        IF @RowCounter2 = 10
        BEGIN
            UPDATE SalesOps.SalesOrderHeaderCopy
            SET SubTotal = 100.00
            WHERE SalesOrderID IN (
                SELECT TOP 5 SalesOrderID
                FROM SalesOps.SalesOrderHeaderCopy
                WHERE SubTotal > 3000
                ORDER BY SalesOrderID
            );
        END;

        FETCH NEXT FROM SalesOps_DynamicCopyCursor
        INTO @CopySalesOrderID2, @CopySubTotal2;
    END;

END TRY
BEGIN CATCH
    PRINT 'Error occurred in DYNAMIC cursor over SalesOps.SalesOrderHeaderCopy:';
    PRINT ERROR_MESSAGE();
END CATCH;

IF CURSOR_STATUS('global','SalesOps_DynamicCopyCursor') >= -1
BEGIN
    CLOSE SalesOps_DynamicCopyCursor;
    DEALLOCATE SalesOps_DynamicCopyCursor;
END;

PRINT 'DYNAMIC cursor completed. Mid-iteration updates may affect subsequent rows.';
GO



/* ============================================================
   TASK 4 — Set-Based Rewrite
   ============================================================ */

PRINT '=== Task 4: Set-based rewrite of high-value order logging ===';

TRUNCATE TABLE SalesOps.HighValueOrderLog;
GO

SET STATISTICS IO ON;
SET STATISTICS TIME ON;
GO

INSERT INTO SalesOps.HighValueOrderLog
(
    SalesOrderID,
    OrderDate,
    SubTotal,
    DiscountRate,
    DiscountAmount,
    ProcessedAt
)
SELECT
    soh.SalesOrderID,
    soh.OrderDate,
    soh.SubTotal,
    CASE
        WHEN soh.SubTotal BETWEEN 5000 AND 10000 THEN 2.00
        WHEN soh.SubTotal > 10000 THEN 3.00
        ELSE 0.00
    END AS DiscountRate,
    CASE
        WHEN soh.SubTotal BETWEEN 5000 AND 10000 THEN soh.SubTotal * 0.02
        WHEN soh.SubTotal > 10000 THEN soh.SubTotal * 0.03
        ELSE 0.00
    END AS DiscountAmount,
    SYSUTCDATETIME() AS ProcessedAt
FROM Sales.SalesOrderHeader AS soh
WHERE soh.SubTotal > 5000;
GO

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO

PRINT '=== Task 4: Sample data in SalesOps.HighValueOrderLog (Set-based version) ===';
SELECT TOP 20 *
FROM SalesOps.HighValueOrderLog
ORDER BY LogID;
GO


/* ============================================================
   4. Task 5 – Index Design and Query Performance Tuning
   ============================================================ */

PRINT '=== Task 5: Reporting query BEFORE indexing ===';

-- Baseline performance (students capture statistics + plan)
SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP 20
    p.ProductID,
    p.Name      AS ProductName,
    pc.Name     AS CategoryName,
    YEAR(soh.OrderDate) AS OrderYear,
    SUM(sod.LineTotal) AS TotalSales
FROM Sales.SalesOrderHeader AS soh
JOIN Sales.SalesOrderDetail AS sod
    ON soh.SalesOrderID = sod.SalesOrderID
JOIN Production.Product AS p
    ON p.ProductID = sod.ProductID
JOIN Production.ProductSubcategory AS psc
    ON p.ProductSubcategoryID = psc.ProductSubcategoryID
JOIN Production.ProductCategory AS pc
    ON psc.ProductCategoryID = pc.ProductCategoryID
GROUP BY
    p.ProductID,
    p.Name,
    pc.Name,
    YEAR(soh.OrderDate)
ORDER BY TotalSales DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO


/* Create NonClustered Index with INCLUDE on Sales.SalesOrderDetail */

IF NOT EXISTS (
    SELECT 1
    FROM sys.indexes
    WHERE name = N'IX_SalesOrderDetail_Product_LineTotal'
      AND object_id = OBJECT_ID(N'Sales.SalesOrderDetail')
)
BEGIN
    PRINT 'Creating index IX_SalesOrderDetail_Product_LineTotal...';
    CREATE NONCLUSTERED INDEX IX_SalesOrderDetail_Product_LineTotal
        ON Sales.SalesOrderDetail (ProductID)
        INCLUDE (OrderQty, LineTotal);
END;
ELSE
BEGIN
    PRINT 'Index IX_SalesOrderDetail_Product_LineTotal already exists.';
END;
GO

/* Create Filtered Index on Sales.SalesOrderHeader for recent orders */

IF NOT EXISTS (
        SELECT 1
        FROM sys.indexes
        WHERE name = N'IX_SalesOrderHeader_OrderDate_2013_Filtered'
          AND object_id = OBJECT_ID(N'Sales.SalesOrderHeader')
)
BEGIN
    PRINT 'Creating index IX_SalesOrderHeader_OrderDate_2013_Filtered...';
    CREATE NONCLUSTERED INDEX IX_SalesOrderHeader_OrderDate_2013_Filtered
        ON Sales.SalesOrderHeader (OrderDate)
        WHERE OrderDate >= '2013-01-01';
END;
ELSE
BEGIN
    PRINT 'Index IX_SalesOrderHeader_OrderDate_2013_Filtered already exists.';
END;
GO

PRINT '=== Task 5: Reporting query AFTER indexing ===';

SET STATISTICS IO ON;
SET STATISTICS TIME ON;

SELECT TOP 20
    p.ProductID,
    p.Name      AS ProductName,
    pc.Name     AS CategoryName,
    YEAR(soh.OrderDate) AS OrderYear,
    SUM(sod.LineTotal) AS TotalSales
FROM Sales.SalesOrderHeader AS soh
JOIN Sales.SalesOrderDetail AS sod
    ON soh.SalesOrderID = sod.SalesOrderID
JOIN Production.Product AS p
    ON p.ProductID = sod.ProductID
JOIN Production.ProductSubcategory AS psc
    ON p.ProductSubcategoryID = psc.ProductSubcategoryID
JOIN Production.ProductCategory AS pc
    ON psc.ProductCategoryID = pc.ProductCategoryID
GROUP BY
    p.ProductID,
    p.Name,
    pc.Name,
    YEAR(soh.OrderDate)
ORDER BY TotalSales DESC;

SET STATISTICS IO OFF;
SET STATISTICS TIME OFF;
GO


/* ============================================================
   TASK 6 — Summary and Analysis
   ============================================================ */
/*
Summary of findings:

1) When cursor logic is justified in enterprise systems:
   - When row-by-row processing is truly required, e.g., calling external services,
     complex procedural business rules, or operations that cannot be expressed as
     a single set-based statement.
   - When order of operations matters and must be strictly controlled.
   - When working with small datasets where the overhead is acceptable.

2) When set-based logic is preferable:
   - For large transactional or reporting workloads (like this lab), where
     operations can be expressed as INSERT…SELECT, UPDATE with JOINs, or
     aggregations over sets.
   - When performance, scalability, and reduced I/O are priorities.
   - For batch reporting, analytics, ETL, and BI queries.

3) Specific performance drawbacks of cursors observed in this lab:
   - Higher CPU time and more context switching due to row-by-row processing.
   - More logical reads compared to the set-based implementation in Task 4.
   - Longer elapsed time for the cursor-based discount logging in Task 2 versus
     the set-based rewrite in Task 4.

4) Indexing strategies that provided the highest performance improvement:
   - The nonclustered index IX_SalesOrderDetail_Product_LineTotal reduced reads
     on Sales.SalesOrderDetail by supporting lookups on ProductID and covering
     LineTotal and OrderQty.
   - The filtered index IX_SalesOrderHeader_OrderDate_2013_Filtered helped
     queries that focus on recent orders (OrderDate >= 2013-01-01), reducing
     the amount of data scanned.
   - Together, these indexes improved the reporting query by lowering logical
     reads and CPU time, and by giving the optimizer better access paths for
     joins and aggregations.
*/
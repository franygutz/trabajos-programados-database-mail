-- ============================================================
-- SCRIPT creacion de la bd
-- ============================================================
-- Este script contiene:
-- 1. Creación de las 4 tablas auxiliares en esquema [Farmalink]
-- 2. Creación de los 4 procedimientos almacenados (con nombres de columna reales)
-- 3. Inserción de datos de prueba suficientes para que los SPs funcionen
-- ============================================================

USE FarmalinkDB;
GO

PRINT '========================================================';
PRINT 'INICIANDO SCRIPT COMPLETO DE FARMAILINKDB';
PRINT '========================================================';
GO

-- ============================================================
-- 1. CREACIÓN DEL ESQUEMA Y TABLAS AUXILIARES
-- ============================================================

IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'Farmalink')
    EXEC('CREATE SCHEMA Farmalink AUTHORIZATION dbo;');
GO
PRINT 'Esquema [Farmalink] verificado/creado.';
GO

-- Tabla 1: Historial de Inventario Bajo
IF OBJECT_ID('Farmalink.Historial_Inventario_Bajo', 'U') IS NOT NULL
    DROP TABLE Farmalink.Historial_Inventario_Bajo;
GO
CREATE TABLE Farmalink.Historial_Inventario_Bajo (
    IdHistorial       INT IDENTITY(1,1) PRIMARY KEY,
    FechaDeteccion    DATETIME2(0) NOT NULL DEFAULT SYSDATETIME(),
    CodigoMedicamento INT NOT NULL,
    NombreMedicamento VARCHAR(200) NOT NULL,
    CodigoBodega      INT NULL,
    NombreBodega      VARCHAR(100) NULL,
    StockActual       INT NOT NULL,
    StockMinimo       INT NOT NULL,
    Observaciones     VARCHAR(500) NULL,
    JobRunTimestamp   DATETIME2(0) NULL
);
GO
PRINT 'Tabla Historial_Inventario_Bajo creada.';
GO

-- Tabla 2: Historial de Medicamentos Próximos a Vencer
IF OBJECT_ID('Farmalink.Historial_Medicamentos_Vencer', 'U') IS NOT NULL
    DROP TABLE Farmalink.Historial_Medicamentos_Vencer;
GO
CREATE TABLE Farmalink.Historial_Medicamentos_Vencer (
    IdHistorial       INT IDENTITY(1,1) PRIMARY KEY,
    FechaDeteccion    DATETIME2(0) NOT NULL DEFAULT SYSDATETIME(),
    CodigoMedicamento INT NOT NULL,
    NombreMedicamento VARCHAR(200) NOT NULL,
    Categoria         VARCHAR(100) NULL,
    Presentacion      VARCHAR(100) NULL,
    FechaVencimiento  DATE NULL,                    -- Se permite NULL porque no existe en el esquema real
    DiasParaVencer    INT NULL,
    CodigoBodega      INT NULL,
    NombreBodega      VARCHAR(100) NULL,
    Observaciones     VARCHAR(500) NULL,
    JobRunTimestamp   DATETIME2(0) NULL
);
GO
PRINT 'Tabla Historial_Medicamentos_Vencer creada.';
GO

-- Tabla 3: Historial de Pedidos Pendientes
IF OBJECT_ID('Farmalink.Historial_Pedidos_Pendientes', 'U') IS NOT NULL
    DROP TABLE Farmalink.Historial_Pedidos_Pendientes;
GO
CREATE TABLE Farmalink.Historial_Pedidos_Pendientes (
    IdHistorial     INT IDENTITY(1,1) PRIMARY KEY,
    FechaControl    DATETIME2(0) NOT NULL DEFAULT SYSDATETIME(),
    CodigoPedido    INT NOT NULL,
    FechaPedido     DATETIME NULL,
    Estado          VARCHAR(20) NOT NULL,
    Observaciones   VARCHAR(500) NULL,
    JobRunTimestamp DATETIME2(0) NULL
);
GO
PRINT 'Tabla Historial_Pedidos_Pendientes creada.';
GO

-- Tabla 4: Resumen de Pedidos Entregados
IF OBJECT_ID('Farmalink.Resumen_Pedidos_Entregados', 'U') IS NOT NULL
    DROP TABLE Farmalink.Resumen_Pedidos_Entregados;
GO
CREATE TABLE Farmalink.Resumen_Pedidos_Entregados (
    IdResumen                 INT IDENTITY(1,1) PRIMARY KEY,
    FechaResumen              DATE NOT NULL DEFAULT CAST(SYSDATETIME() AS DATE),
    PeriodoInicio             DATE NOT NULL,
    PeriodoFin                DATE NOT NULL,
    CantidadPedidosEntregados INT NOT NULL DEFAULT 0,
    MontoTotalConsolidado     DECIMAL(18,2) NOT NULL DEFAULT 0,
    Observaciones             VARCHAR(500) NULL
);
GO
PRINT 'Tabla Resumen_Pedidos_Entregados creada.';
GO

-- ============================================================
-- 2. CREACIÓN DE LOS 4 PROCEDIMIENTOS ALMACENADOS
-- ============================================================

-- SP 1: Control de Inventario Bajo
IF OBJECT_ID('Farmalink.SP_ControlInventarioBajo', 'P') IS NOT NULL
    DROP PROCEDURE Farmalink.SP_ControlInventarioBajo;
GO
CREATE PROCEDURE Farmalink.SP_ControlInventarioBajo
    @JobRunTimestamp DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @JobRunTimestamp IS NULL SET @JobRunTimestamp = SYSDATETIME();

    INSERT INTO Farmalink.Historial_Inventario_Bajo
        (CodigoMedicamento, NombreMedicamento, CodigoBodega, NombreBodega,
         StockActual, StockMinimo, Observaciones, JobRunTimestamp)
    SELECT 
        m.CodigoMedicamento,
        ISNULL(m.Nombre, 'Sin nombre'),
        i.CodigoBodega,
        b.Nombre,
        i.Stock,
        i.StockMinimo,
        'Detectado automáticamente por job de control de inventario',
        @JobRunTimestamp
    FROM dbo.Inventario i
    INNER JOIN dbo.Medicamento m ON i.CodigoMedicamento = m.CodigoMedicamento
    LEFT  JOIN dbo.Bodega b     ON i.CodigoBodega = b.CodigoBodega
    WHERE i.Stock < i.StockMinimo;

    PRINT CONCAT('SP_ControlInventarioBajo → ', @@ROWCOUNT, ' registros insertados.');
END;
GO
PRINT 'Procedimiento SP_ControlInventarioBajo creado.';
GO

-- SP 2: Monitoreo de Medicamentos Próximos a Vencer
IF OBJECT_ID('Farmalink.SP_MonitoreoMedicamentosVencer', 'P') IS NOT NULL
    DROP PROCEDURE Farmalink.SP_MonitoreoMedicamentosVencer;
GO
CREATE PROCEDURE Farmalink.SP_MonitoreoMedicamentosVencer
    @DiasProximos    INT = 30,
    @FechaReferencia DATE = NULL,
    @JobRunTimestamp DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @FechaReferencia IS NULL SET @FechaReferencia = CAST(GETDATE() AS DATE);
    IF @JobRunTimestamp IS NULL SET @JobRunTimestamp = SYSDATETIME();

    INSERT INTO Farmalink.Historial_Medicamentos_Vencer
        (CodigoMedicamento, NombreMedicamento, Categoria, Presentacion,
         FechaVencimiento, DiasParaVencer, CodigoBodega, NombreBodega,
         Observaciones, JobRunTimestamp)
    SELECT 
        m.CodigoMedicamento,
        ISNULL(m.Nombre, 'Sin nombre'),
        NULL,                    -- No existe columna Categoria en la tabla real
        NULL,                    -- No existe columna Presentacion
        NULL,                    -- No existe columna de vencimiento en el esquema actual
        NULL,
        i.CodigoBodega,
        b.Nombre,
        'Columna de fecha de vencimiento no disponible en el esquema actual',
        @JobRunTimestamp
    FROM dbo.Inventario i
    INNER JOIN dbo.Medicamento m ON i.CodigoMedicamento = m.CodigoMedicamento
    LEFT  JOIN dbo.Bodega b     ON i.CodigoBodega = b.CodigoBodega;

    PRINT CONCAT('SP_MonitoreoMedicamentosVencer → ', @@ROWCOUNT, ' registros procesados.');
END;
GO
PRINT 'Procedimiento SP_MonitoreoMedicamentosVencer creado.';
GO

-- SP 3: Seguimiento de Pedidos Pendientes
IF OBJECT_ID('Farmalink.SP_SeguimientoPedidosPendientes', 'P') IS NOT NULL
    DROP PROCEDURE Farmalink.SP_SeguimientoPedidosPendientes;
GO
CREATE PROCEDURE Farmalink.SP_SeguimientoPedidosPendientes
    @JobRunTimestamp DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @JobRunTimestamp IS NULL SET @JobRunTimestamp = SYSDATETIME();

    INSERT INTO Farmalink.Historial_Pedidos_Pendientes
        (CodigoPedido, FechaPedido, Estado, Observaciones, JobRunTimestamp)
    SELECT 
        p.CodigoPedido,
        p.FechaPedido,
        p.Estado,
        'Monitoreo periódico de pedidos en atención al cliente',
        @JobRunTimestamp
    FROM dbo.Pedido p
    WHERE p.Estado IN ('Pendiente', 'Procesando');

    PRINT CONCAT('SP_SeguimientoPedidosPendientes → ', @@ROWCOUNT, ' registros insertados.');
END;
GO
PRINT 'Procedimiento SP_SeguimientoPedidosPendientes creado.';
GO

-- SP 4: Consolidación de Pedidos Entregados
IF OBJECT_ID('Farmalink.SP_ConsolidacionPedidosEntregados', 'P') IS NOT NULL
    DROP PROCEDURE Farmalink.SP_ConsolidacionPedidosEntregados;
GO
CREATE PROCEDURE Farmalink.SP_ConsolidacionPedidosEntregados
    @DiasPeriodo     INT = 7,
    @FechaReferencia DATE = NULL,
    @JobRunTimestamp DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @FechaReferencia IS NULL SET @FechaReferencia = CAST(GETDATE() AS DATE);
    IF @JobRunTimestamp IS NULL SET @JobRunTimestamp = SYSDATETIME();

    DECLARE @Inicio DATE = DATEADD(DAY, -@DiasPeriodo, @FechaReferencia);
    DECLARE @Fin   DATE = @FechaReferencia;

    INSERT INTO Farmalink.Resumen_Pedidos_Entregados
        (FechaResumen, PeriodoInicio, PeriodoFin, 
         CantidadPedidosEntregados, MontoTotalConsolidado, Observaciones)
    SELECT 
        CAST(@FechaReferencia AS DATE),
        @Inicio,
        @Fin,
        COUNT(*) AS CantidadPedidosEntregados,
        ISNULL(SUM(Total), 0) AS MontoTotalConsolidado,
        CONCAT('Resumen automático del período ', 
               CONVERT(VARCHAR(10), @Inicio, 103), ' al ', 
               CONVERT(VARCHAR(10), @Fin, 103))
    FROM dbo.Pedido p
    WHERE p.Estado = 'Entregado'
      AND p.FechaPedido BETWEEN @Inicio AND @Fin;

    PRINT CONCAT('SP_ConsolidacionPedidosEntregados → Resumen generado para el período.');
END;
GO
PRINT 'Procedimiento SP_ConsolidacionPedidosEntregados creado.';
GO

-- ============================================================
-- 3. INSERCIÓN DE DATOS DE PRUEBA
-- ============================================================

PRINT '';
PRINT '========================================================';
PRINT 'INSERTANDO DATOS DE PRUEBA';
PRINT '========================================================';
GO

-- Medicamento de prueba con stock bajo
DECLARE @CodMedPrueba INT;

IF NOT EXISTS (SELECT 1 FROM dbo.Medicamento WHERE Nombre LIKE '%PRUEBA INVENTARIO BAJO%')
BEGIN
    INSERT INTO dbo.Medicamento (Nombre, Precio) 
    VALUES ('Ibuprofeno 400mg (PRUEBA INVENTARIO BAJO)', 4.75);
    SET @CodMedPrueba = SCOPE_IDENTITY();
END
ELSE
BEGIN
    SELECT @CodMedPrueba = CodigoMedicamento 
    FROM dbo.Medicamento 
    WHERE Nombre LIKE '%PRUEBA INVENTARIO BAJO%';
END

-- Bodega de prueba
DECLARE @CodBodPrueba INT;

IF NOT EXISTS (SELECT 1 FROM dbo.Bodega WHERE Nombre LIKE '%PRUEBA%')
BEGIN
    INSERT INTO dbo.Bodega (Nombre, Ubicacion) 
    VALUES ('Bodega Norte (PRUEBA)', 'Managua');
    SET @CodBodPrueba = SCOPE_IDENTITY();
END
ELSE
BEGIN
    SELECT @CodBodPrueba = CodigoBodega 
    FROM dbo.Bodega 
    WHERE Nombre LIKE '%PRUEBA%';
END

-- Inventario con STOCK BAJO (para que lo detecte el SP 1)
IF NOT EXISTS (SELECT 1 FROM dbo.Inventario WHERE CodigoMedicamento = @CodMedPrueba AND CodigoBodega = @CodBodPrueba)
BEGIN
    INSERT INTO dbo.Inventario (CodigoMedicamento, CodigoBodega, Stock, StockMinimo)
    VALUES (@CodMedPrueba, @CodBodPrueba, 4, 15);  -- Stock 4 < Mínimo 15
    PRINT 'Inventario con stock bajo insertado correctamente.';
END
ELSE
BEGIN
    UPDATE dbo.Inventario 
    SET Stock = 4, StockMinimo = 15
    WHERE CodigoMedicamento = @CodMedPrueba AND CodigoBodega = @CodBodPrueba;
    PRINT 'Inventario actualizado a stock bajo.';
END

-- Pedidos de prueba
IF NOT EXISTS (SELECT 1 FROM dbo.Pedido WHERE Estado = 'Pendiente')
BEGIN
    INSERT INTO dbo.Pedido (CodigoCliente, FechaPedido, Estado, Total)
    VALUES (1, GETDATE(), 'Pendiente', 189.50);
    PRINT 'Pedido Pendiente insertado.';
END

IF NOT EXISTS (SELECT 1 FROM dbo.Pedido WHERE Estado = 'Procesando')
BEGIN
    INSERT INTO dbo.Pedido (CodigoCliente, FechaPedido, Estado, Total)
    VALUES (2, DATEADD(HOUR, -5, GETDATE()), 'Procesando', 95.00);
    PRINT 'Pedido Procesando insertado.';
END

IF NOT EXISTS (SELECT 1 FROM dbo.Pedido WHERE Estado = 'Entregado' AND FechaPedido >= DATEADD(DAY, -5, GETDATE()))
BEGIN
    INSERT INTO dbo.Pedido (CodigoCliente, FechaPedido, Estado, Total)
    VALUES (3, DATEADD(DAY, -2, GETDATE()), 'Entregado', 412.30);
    PRINT 'Pedido Entregado reciente insertado.';
END

PRINT 'Datos de prueba insertados correctamente.';
GO

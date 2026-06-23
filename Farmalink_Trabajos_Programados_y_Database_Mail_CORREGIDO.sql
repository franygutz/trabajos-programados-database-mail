-- ============================================================
-- SCRIPT
-- ============================================================
-- AGUILERA, DUARTE, ESTRADA, GUTIERREZ Y SANCHEZ.
-- ============================================================

USE FarmalinkDB;
GO

-- ============================================================
-- 1. ESQUEMA Y TABLAS AUXILIARES
-- ============================================================

IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'Farmalink')
    EXEC('CREATE SCHEMA Farmalink AUTHORIZATION dbo;');
GO

-- Historial Inventario Bajo
IF OBJECT_ID('Farmalink.Historial_Inventario_Bajo','U') IS NOT NULL 
    DROP TABLE Farmalink.Historial_Inventario_Bajo;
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

-- Historial Medicamentos Próximos a Vencer
IF OBJECT_ID('Farmalink.Historial_Medicamentos_Vencer','U') IS NOT NULL 
    DROP TABLE Farmalink.Historial_Medicamentos_Vencer;
CREATE TABLE Farmalink.Historial_Medicamentos_Vencer (
    IdHistorial       INT IDENTITY(1,1) PRIMARY KEY,
    FechaDeteccion    DATETIME2(0) NOT NULL DEFAULT SYSDATETIME(),
    CodigoMedicamento INT NOT NULL,
    NombreMedicamento VARCHAR(200) NOT NULL,
    Categoria         VARCHAR(100) NULL,
    Presentacion      VARCHAR(100) NULL,
    FechaVencimiento  DATE NOT NULL,
    DiasParaVencer    INT NOT NULL,
    CodigoBodega      INT NULL,
    NombreBodega      VARCHAR(100) NULL,
    Observaciones     VARCHAR(500) NULL,
    JobRunTimestamp   DATETIME2(0) NULL
);
GO
PRINT 'Tabla Historial_Medicamentos_Vencer creada.';
GO

-- Historial Pedidos Pendientes
IF OBJECT_ID('Farmalink.Historial_Pedidos_Pendientes','U') IS NOT NULL 
    DROP TABLE Farmalink.Historial_Pedidos_Pendientes;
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

-- Resumen Pedidos Entregados
IF OBJECT_ID('Farmalink.Resumen_Pedidos_Entregados','U') IS NOT NULL 
    DROP TABLE Farmalink.Resumen_Pedidos_Entregados;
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
-- 2. PROCEDIMIENTOS ALMACENADOS (CON NOMBRES REALES)
-- ============================================================

-- SP 1: Control de Inventario Bajo
IF OBJECT_ID('Farmalink.SP_ControlInventarioBajo','P') IS NOT NULL 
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

-- SP 2: Monitoreo Medicamentos Próximos a Vencer
IF OBJECT_ID('Farmalink.SP_MonitoreoMedicamentosVencer','P') IS NOT NULL 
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
        NULL AS Categoria,           -- No existe en la tabla actual
        NULL AS Presentacion,        -- No existe en la tabla actual
        NULL AS FechaVencimiento,    -- No existe columna de vencimiento visible
        0 AS DiasParaVencer,
        i.CodigoBodega,
        b.Nombre,
        'Columna de fecha de vencimiento no encontrada en el esquema actual',
        @JobRunTimestamp
    FROM dbo.Inventario i
    INNER JOIN dbo.Medicamento m ON i.CodigoMedicamento = m.CodigoMedicamento
    LEFT  JOIN dbo.Bodega b     ON i.CodigoBodega = b.CodigoBodega;

    PRINT CONCAT('SP_MonitoreoMedicamentosVencer → ', @@ROWCOUNT, ' registros (NOTA: Falta columna de vencimiento).');
END;
GO

-- SP 3: Seguimiento Pedidos Pendientes
IF OBJECT_ID('Farmalink.SP_SeguimientoPedidosPendientes','P') IS NOT NULL 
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
        'Monitoreo periódico de pedidos',
        @JobRunTimestamp
    FROM dbo.Pedido p
    WHERE p.Estado IN ('Pendiente', 'Procesando');

    PRINT CONCAT('SP_SeguimientoPedidosPendientes → ', @@ROWCOUNT, ' registros insertados.');
END;
GO

-- SP 4: Consolidación Pedidos Entregados (usando columna Total de Pedido)
IF OBJECT_ID('Farmalink.SP_ConsolidacionPedidosEntregados','P') IS NOT NULL 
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

    PRINT 'SP_ConsolidacionPedidosEntregados → Resumen generado.';
END;
GO

-- ============================================================
-- 3. PRUEBAS de funcionamiento
-- ============================================================
PRINT '=== EJECUTANDO PRUEBAS ===';
-- sp. 1
EXEC Farmalink.SP_ControlInventarioBajo;
GO

SELECT 
    IdHistorial,
    FechaDeteccion,
    CodigoMedicamento,
    NombreMedicamento,
    CodigoBodega,
    NombreBodega,
    StockActual,
    StockMinimo,
    Observaciones
FROM Farmalink.Historial_Inventario_Bajo
ORDER BY FechaDeteccion DESC;
GO

-- sp 2.
EXEC Farmalink.SP_MonitoreoMedicamentosVencer @DiasProximos = 30;
GO

SELECT TOP 5 * FROM Farmalink.Historial_Medicamentos_Vencer 
ORDER BY FechaDeteccion DESC;
GO

-- sp. 3
EXEC Farmalink.SP_SeguimientoPedidosPendientes;
GO

SELECT 
    IdHistorial,
    FechaControl,
    CodigoPedido,
    FechaPedido,
    Estado,
    Observaciones
FROM Farmalink.Historial_Pedidos_Pendientes
ORDER BY FechaControl DESC;
GO

-- sp. 4
EXEC Farmalink.SP_ConsolidacionPedidosEntregados @DiasPeriodo = 7;
GO

SELECT 
    IdResumen,
    FechaResumen,
    PeriodoInicio,
    PeriodoFin,
    CantidadPedidosEntregados,
    MontoTotalConsolidado,
    Observaciones
FROM Farmalink.Resumen_Pedidos_Entregados
ORDER BY FechaResumen DESC;
GO

-- ====================================
-- CREACION DE JOBS
-- ====================================

-- Job 1: Farmalink_Control_Inventario_Bajo
EXEC msdb.dbo.sp_add_job 
    @job_name = N'Farmalink_Control_Inventario_Bajo',
    @enabled = 1,
    @description = N'Job que ejecuta diariamente el procedimiento de control de inventario bajo.',
    @owner_login_name = N'sa';

EXEC msdb.dbo.sp_add_jobstep 
    @job_name = N'Farmalink_Control_Inventario_Bajo',
    @step_name = N'Ejecutar SP_ControlInventarioBajo',
    @subsystem = N'TSQL',
    @command = N'EXEC FarmalinkDB.Farmalink.SP_ControlInventarioBajo;',
    @database_name = N'FarmalinkDB',
    @on_success_action = 1;

EXEC msdb.dbo.sp_add_jobschedule 
    @job_name = N'Farmalink_Control_Inventario_Bajo',
    @name = N'Diario_06_00',
    @freq_type = 4,
    @freq_interval = 1,
    @active_start_time = 060000;

EXEC msdb.dbo.sp_add_jobserver 
    @job_name = N'Farmalink_Control_Inventario_Bajo',
    @server_name = N'(LOCAL)';


-- Job 2: Farmalink_Monitoreo_Vencimientos

EXEC msdb.dbo.sp_add_job 
    @job_name = N'Farmalink_Monitoreo_Vencimientos',
    @enabled = 1,
    @description = N'Job que ejecuta el monitoreo de medicamentos próximos a vencer.',
    @owner_login_name = N'sa';

EXEC msdb.dbo.sp_add_jobstep 
    @job_name = N'Farmalink_Monitoreo_Vencimientos',
    @step_name = N'Ejecutar SP_MonitoreoMedicamentosVencer',
    @subsystem = N'TSQL',
    @command = N'EXEC FarmalinkDB.Farmalink.SP_MonitoreoMedicamentosVencer @DiasProximos = 30;',
    @database_name = N'FarmalinkDB',
    @on_success_action = 1;

EXEC msdb.dbo.sp_add_jobschedule 
    @job_name = N'Farmalink_Monitoreo_Vencimientos',
    @name = N'Diario_06_15',
    @freq_type = 4,
    @freq_interval = 1,
    @active_start_time = 061500;

EXEC msdb.dbo.sp_add_jobserver 
    @job_name = N'Farmalink_Monitoreo_Vencimientos',
    @server_name = N'(LOCAL)';

-- Job 3: Farmalink_Seguimiento_Pedidos_Pendientes

EXEC msdb.dbo.sp_add_job 
    @job_name = N'Farmalink_Seguimiento_Pedidos_Pendientes',
    @enabled = 1,
    @description = N'Job que ejecuta el seguimiento de pedidos pendientes y procesando.',
    @owner_login_name = N'sa';

EXEC msdb.dbo.sp_add_jobstep 
    @job_name = N'Farmalink_Seguimiento_Pedidos_Pendientes',
    @step_name = N'Ejecutar SP_SeguimientoPedidosPendientes',
    @subsystem = N'TSQL',
    @command = N'EXEC FarmalinkDB.Farmalink.SP_SeguimientoPedidosPendientes;',
    @database_name = N'FarmalinkDB',
    @on_success_action = 1;

EXEC msdb.dbo.sp_add_jobschedule 
    @job_name = N'Farmalink_Seguimiento_Pedidos_Pendientes',
    @name = N'Cada_4_horas',
    @freq_type = 4,
    @freq_interval = 1,
    @freq_subday_type = 8,
    @freq_subday_interval = 4,
    @active_start_time = 070000;

EXEC msdb.dbo.sp_add_jobserver 
    @job_name = N'Farmalink_Seguimiento_Pedidos_Pendientes',
    @server_name = N'(LOCAL)';

-- Job 4: Farmalink_Consolidacion_Pedidos_Entregados

EXEC msdb.dbo.sp_add_job 
    @job_name = N'Farmalink_Consolidacion_Pedidos_Entregados',
    @enabled = 1,
    @description = N'Job que genera el resumen de pedidos entregados.',
    @owner_login_name = N'sa';

EXEC msdb.dbo.sp_add_jobstep 
    @job_name = N'Farmalink_Consolidacion_Pedidos_Entregados',
    @step_name = N'Ejecutar SP_ConsolidacionPedidosEntregados',
    @subsystem = N'TSQL',
    @command = N'EXEC FarmalinkDB.Farmalink.SP_ConsolidacionPedidosEntregados @DiasPeriodo = 7;',
    @database_name = N'FarmalinkDB',
    @on_success_action = 1;

EXEC msdb.dbo.sp_add_jobschedule 
    @job_name = N'Farmalink_Consolidacion_Pedidos_Entregados',
    @name = N'Diario_06_30',
    @freq_type = 4,
    @freq_interval = 1,
    @active_start_time = 063000;

EXEC msdb.dbo.sp_add_jobserver 
    @job_name = N'Farmalink_Consolidacion_Pedidos_Entregados',
    @server_name = N'(LOCAL)';

-- 5. Verificacion de Jobs
-- La verificaicon de los jobs se ha hecho manualmente, para conocer
-- cómo realizarla, revisar el documento de la entrega.


-- 6. Verificacion de almacenamiento de resultados

-- 1. Conteo general de registros en cada tabla auxiliar
SELECT 'Historial_Inventario_Bajo'      AS Tabla, COUNT(*) AS Total_Registros 
FROM Farmalink.Historial_Inventario_Bajo
UNION ALL
SELECT 'Historial_Medicamentos_Vencer', COUNT(*) FROM Farmalink.Historial_Medicamentos_Vencer
UNION ALL
SELECT 'Historial_Pedidos_Pendientes',  COUNT(*) FROM Farmalink.Historial_Pedidos_Pendientes
UNION ALL
SELECT 'Resumen_Pedidos_Entregados',    COUNT(*) FROM Farmalink.Resumen_Pedidos_Entregados;

-- 2. Verificación de la última ejecución (última hora)
SELECT 
    'Inventario Bajo' AS Job,
    COUNT(*) AS Registros_Ultima_Hora
FROM Farmalink.Historial_Inventario_Bajo
WHERE FechaDeteccion >= DATEADD(HOUR, -1, GETDATE())
UNION ALL
SELECT 'Pedidos Pendientes', COUNT(*) 
FROM Farmalink.Historial_Pedidos_Pendientes
WHERE FechaControl >= DATEADD(HOUR, -1, GETDATE());


-- 3. Detalle de los últimos registros generados (Inventario Bajo)
SELECT TOP 5 *
FROM Farmalink.Historial_Inventario_Bajo
ORDER BY FechaDeteccion DESC;

-- 4. Detalle de los últimos pedidos pendientes registrados
SELECT TOP 5 *
FROM Farmalink.Historial_Pedidos_Pendientes
ORDER BY FechaControl DESC;

-- 5. Último resumen de pedidos entregados
SELECT TOP 1 *
FROM Farmalink.Resumen_Pedidos_Entregados
ORDER BY FechaResumen DESC;
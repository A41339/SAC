-- =====================================================================================
-- SCRIPT: 36_FGA_Procesar_Historico_Alertas_Tempranas_Credito.sql
-- DESCRIPCIÓN:
-- Procedimiento almacenado batch para procesar, calcular y poblar el histórico
-- completo de los 26 indicadores de Alerta Temprana de Riesgo de Crédito
-- (Salida_Alertas_Tempranas_Credito) desde 2017 hasta la última fecha disponible.
--
-- CARACTERÍSTICAS:
-- 1. @SoloFaltantes = 1: Carga inteligente. Solo procesa los meses/períodos que NO 
--    tengan datos calculados, omitiendo los que ya existen para optimizar tiempo.
-- 2. @SoloFaltantes = 0: Fuerza el recálculo y actualización de todo el histórico.
-- 3. @IdEntidad = NULL: Procesa automáticamente todas las entidades activas con datos.
-- 4. @FechaHasta = NULL: Detecta dinámicamente la última fecha cargada en el sistema.
-- 5. Control de errores individual por período (TRY...CATCH) para garantizar que un mes
--    con datos faltantes no interrumpa la ejecución del resto.
-- 6. Resumen de ejecución con métricas de tiempo y conteos de períodos procesados.
-- =====================================================================================

USE [FGA];
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

PRINT '=====================================================================================';
PRINT 'Creando Stored Procedure [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito]...';
PRINT '=====================================================================================';
GO

IF OBJECT_ID('[dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito]', 'P') IS NOT NULL
    DROP PROCEDURE [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito];
GO

CREATE PROCEDURE [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito]
    @IdEntidad NVARCHAR(50) = NULL,                -- NULL para todas las entidades activas, o código específico (ej: '2')
    @FechaDesde DATE = '2017-01-01',               -- Período inicial a procesar (por defecto enero 2017)
    @FechaHasta DATE = NULL,                       -- Período final (NULL = última fecha registrada en Cartera o Balances)
    @SoloFaltantes BIT = 1,                        -- 1 = Solo carga si NO hay datos para ese mes; 0 = Fuerza recálculo
    @Segmento NVARCHAR(50) = 'Todos',              -- Segmento ('Todos' por defecto)
    @ProcesarSegmentosSUGEF BIT = 0                -- 1 = Además de 'Todos', genera segmentos 0 a 7 si existen
AS
BEGIN
    SET NOCOUNT ON;
    SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

    DECLARE @FechaInicioProc DATETIME = GETDATE();

    -- 1. Normalizar fechas a primer día del mes
    SET @FechaDesde = DATEFROMPARTS(YEAR(@FechaDesde), MONTH(@FechaDesde), 1);

    IF @FechaHasta IS NULL
    BEGIN
        SELECT @FechaHasta = MAX(UltimaFecha)
        FROM (
            SELECT MAX(Periodo) AS UltimaFecha FROM [dbo].[Salida_Cartera_Credito] WITH(NOLOCK)
            WHERE (@IdEntidad IS NULL OR IdEntidad = @IdEntidad)
            UNION ALL
            SELECT MAX(PERIODO) AS UltimaFecha FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
            WHERE (@IdEntidad IS NULL OR IDENTIDAD = @IdEntidad)
        ) F;

        IF @FechaHasta IS NULL
            SET @FechaHasta = GETDATE();
    END

    SET @FechaHasta = DATEFROMPARTS(YEAR(@FechaHasta), MONTH(@FechaHasta), 1);

    PRINT 'Iniciando procesamiento de Alertas Tempranas de Crédito:';
    PRINT ' - Entidad: ' + ISNULL(@IdEntidad, 'TODAS LAS ENTIDADES');
    PRINT ' - Rango de fechas: ' + CONVERT(VARCHAR(10), @FechaDesde, 120) + ' a ' + CONVERT(VARCHAR(10), @FechaHasta, 120);
    PRINT ' - Modo de carga: ' + CASE WHEN @SoloFaltantes = 1 THEN 'Solo períodos faltantes (Sin datos previos)' ELSE 'Forzar recálculo completo' END;
    PRINT ' - Segmento: ' + @Segmento;
    PRINT '-------------------------------------------------------------------------------------';

    -- 2. Recopilar períodos disponibles con información financiera o de cartera
    CREATE TABLE #Candidatos (
        Secuencia INT IDENTITY(1,1) PRIMARY KEY,
        IdEntidad NVARCHAR(50) NOT NULL,
        Periodo DATE NOT NULL,
        TieneDatos BIT NOT NULL DEFAULT 0,
        Procesar BIT NOT NULL DEFAULT 1
    );

    INSERT INTO #Candidatos (IdEntidad, Periodo)
    SELECT DISTINCT
        CAST(c.IdEntidad AS NVARCHAR(50)) AS IdEntidad,
        DATEFROMPARTS(YEAR(c.Periodo), MONTH(c.Periodo), 1) AS Periodo
    FROM [dbo].[Salida_Cartera_Credito] c WITH(NOLOCK)
    WHERE c.Periodo >= @FechaDesde
      AND c.Periodo <= @FechaHasta
      AND (@IdEntidad IS NULL OR c.IdEntidad = @IdEntidad)
    UNION
    SELECT DISTINCT
        CAST(b.IDENTIDAD AS NVARCHAR(50)) AS IdEntidad,
        DATEFROMPARTS(YEAR(b.PERIODO), MONTH(b.PERIODO), 1) AS Periodo
    FROM [dbo].[SALIDA_BALANCE_COMPROBACION] b WITH(NOLOCK)
    WHERE b.PERIODO >= @FechaDesde
      AND b.PERIODO <= @FechaHasta
      AND (@IdEntidad IS NULL OR b.IDENTIDAD = @IdEntidad)
    ORDER BY IdEntidad, Periodo;

    -- 3. Identificar cuáles períodos ya tienen datos calculados en Salida_Alertas_Tempranas_Credito
    UPDATE C
    SET TieneDatos = 1
    FROM #Candidatos C
    WHERE EXISTS (
        SELECT 1 
        FROM [dbo].[Salida_Alertas_Tempranas_Credito] S WITH(NOLOCK)
        WHERE S.IdEntidad = C.IdEntidad
          AND S.Periodo = C.Periodo
          AND S.Segmento = @Segmento
    );

    IF @SoloFaltantes = 1
    BEGIN
        UPDATE #Candidatos
        SET Procesar = 0
        WHERE TieneDatos = 1;
    END

    DECLARE @TotalCandidatos INT = (SELECT COUNT(1) FROM #Candidatos);
    DECLARE @TotalOmitidos INT = (SELECT COUNT(1) FROM #Candidatos WHERE Procesar = 0);
    DECLARE @TotalAProcesar INT = (SELECT COUNT(1) FROM #Candidatos WHERE Procesar = 1);

    PRINT 'Total períodos encontrados: ' + CAST(@TotalCandidatos AS VARCHAR(10));
    PRINT 'Total períodos ya calculados (omitidos): ' + CAST(@TotalOmitidos AS VARCHAR(10));
    PRINT 'Total períodos pendientes por procesar: ' + CAST(@TotalAProcesar AS VARCHAR(10));
    PRINT '-------------------------------------------------------------------------------------';

    -- 4. Iteración y ejecución del cálculo
    DECLARE @Sec INT = 1;
    DECLARE @MaxSec INT = (SELECT ISNULL(MAX(Secuencia), 0) FROM #Candidatos);
    DECLARE @CurrEntidad NVARCHAR(50);
    DECLARE @CurrPeriodo DATE;
    DECLARE @CurrProcesar BIT;
    DECLARE @ContadorProcesados INT = 0;
    DECLARE @ContadorErrores INT = 0;

    WHILE @Sec <= @MaxSec
    BEGIN
        SELECT 
            @CurrEntidad = IdEntidad,
            @CurrPeriodo = Periodo,
            @CurrProcesar = Procesar
        FROM #Candidatos
        WHERE Secuencia = @Sec;

        IF @CurrProcesar = 1
        BEGIN
            BEGIN TRY
                -- Ejecutar generación de alertas para el segmento principal
                EXEC [dbo].[FGA_Generar_Alertas_Tempranas_Credito]
                    @IDENTIDAD = @CurrEntidad,
                    @PERIODO_CORTE = @CurrPeriodo,
                    @CARTERA = 'Total',
                    @PRODUCTO = 'Todos',
                    @SEGMENTO = @Segmento;

                -- Si se solicitó procesar también segmentos específicos de SUGEF
                IF @ProcesarSegmentosSUGEF = 1
                BEGIN
                    DECLARE @segIdx INT = 0;
                    WHILE @segIdx <= 7
                    BEGIN
                        DECLARE @segStr NVARCHAR(10) = CAST(@segIdx AS NVARCHAR(10));
                        EXEC [dbo].[FGA_Generar_Alertas_Tempranas_Credito]
                            @IDENTIDAD = @CurrEntidad,
                            @PERIODO_CORTE = @CurrPeriodo,
                            @CARTERA = 'Total',
                            @PRODUCTO = 'Todos',
                            @SEGMENTO = @segStr;

                        SET @segIdx = @segIdx + 1;
                    END
                END

                SET @ContadorProcesados = @ContadorProcesados + 1;

                -- Loguear progreso cada 10 períodos o al final
                IF @ContadorProcesados % 10 = 0 OR @ContadorProcesados = @TotalAProcesar
                BEGIN
                    PRINT ' -> [' + CAST(@ContadorProcesados AS VARCHAR(10)) + '/' + CAST(@TotalAProcesar AS VARCHAR(10)) + '] Procesado Entidad: ' + @CurrEntidad + ' - Período: ' + CONVERT(VARCHAR(10), @CurrPeriodo, 120);
                END
            END TRY
            BEGIN CATCH
                SET @ContadorErrores = @ContadorErrores + 1;
                PRINT ' [!] ERROR en Entidad: ' + @CurrEntidad + ' - Período: ' + CONVERT(VARCHAR(10), @CurrPeriodo, 120) + ': ' + ERROR_MESSAGE();
            END CATCH
        END

        SET @Sec = @Sec + 1;
    END

    -- 5. Resumen final de la operación
    DECLARE @SegundosTotales INT = DATEDIFF(SECOND, @FechaInicioProc, GETDATE());

    PRINT '=====================================================================================';
    PRINT 'Procesamiento histórico completado exitosamente:';
    PRINT ' - Períodos procesados: ' + CAST(@ContadorProcesados AS VARCHAR(10));
    PRINT ' - Períodos omitidos (ya existentes): ' + CAST(@TotalOmitidos AS VARCHAR(10));
    PRINT ' - Errores encontrados: ' + CAST(@ContadorErrores AS VARCHAR(10));
    PRINT ' - Duración: ' + CAST(@SegundosTotales AS VARCHAR(10)) + ' segundos.';
    PRINT '=====================================================================================';

    SELECT 
        ISNULL(@IdEntidad, 'TODAS') AS EntidadFiltro,
        @FechaDesde AS FechaDesde,
        @FechaHasta AS FechaHasta,
        @SoloFaltantes AS ModoSoloFaltantes,
        @Segmento AS Segmento,
        @TotalCandidatos AS TotalPeriodosCandidatos,
        @TotalOmitidos AS TotalPeriodosOmitidos,
        @ContadorProcesados AS TotalPeriodosProcesados,
        @ContadorErrores AS TotalErrores,
        @SegundosTotales AS DuracionSegundos,
        GETDATE() AS FechaFinalizacion;

    DROP TABLE #Candidatos;
END
GO

PRINT 'SP [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito] creado exitosamente.';
GO

-- Permisos
GRANT EXECUTE ON [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito] TO [FGA];
GRANT EXECUTE ON [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito] TO [public];
GO

PRINT 'Permisos concedidos a [FGA] y [public].';
GO

-- =====================================================================================
-- EJEMPLOS DE EJECUCIÓN:
-- =====================================================================================
-- 1. Cargar períodos faltantes para COOPENAE (Entidad 2) desde 2017 a la última fecha:
--    EXEC [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito] 
--        @IdEntidad = '2', 
--        @FechaDesde = '2017-01-01', 
--        @SoloFaltantes = 1;
--
-- 2. Cargar períodos faltantes para TODAS las entidades desde 2017 a la última fecha:
--    EXEC [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito] 
--        @FechaDesde = '2017-01-01', 
--        @SoloFaltantes = 1;
--
-- 3. Forzar el recálculo completo (sobrescribir) de una entidad o de todas:
--    EXEC [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito] 
--        @IdEntidad = '2', 
--        @FechaDesde = '2017-01-01', 
--        @SoloFaltantes = 0;
-- =====================================================================================

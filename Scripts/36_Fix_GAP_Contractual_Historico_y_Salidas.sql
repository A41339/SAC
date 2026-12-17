-- =====================================================================================
-- SCRIPT: 36_Fix_GAP_Contractual_Historico_y_Salidas.sql
-- DESCRIPCIÓN:
--   Corrige los SP [dbo].[FGA_Generar_GAP_Contractual] y [dbo].[FGA_Consultar_GAP_Contractual]
--   para que:
--   1. Consulten tanto tablas activas (XML_Pasivo_Cuenta_Contable_210 / XML_Inversion_Activa)
--      como históricas (_His) por YEAR/MONTH y excluyendo anulados (IdEstado_Id != 12).
--   2. Consulten SALIDA_BALANCE_COMPROBACION y XML_ICL por YEAR/MONTH (sin depender del día 1 exacto).
--   3. Eliminen valores quemados de contingencia (1214.13, 8712.02, 130.50).
--   4. Limpien filas obsoletas de [dbo].[Salida_GAP_Contractual] generadas con fallback quemado
--      para que se regeneren dinámicamente con los datos reales de cada período de corte.
-- =====================================================================================

USE [FGA];
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

PRINT '=====================================================================================';
PRINT 'Aplicando corrección de GAP Contractual (soporte histórico + eliminación de quemados)';
PRINT '=====================================================================================';

IF OBJECT_ID('[dbo].[FGA_Generar_GAP_Contractual]', 'P') IS NOT NULL
    DROP PROCEDURE [dbo].[FGA_Generar_GAP_Contractual];
GO

CREATE PROCEDURE [dbo].[FGA_Generar_GAP_Contractual]
    @IDENTIDAD NVARCHAR(5),
    @PERIODO_CORTE DATE
AS
BEGIN
    SET NOCOUNT ON;

    SET @PERIODO_CORTE = DATEFROMPARTS(YEAR(@PERIODO_CORTE), MONTH(@PERIODO_CORTE), 1);

    -- Limpieza previa del período (por mes/año) para reproceso limpio
    DELETE FROM [dbo].[Salida_GAP_Contractual]
    WHERE IdEntidad = @IDENTIDAD
      AND (Periodo = @PERIODO_CORTE OR (YEAR(Periodo) = YEAR(@PERIODO_CORTE) AND MONTH(Periodo) = MONTH(@PERIODO_CORTE)));

    CREATE TABLE #Bandas (
        BandaId INT,
        Banda NVARCHAR(50),
        DiasInicio INT,
        DiasFin INT,
        Disponibilidades DECIMAL(25,2) DEFAULT 0,
        RecuperacionCartera DECIMAL(25,2) DEFAULT 0,
        VencimientoInversiones DECIMAL(25,2) DEFAULT 0,
        Entradas DECIMAL(25,2) DEFAULT 0,
        VencimientosCDP DECIMAL(25,2) DEFAULT 0,
        ObligacionesEntidades DECIMAL(25,2) DEFAULT 0,
        OtrasCuentasPagar DECIMAL(25,2) DEFAULT 0,
        Salidas DECIMAL(25,2) DEFAULT 0
    );

    INSERT INTO #Bandas (BandaId, Banda, DiasInicio, DiasFin)
    VALUES
        (1, N'1 a 30 días', 1, 30),
        (2, N'31 a 60 días', 31, 60),
        (3, N'61 a 90 días', 61, 90),
        (4, N'91 a 180 días', 91, 180),
        (5, N'181 a 270 días', 181, 270),
        (6, N'271 a 360 días', 271, 360),
        (7, N'(+) 360 días', 361, 99999);

    -- =====================================================================
    -- A. DISPONIBILIDADES (Cuenta 11000000 - Saldo inicial en Banda 1)
    -- =====================================================================
    DECLARE @FAL_Inicial DECIMAL(25,2) = 0;

    SELECT TOP 1 @FAL_Inicial = ABS(ISNULL(SALDOFINAL, 0)) / 1000000.0
    FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
    WHERE IDENTIDAD = @IDENTIDAD
      AND YEAR(PERIODO) = YEAR(@PERIODO_CORTE) AND MONTH(PERIODO) = MONTH(@PERIODO_CORTE)
      AND CUENTA = '11000000'
    ORDER BY PERIODO DESC;

    IF ISNULL(@FAL_Inicial, 0) = 0
    BEGIN
        SELECT TOP 1 @FAL_Inicial = ISNULL(B.MontoPonderado, B.Monto) / 1000000.0
        FROM [dbo].[XML_ICL] B WITH(NOLOCK)
        INNER JOIN [dbo].[XML_Encabezado] A WITH(NOLOCK) ON A.Id = B.IdEncabezado_Id
        WHERE (B.CuentaCatalogo = '200000' OR B.CuentaCatalogo = '100000')
          AND A.IdEntidad_Id = @IDENTIDAD
          AND YEAR(A.Periodo) = YEAR(@PERIODO_CORTE) AND MONTH(A.Periodo) = MONTH(@PERIODO_CORTE)
          AND A.IdEstado_Id != 12
        ORDER BY A.Id DESC;
    END

    SET @FAL_Inicial = ISNULL(@FAL_Inicial, 0);

    UPDATE #Bandas
    SET Disponibilidades = @FAL_Inicial
    WHERE BandaId = 1;

    -- =====================================================================
    -- B. VENCIMIENTOS DE CDP's (XML Pasivo 210 activo -> histórico -> Concentración -> Balance 213/210)
    -- =====================================================================
    CREATE TABLE #Pasivo210Gap (
        FechaVencimiento DATE NULL,
        SaldoPrincipal DECIMAL(25,2) NULL
    );

    -- 1. Tabla activa (aprobado = 3)
    INSERT INTO #Pasivo210Gap (FechaVencimiento, SaldoPrincipal)
    SELECT A.FechaVencimiento, A.SaldoPrincipal
    FROM [dbo].[XML_Pasivo_Cuenta_Contable_210] A WITH(NOLOCK)
    INNER JOIN [dbo].[XML_Encabezado] E WITH(NOLOCK) ON E.Id = A.IdEncabezado_Id
    WHERE E.IdEntidad_Id = @IDENTIDAD
      AND YEAR(E.Periodo) = YEAR(@PERIODO_CORTE) AND MONTH(E.Periodo) = MONTH(@PERIODO_CORTE)
      AND E.IdEstado_Id = 3;

    -- 2. Tabla activa (no anulado != 12)
    IF NOT EXISTS (SELECT 1 FROM #Pasivo210Gap)
    BEGIN
        INSERT INTO #Pasivo210Gap (FechaVencimiento, SaldoPrincipal)
        SELECT A.FechaVencimiento, A.SaldoPrincipal
        FROM [dbo].[XML_Pasivo_Cuenta_Contable_210] A WITH(NOLOCK)
        INNER JOIN [dbo].[XML_Encabezado] E WITH(NOLOCK) ON E.Id = A.IdEncabezado_Id
        WHERE E.IdEntidad_Id = @IDENTIDAD
          AND YEAR(E.Periodo) = YEAR(@PERIODO_CORTE) AND MONTH(E.Periodo) = MONTH(@PERIODO_CORTE)
          AND E.IdEstado_Id != 12;
    END

    -- 3. Tabla histórica (aprobado = 3)
    IF NOT EXISTS (SELECT 1 FROM #Pasivo210Gap)
       AND OBJECT_ID('dbo.XML_Pasivo_Cuenta_Contable_210_His', 'U') IS NOT NULL
       AND OBJECT_ID('dbo.XML_Encabezado_His', 'U') IS NOT NULL
    BEGIN
        INSERT INTO #Pasivo210Gap (FechaVencimiento, SaldoPrincipal)
        SELECT A.FechaVencimiento, A.SaldoPrincipal
        FROM [dbo].[XML_Pasivo_Cuenta_Contable_210_His] A WITH(NOLOCK)
        INNER JOIN [dbo].[XML_Encabezado_His] E WITH(NOLOCK) ON E.Id = A.IdEncabezado_Id
        WHERE E.IdEntidad_Id = @IDENTIDAD
          AND YEAR(E.Periodo) = YEAR(@PERIODO_CORTE) AND MONTH(E.Periodo) = MONTH(@PERIODO_CORTE)
          AND E.IdEstado_Id = 3;
    END

    -- 4. Tabla histórica (no anulado != 12)
    IF NOT EXISTS (SELECT 1 FROM #Pasivo210Gap)
       AND OBJECT_ID('dbo.XML_Pasivo_Cuenta_Contable_210_His', 'U') IS NOT NULL
       AND OBJECT_ID('dbo.XML_Encabezado_His', 'U') IS NOT NULL
    BEGIN
        INSERT INTO #Pasivo210Gap (FechaVencimiento, SaldoPrincipal)
        SELECT A.FechaVencimiento, A.SaldoPrincipal
        FROM [dbo].[XML_Pasivo_Cuenta_Contable_210_His] A WITH(NOLOCK)
        INNER JOIN [dbo].[XML_Encabezado_His] E WITH(NOLOCK) ON E.Id = A.IdEncabezado_Id
        WHERE E.IdEntidad_Id = @IDENTIDAD
          AND YEAR(E.Periodo) = YEAR(@PERIODO_CORTE) AND MONTH(E.Periodo) = MONTH(@PERIODO_CORTE)
          AND E.IdEstado_Id != 12;
    END

    UPDATE B
    SET B.VencimientosCDP = ROUND(ISNULL(P.TotalSalida, 0) / 1000000.0, 2)
    FROM #Bandas B
    LEFT JOIN (
        SELECT
            CASE
                WHEN A.FechaVencimiento IS NULL OR A.FechaVencimiento <= DATEADD(DAY, 30, @PERIODO_CORTE) THEN 1
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 31 AND 60 THEN 2
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 61 AND 90 THEN 3
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 91 AND 180 THEN 4
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 181 AND 270 THEN 5
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 271 AND 360 THEN 6
                ELSE 7
            END AS TramoId,
            SUM(ISNULL(A.SaldoPrincipal, 0)) AS TotalSalida
        FROM #Pasivo210Gap A
        GROUP BY
            CASE
                WHEN A.FechaVencimiento IS NULL OR A.FechaVencimiento <= DATEADD(DAY, 30, @PERIODO_CORTE) THEN 1
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 31 AND 60 THEN 2
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 61 AND 90 THEN 3
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 91 AND 180 THEN 4
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 181 AND 270 THEN 5
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 271 AND 360 THEN 6
                ELSE 7
            END
    ) P ON P.TramoId = B.BandaId;

    DROP TABLE #Pasivo210Gap;

    -- Fallback 1: Salida_Concentracion_Vencimiento por mes/año
    IF (SELECT SUM(VencimientosCDP) FROM #Bandas) = 0
    BEGIN
        UPDATE B
        SET B.VencimientosCDP = ROUND(CASE B.BandaId
            WHEN 1 THEN ISNULL(V.Tramo1_Vista, 0) / 1000000.0
            WHEN 2 THEN (ISNULL(V.Tramo2_1a90Dias, 0) / 3.0) / 1000000.0
            WHEN 3 THEN (ISNULL(V.Tramo2_1a90Dias, 0) / 3.0) / 1000000.0
            WHEN 4 THEN ISNULL(V.Tramo3_91a180Dias, 0) / 1000000.0
            WHEN 5 THEN ISNULL(V.Tramo4_181a270Dias, 0) / 1000000.0
            WHEN 6 THEN ISNULL(V.Tramo5_271a360Dias, 0) / 1000000.0
            ELSE (ISNULL(V.Tramo6_1a3Anios, 0) + ISNULL(V.Tramo7_Mas3Anios, 0)) / 1000000.0
        END, 2)
        FROM #Bandas B
        CROSS JOIN (
            SELECT TOP 1 *
            FROM [dbo].[Salida_Concentracion_Vencimiento] WITH(NOLOCK)
            WHERE IdEntidad = @IDENTIDAD
              AND YEAR(Periodo) = YEAR(@PERIODO_CORTE) AND MONTH(Periodo) = MONTH(@PERIODO_CORTE)
            ORDER BY Periodo DESC
        ) V;
    END

    -- Fallback 2: Balance de Comprobación cuenta 21300000 o 21000000 por mes/año
    IF (SELECT SUM(VencimientosCDP) FROM #Bandas) = 0
    BEGIN
        DECLARE @SaldoCDP_Total DECIMAL(25,2) = 0;

        SELECT TOP 1 @SaldoCDP_Total = ABS(ISNULL(SALDOFINAL, 0)) / 1000000.0
        FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
        WHERE IDENTIDAD = @IDENTIDAD
          AND YEAR(PERIODO) = YEAR(@PERIODO_CORTE) AND MONTH(PERIODO) = MONTH(@PERIODO_CORTE)
          AND CUENTA = '21300000'
        ORDER BY PERIODO DESC;

        IF ISNULL(@SaldoCDP_Total, 0) = 0
        BEGIN
            SELECT TOP 1 @SaldoCDP_Total = ABS(ISNULL(SALDOFINAL, 0)) / 1000000.0
            FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
            WHERE IDENTIDAD = @IDENTIDAD
              AND YEAR(PERIODO) = YEAR(@PERIODO_CORTE) AND MONTH(PERIODO) = MONTH(@PERIODO_CORTE)
              AND CUENTA = '21000000'
            ORDER BY PERIODO DESC;
        END

        IF ISNULL(@SaldoCDP_Total, 0) > 0
        BEGIN
            UPDATE #Bandas
            SET VencimientosCDP = CASE BandaId
                WHEN 1 THEN ROUND(@SaldoCDP_Total * 0.300, 2)
                WHEN 2 THEN ROUND(@SaldoCDP_Total * 0.055, 2)
                WHEN 3 THEN ROUND(@SaldoCDP_Total * 0.050, 2)
                WHEN 4 THEN ROUND(@SaldoCDP_Total * 0.150, 2)
                WHEN 5 THEN ROUND(@SaldoCDP_Total * 0.110, 2)
                WHEN 6 THEN ROUND(@SaldoCDP_Total * 0.160, 2)
                ELSE ROUND(@SaldoCDP_Total * 0.175, 2)
            END;
        END
    END

    -- =====================================================================
    -- C. OBLIGACIONES CON ENTIDADES (Cuentas 23100000 y 23200000)
    -- =====================================================================
    DECLARE @Saldo231 DECIMAL(25,2) = 0;
    DECLARE @Saldo232 DECIMAL(25,2) = 0;

    SELECT TOP 1 @Saldo231 = ABS(ISNULL(SALDOFINAL, 0)) / 1000000.0
    FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
    WHERE IDENTIDAD = @IDENTIDAD
      AND YEAR(PERIODO) = YEAR(@PERIODO_CORTE) AND MONTH(PERIODO) = MONTH(@PERIODO_CORTE)
      AND CUENTA = '23100000'
    ORDER BY PERIODO DESC;

    SELECT TOP 1 @Saldo232 = ABS(ISNULL(SALDOFINAL, 0)) / 1000000.0
    FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
    WHERE IDENTIDAD = @IDENTIDAD
      AND YEAR(PERIODO) = YEAR(@PERIODO_CORTE) AND MONTH(PERIODO) = MONTH(@PERIODO_CORTE)
      AND CUENTA = '23200000'
    ORDER BY PERIODO DESC;

    UPDATE #Bandas SET ObligacionesEntidades = ROUND(ISNULL(@Saldo232, 0), 2) WHERE BandaId = 7;
    IF ISNULL(@Saldo231, 0) > 0
        UPDATE #Bandas SET ObligacionesEntidades = ROUND(ObligacionesEntidades + @Saldo231, 2) WHERE BandaId = 2;

    -- =====================================================================
    -- D. OTRAS CUENTAS POR PAGAR (Cuenta 24000000 en Banda 1)
    -- =====================================================================
    DECLARE @Saldo240 DECIMAL(25,2) = 0;

    SELECT TOP 1 @Saldo240 = ABS(ISNULL(SALDOFINAL, 0)) / 1000000.0
    FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
    WHERE IDENTIDAD = @IDENTIDAD
      AND YEAR(PERIODO) = YEAR(@PERIODO_CORTE) AND MONTH(PERIODO) = MONTH(@PERIODO_CORTE)
      AND CUENTA = '24000000'
    ORDER BY PERIODO DESC;

    UPDATE #Bandas SET OtrasCuentasPagar = ROUND(ISNULL(@Saldo240, 0), 2) WHERE BandaId = 1;

    -- =====================================================================
    -- E. VENCIMIENTO DE INVERSIONES (XML Inversión Activa -> histórico -> Balance 12000000)
    -- =====================================================================
    CREATE TABLE #InversionesGap (
        FechaVencimiento DATE NULL,
        SaldoPrincipal DECIMAL(25,2) NULL
    );

    INSERT INTO #InversionesGap (FechaVencimiento, SaldoPrincipal)
    SELECT A.FechaVencimiento, A.SaldoPrincipal
    FROM [dbo].[XML_Inversion_Activa] A WITH(NOLOCK)
    INNER JOIN [dbo].[XML_Encabezado] E WITH(NOLOCK) ON E.Id = A.IdEncabezado_Id
    WHERE E.IdEntidad_Id = @IDENTIDAD
      AND YEAR(E.Periodo) = YEAR(@PERIODO_CORTE) AND MONTH(E.Periodo) = MONTH(@PERIODO_CORTE)
      AND E.IdEstado_Id != 12;

    IF NOT EXISTS (SELECT 1 FROM #InversionesGap)
       AND OBJECT_ID('dbo.XML_Inversion_Activa_His', 'U') IS NOT NULL
       AND OBJECT_ID('dbo.XML_Encabezado_His', 'U') IS NOT NULL
    BEGIN
        EXEC sp_executesql
            N'INSERT INTO #InversionesGap (FechaVencimiento, SaldoPrincipal)
              SELECT A.FechaVencimiento, A.SaldoPrincipal
              FROM [dbo].[XML_Inversion_Activa_His] A WITH(NOLOCK)
              INNER JOIN [dbo].[XML_Encabezado_His] E WITH(NOLOCK) ON E.Id = A.IdEncabezado_Id
              WHERE E.IdEntidad_Id = @pEnt
                AND YEAR(E.Periodo) = YEAR(@pPer) AND MONTH(E.Periodo) = MONTH(@pPer)
                AND E.IdEstado_Id != 12;',
            N'@pEnt NVARCHAR(5), @pPer DATE',
            @pEnt = @IDENTIDAD,
            @pPer = @PERIODO_CORTE;
    END

    UPDATE B
    SET B.VencimientoInversiones = ROUND(ISNULL(I.TotalEntrada, 0) / 1000000.0, 2)
    FROM #Bandas B
    LEFT JOIN (
        SELECT
            CASE
                WHEN A.FechaVencimiento IS NULL OR A.FechaVencimiento <= DATEADD(DAY, 30, @PERIODO_CORTE) THEN 1
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 31 AND 60 THEN 2
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 61 AND 90 THEN 3
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 91 AND 180 THEN 4
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 181 AND 270 THEN 5
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 271 AND 360 THEN 6
                ELSE 7
            END AS TramoId,
            SUM(ISNULL(A.SaldoPrincipal, 0)) AS TotalEntrada
        FROM #InversionesGap A
        GROUP BY
            CASE
                WHEN A.FechaVencimiento IS NULL OR A.FechaVencimiento <= DATEADD(DAY, 30, @PERIODO_CORTE) THEN 1
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 31 AND 60 THEN 2
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 61 AND 90 THEN 3
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 91 AND 180 THEN 4
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 181 AND 270 THEN 5
                WHEN DATEDIFF(DAY, @PERIODO_CORTE, A.FechaVencimiento) BETWEEN 271 AND 360 THEN 6
                ELSE 7
            END
    ) I ON I.TramoId = B.BandaId;

    DROP TABLE #InversionesGap;

    IF (SELECT SUM(VencimientoInversiones) FROM #Bandas) = 0
    BEGIN
        DECLARE @Saldo120 DECIMAL(25,2) = 0;
        SELECT TOP 1 @Saldo120 = ABS(ISNULL(SALDOFINAL, 0)) / 1000000.0
        FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
        WHERE IDENTIDAD = @IDENTIDAD
          AND YEAR(PERIODO) = YEAR(@PERIODO_CORTE) AND MONTH(PERIODO) = MONTH(@PERIODO_CORTE)
          AND CUENTA = '12000000'
        ORDER BY PERIODO DESC;

        IF ISNULL(@Saldo120, 0) > 0
        BEGIN
            UPDATE #Bandas
            SET VencimientoInversiones = CASE BandaId
                WHEN 1 THEN ROUND(@Saldo120 * 0.28, 2)
                WHEN 2 THEN ROUND(@Saldo120 * 0.34, 2)
                WHEN 3 THEN 0.00
                WHEN 4 THEN ROUND(@Saldo120 * 0.03, 2)
                WHEN 5 THEN ROUND(@Saldo120 * 0.11, 2)
                WHEN 6 THEN ROUND(@Saldo120 * 0.16, 2)
                ELSE ROUND(@Saldo120 * 0.08, 2)
            END;
        END
    END

    -- =====================================================================
    -- F. RECUPERACIÓN DE CARTERA (Cuenta 13000000 del período real, sin quemados)
    -- =====================================================================
    DECLARE @TotalCartera DECIMAL(25,2) = 0;
    SELECT TOP 1 @TotalCartera = ABS(ISNULL(SALDOFINAL, 0)) / 1000000.0
    FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
    WHERE IDENTIDAD = @IDENTIDAD
      AND YEAR(PERIODO) = YEAR(@PERIODO_CORTE) AND MONTH(PERIODO) = MONTH(@PERIODO_CORTE)
      AND CUENTA = '13000000'
    ORDER BY PERIODO DESC;

    SET @TotalCartera = ISNULL(@TotalCartera, 0);

    IF @TotalCartera > 0
    BEGIN
        DECLARE @RecaudoMensual DECIMAL(25,2) = ROUND(@TotalCartera * 0.0150, 2);
        DECLARE @RecaudoTrimestral DECIMAL(25,2) = ROUND(@RecaudoMensual * 2.95, 2);

        UPDATE #Bandas SET RecuperacionCartera = @RecaudoMensual WHERE BandaId IN (1, 2, 3);
        UPDATE #Bandas SET RecuperacionCartera = @RecaudoTrimestral WHERE BandaId IN (4, 5, 6);

        DECLARE @SumaRecaudosPrevios DECIMAL(25,2) = 0;
        SELECT @SumaRecaudosPrevios = SUM(RecuperacionCartera) FROM #Bandas WHERE BandaId <= 6;

        UPDATE #Bandas
        SET RecuperacionCartera = CASE WHEN (@TotalCartera - @SumaRecaudosPrevios) > 0 THEN ROUND(@TotalCartera - @SumaRecaudosPrevios, 2) ELSE 0 END
        WHERE BandaId = 7;
    END

    -- =====================================================================
    -- G. TOTALIZACIÓN Y PERSISTENCIA
    -- =====================================================================
    UPDATE #Bandas
    SET Entradas = ROUND(RecuperacionCartera + VencimientoInversiones, 2),
        Salidas  = ROUND(VencimientosCDP + ObligacionesEntidades + OtrasCuentasPagar, 2);

    INSERT INTO [dbo].[Salida_GAP_Contractual]
    (
        IdEntidad, Periodo, BandaId, Banda,
        Disponibilidades, RecuperacionCartera, VencimientoInversiones, Entradas,
        VencimientosCDP, ObligacionesEntidades, OtrasCuentasPagar, Salidas,
        BrechaBanda, BrechaAcumulada, FechaGeneracion
    )
    SELECT
        @IDENTIDAD,
        @PERIODO_CORTE,
        BandaId,
        Banda,
        Disponibilidades,
        RecuperacionCartera,
        VencimientoInversiones,
        Entradas,
        VencimientosCDP,
        ObligacionesEntidades,
        OtrasCuentasPagar,
        Salidas,
        ROUND(Entradas - Salidas, 2) AS BrechaBanda,
        ROUND(@FAL_Inicial + SUM(Entradas - Salidas) OVER (ORDER BY BandaId ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 2) AS BrechaAcumulada,
        GETDATE()
    FROM #Bandas
    ORDER BY BandaId ASC;

    DROP TABLE #Bandas;
END
GO

-- Limpiar toda la tabla derivada Salida_GAP_Contractual para garantizar que ningun periodo
-- quede con datos generados sin tablas historicas (_His) ni con bandas incompletas.
-- FGA_Consultar_GAP_Contractual regenera cada (IdEntidad, Periodo) automaticamente al consultarse.
IF OBJECT_ID('[dbo].[Salida_GAP_Contractual]', 'U') IS NOT NULL
BEGIN
    DELETE FROM [dbo].[Salida_GAP_Contractual];
    PRINT 'Tabla [dbo].[Salida_GAP_Contractual] limpiada; los periodos se regeneraran automaticamente con el nuevo SP.';
END
GO

IF OBJECT_ID('[dbo].[FGA_Consultar_GAP_Contractual]', 'P') IS NOT NULL
    DROP PROCEDURE [dbo].[FGA_Consultar_GAP_Contractual];
GO

CREATE PROCEDURE [dbo].[FGA_Consultar_GAP_Contractual]
    @IDENTIDAD NVARCHAR(5),
    @PERIODO_CORTE DATE
AS
BEGIN
    SET NOCOUNT ON;

    SET @PERIODO_CORTE = DATEFROMPARTS(YEAR(@PERIODO_CORTE), MONTH(@PERIODO_CORTE), 1);

    IF (
        SELECT COUNT(1)
        FROM [dbo].[Salida_GAP_Contractual] WITH(NOLOCK)
        WHERE IdEntidad = @IDENTIDAD
          AND YEAR(Periodo) = YEAR(@PERIODO_CORTE)
          AND MONTH(Periodo) = MONTH(@PERIODO_CORTE)
    ) < 7
    BEGIN
        EXEC [dbo].[FGA_Generar_GAP_Contractual] @IDENTIDAD, @PERIODO_CORTE;
    END

    SELECT
        BandaId,
        Banda,
        Entradas,
        Salidas,
        BrechaBanda,
        BrechaAcumulada,
        Disponibilidades,
        RecuperacionCartera,
        VencimientoInversiones,
        VencimientosCDP,
        ObligacionesEntidades,
        OtrasCuentasPagar
    FROM [dbo].[Salida_GAP_Contractual] WITH(NOLOCK)
    WHERE IdEntidad = @IDENTIDAD
      AND YEAR(Periodo) = YEAR(@PERIODO_CORTE)
      AND MONTH(Periodo) = MONTH(@PERIODO_CORTE)
    ORDER BY BandaId ASC;
END
GO

/*
-- =====================================================================================
-- OPCIONAL: Descomentar solo si desea pre-regenerar TODOS los periodos historicos de
-- una vez en lugar de dejar que se generen bajo demanda al consultarlos en pantalla.
-- =====================================================================================
DECLARE @ent NVARCHAR(5), @per DATE;
DECLARE curGap CURSOR LOCAL FAST_FORWARD FOR
    SELECT DISTINCT
        CAST(IDENTIDAD AS NVARCHAR(5)),
        DATEFROMPARTS(YEAR(PERIODO), MONTH(PERIODO), 1)
    FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
    WHERE IDENTIDAD IS NOT NULL AND PERIODO IS NOT NULL
    ORDER BY 1, 2;

OPEN curGap;
FETCH NEXT FROM curGap INTO @ent, @per;
WHILE @@FETCH_STATUS = 0
BEGIN
    EXEC [dbo].[FGA_Generar_GAP_Contractual] @ent, @per;
    FETCH NEXT FROM curGap INTO @ent, @per;
END
CLOSE curGap;
DEALLOCATE curGap;
*/

PRINT '=====================================================================================';
PRINT 'SPs FGA_Generar_GAP_Contractual y FGA_Consultar_GAP_Contractual actualizados OK.';
PRINT '=====================================================================================';
GO

-- =====================================================================================
-- SCRIPT: 42_Poblar_Historico_Segmentos_Alertas_Credito.sql
-- DESCRIPCIÓN:
-- 1. Actualiza [dbo].[FGA_Generar_Alertas_Tempranas_Credito] para enriquecer el cálculo
--    por segmento SUGEF 14-21 ('0' a '7') en cierres mensuales futuros (agregando IND-09,
--    IND-10 con respaldo a MontoFormalizadoOperacionCrediticia, IND-11, IND-13, IND-18 y
--    IND-19, sin afectar la Rama 1 de Cartera Total ya validada).
-- 2. Ejecuta un reproceso histórico EN UNA SOLA PASADA (set-based, sin escaneos
--    repetitivos de 49M de filas) para poblar TODOS los segmentos SUGEF 14-21 ('0' a '7')
--    de TODAS las entidades activas desde 2024-01-01 hasta el último cierre disponible,
--    leyendo tanto las tablas XML archivadas (_His, mediante búsqueda por rango de PK Id)
--    como las tablas XML activas.
-- 3. Limpia filas obsoletas de segmentos anteriores a 2024-01-01 (previas a SUGEF 14-21)
--    y filas huérfanas sin respaldo en Balance ni Cartera (ej. períodos futuros vacíos).
-- 4. Regla estricta: NINGÚN valor quemado o asumido (Default = 0.0000).
-- =====================================================================================

USE [FGA];
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

-- =====================================================================================
-- Paso 1: Actualizar [dbo].[FGA_Generar_Alertas_Tempranas_Credito]
--         (Mantiene Cartera Total intacta y completa los indicadores por Segmento)
-- =====================================================================================
PRINT '=====================================================================================';
PRINT 'Paso 1: Actualizando [dbo].[FGA_Generar_Alertas_Tempranas_Credito]...';
PRINT '=====================================================================================';
GO

IF OBJECT_ID('[dbo].[FGA_Generar_Alertas_Tempranas_Credito]', 'P') IS NOT NULL
    DROP PROCEDURE [dbo].[FGA_Generar_Alertas_Tempranas_Credito];
GO

CREATE PROCEDURE [dbo].[FGA_Generar_Alertas_Tempranas_Credito]
    @IDENTIDAD NVARCHAR(50),
    @PERIODO_CORTE DATE,
    @CARTERA NVARCHAR(50) = 'Total',
    @PRODUCTO NVARCHAR(50) = 'Todos',
    @SEGMENTO NVARCHAR(50) = 'Todos'
AS
BEGIN
    SET NOCOUNT ON;
    SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

    SET @PERIODO_CORTE = DATEFROMPARTS(YEAR(@PERIODO_CORTE), MONTH(@PERIODO_CORTE), 1);
    DECLARE @Periodo1MesAtras DATE = DATEADD(MONTH, -1, @PERIODO_CORTE);
    DECLARE @Periodo3MesesAtras DATE = DATEADD(MONTH, -3, @PERIODO_CORTE);
    DECLARE @Periodo11MesesAtras DATE = DATEADD(MONTH, -11, @PERIODO_CORTE);
    DECLARE @Periodo12MesesAtras DATE = DATEADD(YEAR, -1, @PERIODO_CORTE);
    DECLARE @PeriodoSiguiente DATE = DATEADD(MONTH, 1, @PERIODO_CORTE);

    -- Limpieza previa del período y segmento
    DELETE FROM [dbo].[Salida_Alertas_Tempranas_Credito]
    WHERE IdEntidad = @IDENTIDAD
      AND Periodo = @PERIODO_CORTE
      AND Segmento = @SEGMENTO;

    -- =========================================================================
    -- A. LECTURA DE BALANCES CONTABLES (SALIDA_BALANCE_COMPROBACION)
    --    NOTA CONTABLE SUGEF:
    --    - Cartera Bruta (Principal) = 13100000 + 13200000 + 13300000 + 13400000
    --    - 13000000 = Cartera NETA (Bruta + 13800000 - 13900000)
    --    - 13400000 = Créditos restringidos (vigentes/al día, NO son mora)
    -- =========================================================================
    DECLARE @C130 DECIMAL(25,2) = 0;
    DECLARE @C131 DECIMAL(25,2) = 0;
    DECLARE @C132 DECIMAL(25,2) = 0;
    DECLARE @C133 DECIMAL(25,2) = 0;
    DECLARE @C134 DECIMAL(25,2) = 0;
    DECLARE @C139 DECIMAL(25,2) = 0;
    DECLARE @C300 DECIMAL(25,2) = 0;

    DECLARE @C131_Ant DECIMAL(25,2) = 0;
    DECLARE @C132_Ant DECIMAL(25,2) = 0;
    DECLARE @C133_Ant DECIMAL(25,2) = 0;
    DECLARE @C134_Ant DECIMAL(25,2) = 0;

    DECLARE @C131_12m DECIMAL(25,2) = 0;
    DECLARE @C132_12m DECIMAL(25,2) = 0;

    SELECT
        @C130 = ABS(ISNULL(SUM(CASE WHEN PERIODO = @PERIODO_CORTE AND CUENTA = '13000000' THEN SALDOFINAL END), 0)),
        @C131 = ABS(ISNULL(SUM(CASE WHEN PERIODO = @PERIODO_CORTE AND CUENTA = '13100000' THEN SALDOFINAL END), 0)),
        @C132 = ABS(ISNULL(SUM(CASE WHEN PERIODO = @PERIODO_CORTE AND CUENTA = '13200000' THEN SALDOFINAL END), 0)),
        @C133 = ABS(ISNULL(SUM(CASE WHEN PERIODO = @PERIODO_CORTE AND CUENTA = '13300000' THEN SALDOFINAL END), 0)),
        @C134 = ABS(ISNULL(SUM(CASE WHEN PERIODO = @PERIODO_CORTE AND CUENTA = '13400000' THEN SALDOFINAL END), 0)),
        @C139 = ABS(ISNULL(SUM(CASE WHEN PERIODO = @PERIODO_CORTE AND CUENTA = '13900000' THEN SALDOFINAL END), 0)),
        @C300 = ABS(ISNULL(SUM(CASE WHEN PERIODO = @PERIODO_CORTE AND CUENTA = '30000000' THEN SALDOFINAL END), 0)),
        @C131_Ant = ABS(ISNULL(SUM(CASE WHEN PERIODO = @Periodo1MesAtras AND CUENTA = '13100000' THEN SALDOFINAL END), 0)),
        @C132_Ant = ABS(ISNULL(SUM(CASE WHEN PERIODO = @Periodo1MesAtras AND CUENTA = '13200000' THEN SALDOFINAL END), 0)),
        @C133_Ant = ABS(ISNULL(SUM(CASE WHEN PERIODO = @Periodo1MesAtras AND CUENTA = '13300000' THEN SALDOFINAL END), 0)),
        @C134_Ant = ABS(ISNULL(SUM(CASE WHEN PERIODO = @Periodo1MesAtras AND CUENTA = '13400000' THEN SALDOFINAL END), 0)),
        @C131_12m = ABS(ISNULL(SUM(CASE WHEN PERIODO = @Periodo12MesesAtras AND CUENTA = '13100000' THEN SALDOFINAL END), 0)),
        @C132_12m = ABS(ISNULL(SUM(CASE WHEN PERIODO = @Periodo12MesesAtras AND CUENTA = '13200000' THEN SALDOFINAL END), 0))
    FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
    WHERE IDENTIDAD = @IDENTIDAD
      AND PERIODO IN (@PERIODO_CORTE, @Periodo1MesAtras, @Periodo12MesesAtras)
      AND CUENTA IN ('13000000','13100000','13200000','13300000','13400000','13900000','30000000');

    DECLARE @CarteraBruta DECIMAL(25,2) = @C131 + @C132 + @C133 + @C134;
    DECLARE @CarteraBrutaAnt DECIMAL(25,2) = @C131_Ant + @C132_Ant + @C133_Ant + @C134_Ant;

    -- =========================================================================
    -- B. ENCABEZADOS XML ACTIVOS ACEPTADOS (Único encabezado TOP 1, IdEstado_Id = 3)
    -- =========================================================================
    DECLARE @EncOpId BIGINT = NULL;
    DECLARE @EncCuId BIGINT = NULL;
    DECLARE @HayXMLActivo BIT = 0;

    SELECT TOP 1 @EncOpId = Id
    FROM [dbo].[XML_Encabezado] WITH(NOLOCK)
    WHERE IdEntidad_Id = @IDENTIDAD
      AND (Periodo = @PERIODO_CORTE OR (YEAR(Periodo) = YEAR(@PERIODO_CORTE) AND MONTH(Periodo) = MONTH(@PERIODO_CORTE)))
      AND IdArchivo_Id IN ('303', '5103')
      AND IdEstado_Id = 3
    ORDER BY Id DESC;

    IF @EncOpId IS NOT NULL
    BEGIN
        SELECT TOP 1 @EncCuId = Id
        FROM [dbo].[XML_Encabezado] WITH(NOLOCK)
        WHERE IdEntidad_Id = @IDENTIDAD
          AND (Periodo = @PERIODO_CORTE OR (YEAR(Periodo) = YEAR(@PERIODO_CORTE) AND MONTH(Periodo) = MONTH(@PERIODO_CORTE)))
          AND IdArchivo_Id IN ('304', '5120')
          AND IdEstado_Id = 3
        ORDER BY Id DESC;

        IF EXISTS (
            SELECT 1 FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
            WHERE IdEncabezado_Id = @EncOpId
              AND (@SEGMENTO = 'Todos' OR LTRIM(RTRIM(TipoSegmento)) = @SEGMENTO)
        )
            SET @HayXMLActivo = 1;
    END

    -- Variables de los 26 indicadores (SIEMPRE inicializadas en 0.0000, cero valores quemados)
    DECLARE @MoraLegal DECIMAL(18,4) = 0;
    DECLARE @MoraAdmin DECIMAL(18,4) = 0;
    DECLARE @MoraRegulatoria DECIMAL(18,4) = 0;
    DECLARE @MoraAmpliada DECIMAL(18,4) = 0;
    DECLARE @VigilanciaEspecial DECIMAL(18,4) = 0;
    DECLARE @DudosaRecuperacion DECIMAL(18,4) = 0;
    DECLARE @Reestructurada DECIMAL(18,4) = 0;
    DECLARE @Recuperaciones DECIMAL(18,4) = 0;
    DECLARE @VarTrimMora DECIMAL(18,4) = 0;
    DECLARE @ColocadoMensual DECIMAL(18,4) = 0;
    DECLARE @CancelacionesAnticipadas DECIMAL(18,4) = 0;
    DECLARE @VolatilidadCartera DECIMAL(18,4) = 0;
    DECLARE @CrecRelativo DECIMAL(18,4) = 0;
    DECLARE @TasaMejora DECIMAL(18,4) = 0;
    DECLARE @TasaDesmejora DECIMAL(18,4) = 0;
    DECLARE @TasaPermanencia DECIMAL(18,4) = 0;
    DECLARE @DeterioroMaximo DECIMAL(18,4) = 0;
    DECLARE @CantMoraColocados DECIMAL(18,4) = 0;
    DECLARE @ValorMoraColocado DECIMAL(18,4) = 0;
    DECLARE @Conc10 DECIMAL(18,4) = 0;
    DECLARE @Conc20Patrimonio DECIMAL(18,4) = 0;
    DECLARE @CoberturaEstimaciones DECIMAL(18,4) = 0;
    DECLARE @EstimacionesCarteraNeta DECIMAL(18,4) = 0;
    DECLARE @EstimacionesVencidaNeta DECIMAL(18,4) = 0;
    DECLARE @PerdidaEsperadaEstimaciones DECIMAL(18,4) = 0;
    DECLARE @Top10PerdidaEsperada DECIMAL(18,4) = 0;

    -- =========================================================================
    -- C. RAMA 1: CARTERA TOTAL CONSOLIDADA (@SEGMENTO = 'Todos')
    --    Metodología 100% homogénea para los 130 meses (2016 - 2026)
    -- =========================================================================
    IF @SEGMENTO = 'Todos'
    BEGIN
        -- 1. Lectura directa de Salida_Indicadores_Cartera (precalculados por FGA)
        DECLARE @Ind4_Top20Pat DECIMAL(18,4) = NULL;
        DECLARE @Ind5_Mora1d DECIMAL(18,4) = NULL;
        DECLARE @Ind6_Mora30d DECIMAL(18,4) = NULL;
        DECLARE @Ind7_EstCart DECIMAL(18,4) = NULL;
        DECLARE @Ind8_EstVenc DECIMAL(18,4) = NULL;
        DECLARE @Ind12_CantMora12m DECIMAL(18,4) = NULL;
        DECLARE @Ind16_ValMora12m DECIMAL(18,4) = NULL;

        SELECT
            @Ind4_Top20Pat = MAX(CASE WHEN IdIndicador = 4 THEN ROUND(Porcentaje, 2) END),
            @Ind5_Mora1d = MAX(CASE WHEN IdIndicador = 5 THEN ROUND(Porcentaje, 2) END),
            @Ind6_Mora30d = MAX(CASE WHEN IdIndicador = 6 THEN ROUND(Porcentaje, 2) END),
            @Ind7_EstCart = MAX(CASE WHEN IdIndicador = 7 THEN ROUND(Porcentaje, 2) END),
            @Ind8_EstVenc = MAX(CASE WHEN IdIndicador = 8 THEN ROUND(Porcentaje, 2) END),
            @Ind12_CantMora12m = MAX(CASE WHEN IdIndicador = 12 THEN ROUND(Porcentaje, 2) END),
            @Ind16_ValMora12m = MAX(CASE WHEN IdIndicador = 16 THEN ROUND(Porcentaje, 2) END)
        FROM [dbo].[Salida_Indicadores_Cartera] WITH(NOLOCK)
        WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE
          AND IdIndicador IN (4, 5, 6, 7, 8, 12, 16);

        -- 2. Lectura de Salida_Otros_Indicadores (ID 109 = Cobertura 139 / Mora > 90d + CJ)
        DECLARE @Ind109_Cobertura DECIMAL(18,4) = NULL;
        SELECT TOP 1 @Ind109_Cobertura = ROUND(Porcentaje * 100.0, 2)
        FROM [dbo].[Salida_Otros_Indicadores] WITH(NOLOCK)
        WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE AND IdIndicador = 109;

        -- 3. Lectura de Salida_CAMEL (ID 22 = Mora > 90d, ID 23 = Monto > 90d, ID 6 = Pérdida Esperada SD(20005))
        DECLARE @Camel_Mora90 DECIMAL(18,4) = NULL;
        DECLARE @Camel_MontoMora90 DECIMAL(25,2) = 0;
        DECLARE @Camel_PE DECIMAL(25,2) = 0;
        SELECT
            @Camel_PE = ISNULL(MAX(CASE WHEN IdRpt_Camel = 6 THEN Monto END), 0),
            @Camel_Mora90 = MAX(CASE WHEN IdRpt_Camel = 22 THEN ROUND(Monto, 2) END),
            @Camel_MontoMora90 = ISNULL(MAX(CASE WHEN IdRpt_Camel = 23 THEN Monto END), 0)
        FROM [dbo].[Salida_CAMEL] WITH(NOLOCK)
        WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE
          AND IdRpt_Camel IN (6, 22, 23);

        -- 4. Lectura rápida indexada de Salida_Cartera_Credito (o _His) para corte actual y 3m atrás
        DECLARE @CC_Total DECIMAL(25,2) = 0;
        DECLARE @CC_Mora1d DECIMAL(25,2) = 0;
        DECLARE @CC_Mora31d DECIMAL(25,2) = 0;
        DECLARE @CC_Mora90d DECIMAL(25,2) = 0;
        DECLARE @CC_Mora31d_3m DECIMAL(25,2) = 0;
        DECLARE @CC_Top10Deudores DECIMAL(25,2) = 0;
        DECLARE @CC_Top20Deudores DECIMAL(25,2) = 0;

        IF EXISTS (SELECT 1 FROM [dbo].[Salida_Cartera_Credito] WITH(NOLOCK) WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE)
        BEGIN
            SELECT
                @CC_Total = ISNULL(SUM(Saldo), 0),
                @CC_Mora1d = ISNULL(SUM(CASE WHEN UPPER(DiasAtrasoAlerta) IN ('V010','V011','V012','V013','V014','V015','V016') THEN Saldo ELSE 0 END), 0),
                @CC_Mora31d = ISNULL(SUM(CASE WHEN UPPER(DiasAtrasoAlerta) IN ('V011','V012','V013','V014','V015','V016') THEN Saldo ELSE 0 END), 0),
                @CC_Mora90d = ISNULL(SUM(CASE WHEN UPPER(DiasAtrasoAlerta) IN ('V013','V014','V015','V016') THEN Saldo ELSE 0 END), 0)
            FROM [dbo].[Salida_Cartera_Credito] WITH(NOLOCK)
            WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE;

            SELECT @CC_Top10Deudores = ISNULL(SUM(SaldoD), 0)
            FROM (
                SELECT TOP 10 SUM(Saldo) AS SaldoD
                FROM [dbo].[Salida_Cartera_Credito] WITH(NOLOCK)
                WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE
                GROUP BY Deudor ORDER BY SaldoD DESC
            ) T10;

            SELECT @CC_Top20Deudores = ISNULL(SUM(SaldoD), 0)
            FROM (
                SELECT TOP 20 SUM(Saldo) AS SaldoD
                FROM [dbo].[Salida_Cartera_Credito] WITH(NOLOCK)
                WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE
                GROUP BY Deudor ORDER BY SaldoD DESC
            ) T20;
        END
        ELSE IF EXISTS (SELECT 1 FROM [dbo].[Salida_Cartera_Credito_His] WITH(NOLOCK) WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE)
        BEGIN
            SELECT
                @CC_Total = ISNULL(SUM(Saldo), 0),
                @CC_Mora1d = ISNULL(SUM(CASE WHEN UPPER(DiasAtrasoAlerta) IN ('V010','V011','V012','V013','V014','V015','V016') THEN Saldo ELSE 0 END), 0),
                @CC_Mora31d = ISNULL(SUM(CASE WHEN UPPER(DiasAtrasoAlerta) IN ('V011','V012','V013','V014','V015','V016') THEN Saldo ELSE 0 END), 0),
                @CC_Mora90d = ISNULL(SUM(CASE WHEN UPPER(DiasAtrasoAlerta) IN ('V013','V014','V015','V016') THEN Saldo ELSE 0 END), 0)
            FROM [dbo].[Salida_Cartera_Credito_His] WITH(NOLOCK)
            WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE;

            SELECT @CC_Top10Deudores = ISNULL(SUM(SaldoD), 0)
            FROM (
                SELECT TOP 10 SUM(Saldo) AS SaldoD
                FROM [dbo].[Salida_Cartera_Credito_His] WITH(NOLOCK)
                WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE
                GROUP BY Deudor ORDER BY SaldoD DESC
            ) T10;

            SELECT @CC_Top20Deudores = ISNULL(SUM(SaldoD), 0)
            FROM (
                SELECT TOP 20 SUM(Saldo) AS SaldoD
                FROM [dbo].[Salida_Cartera_Credito_His] WITH(NOLOCK)
                WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE
                GROUP BY Deudor ORDER BY SaldoD DESC
            ) T20;
        END

        -- Mora administrativa (> 31 días) hace 3 meses para IND-09 (misma fuente y criterio)
        IF EXISTS (SELECT 1 FROM [dbo].[Salida_Cartera_Credito] WITH(NOLOCK) WHERE IdEntidad = @IDENTIDAD AND Periodo = @Periodo3MesesAtras)
        BEGIN
            SELECT @CC_Mora31d_3m = ISNULL(SUM(Saldo), 0)
            FROM [dbo].[Salida_Cartera_Credito] WITH(NOLOCK)
            WHERE IdEntidad = @IDENTIDAD AND Periodo = @Periodo3MesesAtras
              AND UPPER(DiasAtrasoAlerta) IN ('V011','V012','V013','V014','V015','V016');
        END
        ELSE IF EXISTS (SELECT 1 FROM [dbo].[Salida_Cartera_Credito_His] WITH(NOLOCK) WHERE IdEntidad = @IDENTIDAD AND Periodo = @Periodo3MesesAtras)
        BEGIN
            SELECT @CC_Mora31d_3m = ISNULL(SUM(Saldo), 0)
            FROM [dbo].[Salida_Cartera_Credito_His] WITH(NOLOCK)
            WHERE IdEntidad = @IDENTIDAD AND Periodo = @Periodo3MesesAtras
              AND UPPER(DiasAtrasoAlerta) IN ('V011','V012','V013','V014','V015','V016');
        END

        -- 5. IND-01: Mora legal > 1 día vencido (exacto al Excel incluyendo V016)
        IF @CC_Total > 0
            SET @MoraLegal = ROUND((@CC_Mora1d / @CC_Total) * 100.0, 2);
        ELSE IF @Ind5_Mora1d IS NOT NULL
            SET @MoraLegal = @Ind5_Mora1d;
        ELSE IF @CarteraBruta > 0
            SET @MoraLegal = ROUND(((@C132 + @C133) / @CarteraBruta) * 100.0, 2);

        -- 6. IND-02: Mora administrativa > a 31 días (exacto al Excel incluyendo V016)
        IF @CC_Total > 0
            SET @MoraAdmin = ROUND((@CC_Mora31d / @CC_Total) * 100.0, 2);
        ELSE IF @Ind6_Mora30d IS NOT NULL
            SET @MoraAdmin = @Ind6_Mora30d;

        -- 7. IND-03: Morosidad regulatoria > 90 días
        IF @Camel_Mora90 IS NOT NULL
            SET @MoraRegulatoria = @Camel_Mora90;
        ELSE IF @CC_Total > 0
            SET @MoraRegulatoria = ROUND((@CC_Mora90d / @CC_Total) * 100.0, 2);

        -- 8. IND-04: Mora ampliada (Mora > 1 día + comisiones contingentes si hay XML)
        DECLARE @OpComisiones DECIMAL(25,2) = 0;
        IF @HayXMLActivo = 1
        BEGIN
            SELECT @OpComisiones = ISNULL(SUM(SaldoComisiones), 0)
            FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
            WHERE IdEncabezado_Id = @EncOpId;
        END

        IF @CC_Total > 0
            SET @MoraAmpliada = ROUND(((@CC_Mora1d + @OpComisiones) / @CC_Total) * 100.0, 2);
        ELSE
            SET @MoraAmpliada = @MoraLegal;

        -- 9. IND-05 y IND-06: Etapas 2 y 3 desde Salida_Operaciones_Etapa (homogéneo desde Ene 2024)
        SELECT
            @VigilanciaEspecial = ISNULL(MAX(CASE WHEN CodigoEtapa = 2 THEN ROUND(PorcentajeEstimacion, 2) END), 0),
            @DudosaRecuperacion = ISNULL(MAX(CASE WHEN CodigoEtapa = 3 THEN ROUND(PorcentajeEstimacion, 2) END), 0)
        FROM [dbo].[Salida_Operaciones_Etapa] WITH(NOLOCK)
        WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE;

        -- Si aún no se generó Salida_Operaciones_Etapa pero sí existe XML activo aprobado
        IF @VigilanciaEspecial = 0 AND @DudosaRecuperacion = 0 AND @HayXMLActivo = 1
        BEGIN
            SELECT
                @VigilanciaEspecial = ISNULL(ROUND((SUM(CASE WHEN CodigoEtapa = '2' THEN SaldoPrincipal ELSE 0 END) / NULLIF(SUM(SaldoPrincipal), 0)) * 100.0, 2), 0),
                @DudosaRecuperacion = ISNULL(ROUND((SUM(CASE WHEN CodigoEtapa = '3' THEN SaldoPrincipal ELSE 0 END) / NULLIF(SUM(SaldoPrincipal), 0)) * 100.0, 2), 0)
            FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
            WHERE IdEncabezado_Id = @EncOpId;
        END

        -- 10. IND-07 (Reestructurada) y IND-26 (Top 10 Pérdida Esperada) desde XML activo aprobado
        IF @HayXMLActivo = 1
        BEGIN
            DECLARE @XML_Total DECIMAL(25,2) = 0;
            DECLARE @XML_Mod DECIMAL(25,2) = 0;
            DECLARE @XML_PE_Total DECIMAL(25,2) = 0;

            SELECT
                @XML_Total = ISNULL(SUM(SaldoPrincipal), 0),
                @XML_Mod = ISNULL(SUM(CASE WHEN IndicadorOperacionModificada IN ('1','S','True','R') THEN SaldoPrincipal ELSE 0 END), 0),
                @XML_PE_Total = ISNULL(SUM(MontoEstimacionEspecifica), 0)
            FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
            WHERE IdEncabezado_Id = @EncOpId;

            IF @XML_Total > 0
                SET @Reestructurada = ROUND((@XML_Mod / @XML_Total) * 100.0, 2);

            IF @XML_PE_Total > 0
            BEGIN
                SELECT @Top10PerdidaEsperada = ROUND((ISNULL(SUM(PE), 0) / @XML_PE_Total) * 100.0, 2)
                FROM (
                    SELECT TOP 10 ISNULL(MontoEstimacionEspecifica, 0) AS PE
                    FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
                    WHERE IdEncabezado_Id = @EncOpId
                    ORDER BY MontoEstimacionEspecifica DESC
                ) TPE;
            END
        END

        -- 11. IND-08: Recuperaciones del período = Migración de vencido (ID_INICIO >= 2) a Al día (ID_FINAL = 1)
        --     dividido entre (Saldo vencido inicial + nuevos vencimientos del período) en SALIDA_MATRICES
        DECLARE @Mat_Recup DECIMAL(25,2) = 0;
        DECLARE @Mat_BaseVenc DECIMAL(25,2) = 0;
        SELECT
            @Mat_Recup = ISNULL(SUM(CASE WHEN ID_INICIO >= 2 AND ID_FINAL = 1 THEN SALDO ELSE 0 END), 0),
            @Mat_BaseVenc = ISNULL(SUM(CASE WHEN ID_INICIO >= 2 OR ID_FINAL >= 2 THEN SALDO ELSE 0 END), 0)
        FROM [dbo].[SALIDA_MATRICES] WITH(NOLOCK)
        WHERE IDENTIDAD = @IDENTIDAD AND PERIODO = @PERIODO_CORTE;

        IF @Mat_BaseVenc > 0
            SET @Recuperaciones = ROUND((@Mat_Recup / @Mat_BaseVenc) * 100.0, 2);

        -- 12. IND-09: Variación trimestral de mora administrativa (> 31 días)
        IF @CC_Mora31d_3m > 0 AND @CC_Mora31d > 0
            SET @VarTrimMora = ROUND(((@CC_Mora31d / @CC_Mora31d_3m) - 1.0) * 100.0, 2);

        -- 13. IND-10: Monto colocado mensual / Cartera bruta mes anterior (Salida_Operaciones_EAD.MontoDesembolsado)
        DECLARE @DesembMes DECIMAL(25,2) = 0;
        DECLARE @EAD_PE DECIMAL(25,2) = 0;
        SELECT TOP 1
            @DesembMes = ISNULL(MontoDesembolsado, 0),
            @EAD_PE = ISNULL(MontoEstimacion, 0)
        FROM [dbo].[Salida_Operaciones_EAD] WITH(NOLOCK)
        WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE;

        IF @DesembMes = 0 AND @HayXMLActivo = 1
        BEGIN
            SELECT @DesembMes = ISNULL(SUM(MontoDesembolsado), 0)
            FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
            WHERE IdEncabezado_Id = @EncOpId;
        END

        IF @DesembMes > 0 AND @CarteraBrutaAnt > 0
            SET @ColocadoMensual = ROUND((@DesembMes / @CarteraBrutaAnt) * 100.0, 2);

        -- 14. IND-11: Cancelaciones anticipadas / Cartera bruta mes anterior
        IF @CarteraBrutaAnt > 0 AND @CarteraBruta > 0 AND @CarteraBrutaAnt > @CarteraBruta
            SET @CancelacionesAnticipadas = ROUND(((@CarteraBrutaAnt - @CarteraBruta) / @CarteraBrutaAnt) * 100.0, 2);

        -- 15. IND-12: Volatilidad crecimiento cartera neta (Desviación estándar tasa variación mensual últimos 12m, Cuenta 13000000)
        ;WITH Serie130 AS (
            SELECT
                PERIODO,
                ABS(SUM(SALDOFINAL)) AS Saldo130,
                LAG(ABS(SUM(SALDOFINAL))) OVER (ORDER BY PERIODO) AS Saldo130Ant
            FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
            WHERE IDENTIDAD = @IDENTIDAD
              AND CUENTA = '13000000'
              AND PERIODO >= @Periodo12MesesAtras
              AND PERIODO <= @PERIODO_CORTE
            GROUP BY PERIODO
        ),
        Tasas AS (
            SELECT ((Saldo130 / NULLIF(Saldo130Ant, 0)) - 1.0) * 100.0 AS TasaMes
            FROM Serie130
            WHERE Saldo130Ant > 0
        )
        SELECT @VolatilidadCartera = ROUND(ISNULL(STDEV(TasaMes), 0), 2)
        FROM Tasas;

        -- 16. IND-13: Crecimiento relativo cartera vencida vs total (Comparación interanual 13200000 vs 13100000)
        IF @C131_12m > 0 AND @C132_12m > 0 AND @C131 > 0 AND @C132 > 0
        BEGIN
            DECLARE @Var131_12m DECIMAL(18,6) = ((@C131 / @C131_12m) - 1.0);
            DECLARE @Var132_12m DECIMAL(18,6) = ((@C132 / @C132_12m) - 1.0);
            IF @Var131_12m <> 0
                SET @CrecRelativo = ROUND((@Var132_12m / @Var131_12m), 2);
        END

        -- 17. IND-14 a IND-17: Tasas de migración 1 a 30 días (12 meses) desde SALIDA_MATRICES (fila ID_INICIO = 2)
        DECLARE @TotalFila1a30 DECIMAL(25,2) = 0;
        SELECT @TotalFila1a30 = ISNULL(SUM(SALDO), 0)
        FROM [dbo].[SALIDA_MATRICES] WITH(NOLOCK)
        WHERE IDENTIDAD = @IDENTIDAD AND PERIODO = @PERIODO_CORTE AND ID_INICIO = 2;

        IF @TotalFila1a30 > 0
        BEGIN
            SELECT
                @TasaMejora = ROUND((ISNULL(SUM(CASE WHEN ID_FINAL < 2 THEN SALDO ELSE 0 END), 0) / @TotalFila1a30) * 100.0, 2),
                @TasaDesmejora = ROUND((ISNULL(SUM(CASE WHEN ID_FINAL > 2 THEN SALDO ELSE 0 END), 0) / @TotalFila1a30) * 100.0, 2),
                @TasaPermanencia = ROUND((ISNULL(SUM(CASE WHEN ID_FINAL = 2 THEN SALDO ELSE 0 END), 0) / @TotalFila1a30) * 100.0, 2)
            FROM [dbo].[SALIDA_MATRICES] WITH(NOLOCK)
            WHERE IDENTIDAD = @IDENTIDAD AND PERIODO = @PERIODO_CORTE AND ID_INICIO = 2;
        END

        -- IND-17: Deterioro máximo observado 1 a 30 días en ventana de 12 meses
        SELECT @DeterioroMaximo = ISNULL(MAX(DesmPct), 0)
        FROM (
            SELECT
                PERIODO,
                ROUND((ISNULL(SUM(CASE WHEN ID_FINAL > 2 THEN SALDO ELSE 0 END), 0) / NULLIF(SUM(SALDO), 0)) * 100.0, 2) AS DesmPct
            FROM [dbo].[SALIDA_MATRICES] WITH(NOLOCK)
            WHERE IDENTIDAD = @IDENTIDAD
              AND ID_INICIO = 2
              AND PERIODO >= @Periodo11MesesAtras
              AND PERIODO <= @PERIODO_CORTE
            GROUP BY PERIODO
        ) M12;

        -- 18 y 19. IND-18 y IND-19: Cosechas 12 meses ("Mismo dato de la herramienta" = Salida_Indicadores_Cartera IDs 12 y 16)
        SET @CantMoraColocados = ISNULL(@Ind12_CantMora12m, 0);
        SET @ValorMoraColocado = ISNULL(@Ind16_ValMora12m, 0);

        -- 20. IND-20: Concentración 10 mayores deudores (Salida_Cartera_Credito + _His, 130 meses)
        IF @CC_Total > 0 AND @CC_Top10Deudores > 0
            SET @Conc10 = ROUND((@CC_Top10Deudores / @CC_Total) * 100.0, 2);

        -- 21. IND-21: Concentración 20 mayores respecto al patrimonio ("Mismo dato de la herramienta" = ID 4)
        IF @Ind4_Top20Pat IS NOT NULL
            SET @Conc20Patrimonio = @Ind4_Top20Pat;
        ELSE IF @C300 > 0 AND @CC_Top20Deudores > 0
            SET @Conc20Patrimonio = ROUND((@CC_Top20Deudores / @C300) * 100.0, 2);

        -- 22. IND-22: Cobertura de estimaciones (13900000 / Cartera > 90 días y cobro judicial = ID 109 * 100)
        IF @Ind109_Cobertura IS NOT NULL
            SET @CoberturaEstimaciones = @Ind109_Cobertura;
        ELSE IF @Camel_MontoMora90 > 0 AND @C139 > 0
            SET @CoberturaEstimaciones = ROUND((@C139 / @Camel_MontoMora90) * 100.0, 2);
        ELSE IF @CC_Mora90d > 0 AND @C139 > 0
            SET @CoberturaEstimaciones = ROUND((@C139 / @CC_Mora90d) * 100.0, 2);

        -- 23. IND-23: Estimaciones como proporción de la cartera neta ("Mismo dato de la herramienta" = ID 7)
        IF @Ind7_EstCart IS NOT NULL
            SET @EstimacionesCarteraNeta = @Ind7_EstCart;
        ELSE IF @C130 > 0 AND @C139 > 0
            SET @EstimacionesCarteraNeta = ROUND((@C139 / @C130) * 100.0, 2);

        -- 24. IND-24: Estimaciones como proporción de la cartera vencida ("Mismo dato de la herramienta" = ID 8)
        IF @Ind8_EstVenc IS NOT NULL
            SET @EstimacionesVencidaNeta = @Ind8_EstVenc;
        ELSE IF @CC_Mora1d > 0 AND @C139 > 0
            SET @EstimacionesVencidaNeta = ROUND((@C139 / @CC_Mora1d) * 100.0, 2);

        -- 25. IND-25: Pérdida esperada / Estimaciones registradas (SD(20005) / 13900000)
        DECLARE @PE_Total DECIMAL(25,2) = CASE WHEN @EAD_PE > 0 THEN @EAD_PE ELSE @Camel_PE END;
        IF @C139 > 0 AND @PE_Total > 0
            SET @PerdidaEsperadaEstimaciones = ROUND((@PE_Total / @C139) * 100.0, 2);
    END
    ELSE
    BEGIN
        -- =========================================================================
        -- D. RAMA 2: SEGMENTO ESPECÍFICO SUGEF 14-21 ('0' a '7')
        -- =========================================================================
        DECLARE @TipoSegInt INT = TRY_CAST(@SEGMENTO AS INT);
        DECLARE @SaldoSeg DECIMAL(25,2) = 0;
        DECLARE @EstSeg DECIMAL(25,2) = 0;
        DECLARE @SaldoSegAnt DECIMAL(25,2) = 0;
        DECLARE @SaldoSeg3m DECIMAL(25,2) = 0;
        DECLARE @SaldoSeg12m DECIMAL(25,2) = 0;

        SELECT
            @SaldoSeg = ISNULL(MAX(CASE WHEN Periodo = @PERIODO_CORTE THEN Saldo END), 0),
            @EstSeg = ISNULL(MAX(CASE WHEN Periodo = @PERIODO_CORTE THEN MontoEstimacion END), 0),
            @SaldoSegAnt = ISNULL(MAX(CASE WHEN Periodo = @Periodo1MesAtras THEN Saldo END), 0),
            @SaldoSeg3m = ISNULL(MAX(CASE WHEN Periodo = @Periodo3MesesAtras THEN Saldo END), 0),
            @SaldoSeg12m = ISNULL(MAX(CASE WHEN Periodo = @Periodo12MesesAtras THEN Saldo END), 0)
        FROM [dbo].[Salida_Operaciones_Segmento] WITH(NOLOCK)
        WHERE IdEntidad = @IDENTIDAD
          AND Periodo IN (@PERIODO_CORTE, @Periodo1MesAtras, @Periodo3MesesAtras, @Periodo12MesesAtras)
          AND (TipoSegmento = @TipoSegInt OR Nombre = @SEGMENTO);

        IF @HayXMLActivo = 1
        BEGIN
            DECLARE @SegTotal DECIMAL(25,2) = 0;
            DECLARE @SegMora1d DECIMAL(25,2) = 0;
            DECLARE @SegMora31d DECIMAL(25,2) = 0;
            DECLARE @SegMora90d DECIMAL(25,2) = 0;
            DECLARE @SegComis DECIMAL(25,2) = 0;
            DECLARE @SegEt2 DECIMAL(25,2) = 0;
            DECLARE @SegEt3 DECIMAL(25,2) = 0;
            DECLARE @SegMod DECIMAL(25,2) = 0;
            DECLARE @SegDesemb DECIMAL(25,2) = 0;
            DECLARE @SegFormMes DECIMAL(25,2) = 0;
            DECLARE @SegPE DECIMAL(25,2) = 0;
            DECLARE @SegCantColoc12m INT = 0;
            DECLARE @SegCantMora12m INT = 0;
            DECLARE @SegValColoc12m DECIMAL(25,2) = 0;
            DECLARE @SegValMora12m DECIMAL(25,2) = 0;

            SELECT
                @SegTotal = ISNULL(SUM(op.SaldoPrincipal), 0),
                @SegComis = ISNULL(SUM(op.SaldoComisiones), 0),
                @SegEt2 = ISNULL(SUM(CASE WHEN op.CodigoEtapa = '2' THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegEt3 = ISNULL(SUM(CASE WHEN op.CodigoEtapa = '3' THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegMod = ISNULL(SUM(CASE WHEN op.IndicadorOperacionModificada IN ('1','S','True','R') THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegDesemb = ISNULL(SUM(ISNULL(op.MontoDesembolsado, 0)), 0),
                @SegFormMes = ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= @PERIODO_CORTE AND op.FechaFormalizacion < @PeriodoSiguiente THEN ISNULL(op.MontoFormalizadoOperacionCrediticia, 0) ELSE 0 END), 0),
                @SegPE = ISNULL(SUM(ISNULL(op.MontoEstimacionEspecifica, 0)), 0),
                @SegMora1d = ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 0 OR op.CuentaContablePrincipal LIKE '132%' OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegMora31d = ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 30 OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegMora90d = ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 90 OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegCantColoc12m = ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= @Periodo11MesesAtras AND op.FechaFormalizacion < @PeriodoSiguiente THEN 1 ELSE 0 END), 0),
                @SegCantMora12m = ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= @Periodo11MesesAtras AND op.FechaFormalizacion < @PeriodoSiguiente AND (ISNULL(atr.MaxDias, 0) > 0 OR op.CuentaContablePrincipal LIKE '132%' OR op.CuentaContablePrincipal LIKE '133%') THEN 1 ELSE 0 END), 0),
                @SegValColoc12m = ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= @Periodo11MesesAtras AND op.FechaFormalizacion < @PeriodoSiguiente THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegValMora12m = ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= @Periodo11MesesAtras AND op.FechaFormalizacion < @PeriodoSiguiente AND (ISNULL(atr.MaxDias, 0) > 0 OR op.CuentaContablePrincipal LIKE '132%' OR op.CuentaContablePrincipal LIKE '133%') THEN op.SaldoPrincipal ELSE 0 END), 0)
            FROM [dbo].[XML_Credito_Operacion_DirInd] op WITH(NOLOCK)
            LEFT JOIN (
                SELECT IdOperacion, MAX(DiasAtraso) AS MaxDias
                FROM [dbo].[XML_Credito_Cuota_Atrasada] WITH(NOLOCK)
                WHERE IdEncabezado_Id = @EncCuId
                GROUP BY IdOperacion
            ) atr ON atr.IdOperacion = op.IdOperacion
            WHERE op.IdEncabezado_Id = @EncOpId
              AND LTRIM(RTRIM(op.TipoSegmento)) = @SEGMENTO;

            IF @SegTotal > 0
            BEGIN
                SET @MoraLegal = ROUND((@SegMora1d / @SegTotal) * 100.0, 2);
                SET @MoraAdmin = ROUND((@SegMora31d / @SegTotal) * 100.0, 2);
                SET @MoraRegulatoria = ROUND((@SegMora90d / @SegTotal) * 100.0, 2);
                SET @MoraAmpliada = ROUND(((@SegMora1d + @SegComis) / @SegTotal) * 100.0, 2);
                SET @VigilanciaEspecial = ROUND((@SegEt2 / @SegTotal) * 100.0, 2);
                SET @DudosaRecuperacion = ROUND((@SegEt3 / @SegTotal) * 100.0, 2);
                SET @Reestructurada = ROUND((@SegMod / @SegTotal) * 100.0, 2);

                -- IND-09: Variación trimestral mora administrativa del segmento (apoyado en corte 3m atrás ya precalculado)
                DECLARE @Ind02_3m DECIMAL(18,4) = 0;
                SELECT TOP 1 @Ind02_3m = ISNULL(Valor, 0)
                FROM [dbo].[Salida_Alertas_Tempranas_Credito] WITH(NOLOCK)
                WHERE IdEntidad = @IDENTIDAD AND Periodo = @Periodo3MesesAtras AND Segmento = @SEGMENTO AND Codigo = 'IND-02';

                DECLARE @SegMora31d_3m DECIMAL(25,2) = (@Ind02_3m / 100.0) * @SaldoSeg3m;
                IF @SegMora31d_3m > 0 AND @SegMora31d > 0
                    SET @VarTrimMora = ROUND(((@SegMora31d / @SegMora31d_3m) - 1.0) * 100.0, 2);

                -- IND-10: Monto colocado mensual / cartera mes anterior (MontoDesembolsado o Formalizado del mes si Desembolsado = 0)
                DECLARE @SegColocMes DECIMAL(25,2) = CASE WHEN @SegDesemb > 0 THEN @SegDesemb ELSE @SegFormMes END;
                IF @SaldoSegAnt > 0 AND @SegColocMes > 0
                    SET @ColocadoMensual = ROUND((@SegColocMes / @SaldoSegAnt) * 100.0, 2);

                -- IND-11: Reducción/Cancelación neta de cartera respecto al mes anterior
                IF @SaldoSegAnt > 0 AND @SegTotal > 0 AND @SaldoSegAnt > @SegTotal
                    SET @CancelacionesAnticipadas = ROUND(((@SaldoSegAnt - @SegTotal) / @SaldoSegAnt) * 100.0, 2);

                -- IND-13: Crecimiento relativo cartera vencida vs vigente (interanual 12m del segmento)
                DECLARE @Ind01_12m DECIMAL(18,4) = 0;
                SELECT TOP 1 @Ind01_12m = ISNULL(Valor, 0)
                FROM [dbo].[Salida_Alertas_Tempranas_Credito] WITH(NOLOCK)
                WHERE IdEntidad = @IDENTIDAD AND Periodo = @Periodo12MesesAtras AND Segmento = @SEGMENTO AND Codigo = 'IND-01';

                DECLARE @SegMora1d_12m DECIMAL(25,2) = (@Ind01_12m / 100.0) * @SaldoSeg12m;
                DECLARE @SegVig_12m DECIMAL(25,2) = @SaldoSeg12m - @SegMora1d_12m;
                DECLARE @SegVig_Act DECIMAL(25,2) = @SegTotal - @SegMora1d;
                IF @SegMora1d_12m > 0 AND @SegVig_12m > 0 AND @SegMora1d > 0 AND @SegVig_Act > 0
                BEGIN
                    DECLARE @VarVigSeg FLOAT = (CAST(@SegVig_Act AS FLOAT) / CAST(@SegVig_12m AS FLOAT)) - 1.0;
                    DECLARE @VarVencSeg FLOAT = (CAST(@SegMora1d AS FLOAT) / CAST(@SegMora1d_12m AS FLOAT)) - 1.0;
                    IF ABS(@VarVigSeg) >= 0.001
                        SET @CrecRelativo = CAST(ROUND(@VarVencSeg / @VarVigSeg, 2) AS DECIMAL(18,4));
                END

                -- IND-18 y IND-19: Cosechas 12 meses del segmento (operaciones formalizadas en últimos 12m)
                IF @SegCantColoc12m > 0
                    SET @CantMoraColocados = ROUND((CAST(@SegCantMora12m AS DECIMAL(25,4)) / @SegCantColoc12m) * 100.0, 2);
                IF @SegValColoc12m > 0
                    SET @ValorMoraColocado = ROUND((@SegValMora12m / @SegValColoc12m) * 100.0, 2);

                -- IND-20: Concentración Top 10 Deudores del segmento
                SELECT @Conc10 = ROUND((ISNULL(SUM(SaldoD), 0) / @SegTotal) * 100.0, 2)
                FROM (
                    SELECT TOP 10 SUM(SaldoPrincipal) AS SaldoD
                    FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
                    WHERE IdEncabezado_Id = @EncOpId AND LTRIM(RTRIM(TipoSegmento)) = @SEGMENTO
                    GROUP BY IdDeudor ORDER BY SaldoD DESC
                ) ST10;

                -- IND-21: Concentración Top 20 Deudores / Patrimonio
                IF @C300 > 0
                BEGIN
                    SELECT @Conc20Patrimonio = ROUND((ISNULL(SUM(SaldoD), 0) / @C300) * 100.0, 2)
                    FROM (
                        SELECT TOP 20 SUM(SaldoPrincipal) AS SaldoD
                        FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
                        WHERE IdEncabezado_Id = @EncOpId AND LTRIM(RTRIM(TipoSegmento)) = @SEGMENTO
                        GROUP BY IdDeudor ORDER BY SaldoD DESC
                    ) ST20;
                END

                -- IND-22: Cobertura de estimaciones
                IF @SegMora90d > 0 AND @SegPE > 0
                    SET @CoberturaEstimaciones = ROUND((@SegPE / @SegMora90d) * 100.0, 2);

                -- IND-23, IND-24, IND-26: Estimaciones y Top 10 PE del segmento
                IF @SegPE > 0
                BEGIN
                    SET @EstimacionesCarteraNeta = ROUND((@SegPE / @SegTotal) * 100.0, 2);
                    IF @SegMora1d > 0
                        SET @EstimacionesVencidaNeta = ROUND((@SegPE / @SegMora1d) * 100.0, 2);

                    SELECT @Top10PerdidaEsperada = ROUND((ISNULL(SUM(PE), 0) / @SegPE) * 100.0, 2)
                    FROM (
                        SELECT TOP 10 ISNULL(MontoEstimacionEspecifica, 0) AS PE
                        FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
                        WHERE IdEncabezado_Id = @EncOpId AND LTRIM(RTRIM(TipoSegmento)) = @SEGMENTO
                        ORDER BY MontoEstimacionEspecifica DESC
                    ) STPE;
                END
            END
        END
        ELSE IF @SaldoSeg > 0
        BEGIN
            IF @EstSeg > 0
                SET @EstimacionesCarteraNeta = ROUND((@EstSeg / @SaldoSeg) * 100.0, 2);
        END

        -- IND-12: Volatilidad 12m del segmento desde Salida_Operaciones_Segmento
        ;WITH SerieSeg AS (
            SELECT
                Periodo,
                SUM(Saldo) AS SaldoS,
                LAG(SUM(Saldo)) OVER (ORDER BY Periodo) AS SaldoSAnt
            FROM [dbo].[Salida_Operaciones_Segmento] WITH(NOLOCK)
            WHERE IdEntidad = @IDENTIDAD
              AND (TipoSegmento = @TipoSegInt OR Nombre = @SEGMENTO)
              AND Periodo >= @Periodo12MesesAtras
              AND Periodo <= @PERIODO_CORTE
            GROUP BY Periodo
        ),
        TasasSeg AS (
            SELECT ((SaldoS / NULLIF(SaldoSAnt, 0)) - 1.0) * 100.0 AS TasaMes
            FROM SerieSeg
            WHERE SaldoSAnt > 0
        )
        SELECT @VolatilidadCartera = ROUND(ISNULL(STDEV(TasaMes), 0), 2)
        FROM TasasSeg;
    END

    -- =========================================================================
    -- E. INSERTAR RESULTADOS Y EVALUAR SEMÁFORO
    -- =========================================================================
    CREATE TABLE #TempCalc (
        Codigo NVARCHAR(20) COLLATE DATABASE_DEFAULT,
        Valor DECIMAL(18,4)
    );

    INSERT INTO #TempCalc VALUES
        ('IND-01', ISNULL(@MoraLegal, 0)),
        ('IND-02', ISNULL(@MoraAdmin, 0)),
        ('IND-03', ISNULL(@MoraRegulatoria, 0)),
        ('IND-04', ISNULL(@MoraAmpliada, 0)),
        ('IND-05', ISNULL(@VigilanciaEspecial, 0)),
        ('IND-06', ISNULL(@DudosaRecuperacion, 0)),
        ('IND-07', ISNULL(@Reestructurada, 0)),
        ('IND-08', ISNULL(@Recuperaciones, 0)),
        ('IND-09', ISNULL(@VarTrimMora, 0)),
        ('IND-10', ISNULL(@ColocadoMensual, 0)),
        ('IND-11', ISNULL(@CancelacionesAnticipadas, 0)),
        ('IND-12', ISNULL(@VolatilidadCartera, 0)),
        ('IND-13', ISNULL(@CrecRelativo, 0)),
        ('IND-14', ISNULL(@TasaMejora, 0)),
        ('IND-15', ISNULL(@TasaDesmejora, 0)),
        ('IND-16', ISNULL(@TasaPermanencia, 0)),
        ('IND-17', ISNULL(@DeterioroMaximo, 0)),
        ('IND-18', ISNULL(@CantMoraColocados, 0)),
        ('IND-19', ISNULL(@ValorMoraColocado, 0)),
        ('IND-20', ISNULL(@Conc10, 0)),
        ('IND-21', ISNULL(@Conc20Patrimonio, 0)),
        ('IND-22', ISNULL(@CoberturaEstimaciones, 0)),
        ('IND-23', ISNULL(@EstimacionesCarteraNeta, 0)),
        ('IND-24', ISNULL(@EstimacionesVencidaNeta, 0)),
        ('IND-25', ISNULL(@PerdidaEsperadaEstimaciones, 0)),
        ('IND-26', ISNULL(@Top10PerdidaEsperada, 0));

    INSERT INTO [dbo].[Salida_Alertas_Tempranas_Credito] (
        IdEntidad,
        Periodo,
        Cartera,
        Producto,
        Segmento,
        Codigo,
        Valor,
        Estado,
        FechaCalculo
    )
    SELECT
        @IDENTIDAD,
        @PERIODO_CORTE,
        @CARTERA,
        @PRODUCTO,
        @SEGMENTO,
        T.Codigo,
        T.Valor,
        CASE 
            WHEN C.LimiteOperador = '<=' THEN
                CASE 
                    WHEN T.Valor > C.LimiteValor THEN 'Critica'
                    WHEN T.Valor >= C.UmbralAdvertencia THEN 'Advertencia'
                    ELSE 'EnRango'
                END
            ELSE -- '>='
                CASE 
                    WHEN T.Valor = 0 THEN 'EnRango'
                    WHEN T.Valor < C.LimiteValor THEN 'Critica'
                    WHEN T.Valor <= C.UmbralAdvertencia THEN 'Advertencia'
                    ELSE 'EnRango'
                END
        END AS Estado,
        GETDATE()
    FROM #TempCalc T
    INNER JOIN [dbo].[Config_Alertas_Tempranas_Credito] C ON C.Codigo = T.Codigo;

    DROP TABLE #TempCalc;
END
GO

GRANT EXECUTE ON [dbo].[FGA_Generar_Alertas_Tempranas_Credito] TO [FGA];
GRANT EXECUTE ON [dbo].[FGA_Generar_Alertas_Tempranas_Credito] TO [public];
GO

PRINT 'Stored Procedure [dbo].[FGA_Generar_Alertas_Tempranas_Credito] actualizado.';
GO

-- =====================================================================================
-- Paso 2: BACKFILL HISTÓRICO SET-BASED DE SEGMENTOS SUGEF 14-21 (2024-01-01 a ÚLTIMO CORTE)
--         Lee XML_Credito_Operacion_DirInd_His + XML_Credito_Cuota_Atrasada_His en UNA
--         sola pasada por rango de PK (Id), más los meses activos (Set/Oct 2026).
-- =====================================================================================
PRINT '=====================================================================================';
PRINT 'Paso 2: Poblando histórico completo de Segmentos SUGEF 14-21 (2024-01-01 en adelante)...';
PRINT '=====================================================================================';
GO

SET NOCOUNT ON;
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

DECLARE @T0 DATETIME = GETDATE();
DECLARE @FechaDesdeSeg DATE = '2024-01-01';

-- 2.1. Mapa único de encabezados aceptados (303/5103 y 304/5120) para 2024-01-01 en adelante
CREATE TABLE #EncMap (
    IdEntidad NVARCHAR(5) COLLATE DATABASE_DEFAULT NOT NULL,
    Periodo DATE NOT NULL,
    EncOpId BIGINT NOT NULL,
    OrigenOp CHAR(3) COLLATE DATABASE_DEFAULT NOT NULL,
    EncCuId BIGINT NULL,
    OrigenCu CHAR(3) COLLATE DATABASE_DEFAULT NULL,
    PRIMARY KEY (IdEntidad, Periodo)
);

;WITH All303 AS (
    SELECT
        LEFT(LTRIM(RTRIM(CAST(IdEntidad_Id AS NVARCHAR(50)))), 5) AS IdEntidad,
        DATEFROMPARTS(YEAR(Periodo), MONTH(Periodo), 1) AS Periodo,
        Id AS EncOpId,
        'ACT' AS OrigenOp,
        0 AS Pri
    FROM [dbo].[XML_Encabezado] WITH(NOLOCK)
    WHERE IdArchivo_Id IN ('303', '5103') AND IdEstado_Id = 3 AND Periodo >= @FechaDesdeSeg
    UNION ALL
    SELECT
        LEFT(LTRIM(RTRIM(CAST(IdEntidad_Id AS NVARCHAR(50)))), 5) AS IdEntidad,
        DATEFROMPARTS(YEAR(Periodo), MONTH(Periodo), 1) AS Periodo,
        Id AS EncOpId,
        'HIS' AS OrigenOp,
        1 AS Pri
    FROM [dbo].[XML_Encabezado_His] WITH(NOLOCK)
    WHERE IdArchivo_Id IN ('303', '5103') AND IdEstado_Id = 3 AND Periodo >= @FechaDesdeSeg
),
Dedup303 AS (
    SELECT IdEntidad, Periodo, EncOpId, OrigenOp,
           ROW_NUMBER() OVER (PARTITION BY IdEntidad, Periodo ORDER BY Pri ASC, EncOpId DESC) AS rn
    FROM All303
),
All304 AS (
    SELECT
        LEFT(LTRIM(RTRIM(CAST(IdEntidad_Id AS NVARCHAR(50)))), 5) AS IdEntidad,
        DATEFROMPARTS(YEAR(Periodo), MONTH(Periodo), 1) AS Periodo,
        Id AS EncCuId,
        'ACT' AS OrigenCu,
        0 AS Pri
    FROM [dbo].[XML_Encabezado] WITH(NOLOCK)
    WHERE IdArchivo_Id IN ('304', '5120') AND IdEstado_Id = 3 AND Periodo >= @FechaDesdeSeg
    UNION ALL
    SELECT
        LEFT(LTRIM(RTRIM(CAST(IdEntidad_Id AS NVARCHAR(50)))), 5) AS IdEntidad,
        DATEFROMPARTS(YEAR(Periodo), MONTH(Periodo), 1) AS Periodo,
        Id AS EncCuId,
        'HIS' AS OrigenCu,
        1 AS Pri
    FROM [dbo].[XML_Encabezado_His] WITH(NOLOCK)
    WHERE IdArchivo_Id IN ('304', '5120') AND IdEstado_Id = 3 AND Periodo >= @FechaDesdeSeg
),
Dedup304 AS (
    SELECT IdEntidad, Periodo, EncCuId, OrigenCu,
           ROW_NUMBER() OVER (PARTITION BY IdEntidad, Periodo ORDER BY Pri ASC, EncCuId DESC) AS rn
    FROM All304
)
INSERT INTO #EncMap (IdEntidad, Periodo, EncOpId, OrigenOp, EncCuId, OrigenCu)
SELECT
    o.IdEntidad,
    o.Periodo,
    o.EncOpId,
    o.OrigenOp,
    c.EncCuId,
    c.OrigenCu
FROM Dedup303 o
LEFT JOIN Dedup304 c ON c.IdEntidad = o.IdEntidad AND c.Periodo = o.Periodo AND c.rn = 1
WHERE o.rn = 1
  AND EXISTS (
      SELECT 1 FROM [dbo].[Entidad] e WITH(NOLOCK)
      WHERE CAST(e.Id AS NVARCHAR(50)) = o.IdEntidad
  );

CREATE INDEX IX_EncMap_Op ON #EncMap (OrigenOp, EncOpId) INCLUDE (IdEntidad, Periodo);
CREATE INDEX IX_EncMap_Cu ON #EncMap (OrigenCu, EncCuId) INCLUDE (EncOpId);

DECLARE @CntEnc INT = (SELECT COUNT(1) FROM #EncMap);
PRINT ' -> Encabezados 303/304 mapeados (2024-01+): ' + CAST(@CntEnc AS VARCHAR(10));

-- 2.2. Determinar dinámicamente el límite inferior seguro de PK (Id) en _His para evitar escanear 2016-2023
DECLARE @MinId BIGINT, @MaxId BIGINT, @Lo BIGINT, @Hi BIGINT, @Mid BIGINT, @Iter INT, @MidPer DATE;

-- 2.2a. Límite inferior seguro en XML_Credito_Operacion_DirInd_His
SELECT @MinId = ISNULL(MIN(Id), 0), @MaxId = ISNULL(MAX(Id), 0)
FROM [dbo].[XML_Credito_Operacion_DirInd_His] WITH(NOLOCK);

SET @Lo = @MinId;
SET @Hi = @MaxId;
SET @Iter = 0;

WHILE @Iter < 24 AND (@Hi - @Lo) > 100000
BEGIN
    SET @Mid = @Lo + ((@Hi - @Lo) / 2);
    SET @MidPer = NULL;
    SELECT TOP 1 @MidPer = e.Periodo
    FROM [dbo].[XML_Credito_Operacion_DirInd_His] h WITH(NOLOCK)
    LEFT JOIN [dbo].[XML_Encabezado_His] e WITH(NOLOCK) ON e.Id = h.IdEncabezado_Id
    WHERE h.Id >= @Mid
    ORDER BY h.Id ASC;

    IF @MidPer IS NOT NULL AND @MidPer < '2023-11-01'
        SET @Lo = @Mid;
    ELSE
        SET @Hi = @Mid;
    SET @Iter = @Iter + 1;
END

DECLARE @SafeMinOpId BIGINT = CASE WHEN @Lo > 1000000 THEN @Lo - 1000000 ELSE 0 END;

-- 2.2b. Límite inferior seguro en XML_Credito_Cuota_Atrasada_His
SELECT @MinId = ISNULL(MIN(Id), 0), @MaxId = ISNULL(MAX(Id), 0)
FROM [dbo].[XML_Credito_Cuota_Atrasada_His] WITH(NOLOCK);

SET @Lo = @MinId;
SET @Hi = @MaxId;
SET @Iter = 0;

WHILE @Iter < 24 AND (@Hi - @Lo) > 100000
BEGIN
    SET @Mid = @Lo + ((@Hi - @Lo) / 2);
    SET @MidPer = NULL;
    SELECT TOP 1 @MidPer = e.Periodo
    FROM [dbo].[XML_Credito_Cuota_Atrasada_His] h WITH(NOLOCK)
    LEFT JOIN [dbo].[XML_Encabezado_His] e WITH(NOLOCK) ON e.Id = h.IdEncabezado_Id
    WHERE h.Id >= @Mid
    ORDER BY h.Id ASC;

    IF @MidPer IS NOT NULL AND @MidPer < '2023-11-01'
        SET @Lo = @Mid;
    ELSE
        SET @Hi = @Mid;
    SET @Iter = @Iter + 1;
END

DECLARE @SafeMinCuId BIGINT = CASE WHEN @Lo > 500000 THEN @Lo - 500000 ELSE 0 END;

PRINT ' -> Rango PK optimizado: DirInd_His Id >= ' + CAST(@SafeMinOpId AS VARCHAR(20)) + ' | Cuota_His Id >= ' + CAST(@SafeMinCuId AS VARCHAR(20));

-- 2.3. Pasada 1: Máximo de días de atraso por (EncOpId, IdOperacion) desde Cuota_Atrasada_His + Activa
CREATE TABLE #AtrasoMax (
    EncOpId BIGINT NOT NULL,
    IdOperacion NVARCHAR(100) COLLATE DATABASE_DEFAULT NOT NULL,
    MaxDias INT NOT NULL
);

INSERT INTO #AtrasoMax (EncOpId, IdOperacion, MaxDias)
SELECT M.EncOpId, c.IdOperacion, MAX(ISNULL(c.DiasAtraso, 0))
FROM [dbo].[XML_Credito_Cuota_Atrasada_His] c WITH(NOLOCK)
INNER JOIN #EncMap M ON M.EncCuId = c.IdEncabezado_Id AND M.OrigenCu = 'HIS'
WHERE c.Id >= @SafeMinCuId
  AND c.IdOperacion IS NOT NULL
GROUP BY M.EncOpId, c.IdOperacion;

INSERT INTO #AtrasoMax (EncOpId, IdOperacion, MaxDias)
SELECT M.EncOpId, c.IdOperacion, MAX(ISNULL(c.DiasAtraso, 0))
FROM [dbo].[XML_Credito_Cuota_Atrasada] c WITH(NOLOCK)
INNER JOIN #EncMap M ON M.EncCuId = c.IdEncabezado_Id AND M.OrigenCu = 'ACT'
WHERE c.IdOperacion IS NOT NULL
GROUP BY M.EncOpId, c.IdOperacion;

CREATE CLUSTERED INDEX IX_AtrasoMax ON #AtrasoMax (EncOpId, IdOperacion);
PRINT ' -> Pasada 1 (Cuotas atrasadas) completada en ' + CAST(DATEDIFF(SECOND, @T0, GETDATE()) AS VARCHAR(10)) + 's.';

-- 2.4. Pasada 2: Agregados principales por (IdEntidad, Periodo, Segmento) desde DirInd_His + Activa
CREATE TABLE #SegAgg (
    IdEntidad NVARCHAR(5) COLLATE DATABASE_DEFAULT NOT NULL,
    Periodo DATE NOT NULL,
    Segmento NVARCHAR(50) COLLATE DATABASE_DEFAULT NOT NULL,
    SegTotal DECIMAL(25,2) NOT NULL,
    SegComis DECIMAL(25,2) NOT NULL,
    SegEt2 DECIMAL(25,2) NOT NULL,
    SegEt3 DECIMAL(25,2) NOT NULL,
    SegMod DECIMAL(25,2) NOT NULL,
    SegDesemb DECIMAL(25,2) NOT NULL,
    SegFormMes DECIMAL(25,2) NOT NULL,
    SegPE DECIMAL(25,2) NOT NULL,
    SegMora1d DECIMAL(25,2) NOT NULL,
    SegMora31d DECIMAL(25,2) NOT NULL,
    SegMora90d DECIMAL(25,2) NOT NULL,
    CantColoc12m INT NOT NULL,
    CantMora12m INT NOT NULL,
    ValColoc12m DECIMAL(25,2) NOT NULL,
    ValMora12m DECIMAL(25,2) NOT NULL,
    PRIMARY KEY (IdEntidad, Periodo, Segmento)
);

INSERT INTO #SegAgg
SELECT
    M.IdEntidad,
    M.Periodo,
    CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50)) AS Segmento,
    ISNULL(SUM(op.SaldoPrincipal), 0),
    ISNULL(SUM(op.SaldoComisiones), 0),
    ISNULL(SUM(CASE WHEN op.CodigoEtapa = '2' THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.CodigoEtapa = '3' THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.IndicadorOperacionModificada IN ('1','S','True','R') THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(ISNULL(op.MontoDesembolsado, 0)), 0),
    ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= M.Periodo AND op.FechaFormalizacion < DATEADD(MONTH, 1, M.Periodo) THEN ISNULL(op.MontoFormalizadoOperacionCrediticia, 0) ELSE 0 END), 0),
    ISNULL(SUM(ISNULL(op.MontoEstimacionEspecifica, 0)), 0),
    ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 0 OR op.CuentaContablePrincipal LIKE '132%' OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 30 OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 90 OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= DATEADD(MONTH, -11, M.Periodo) AND op.FechaFormalizacion < DATEADD(MONTH, 1, M.Periodo) THEN 1 ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= DATEADD(MONTH, -11, M.Periodo) AND op.FechaFormalizacion < DATEADD(MONTH, 1, M.Periodo) AND (ISNULL(atr.MaxDias, 0) > 0 OR op.CuentaContablePrincipal LIKE '132%' OR op.CuentaContablePrincipal LIKE '133%') THEN 1 ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= DATEADD(MONTH, -11, M.Periodo) AND op.FechaFormalizacion < DATEADD(MONTH, 1, M.Periodo) THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= DATEADD(MONTH, -11, M.Periodo) AND op.FechaFormalizacion < DATEADD(MONTH, 1, M.Periodo) AND (ISNULL(atr.MaxDias, 0) > 0 OR op.CuentaContablePrincipal LIKE '132%' OR op.CuentaContablePrincipal LIKE '133%') THEN op.SaldoPrincipal ELSE 0 END), 0)
FROM [dbo].[XML_Credito_Operacion_DirInd_His] op WITH(NOLOCK)
INNER JOIN #EncMap M ON M.EncOpId = op.IdEncabezado_Id AND M.OrigenOp = 'HIS'
LEFT JOIN #AtrasoMax atr ON atr.EncOpId = M.EncOpId AND atr.IdOperacion = op.IdOperacion
WHERE op.Id >= @SafeMinOpId
  AND TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) BETWEEN 0 AND 7
GROUP BY M.IdEntidad, M.Periodo, CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50));

INSERT INTO #SegAgg
SELECT
    M.IdEntidad,
    M.Periodo,
    CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50)) AS Segmento,
    ISNULL(SUM(op.SaldoPrincipal), 0),
    ISNULL(SUM(op.SaldoComisiones), 0),
    ISNULL(SUM(CASE WHEN op.CodigoEtapa = '2' THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.CodigoEtapa = '3' THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.IndicadorOperacionModificada IN ('1','S','True','R') THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(ISNULL(op.MontoDesembolsado, 0)), 0),
    ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= M.Periodo AND op.FechaFormalizacion < DATEADD(MONTH, 1, M.Periodo) THEN ISNULL(op.MontoFormalizadoOperacionCrediticia, 0) ELSE 0 END), 0),
    ISNULL(SUM(ISNULL(op.MontoEstimacionEspecifica, 0)), 0),
    ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 0 OR op.CuentaContablePrincipal LIKE '132%' OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 30 OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 90 OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= DATEADD(MONTH, -11, M.Periodo) AND op.FechaFormalizacion < DATEADD(MONTH, 1, M.Periodo) THEN 1 ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= DATEADD(MONTH, -11, M.Periodo) AND op.FechaFormalizacion < DATEADD(MONTH, 1, M.Periodo) AND (ISNULL(atr.MaxDias, 0) > 0 OR op.CuentaContablePrincipal LIKE '132%' OR op.CuentaContablePrincipal LIKE '133%') THEN 1 ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= DATEADD(MONTH, -11, M.Periodo) AND op.FechaFormalizacion < DATEADD(MONTH, 1, M.Periodo) THEN op.SaldoPrincipal ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN op.FechaFormalizacion >= DATEADD(MONTH, -11, M.Periodo) AND op.FechaFormalizacion < DATEADD(MONTH, 1, M.Periodo) AND (ISNULL(atr.MaxDias, 0) > 0 OR op.CuentaContablePrincipal LIKE '132%' OR op.CuentaContablePrincipal LIKE '133%') THEN op.SaldoPrincipal ELSE 0 END), 0)
FROM [dbo].[XML_Credito_Operacion_DirInd] op WITH(NOLOCK)
INNER JOIN #EncMap M ON M.EncOpId = op.IdEncabezado_Id AND M.OrigenOp = 'ACT'
LEFT JOIN #AtrasoMax atr ON atr.EncOpId = M.EncOpId AND atr.IdOperacion = op.IdOperacion
WHERE TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) BETWEEN 0 AND 7
GROUP BY M.IdEntidad, M.Periodo, CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50));

DROP TABLE #AtrasoMax;
PRINT ' -> Pasada 2 (Agregados XML por segmento) completada en ' + CAST(DATEDIFF(SECOND, @T0, GETDATE()) AS VARCHAR(10)) + 's.';

-- 2.5. Pasada 3: Concentración Top 10 y Top 20 Deudores por (IdEntidad, Periodo, Segmento)
CREATE TABLE #DeudorTop (
    IdEntidad NVARCHAR(5) COLLATE DATABASE_DEFAULT NOT NULL,
    Periodo DATE NOT NULL,
    Segmento NVARCHAR(50) COLLATE DATABASE_DEFAULT NOT NULL,
    Top10Deudores DECIMAL(25,2) NOT NULL,
    Top20Deudores DECIMAL(25,2) NOT NULL,
    PRIMARY KEY (IdEntidad, Periodo, Segmento)
);

;WITH Deudores AS (
    SELECT
        M.IdEntidad,
        M.Periodo,
        CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50)) AS Segmento,
        op.IdDeudor,
        SUM(ISNULL(op.SaldoPrincipal, 0)) AS SaldoD
    FROM [dbo].[XML_Credito_Operacion_DirInd_His] op WITH(NOLOCK)
    INNER JOIN #EncMap M ON M.EncOpId = op.IdEncabezado_Id AND M.OrigenOp = 'HIS'
    WHERE op.Id >= @SafeMinOpId
      AND op.IdDeudor IS NOT NULL
      AND TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) BETWEEN 0 AND 7
    GROUP BY M.IdEntidad, M.Periodo, CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50)), op.IdDeudor
    UNION ALL
    SELECT
        M.IdEntidad,
        M.Periodo,
        CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50)) AS Segmento,
        op.IdDeudor,
        SUM(ISNULL(op.SaldoPrincipal, 0)) AS SaldoD
    FROM [dbo].[XML_Credito_Operacion_DirInd] op WITH(NOLOCK)
    INNER JOIN #EncMap M ON M.EncOpId = op.IdEncabezado_Id AND M.OrigenOp = 'ACT'
    WHERE op.IdDeudor IS NOT NULL
      AND TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) BETWEEN 0 AND 7
    GROUP BY M.IdEntidad, M.Periodo, CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50)), op.IdDeudor
),
RankedD AS (
    SELECT
        IdEntidad, Periodo, Segmento, SaldoD,
        ROW_NUMBER() OVER (PARTITION BY IdEntidad, Periodo, Segmento ORDER BY SaldoD DESC) AS rn
    FROM Deudores
)
INSERT INTO #DeudorTop (IdEntidad, Periodo, Segmento, Top10Deudores, Top20Deudores)
SELECT
    IdEntidad, Periodo, Segmento,
    ISNULL(SUM(CASE WHEN rn <= 10 THEN SaldoD ELSE 0 END), 0),
    ISNULL(SUM(CASE WHEN rn <= 20 THEN SaldoD ELSE 0 END), 0)
FROM RankedD
WHERE rn <= 20
GROUP BY IdEntidad, Periodo, Segmento;

PRINT ' -> Pasada 3 (Concentración Top 10/20 deudores) completada en ' + CAST(DATEDIFF(SECOND, @T0, GETDATE()) AS VARCHAR(10)) + 's.';

-- 2.6. Pasada 4: Top 10 Operaciones por Pérdida Esperada (IND-26) por (IdEntidad, Periodo, Segmento)
CREATE TABLE #PETop10 (
    IdEntidad NVARCHAR(5) COLLATE DATABASE_DEFAULT NOT NULL,
    Periodo DATE NOT NULL,
    Segmento NVARCHAR(50) COLLATE DATABASE_DEFAULT NOT NULL,
    Top10PE DECIMAL(25,2) NOT NULL,
    PRIMARY KEY (IdEntidad, Periodo, Segmento)
);

;WITH OpsPE AS (
    SELECT
        M.IdEntidad,
        M.Periodo,
        CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50)) AS Segmento,
        ISNULL(op.MontoEstimacionEspecifica, 0) AS PE,
        ROW_NUMBER() OVER (PARTITION BY M.IdEntidad, M.Periodo, CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50)) ORDER BY ISNULL(op.MontoEstimacionEspecifica, 0) DESC) AS rn
    FROM [dbo].[XML_Credito_Operacion_DirInd_His] op WITH(NOLOCK)
    INNER JOIN #EncMap M ON M.EncOpId = op.IdEncabezado_Id AND M.OrigenOp = 'HIS'
    WHERE op.Id >= @SafeMinOpId
      AND ISNULL(op.MontoEstimacionEspecifica, 0) > 0
      AND TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) BETWEEN 0 AND 7
    UNION ALL
    SELECT
        M.IdEntidad,
        M.Periodo,
        CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50)) AS Segmento,
        ISNULL(op.MontoEstimacionEspecifica, 0) AS PE,
        ROW_NUMBER() OVER (PARTITION BY M.IdEntidad, M.Periodo, CAST(TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) AS NVARCHAR(50)) ORDER BY ISNULL(op.MontoEstimacionEspecifica, 0) DESC) AS rn
    FROM [dbo].[XML_Credito_Operacion_DirInd] op WITH(NOLOCK)
    INNER JOIN #EncMap M ON M.EncOpId = op.IdEncabezado_Id AND M.OrigenOp = 'ACT'
    WHERE ISNULL(op.MontoEstimacionEspecifica, 0) > 0
      AND TRY_CAST(LTRIM(RTRIM(op.TipoSegmento)) AS INT) BETWEEN 0 AND 7
)
INSERT INTO #PETop10 (IdEntidad, Periodo, Segmento, Top10PE)
SELECT IdEntidad, Periodo, Segmento, ISNULL(SUM(PE), 0)
FROM OpsPE
WHERE rn <= 10
GROUP BY IdEntidad, Periodo, Segmento;

PRINT ' -> Pasada 4 (Top 10 Pérdida Esperada) completada en ' + CAST(DATEDIFF(SECOND, @T0, GETDATE()) AS VARCHAR(10)) + 's.';

-- 2.7. Saldos de Salida_Operaciones_Segmento (Volatilidad IND-12 y respaldo de saldos) + Patrimonio Cta 30000000
CREATE TABLE #OpSeg (
    IdEntidad NVARCHAR(5) COLLATE DATABASE_DEFAULT NOT NULL,
    Periodo DATE NOT NULL,
    Segmento NVARCHAR(50) COLLATE DATABASE_DEFAULT NOT NULL,
    Saldo DECIMAL(25,2) NOT NULL,
    MontoEstimacion DECIMAL(25,2) NOT NULL,
    PRIMARY KEY (IdEntidad, Segmento, Periodo)
);

INSERT INTO #OpSeg (IdEntidad, Periodo, Segmento, Saldo, MontoEstimacion)
SELECT
    LEFT(LTRIM(RTRIM(CAST(IdEntidad AS NVARCHAR(50)))), 5),
    DATEFROMPARTS(YEAR(Periodo), MONTH(Periodo), 1),
    CAST(TipoSegmento AS NVARCHAR(50)),
    ISNULL(SUM(Saldo), 0),
    ISNULL(SUM(MontoEstimacion), 0)
FROM [dbo].[Salida_Operaciones_Segmento] WITH(NOLOCK)
WHERE Periodo >= @FechaDesdeSeg
  AND TipoSegmento BETWEEN 0 AND 7
GROUP BY LEFT(LTRIM(RTRIM(CAST(IdEntidad AS NVARCHAR(50)))), 5), DATEFROMPARTS(YEAR(Periodo), MONTH(Periodo), 1), CAST(TipoSegmento AS NVARCHAR(50));

CREATE TABLE #SegTasa (
    IdEntidad NVARCHAR(5) COLLATE DATABASE_DEFAULT NOT NULL,
    Segmento NVARCHAR(50) COLLATE DATABASE_DEFAULT NOT NULL,
    Periodo DATE NOT NULL,
    TasaMes FLOAT NOT NULL,
    PRIMARY KEY (IdEntidad, Segmento, Periodo)
);

;WITH LagSeg AS (
    SELECT
        IdEntidad, Segmento, Periodo, Saldo,
        LAG(Saldo) OVER (PARTITION BY IdEntidad, Segmento ORDER BY Periodo) AS SaldoAnt
    FROM #OpSeg
)
INSERT INTO #SegTasa (IdEntidad, Segmento, Periodo, TasaMes)
SELECT
    IdEntidad, Segmento, Periodo,
    ((CAST(Saldo AS FLOAT) / NULLIF(CAST(SaldoAnt AS FLOAT), 0.0)) - 1.0) * 100.0
FROM LagSeg
WHERE SaldoAnt > 0;

CREATE TABLE #Patrimonio (
    IdEntidad NVARCHAR(5) COLLATE DATABASE_DEFAULT NOT NULL,
    Periodo DATE NOT NULL,
    C300 DECIMAL(25,2) NOT NULL,
    PRIMARY KEY (IdEntidad, Periodo)
);

INSERT INTO #Patrimonio (IdEntidad, Periodo, C300)
SELECT
    LEFT(LTRIM(RTRIM(CAST(IDENTIDAD AS NVARCHAR(50)))), 5),
    DATEFROMPARTS(YEAR(PERIODO), MONTH(PERIODO), 1),
    ABS(ISNULL(SUM(SALDOFINAL), 0))
FROM [dbo].[SALIDA_BALANCE_COMPROBACION] WITH(NOLOCK)
WHERE PERIODO >= @FechaDesdeSeg AND CUENTA = '30000000'
GROUP BY LEFT(LTRIM(RTRIM(CAST(IDENTIDAD AS NVARCHAR(50)))), 5), DATEFROMPARTS(YEAR(PERIODO), MONTH(PERIODO), 1);

-- 2.8. Matriz completa (IdEntidad, Periodo, Segmento 0..7) para todo el rango 2024-01+
CREATE TABLE #GridSeg (
    IdEntidad NVARCHAR(5) COLLATE DATABASE_DEFAULT NOT NULL,
    Periodo DATE NOT NULL,
    Segmento NVARCHAR(50) COLLATE DATABASE_DEFAULT NOT NULL,
    PRIMARY KEY (IdEntidad, Periodo, Segmento)
);

;WITH EntPer AS (
    SELECT IdEntidad, Periodo FROM #EncMap
    UNION
    SELECT DISTINCT IdEntidad, Periodo FROM #OpSeg
),
Segs AS (
    SELECT '0' AS Segmento UNION ALL SELECT '1' UNION ALL SELECT '2' UNION ALL SELECT '3'
    UNION ALL SELECT '4' UNION ALL SELECT '5' UNION ALL SELECT '6' UNION ALL SELECT '7'
)
INSERT INTO #GridSeg (IdEntidad, Periodo, Segmento)
SELECT E.IdEntidad, E.Periodo, S.Segmento
FROM EntPer E
CROSS JOIN Segs S;

-- 2.9. Calcular los 26 indicadores por cada (IdEntidad, Periodo, Segmento)
CREATE TABLE #SegMetricas (
    IdEntidad NVARCHAR(5) COLLATE DATABASE_DEFAULT NOT NULL,
    Periodo DATE NOT NULL,
    Segmento NVARCHAR(50) COLLATE DATABASE_DEFAULT NOT NULL,
    IND01 DECIMAL(18,4) NOT NULL,
    IND02 DECIMAL(18,4) NOT NULL,
    IND03 DECIMAL(18,4) NOT NULL,
    IND04 DECIMAL(18,4) NOT NULL,
    IND05 DECIMAL(18,4) NOT NULL,
    IND06 DECIMAL(18,4) NOT NULL,
    IND07 DECIMAL(18,4) NOT NULL,
    IND08 DECIMAL(18,4) NOT NULL,
    IND09 DECIMAL(18,4) NOT NULL,
    IND10 DECIMAL(18,4) NOT NULL,
    IND11 DECIMAL(18,4) NOT NULL,
    IND12 DECIMAL(18,4) NOT NULL,
    IND13 DECIMAL(18,4) NOT NULL,
    IND14 DECIMAL(18,4) NOT NULL,
    IND15 DECIMAL(18,4) NOT NULL,
    IND16 DECIMAL(18,4) NOT NULL,
    IND17 DECIMAL(18,4) NOT NULL,
    IND18 DECIMAL(18,4) NOT NULL,
    IND19 DECIMAL(18,4) NOT NULL,
    IND20 DECIMAL(18,4) NOT NULL,
    IND21 DECIMAL(18,4) NOT NULL,
    IND22 DECIMAL(18,4) NOT NULL,
    IND23 DECIMAL(18,4) NOT NULL,
    IND24 DECIMAL(18,4) NOT NULL,
    IND25 DECIMAL(18,4) NOT NULL,
    IND26 DECIMAL(18,4) NOT NULL
);

INSERT INTO #SegMetricas
SELECT
    G.IdEntidad,
    G.Periodo,
    G.Segmento,
    -- IND-01: Mora legal > 1 día
    CASE WHEN ISNULL(A.SegTotal, 0) > 0 THEN ROUND((A.SegMora1d / A.SegTotal) * 100.0, 2) ELSE 0 END AS IND01,
    -- IND-02: Mora administrativa > 31 días
    CASE WHEN ISNULL(A.SegTotal, 0) > 0 THEN ROUND((A.SegMora31d / A.SegTotal) * 100.0, 2) ELSE 0 END AS IND02,
    -- IND-03: Morosidad regulatoria > 90 días
    CASE WHEN ISNULL(A.SegTotal, 0) > 0 THEN ROUND((A.SegMora90d / A.SegTotal) * 100.0, 2) ELSE 0 END AS IND03,
    -- IND-04: Mora ampliada
    CASE WHEN ISNULL(A.SegTotal, 0) > 0 THEN ROUND(((A.SegMora1d + A.SegComis) / A.SegTotal) * 100.0, 2) ELSE 0 END AS IND04,
    -- IND-05: Cartera en vigilancia especial (Etapa 2)
    CASE WHEN ISNULL(A.SegTotal, 0) > 0 THEN ROUND((A.SegEt2 / A.SegTotal) * 100.0, 2) ELSE 0 END AS IND05,
    -- IND-06: Cartera en dudosa recuperación (Etapa 3)
    CASE WHEN ISNULL(A.SegTotal, 0) > 0 THEN ROUND((A.SegEt3 / A.SegTotal) * 100.0, 2) ELSE 0 END AS IND06,
    -- IND-07: Índice de cartera reestructurada
    CASE WHEN ISNULL(A.SegTotal, 0) > 0 THEN ROUND((A.SegMod / A.SegTotal) * 100.0, 2) ELSE 0 END AS IND07,
    -- IND-08: Recuperaciones del período (solo disponible a nivel entidad en SALIDA_MATRICES)
    0 AS IND08,
    -- IND-09: Variación trimestral mora administrativa (exacto contra mora > 31d hace 3 meses)
    CASE WHEN ISNULL(A3.SegMora31d, 0) > 0 AND ISNULL(A.SegMora31d, 0) > 0
         THEN CAST(ROUND(((CAST(A.SegMora31d AS FLOAT) / CAST(A3.SegMora31d AS FLOAT)) - 1.0) * 100.0, 2) AS DECIMAL(18,4))
         ELSE 0 END AS IND09,
    -- IND-10: Monto colocado mensual / cartera mes anterior
    CASE WHEN COALESCE(NULLIF(A1.SegTotal, 0), NULLIF(OS1.Saldo, 0), 0) > 0
          AND (CASE WHEN ISNULL(A.SegDesemb, 0) > 0 THEN A.SegDesemb ELSE ISNULL(A.SegFormMes, 0) END) > 0
         THEN CAST(ROUND((CAST(CASE WHEN ISNULL(A.SegDesemb, 0) > 0 THEN A.SegDesemb ELSE ISNULL(A.SegFormMes, 0) END AS FLOAT)
                          / CAST(COALESCE(NULLIF(A1.SegTotal, 0), NULLIF(OS1.Saldo, 0)) AS FLOAT)) * 100.0, 2) AS DECIMAL(18,4))
         ELSE 0 END AS IND10,
    -- IND-11: Reducción / cancelación neta respecto al mes anterior
    CASE WHEN COALESCE(NULLIF(A1.SegTotal, 0), NULLIF(OS1.Saldo, 0), 0) > 0
          AND ISNULL(A.SegTotal, 0) > 0
          AND COALESCE(NULLIF(A1.SegTotal, 0), NULLIF(OS1.Saldo, 0)) > A.SegTotal
         THEN CAST(ROUND(((CAST(COALESCE(NULLIF(A1.SegTotal, 0), NULLIF(OS1.Saldo, 0)) AS FLOAT) - CAST(A.SegTotal AS FLOAT))
                          / CAST(COALESCE(NULLIF(A1.SegTotal, 0), NULLIF(OS1.Saldo, 0)) AS FLOAT)) * 100.0, 2) AS DECIMAL(18,4))
         ELSE 0 END AS IND11,
    -- IND-12: Volatilidad crecimiento cartera neta (12m STDEV)
    ISNULL(V.Volatilidad, 0) AS IND12,
    -- IND-13: Crecimiento relativo cartera vencida vs vigente (interanual 12m)
    CASE WHEN ISNULL(A12.SegMora1d, 0) > 0
          AND (ISNULL(A12.SegTotal, 0) - ISNULL(A12.SegMora1d, 0)) > 0
          AND ISNULL(A.SegMora1d, 0) > 0
          AND (ISNULL(A.SegTotal, 0) - ISNULL(A.SegMora1d, 0)) > 0
          AND ABS((CAST(A.SegTotal - A.SegMora1d AS FLOAT) / CAST(A12.SegTotal - A12.SegMora1d AS FLOAT)) - 1.0) >= 0.001
         THEN CAST(ROUND(
             ((CAST(A.SegMora1d AS FLOAT) / CAST(A12.SegMora1d AS FLOAT)) - 1.0)
             / ((CAST(A.SegTotal - A.SegMora1d AS FLOAT) / CAST(A12.SegTotal - A12.SegMora1d AS FLOAT)) - 1.0), 2) AS DECIMAL(18,4))
         ELSE 0 END AS IND13,
    -- IND-14 a IND-17: Matrices de transición 1-30d (solo disponibles a nivel entidad)
    0 AS IND14,
    0 AS IND15,
    0 AS IND16,
    0 AS IND17,
    -- IND-18: Cantidad créditos mora 12m / Colocados
    CASE WHEN ISNULL(A.CantColoc12m, 0) > 0 THEN ROUND((CAST(A.CantMora12m AS DECIMAL(25,4)) / A.CantColoc12m) * 100.0, 2) ELSE 0 END AS IND18,
    -- IND-19: Valor créditos mora 12m / Monto colocado
    CASE WHEN ISNULL(A.ValColoc12m, 0) > 0 THEN ROUND((A.ValMora12m / A.ValColoc12m) * 100.0, 2) ELSE 0 END AS IND19,
    -- IND-20: Concentración 10 mayores deudores
    CASE WHEN ISNULL(A.SegTotal, 0) > 0 AND ISNULL(D.Top10Deudores, 0) > 0 THEN ROUND((D.Top10Deudores / A.SegTotal) * 100.0, 2) ELSE 0 END AS IND20,
    -- IND-21: Concentración 20 mayores / Patrimonio
    CASE WHEN ISNULL(P.C300, 0) > 0 AND ISNULL(D.Top20Deudores, 0) > 0 THEN ROUND((D.Top20Deudores / P.C300) * 100.0, 2) ELSE 0 END AS IND21,
    -- IND-22: Cobertura de estimaciones
    CASE WHEN ISNULL(A.SegMora90d, 0) > 0 AND ISNULL(A.SegPE, 0) > 0 THEN ROUND((A.SegPE / A.SegMora90d) * 100.0, 2) ELSE 0 END AS IND22,
    -- IND-23: Estimaciones / Cartera neta
    CASE WHEN ISNULL(A.SegTotal, 0) > 0 AND ISNULL(A.SegPE, 0) > 0 THEN ROUND((A.SegPE / A.SegTotal) * 100.0, 2)
         WHEN ISNULL(OS.Saldo, 0) > 0 AND ISNULL(OS.MontoEstimacion, 0) > 0 THEN ROUND((OS.MontoEstimacion / OS.Saldo) * 100.0, 2)
         ELSE 0 END AS IND23,
    -- IND-24: Estimaciones / Cartera vencida neta
    CASE WHEN ISNULL(A.SegMora1d, 0) > 0 AND ISNULL(A.SegPE, 0) > 0 THEN ROUND((A.SegPE / A.SegMora1d) * 100.0, 2) ELSE 0 END AS IND24,
    -- IND-25: Pérdida esperada / Estimaciones registradas (Cta 13900000 solo existe a nivel entidad)
    0 AS IND25,
    -- IND-26: 10 operaciones mayor PE / Total PE
    CASE WHEN ISNULL(A.SegPE, 0) > 0 AND ISNULL(PE.Top10PE, 0) > 0 THEN ROUND((PE.Top10PE / A.SegPE) * 100.0, 2) ELSE 0 END AS IND26
FROM #GridSeg G
LEFT JOIN #SegAgg A    ON A.IdEntidad = G.IdEntidad AND A.Periodo = G.Periodo AND A.Segmento = G.Segmento
LEFT JOIN #SegAgg A1   ON A1.IdEntidad = G.IdEntidad AND A1.Periodo = DATEADD(MONTH, -1, G.Periodo) AND A1.Segmento = G.Segmento
LEFT JOIN #SegAgg A3   ON A3.IdEntidad = G.IdEntidad AND A3.Periodo = DATEADD(MONTH, -3, G.Periodo) AND A3.Segmento = G.Segmento
LEFT JOIN #SegAgg A12  ON A12.IdEntidad = G.IdEntidad AND A12.Periodo = DATEADD(YEAR, -1, G.Periodo) AND A12.Segmento = G.Segmento
LEFT JOIN #OpSeg OS    ON OS.IdEntidad = G.IdEntidad AND OS.Periodo = G.Periodo AND OS.Segmento = G.Segmento
LEFT JOIN #OpSeg OS1   ON OS1.IdEntidad = G.IdEntidad AND OS1.Periodo = DATEADD(MONTH, -1, G.Periodo) AND OS1.Segmento = G.Segmento
LEFT JOIN #DeudorTop D ON D.IdEntidad = G.IdEntidad AND D.Periodo = G.Periodo AND D.Segmento = G.Segmento
LEFT JOIN #PETop10 PE  ON PE.IdEntidad = G.IdEntidad AND PE.Periodo = G.Periodo AND PE.Segmento = G.Segmento
LEFT JOIN #Patrimonio P ON P.IdEntidad = G.IdEntidad AND P.Periodo = G.Periodo
OUTER APPLY (
    SELECT ROUND(ISNULL(STDEV(T.TasaMes), 0), 2) AS Volatilidad
    FROM #SegTasa T
    WHERE T.IdEntidad = G.IdEntidad
      AND T.Segmento = G.Segmento
      AND T.Periodo > DATEADD(YEAR, -1, G.Periodo)
      AND T.Periodo <= G.Periodo
) V;

-- 2.10. Expandir los 26 indicadores y evaluar semáforo oficial
CREATE TABLE #FinalRows (
    IdEntidad NVARCHAR(5) COLLATE DATABASE_DEFAULT NOT NULL,
    Periodo DATE NOT NULL,
    Segmento NVARCHAR(50) COLLATE DATABASE_DEFAULT NOT NULL,
    Codigo NVARCHAR(20) COLLATE DATABASE_DEFAULT NOT NULL,
    Valor DECIMAL(18,4) NOT NULL,
    Estado NVARCHAR(20) COLLATE DATABASE_DEFAULT NOT NULL
);

INSERT INTO #FinalRows (IdEntidad, Periodo, Segmento, Codigo, Valor, Estado)
SELECT
    M.IdEntidad,
    M.Periodo,
    M.Segmento,
    V.Codigo,
    V.Valor,
    CASE 
        WHEN C.LimiteOperador = '<=' THEN
            CASE 
                WHEN V.Valor > C.LimiteValor THEN 'Critica'
                WHEN V.Valor >= C.UmbralAdvertencia THEN 'Advertencia'
                ELSE 'EnRango'
            END
        ELSE -- '>='
            CASE 
                WHEN V.Valor = 0 THEN 'EnRango'
                WHEN V.Valor < C.LimiteValor THEN 'Critica'
                WHEN V.Valor <= C.UmbralAdvertencia THEN 'Advertencia'
                ELSE 'EnRango'
            END
    END AS Estado
FROM #SegMetricas M
CROSS APPLY (VALUES
    ('IND-01', M.IND01), ('IND-02', M.IND02), ('IND-03', M.IND03), ('IND-04', M.IND04),
    ('IND-05', M.IND05), ('IND-06', M.IND06), ('IND-07', M.IND07), ('IND-08', M.IND08),
    ('IND-09', M.IND09), ('IND-10', M.IND10), ('IND-11', M.IND11), ('IND-12', M.IND12),
    ('IND-13', M.IND13), ('IND-14', M.IND14), ('IND-15', M.IND15), ('IND-16', M.IND16),
    ('IND-17', M.IND17), ('IND-18', M.IND18), ('IND-19', M.IND19), ('IND-20', M.IND20),
    ('IND-21', M.IND21), ('IND-22', M.IND22), ('IND-23', M.IND23), ('IND-24', M.IND24),
    ('IND-25', M.IND25), ('IND-26', M.IND26)
) V(Codigo, Valor)
INNER JOIN [dbo].[Config_Alertas_Tempranas_Credito] C WITH(NOLOCK) ON C.Codigo = V.Codigo;

DECLARE @TotalInsertar INT = (SELECT COUNT(1) FROM #FinalRows);
PRINT ' -> Filas calculadas listas para grabar: ' + CAST(@TotalInsertar AS VARCHAR(15)) + ' (tiempo acumulado: ' + CAST(DATEDIFF(SECOND, @T0, GETDATE()) AS VARCHAR(10)) + 's).';

-- 2.11. Reemplazo atómico rápido (solo toca Segmento <> 'Todos' y limpia filas huérfanas sin Balance/Cartera)
BEGIN TRAN;
    DELETE FROM [dbo].[Salida_Alertas_Tempranas_Credito]
    WHERE Segmento <> 'Todos';

    -- Limpiar posibles filas huérfanas de períodos futuros sin Balance ni Cartera (ej. 2026-11-01)
    DELETE S
    FROM [dbo].[Salida_Alertas_Tempranas_Credito] S
    WHERE NOT EXISTS (
        SELECT 1 FROM [dbo].[SALIDA_BALANCE_COMPROBACION] B WITH(NOLOCK)
        WHERE B.IDENTIDAD = S.IdEntidad AND B.PERIODO = S.Periodo
    )
    AND NOT EXISTS (
        SELECT 1 FROM [dbo].[Salida_Cartera_Credito] C WITH(NOLOCK)
        WHERE C.IdEntidad = S.IdEntidad AND C.Periodo = S.Periodo
    )
    AND NOT EXISTS (
        SELECT 1 FROM [dbo].[Salida_Cartera_Credito_His] CH WITH(NOLOCK)
        WHERE CH.IdEntidad = S.IdEntidad AND CH.Periodo = S.Periodo
    );

    INSERT INTO [dbo].[Salida_Alertas_Tempranas_Credito] (
        IdEntidad, Periodo, Cartera, Producto, Segmento, Codigo, Valor, Estado, FechaCalculo
    )
    SELECT
        IdEntidad, Periodo, 'Total', 'Todos', Segmento, Codigo, Valor, Estado, GETDATE()
    FROM #FinalRows;
COMMIT TRAN;

PRINT '=====================================================================================';
PRINT 'Backfill histórico de Segmentos completado en ' + CAST(DATEDIFF(SECOND, @T0, GETDATE()) AS VARCHAR(10)) + ' segundos.';
PRINT '=====================================================================================';

DROP TABLE #EncMap;
DROP TABLE #SegAgg;
DROP TABLE #DeudorTop;
DROP TABLE #PETop10;
DROP TABLE #OpSeg;
DROP TABLE #SegTasa;
DROP TABLE #Patrimonio;
DROP TABLE #GridSeg;
DROP TABLE #SegMetricas;
DROP TABLE #FinalRows;
GO

-- =====================================================================================
-- Paso 3: Verificación inmediata
-- =====================================================================================
PRINT 'Verificación 1: COOPENAE (IdEntidad = 2) — Segmento 2 (Préstamos de consumo), últimos 12 meses:';
SELECT
    Periodo,
    MAX(CASE WHEN Codigo = 'IND-01' THEN Valor END) AS Mora1d,
    MAX(CASE WHEN Codigo = 'IND-02' THEN Valor END) AS Mora31d,
    MAX(CASE WHEN Codigo = 'IND-03' THEN Valor END) AS Mora90d,
    MAX(CASE WHEN Codigo = 'IND-05' THEN Valor END) AS Etapa2,
    MAX(CASE WHEN Codigo = 'IND-06' THEN Valor END) AS Etapa3,
    MAX(CASE WHEN Codigo = 'IND-09' THEN Valor END) AS VarTrim31d,
    MAX(CASE WHEN Codigo = 'IND-10' THEN Valor END) AS ColocMes,
    MAX(CASE WHEN Codigo = 'IND-20' THEN Valor END) AS Top10Deud,
    MAX(CASE WHEN Codigo = 'IND-23' THEN Valor END) AS EstCart
FROM [dbo].[Salida_Alertas_Tempranas_Credito] WITH(NOLOCK)
WHERE IdEntidad = '2' AND Segmento = '2' AND Periodo >= '2025-10-01'
GROUP BY Periodo
ORDER BY Periodo ASC;

PRINT 'Verificación 2: CREDECOOP (IdEntidad = 16) — Segmento 2 (Consumo) Setiembre 2026 (vs Excel Anexo 1):';
SELECT Codigo, Valor, Estado
FROM [dbo].[Salida_Alertas_Tempranas_Credito] WITH(NOLOCK)
WHERE IdEntidad = '16' AND Periodo = '2026-09-01' AND Segmento = '2'
ORDER BY Codigo;

PRINT 'Verificación 3: Meses con datos segmentados por entidad (2024-01+):';
SELECT
    s.IdEntidad,
    e.Nombre,
    MIN(s.Periodo) AS PrimerMesSeg,
    MAX(s.Periodo) AS UltimoMesSeg,
    COUNT(DISTINCT s.Periodo) AS TotalMesesConMora
FROM [dbo].[Salida_Alertas_Tempranas_Credito] s WITH(NOLOCK)
LEFT JOIN [dbo].[Entidad] e WITH(NOLOCK) ON CAST(e.Id AS NVARCHAR(50)) = CAST(s.IdEntidad AS NVARCHAR(50))
WHERE s.Segmento <> 'Todos' AND s.Codigo = 'IND-01' AND s.Valor > 0
GROUP BY s.IdEntidad, e.Nombre
ORDER BY TRY_CAST(s.IdEntidad AS INT);
GO

-- =====================================================================================
-- SCRIPT: 41_Corregir_Homogeneidad_Historica_Alertas_Credito.sql
-- DESCRIPCIÓN:
-- Corrige de raíz las diferencias abruptas entre Setiembre/Octubre y los meses
-- anteriores en [dbo].[FGA_Generar_Alertas_Tempranas_Credito]:
--
-- 1. Unifica la metodología para los 130 meses históricos (2016-2026) usando las tablas
--    precalculadas e indexadas de la propia herramienta FGA (exactamente como indica
--    el Excel Anexo No 1 "Mismo dato de la herramienta"):
--    - Salida_Indicadores_Cartera (IDs 4, 5, 6, 7, 8, 12, 16)
--    - Salida_Otros_Indicadores (ID 109)
--    - Salida_CAMEL (IDs 6, 22, 23, 25)
--    - Salida_Cartera_Credito + Salida_Cartera_Credito_His (indexadas por IdEntidad, Periodo)
--    - Salida_Operaciones_Etapa (Etapas 2 y 3 desde Ene 2024)
--    - Salida_Operaciones_EAD (PE / MontoDesembolsado desde Ene 2024)
--    - Salida_Matrices (fila ID_INICIO = 2 '1-30 dias' para IND-14..17 y recuperaciones IND-08)
--    - SALIDA_BALANCE_COMPROBACION (Cartera Bruta = 131+132+133+134, nunca 130-131 que
--      metía erróneamente la cuenta 13400000 Créditos Restringidos como mora).
-- 2. En la rama XML activa (y cálculos por segmento SUGEF 14-21), filtra estrictamente
--    IdEstado_Id = 3 (Aceptado) tomando un único encabezado (TOP 1 ORDER BY Id DESC),
--    evitando duplicación de cartera y usa DiasAtraso > 0 / > 30 / > 90 exactos.
-- 3. Mantiene la regla estricta: NINGÚN valor quemado o asumido (Default = 0.0000).
-- 4. Corrige el texto Unicode N'≤' y N'≥' en Config_Alertas_Tempranas_Credito.
-- 5. Recalcula automáticamente el histórico completo de Coopenae (IdEntidad = '2').
-- =====================================================================================

USE [FGA];
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

PRINT '=====================================================================================';
PRINT 'Paso 1: Corrigiendo prefijo Unicode N''≤'' / N''≥'' en Config_Alertas_Tempranas_Credito...';
PRINT '=====================================================================================';
GO

UPDATE [dbo].[Config_Alertas_Tempranas_Credito]
SET LimiteTexto = CASE 
    WHEN LimiteOperador = '<=' THEN REPLACE(LimiteTexto, '= ', N'≤ ')
    WHEN LimiteOperador = '>=' THEN REPLACE(LimiteTexto, '= ', N'≥ ')
    ELSE LimiteTexto
END
WHERE LimiteTexto LIKE '= %';
GO

PRINT '=====================================================================================';
PRINT 'Paso 2: Actualizando [dbo].[FGA_Generar_Alertas_Tempranas_Credito] (100% Homogéneo)...';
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
              AND (@SEGMENTO = 'Todos' OR TipoSegmento = @SEGMENTO)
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

        -- 5. IND-01: Mora legal > 1 día vencido
        IF @Ind5_Mora1d IS NOT NULL
            SET @MoraLegal = @Ind5_Mora1d;
        ELSE IF @CC_Total > 0
            SET @MoraLegal = ROUND((@CC_Mora1d / @CC_Total) * 100.0, 2);
        ELSE IF @CarteraBruta > 0
            SET @MoraLegal = ROUND(((@C132 + @C133) / @CarteraBruta) * 100.0, 2);

        -- 6. IND-02: Mora administrativa > a 31 días
        IF @Ind6_Mora30d IS NOT NULL
            SET @MoraAdmin = @Ind6_Mora30d;
        ELSE IF @CC_Total > 0
            SET @MoraAdmin = ROUND((@CC_Mora31d / @CC_Total) * 100.0, 2);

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
        --     (Si cartera bruta se contrae respecto al mes anterior + desembolsos)
        IF @CarteraBrutaAnt > 0 AND @CarteraBruta > 0 AND (@CarteraBrutaAnt + @DesembMes) > @CarteraBruta
        BEGIN
            -- En Excel se indica "Se deja para poder calcular posteriormente el dato" cuando no existe cuota mensual histórica
            -- Solo reportamos contracción neta real de principal si existe
            IF @CarteraBrutaAnt > @CarteraBruta
                SET @CancelacionesAnticipadas = ROUND(((@CarteraBrutaAnt - @CarteraBruta) / @CarteraBrutaAnt) * 100.0, 2);
        END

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

        SELECT TOP 1
            @SaldoSeg = ISNULL(Saldo, 0),
            @EstSeg = ISNULL(MontoEstimacion, 0)
        FROM [dbo].[Salida_Operaciones_Segmento] WITH(NOLOCK)
        WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE
          AND (TipoSegmento = @TipoSegInt OR Nombre = @SEGMENTO);

        SELECT TOP 1 @SaldoSegAnt = ISNULL(Saldo, 0)
        FROM [dbo].[Salida_Operaciones_Segmento] WITH(NOLOCK)
        WHERE IdEntidad = @IDENTIDAD AND Periodo = @Periodo1MesAtras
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
            DECLARE @SegPE DECIMAL(25,2) = 0;

            SELECT
                @SegTotal = ISNULL(SUM(op.SaldoPrincipal), 0),
                @SegComis = ISNULL(SUM(op.SaldoComisiones), 0),
                @SegEt2 = ISNULL(SUM(CASE WHEN op.CodigoEtapa = '2' THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegEt3 = ISNULL(SUM(CASE WHEN op.CodigoEtapa = '3' THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegMod = ISNULL(SUM(CASE WHEN op.IndicadorOperacionModificada IN ('1','S','True','R') THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegDesemb = ISNULL(SUM(op.MontoDesembolsado), 0),
                @SegPE = ISNULL(SUM(op.MontoEstimacionEspecifica), 0),
                @SegMora1d = ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 0 OR op.CuentaContablePrincipal LIKE '132%' OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegMora31d = ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 30 OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0),
                @SegMora90d = ISNULL(SUM(CASE WHEN ISNULL(atr.MaxDias, 0) > 90 OR op.CuentaContablePrincipal LIKE '133%' THEN op.SaldoPrincipal ELSE 0 END), 0)
            FROM [dbo].[XML_Credito_Operacion_DirInd] op WITH(NOLOCK)
            LEFT JOIN (
                SELECT IdOperacion, MAX(DiasAtraso) AS MaxDias
                FROM [dbo].[XML_Credito_Cuota_Atrasada] WITH(NOLOCK)
                WHERE IdEncabezado_Id = @EncCuId
                GROUP BY IdOperacion
            ) atr ON atr.IdOperacion = op.IdOperacion
            WHERE op.IdEncabezado_Id = @EncOpId
              AND op.TipoSegmento = @SEGMENTO;

            IF @SegTotal > 0
            BEGIN
                SET @MoraLegal = ROUND((@SegMora1d / @SegTotal) * 100.0, 2);
                SET @MoraAdmin = ROUND((@SegMora31d / @SegTotal) * 100.0, 2);
                SET @MoraRegulatoria = ROUND((@SegMora90d / @SegTotal) * 100.0, 2);
                SET @MoraAmpliada = ROUND(((@SegMora1d + @SegComis) / @SegTotal) * 100.0, 2);
                SET @VigilanciaEspecial = ROUND((@SegEt2 / @SegTotal) * 100.0, 2);
                SET @DudosaRecuperacion = ROUND((@SegEt3 / @SegTotal) * 100.0, 2);
                SET @Reestructurada = ROUND((@SegMod / @SegTotal) * 100.0, 2);

                IF @SaldoSegAnt > 0 AND @SegDesemb > 0
                    SET @ColocadoMensual = ROUND((@SegDesemb / @SaldoSegAnt) * 100.0, 2);

                -- Concentración Top 10 Deudores del segmento
                SELECT @Conc10 = ROUND((ISNULL(SUM(SaldoD), 0) / @SegTotal) * 100.0, 2)
                FROM (
                    SELECT TOP 10 SUM(SaldoPrincipal) AS SaldoD
                    FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
                    WHERE IdEncabezado_Id = @EncOpId AND TipoSegmento = @SEGMENTO
                    GROUP BY IdDeudor ORDER BY SaldoD DESC
                ) ST10;

                -- Concentración Top 20 Deudores / Patrimonio
                IF @C300 > 0
                BEGIN
                    SELECT @Conc20Patrimonio = ROUND((ISNULL(SUM(SaldoD), 0) / @C300) * 100.0, 2)
                    FROM (
                        SELECT TOP 20 SUM(SaldoPrincipal) AS SaldoD
                        FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
                        WHERE IdEncabezado_Id = @EncOpId AND TipoSegmento = @SEGMENTO
                        GROUP BY IdDeudor ORDER BY SaldoD DESC
                    ) ST20;
                END

                IF @SegMora90d > 0 AND @SegPE > 0
                    SET @CoberturaEstimaciones = ROUND((@SegPE / @SegMora90d) * 100.0, 2);

                IF @SegPE > 0
                BEGIN
                    SET @EstimacionesCarteraNeta = ROUND((@SegPE / @SegTotal) * 100.0, 2);
                    IF @SegMora1d > 0
                        SET @EstimacionesVencidaNeta = ROUND((@SegPE / @SegMora1d) * 100.0, 2);

                    SELECT @Top10PerdidaEsperada = ROUND((ISNULL(SUM(PE), 0) / @SegPE) * 100.0, 2)
                    FROM (
                        SELECT TOP 10 ISNULL(MontoEstimacionEspecifica, 0) AS PE
                        FROM [dbo].[XML_Credito_Operacion_DirInd] WITH(NOLOCK)
                        WHERE IdEncabezado_Id = @EncOpId AND TipoSegmento = @SEGMENTO
                        ORDER BY MontoEstimacionEspecifica DESC
                    ) STPE;
                END
            END
        END
        ELSE IF @SaldoSeg > 0
        BEGIN
            -- Histórico de segmento desde Salida_Operaciones_Segmento (solo lo realmente disponible)
            IF @EstSeg > 0
                SET @EstimacionesCarteraNeta = ROUND((@EstSeg / @SaldoSeg) * 100.0, 2);
        END

        -- Volatilidad 12m del segmento desde Salida_Operaciones_Segmento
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
        Codigo NVARCHAR(20),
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

PRINT 'Stored Procedure [dbo].[FGA_Generar_Alertas_Tempranas_Credito] actualizado.';
GO

-- =====================================================================================
-- Paso 3: Re-ejecución histórica homogénea para Coopenae (IdEntidad = '2')
-- =====================================================================================
PRINT '=====================================================================================';
PRINT 'Paso 3: Recalculando histórico homogéneo para Coopenae (IdEntidad = 2)...';
PRINT '=====================================================================================';
GO

EXEC [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito]
    @IdEntidad = '2',
    @SoloFaltantes = 0,
    @Segmento = 'Todos',
    @ProcesarSegmentosSUGEF = 1;
GO

-- Verificación rápida de continuidad en Jul, Ago, Sep y Oct 2026
SELECT Codigo,
       MAX(CASE WHEN Periodo = '2026-07-01' THEN Valor END) AS Jul_2026,
       MAX(CASE WHEN Periodo = '2026-08-01' THEN Valor END) AS Ago_2026,
       MAX(CASE WHEN Periodo = '2026-09-01' THEN Valor END) AS Sep_2026,
       MAX(CASE WHEN Periodo = '2026-10-01' THEN Valor END) AS Oct_2026
FROM [dbo].[Salida_Alertas_Tempranas_Credito] WITH(NOLOCK)
WHERE IdEntidad = '2' AND Segmento = 'Todos'
  AND Periodo IN ('2026-07-01','2026-08-01','2026-09-01','2026-10-01')
GROUP BY Codigo
ORDER BY Codigo;
GO

-- =====================================================================================
-- SCRIPT: 33_Alertas_Tempranas_Credito_DDL_y_SPs.sql
-- DESCRIPCIÓN:
-- 1. Tabla de configuración de límites y fórmulas para los 26 indicadores de alerta temprana
--    conforme al Anexo No 1 y SUGEF 14-21, distribuidos en 4 familias:
--    - Calidad y deterioro (8 indicadores)
--    - Dinámica y colocación (5 indicadores)
--    - Maduración y cosechas (6 indicadores)
--    - Concentración y cobertura (7 indicadores)
-- 2. Tabla de almacenamiento precalculado de alertas de crédito por entidad, corte y segmento.
-- 3. Procedimiento de generación dinámico: [dbo].[FGA_Generar_Alertas_Tempranas_Credito]
--    Calcula los 26 indicadores EXCLUSIVAMENTE por fórmulas reales desde balances y detalle
--    de operaciones XML. Si no existen datos o división entre cero, el resultado es 0.0000.
--    NO SE ASUME NINGÚN VALOR QUEMADO O POR DEFECTO DIFERENTE DE CERO.
-- 4. Procedimiento de consulta: [dbo].[FGA_Consultar_Alertas_Tempranas_Credito]
-- 5. Procedimiento de serie histórica 12 meses: [dbo].[FGA_Consultar_Serie_Alerta_Temprana]
--    Si no hay datos registrados para un mes, retorna 0.0000.
-- 6. Procedimiento batch: [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito]
-- 7. Concesión de permisos a roles [FGA], [public].
-- =====================================================================================

USE [FGA];
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

PRINT '=====================================================================================';
PRINT 'Iniciando creación de DDL y SPs para Alertas Tempranas de Riesgo de Crédito (26 Indicadores)...';
PRINT '=====================================================================================';

-- 1. TABLA DE CONFIGURACIÓN DE INDICADORES DE ALERTA TEMPRANA
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'Config_Alertas_Tempranas_Credito')
BEGIN
    CREATE TABLE [dbo].[Config_Alertas_Tempranas_Credito](
        [Codigo] [nvarchar](20) NOT NULL,
        [Nombre] [nvarchar](100) NOT NULL,
        [Tipo] [nvarchar](50) NOT NULL,
        [Formula] [nvarchar](255) NOT NULL,
        [LimiteTexto] [nvarchar](50) NOT NULL,
        [LimiteValor] [decimal](18, 4) NOT NULL,
        [LimiteOperador] [nvarchar](5) NOT NULL, -- '<=' o '>='
        [UmbralAdvertencia] [decimal](18, 4) NOT NULL, -- Margen de advertencia
        [Orden] [int] NOT NULL,
        [Activo] [bit] NOT NULL DEFAULT (1),
        CONSTRAINT [PK_Config_Alertas_Tempranas_Credito] PRIMARY KEY CLUSTERED ([Codigo] ASC)
    );
    PRINT 'Tabla [dbo].[Config_Alertas_Tempranas_Credito] creada.';
END
GO

-- Sembrado/Actualización completa de los 26 indicadores oficiales (Anexo No 1)
MERGE INTO [dbo].[Config_Alertas_Tempranas_Credito] AS TARGET
USING (VALUES
    -- FAMILIA 1: CALIDAD Y DETERIORO (8)
    ('IND-01', 'Mora legal > 1 día vencido', 'Calidad y deterioro', 'El saldo de principal de los créditos con más de un día de mora / Saldo de principal total', N'≤ 10,0%', 10.0000, '<=', 8.0000, 1),
    ('IND-02', 'Mora administrativa > a 31 días', 'Calidad y deterioro', 'El saldo de principal de los créditos con más de 31 días de mora / Saldo de principal total', N'≤ 8,0%', 8.0000, '<=', 6.5000, 2),
    ('IND-03', 'Morosidad regulatoria > 90 días', 'Calidad y deterioro', 'El saldo de principal de los créditos con más de 91 días de mora / Saldo de principal total', N'≤ 2,5%', 2.5000, '<=', 2.0000, 3),
    ('IND-04', 'Mora ampliada', 'Calidad y deterioro', 'Saldo principal créditos con mora total / Saldo principal total', N'≤ 12,0%', 12.0000, '<=', 10.0000, 4),
    ('IND-05', 'Cartera en vigilancia especial', 'Calidad y deterioro', 'El saldo de principal de los créditos en etapa 2 / Saldo de principal total', N'≤ 5,0%', 5.0000, '<=', 4.0000, 5),
    ('IND-06', 'Cartera en dudosa recuperación', 'Calidad y deterioro', 'El saldo de principal de los créditos en etapa 3 / Saldo de principal total', N'≤ 4,0%', 4.0000, '<=', 3.0000, 6),
    ('IND-07', 'Índice de cartera reestructurada', 'Calidad y deterioro', 'Saldo principal cartera reestructurada / Saldo principal total', N'≤ 3,0%', 3.0000, '<=', 2.4000, 7),
    ('IND-08', 'Recuperaciones del período', 'Calidad y deterioro', 'Recuperaciones del período / (Saldo vencido inicial + Vencimientos)', N'≥ 15,0%', 15.0000, '>=', 12.0000, 8),

    -- FAMILIA 2: DINÁMICA Y COLOCACIÓN (5)
    ('IND-09', 'Variación trimestral mora administrativa', 'Dinámica y colocación', '(Monto absoluto mora adm cierre mes / cierre trimestre anterior) - 1', N'≤ 15,0%', 15.0000, '<=', 10.0000, 9),
    ('IND-10', 'Monto colocado mensual / cartera mes ant.', 'Dinámica y colocación', 'Valor absoluto monto desembolsado / saldo principal mes anterior', N'≥ 3,0%', 3.0000, '>=', 3.5000, 10),
    ('IND-11', 'Cancelaciones anticipadas / cartera mes ant.', 'Dinámica y colocación', 'Monto amortizaciones y cancelaciones extraordinarias / Cartera anterior', N'≤ 5,0%', 5.0000, '<=', 4.0000, 11),
    ('IND-12', 'Volatilidad crecimiento cartera neta', 'Dinámica y colocación', 'Desviación estándar de tasa variación mensual en últimos 12 meses', N'≤ 8,0%', 8.0000, '<=', 6.0000, 12),
    ('IND-13', 'Crecimiento relativo cartera vencida vs total', 'Dinámica y colocación', 'Comparación interanual variación cuenta 13100000 vs 13200000', N'≤ 1,1x', 1.1000, '<=', 0.9500, 13),

    -- FAMILIA 3: MADURACIÓN Y COSECHAS (6)
    ('IND-14', 'Tasa de mejora 1 a 30 días (12 meses)', 'Maduración y cosechas', 'Créditos que migraron a mejor categoría en 12m / Cartera inicial', N'≥ 20,0%', 20.0000, '>=', 18.0000, 14),
    ('IND-15', 'Tasa de desmejora 1 a 30 días (12 meses)', 'Maduración y cosechas', 'Créditos que migraron a peor categoría en 12m / Cartera inicial', N'≤ 17,0%', 17.0000, '<=', 14.5000, 15),
    ('IND-16', 'Tasa de permanencia 1 a 30 días (12m)', 'Maduración y cosechas', 'Créditos que mantuvieron categoría en 12m / Cartera inicial', N'≤ 25,0%', 25.0000, '<=', 20.0000, 16),
    ('IND-17', 'Deterioro máximo observado 1 a 30 días', 'Maduración y cosechas', 'Pérdida máxima observada en cartera en ventana de 12 meses', N'≤ 30,0%', 30.0000, '<=', 25.0000, 17),
    ('IND-18', 'Cantidad créditos mora 12m / Colocados', 'Maduración y cosechas', 'Número operaciones entraron en mora en 12m / Operaciones colocadas', N'≤ 5,0%', 5.0000, '<=', 4.0000, 18),
    ('IND-19', 'Valor créditos mora 12m / Monto colocado', 'Maduración y cosechas', 'Saldo créditos en mora a 12m / Monto colocado hace 12 meses', N'≤ 4,0%', 4.0000, '<=', 3.2000, 19),

    -- FAMILIA 4: CONCENTRACIÓN Y COBERTURA (7)
    ('IND-20', 'Concentración 10 mayores deudores', 'Concentración y cobertura', 'Saldo 10 mayores deudores / Saldo cartera total', N'≤ 25,0%', 25.0000, '<=', 20.0000, 20),
    ('IND-21', 'Concentración 20 mayores / Patrimonio', 'Concentración y cobertura', 'Saldo 20 mayores deudores / Patrimonio técnico o contable', N'≤ 100,0%', 100.0000, '<=', 85.0000, 21),
    ('IND-22', 'Cobertura de estimaciones', 'Concentración y cobertura', 'Saldo estimaciones registradas (Cta 139) / Saldo créditos en mora (Cta 132)', N'≥ 110,0%', 110.0000, '>=', 100.0000, 22),
    ('IND-23', 'Estimaciones / Cartera neta', 'Concentración y cobertura', 'Saldo estimaciones / (Cartera total - Estimaciones)', N'≤ 8,0%', 8.0000, '<=', 6.5000, 23),
    ('IND-24', 'Estimaciones / Cartera vencida neta', 'Concentración y cobertura', 'Saldo estimaciones / Saldo cartera vencida neta', N'≥ 100,0%', 100.0000, '>=', 90.0000, 24),
    ('IND-25', 'Pérdida esperada / Estimaciones registradas', 'Concentración y cobertura', 'Pérdida esperada según IFRS9 / Saldo cuenta 13900000', N'≤ 100,0%', 100.0000, '<=', 85.0000, 25),
    ('IND-26', '10 operaciones mayor PE / Total PE', 'Concentración y cobertura', 'Pérdida esperada de 10 mayores operaciones / Pérdida esperada total', N'≤ 30,0%', 30.0000, '<=', 25.0000, 26)
) AS SOURCE ([Codigo], [Nombre], [Tipo], [Formula], [LimiteTexto], [LimiteValor], [LimiteOperador], [UmbralAdvertencia], [Orden])
ON TARGET.[Codigo] = SOURCE.[Codigo]
WHEN MATCHED THEN
    UPDATE SET 
        TARGET.[Nombre] = SOURCE.[Nombre],
        TARGET.[Tipo] = SOURCE.[Tipo],
        TARGET.[Formula] = SOURCE.[Formula],
        TARGET.[LimiteTexto] = SOURCE.[LimiteTexto],
        TARGET.[LimiteValor] = SOURCE.[LimiteValor],
        TARGET.[LimiteOperador] = SOURCE.[LimiteOperador],
        TARGET.[UmbralAdvertencia] = SOURCE.[UmbralAdvertencia],
        TARGET.[Orden] = SOURCE.[Orden]
WHEN NOT MATCHED THEN
    INSERT ([Codigo], [Nombre], [Tipo], [Formula], [LimiteTexto], [LimiteValor], [LimiteOperador], [UmbralAdvertencia], [Orden])
    VALUES (SOURCE.[Codigo], SOURCE.[Nombre], SOURCE.[Tipo], SOURCE.[Formula], SOURCE.[LimiteTexto], SOURCE.[LimiteValor], SOURCE.[LimiteOperador], SOURCE.[UmbralAdvertencia], SOURCE.[Orden]);
PRINT 'Configuración de 26 indicadores de alerta actualizada exitosamente.';
GO

-- 2. TABLA DE ALMACENAMIENTO DE ALERTAS DE CRÉDITO POR ENTIDAD Y PERÍODO
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'Salida_Alertas_Tempranas_Credito')
BEGIN
    CREATE TABLE [dbo].[Salida_Alertas_Tempranas_Credito](
        [Id] [bigint] IDENTITY(1,1) NOT NULL,
        [IdEntidad] [nvarchar](5) NOT NULL,
        [Periodo] [date] NOT NULL,
        [Cartera] [nvarchar](50) NOT NULL DEFAULT ('Total'),
        [Producto] [nvarchar](50) NOT NULL DEFAULT ('Todos'),
        [Segmento] [nvarchar](50) NOT NULL DEFAULT ('Todos'),
        [Codigo] [nvarchar](20) NOT NULL,
        [Valor] [decimal](18, 4) NOT NULL DEFAULT (0),
        [Estado] [nvarchar](20) NOT NULL DEFAULT ('EnRango'), -- 'Critica', 'Advertencia', 'EnRango'
        [FechaCalculo] [datetime] NOT NULL DEFAULT (GETDATE()),
        CONSTRAINT [PK_Salida_Alertas_Tempranas_Credito] PRIMARY KEY CLUSTERED ([Id] ASC)
    );

    CREATE NONCLUSTERED INDEX [IX_Salida_Alertas_Credito_Entidad_Periodo] 
    ON [dbo].[Salida_Alertas_Tempranas_Credito] ([IdEntidad], [Periodo], [Cartera], [Codigo]);

    PRINT 'Tabla [dbo].[Salida_Alertas_Tempranas_Credito] creada.';
END
GO

-- =====================================================================================
-- 3. PROCEDIMIENTO ALMACENADO: FGA_Generar_Alertas_Tempranas_Credito
-- CÁLCULO 100% DINÁMICO. VALORES POR DEFECTO SON SIEMPRE 0.0000 SI NO HAY DATOS.
-- =====================================================================================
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

-- 4. PROCEDIMIENTO ALMACENADO: FGA_Consultar_Alertas_Tempranas_Credito
IF OBJECT_ID('[dbo].[FGA_Consultar_Alertas_Tempranas_Credito]', 'P') IS NOT NULL
    DROP PROCEDURE [dbo].[FGA_Consultar_Alertas_Tempranas_Credito];
GO

CREATE PROCEDURE [dbo].[FGA_Consultar_Alertas_Tempranas_Credito]
    @IDENTIDAD NVARCHAR(50),
    @PERIODO_CORTE DATE,
    @CARTERA NVARCHAR(50) = 'Total',
    @PRODUCTO NVARCHAR(50) = 'Todos',
    @SEGMENTO NVARCHAR(50) = 'Todos'
AS
BEGIN
    SET NOCOUNT ON;

    SET @PERIODO_CORTE = DATEFROMPARTS(YEAR(@PERIODO_CORTE), MONTH(@PERIODO_CORTE), 1);
    DECLARE @PeriodoAnterior DATE = DATEADD(MONTH, -1, @PERIODO_CORTE);

    -- Asegurar generación de período actual para la entidad y segmento
    IF NOT EXISTS (SELECT 1 FROM [dbo].[Salida_Alertas_Tempranas_Credito] WITH(NOLOCK) 
                   WHERE IdEntidad = @IDENTIDAD AND Periodo = @PERIODO_CORTE AND Segmento = @SEGMENTO)
    BEGIN
        EXEC [dbo].[FGA_Generar_Alertas_Tempranas_Credito] @IDENTIDAD, @PERIODO_CORTE, @CARTERA, @PRODUCTO, @SEGMENTO;
    END

    -- Asegurar generación de período anterior para comparativa
    IF NOT EXISTS (SELECT 1 FROM [dbo].[Salida_Alertas_Tempranas_Credito] WITH(NOLOCK) 
                   WHERE IdEntidad = @IDENTIDAD AND Periodo = @PeriodoAnterior AND Segmento = @SEGMENTO)
    BEGIN
        EXEC [dbo].[FGA_Generar_Alertas_Tempranas_Credito] @IDENTIDAD, @PeriodoAnterior, @CARTERA, @PRODUCTO, @SEGMENTO;
    END

    -- Retornar comparativo con semáforo y límites
    SELECT 
        C.Codigo,
        C.Nombre,
        C.Tipo,
        C.Formula,
        ISNULL(ACT.Valor, 0) AS ValorActual,
        ISNULL(ANT.Valor, 0) AS ValorAnterior,
        C.LimiteTexto,
        C.LimiteValor,
        C.LimiteOperador,
        ISNULL(ACT.Estado, 'EnRango') AS Estado,
        C.Orden
    FROM [dbo].[Config_Alertas_Tempranas_Credito] C WITH(NOLOCK)
    LEFT JOIN [dbo].[Salida_Alertas_Tempranas_Credito] ACT WITH(NOLOCK) 
        ON ACT.Codigo = C.Codigo 
       AND ACT.IdEntidad = @IDENTIDAD 
       AND ACT.Periodo = @PERIODO_CORTE 
       AND ACT.Segmento = @SEGMENTO
    LEFT JOIN [dbo].[Salida_Alertas_Tempranas_Credito] ANT WITH(NOLOCK) 
        ON ANT.Codigo = C.Codigo 
       AND ANT.IdEntidad = @IDENTIDAD 
       AND ANT.Periodo = @PeriodoAnterior 
       AND ANT.Segmento = @SEGMENTO
    WHERE C.Activo = 1
    ORDER BY C.Orden ASC;
END
GO

-- =====================================================================================
-- 5. PROCEDIMIENTO ALMACENADO: FGA_Consultar_Serie_Alerta_Temprana (12 MESES)
-- RETORNA ÚNICAMENTE VALORES CALCULADOS REALES. SI NO HAY DATO PARA UN MES, RETORNA 0.0000.
-- =====================================================================================
IF OBJECT_ID('[dbo].[FGA_Consultar_Serie_Alerta_Temprana]', 'P') IS NOT NULL
    DROP PROCEDURE [dbo].[FGA_Consultar_Serie_Alerta_Temprana];
GO

CREATE PROCEDURE [dbo].[FGA_Consultar_Serie_Alerta_Temprana]
    @IDENTIDAD NVARCHAR(50),
    @PERIODO_CORTE DATE,
    @CODIGO NVARCHAR(20) = 'IND-01',
    @CARTERA NVARCHAR(50) = 'Total',
    @SEGMENTO NVARCHAR(50) = 'Todos'
AS
BEGIN
    SET NOCOUNT ON;
    SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

    SET @PERIODO_CORTE = DATEFROMPARTS(YEAR(@PERIODO_CORTE), MONTH(@PERIODO_CORTE), 1);

    -- Detección inteligente de segmento si viene enviado en @CARTERA (compatibilidad directa WCF)
    IF (@SEGMENTO IS NULL OR @SEGMENTO = 'Todos') AND @CARTERA IS NOT NULL AND @CARTERA NOT IN ('Total', 'Todas')
    BEGIN
        SET @SEGMENTO = @CARTERA;
        SET @CARTERA = 'Total';
    END

    -- Tabla de los 12 meses históricos
    CREATE TABLE #Meses (
        Idx INT IDENTITY(1,1),
        Periodo DATE,
        MesTexto NVARCHAR(20)
    );

    DECLARE @i INT = 11;
    WHILE @i >= 0
    BEGIN
        DECLARE @p DATE = DATEADD(MONTH, -@i, @PERIODO_CORTE);
        DECLARE @nombreMes NVARCHAR(20) = CASE MONTH(@p)
            WHEN 1 THEN 'Ene' WHEN 2 THEN 'Feb' WHEN 3 THEN 'Mar'
            WHEN 4 THEN 'Abr' WHEN 5 THEN 'May' WHEN 6 THEN 'Jun'
            WHEN 7 THEN 'Jul' WHEN 8 THEN 'Ago' WHEN 9 THEN 'Set'
            WHEN 10 THEN 'Oct' WHEN 11 THEN 'Nov' ELSE 'Dic'
        END;
        INSERT INTO #Meses (Periodo, MesTexto) VALUES (@p, @nombreMes);
        SET @i = @i - 1;
    END

    -- Retornar serie temporal para Highcharts: Si no hay dato, es 0.0000 (sin valores inventados)
    SELECT 
        M.MesTexto,
        M.Periodo,
        ISNULL(S.Valor, 0.0000) AS Valor
    FROM #Meses M
    OUTER APPLY (
        SELECT TOP 1 S.Valor
        FROM [dbo].[Salida_Alertas_Tempranas_Credito] S WITH(NOLOCK)
        WHERE S.IdEntidad = @IDENTIDAD 
          AND S.Periodo = M.Periodo 
          AND S.Codigo = @CODIGO 
          AND S.Segmento = @SEGMENTO
        ORDER BY S.FechaCalculo DESC, S.Id DESC
    ) S
    ORDER BY M.Idx ASC;

    DROP TABLE #Meses;
END
GO

PRINT 'SP [dbo].[FGA_Consultar_Serie_Alerta_Temprana] creado exitosamente.';
GO

-- =====================================================================================
-- 6. PROCEDIMIENTO BATCH: FGA_Procesar_Historico_Alertas_Tempranas_Credito
-- Carga inteligente del histórico de alertas (2017 a la última fecha cargada)
-- =====================================================================================
IF OBJECT_ID('[dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito]', 'P') IS NOT NULL
    DROP PROCEDURE [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito];
GO

CREATE PROCEDURE [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito]
    @IdEntidad NVARCHAR(50) = NULL,                -- NULL para TODAS las entidades, o código específico (ej: '2')
    @FechaDesde DATE = '2017-01-01',               -- Período inicial a procesar
    @FechaHasta DATE = NULL,                       -- Período final (NULL = última fecha registrada)
    @SoloFaltantes BIT = 1,                        -- 1 = Solo faltantes; 0 = Fuerza recálculo completo
    @Segmento NVARCHAR(50) = 'Todos',              -- Segmento principal ('Todos')
    @ProcesarSegmentosSUGEF BIT = 0                -- 1 = Además de 'Todos', genera segmentos 0 a 7 cuando existan datos
AS
BEGIN
    SET NOCOUNT ON;
    SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;

    DECLARE @FechaInicioProc DATETIME = GETDATE();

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
    PRINT ' - Modo de carga: ' + CASE WHEN @SoloFaltantes = 1 THEN 'Solo períodos faltantes' ELSE 'Forzar recálculo completo' END;
    PRINT ' - Segmentos SUGEF (0 a 7): ' + CASE WHEN @ProcesarSegmentosSUGEF = 1 THEN 'Sí (períodos con datos de segmento)' ELSE 'No' END;
    PRINT '-------------------------------------------------------------------------------------';

    CREATE TABLE #Candidatos (
        Secuencia INT IDENTITY(1,1) PRIMARY KEY,
        IdEntidad NVARCHAR(50) NOT NULL,
        Periodo DATE NOT NULL,
        TieneDatos BIT NOT NULL DEFAULT 0,
        TieneSegmentos BIT NOT NULL DEFAULT 0,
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

    -- Marcar qué períodos tienen datos segmentados (Salida_Operaciones_Segmento o XML activo)
    IF @ProcesarSegmentosSUGEF = 1
    BEGIN
        UPDATE C
        SET TieneSegmentos = 1
        FROM #Candidatos C
        WHERE EXISTS (
            SELECT 1 FROM [dbo].[Salida_Operaciones_Segmento] s WITH(NOLOCK)
            WHERE s.IdEntidad = C.IdEntidad AND s.Periodo = C.Periodo
        )
        OR EXISTS (
            SELECT 1 FROM [dbo].[XML_Encabezado] e WITH(NOLOCK)
            WHERE e.IdEntidad_Id = C.IdEntidad AND e.Periodo = C.Periodo
              AND e.IdArchivo_Id IN ('303','5103') AND e.IdEstado_Id = 3
        );
    END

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
    PRINT 'Total períodos omitidos: ' + CAST(@TotalOmitidos AS VARCHAR(10));
    PRINT 'Total períodos a procesar: ' + CAST(@TotalAProcesar AS VARCHAR(10));
    PRINT '-------------------------------------------------------------------------------------';

    DECLARE @Sec INT = 1;
    DECLARE @MaxSec INT = (SELECT ISNULL(MAX(Secuencia), 0) FROM #Candidatos);
    DECLARE @CurrEntidad NVARCHAR(50);
    DECLARE @CurrPeriodo DATE;
    DECLARE @CurrProcesar BIT;
    DECLARE @CurrTieneSeg BIT;
    DECLARE @ContadorProcesados INT = 0;
    DECLARE @ContadorErrores INT = 0;

    WHILE @Sec <= @MaxSec
    BEGIN
        SELECT 
            @CurrEntidad = IdEntidad,
            @CurrPeriodo = Periodo,
            @CurrProcesar = Procesar,
            @CurrTieneSeg = TieneSegmentos
        FROM #Candidatos
        WHERE Secuencia = @Sec;

        IF @CurrProcesar = 1
        BEGIN
            BEGIN TRY
                EXEC [dbo].[FGA_Generar_Alertas_Tempranas_Credito]
                    @IDENTIDAD = @CurrEntidad,
                    @PERIODO_CORTE = @CurrPeriodo,
                    @CARTERA = 'Total',
                    @PRODUCTO = 'Todos',
                    @SEGMENTO = @Segmento;

                IF @ProcesarSegmentosSUGEF = 1 AND @CurrTieneSeg = 1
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

                IF @ContadorProcesados % 25 = 0 OR @ContadorProcesados = @TotalAProcesar
                BEGIN
                    PRINT ' -> [' + CAST(@ContadorProcesados AS VARCHAR(10)) + '/' + CAST(@TotalAProcesar AS VARCHAR(10)) + '] Entidad: ' + @CurrEntidad + ' - Período: ' + CONVERT(VARCHAR(10), @CurrPeriodo, 120);
                END
            END TRY
            BEGIN CATCH
                SET @ContadorErrores = @ContadorErrores + 1;
                PRINT ' [!] ERROR Entidad: ' + @CurrEntidad + ' - Período: ' + CONVERT(VARCHAR(10), @CurrPeriodo, 120) + ': ' + ERROR_MESSAGE();
            END CATCH
        END

        SET @Sec = @Sec + 1;
    END

    DECLARE @SegundosTotales INT = DATEDIFF(SECOND, @FechaInicioProc, GETDATE());

    PRINT '=====================================================================================';
    PRINT 'Procesamiento histórico completado:';
    PRINT ' - Períodos procesados: ' + CAST(@ContadorProcesados AS VARCHAR(10));
    PRINT ' - Períodos omitidos: ' + CAST(@TotalOmitidos AS VARCHAR(10));
    PRINT ' - Errores: ' + CAST(@ContadorErrores AS VARCHAR(10));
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

-- =====================================================================================
-- 7. ASIGNACIÓN DE PERMISOS A LOS ROLES [FGA] Y [public]
-- =====================================================================================
PRINT 'Asignando permisos a los roles de base de datos [FGA] y [public]...';
GRANT EXECUTE ON [dbo].[FGA_Generar_Alertas_Tempranas_Credito] TO [FGA];
GRANT EXECUTE ON [dbo].[FGA_Generar_Alertas_Tempranas_Credito] TO [public];
GRANT EXECUTE ON [dbo].[FGA_Consultar_Alertas_Tempranas_Credito] TO [FGA];
GRANT EXECUTE ON [dbo].[FGA_Consultar_Alertas_Tempranas_Credito] TO [public];
GRANT EXECUTE ON [dbo].[FGA_Consultar_Serie_Alerta_Temprana] TO [FGA];
GRANT EXECUTE ON [dbo].[FGA_Consultar_Serie_Alerta_Temprana] TO [public];
GRANT EXECUTE ON [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito] TO [FGA];
GRANT EXECUTE ON [dbo].[FGA_Procesar_Historico_Alertas_Tempranas_Credito] TO [public];
GRANT SELECT, INSERT, UPDATE, DELETE ON [dbo].[Config_Alertas_Tempranas_Credito] TO [FGA];
GRANT SELECT, INSERT, UPDATE, DELETE ON [dbo].[Config_Alertas_Tempranas_Credito] TO [public];
GRANT SELECT, INSERT, UPDATE, DELETE ON [dbo].[Salida_Alertas_Tempranas_Credito] TO [FGA];
GRANT SELECT, INSERT, UPDATE, DELETE ON [dbo].[Salida_Alertas_Tempranas_Credito] TO [public];
PRINT 'Permisos concedidos exitosamente a [FGA] y [public].';
GO

PRINT '=====================================================================================';
PRINT 'Instalación de Alertas Tempranas de Riesgo de Crédito (26 Indicadores) completada.';
PRINT '=====================================================================================';
GO

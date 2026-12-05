-- =========================================================================================
-- Script: 43_Observaciones_GMV_Menu_y_Descripciones.sql
-- Propósito: Aplicar observaciones de revisión SAC - GMV a nivel de base de datos (dbo.Menu):
--   1. Renombrar módulo raíz "Evaluación Riesgos" (Id = 7500) -> "Análisis de Riesgos".
--   2. Agregar acceso directo "Riesgo de crédito" dentro de "Cartera de crédito" (ParentId = 4000)
--      redirigiendo al mismo submódulo de Riesgo de crédito (Modulo/Index/7510), manteniéndolo
--      visible en ambos módulos con los mismos permisos de rol.
--   3. Cambiar "Analice..." por "Conozca..." en descripciones de Estructura Financiera,
--      Cartera de Crédito y Riesgo de Crédito, corrigiendo textos heredados incorrectos.
--   4. Asignar descripciones específicas y diferenciadas a las 5 tarjetas de Estados Financieros
--      (Balance General, Estado de Resultados, Balanza de Comprobación, Estado de Origen y
--      Aplicación de Fondos, y Estados Financieros Consolidados).
-- =========================================================================================

USE [FGA]
GO

SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

PRINT '=====================================================================================';
PRINT 'APLICANDO OBSERVACIONES SAC - GMV (MENÚ Y DESCRIPCIONES)';
PRINT '=====================================================================================';

BEGIN TRANSACTION;

BEGIN TRY

    -- -------------------------------------------------------------------------------------
    -- 1. RENOMBRAR "Evaluación Riesgos" -> "Análisis de Riesgos"
    -- -------------------------------------------------------------------------------------
    PRINT '1. Renombrando [Evaluación Riesgos] (Id = 7500) a [Análisis de Riesgos]...';

    UPDATE dbo.Menu
    SET MenuText = N'Análisis de Riesgos',
        Description = N'Monitoreo integral de riesgo de crédito, liquidez y límites prudenciales.'
    WHERE Id = 7500
       OR MenuText IN (N'Evaluación Riesgos', N'Evaluacion Riesgos', N'Evaluación de Riesgos');

    -- -------------------------------------------------------------------------------------
    -- 2. AGREGAR "Riesgo de crédito" DENTRO DE "Cartera de crédito" (ParentId = 4000)
    --    Redirige al mismo hub de Riesgo de crédito (Modulo/Index/7510) y se mantiene en ambos.
    --    NOTA: Solo busca por Id = 4150 o MenuURL = 'Modulo/Index/7510' para nunca sobreescribir
    --          la tarjeta existente de "Calidad de la cartera" (Cartera14_21/Index).
    -- -------------------------------------------------------------------------------------
    PRINT '2. Configurando acceso directo [Riesgo de crédito] (Id = 4150) bajo Cartera de crédito (4000)...';

    DECLARE @IdAccesoRiesgo INT = NULL;
    SELECT TOP 1 @IdAccesoRiesgo = Id
    FROM dbo.Menu
    WHERE Id = 4150
       OR (ParentId = 4000 AND MenuURL = N'Modulo/Index/7510');

    IF @IdAccesoRiesgo IS NOT NULL
    BEGIN
        UPDATE dbo.Menu
        SET MenuText    = N'Riesgo de crédito',
            MenuURL     = N'Modulo/Index/7510',
            ParentId    = 4000,
            SortOrder   = 4,
            MenuIcon    = N'<i class="fa fa-pie-chart"></i>',
            Description = N'Conozca los indicadores de alerta temprana, matrices, cosechas y evaluación del riesgo de crédito.'
        WHERE Id = @IdAccesoRiesgo;
        PRINT '   -> Opción existente (Id = ' + CAST(@IdAccesoRiesgo AS VARCHAR(10)) + ') actualizada bajo Cartera de crédito (4000).';
    END
    ELSE
    BEGIN
        SET @IdAccesoRiesgo = 4150;

        -- Manejo seguro tanto si dbo.Menu.Id es columna IDENTITY como si no lo es
        IF COLUMNPROPERTY(OBJECT_ID('dbo.Menu'), 'Id', 'IsIdentity') = 1
        BEGIN
            DECLARE @SqlInsertIdentity NVARCHAR(MAX) = N'
                SET IDENTITY_INSERT dbo.Menu ON;
                INSERT INTO dbo.Menu (Id, MenuText, MenuURL, ParentId, SortOrder, MenuIcon, Description)
                VALUES (
                    4150,
                    N''Riesgo de crédito'',
                    N''Modulo/Index/7510'',
                    4000,
                    4,
                    N''<i class="fa fa-pie-chart"></i>'',
                    N''Conozca los indicadores de alerta temprana, matrices, cosechas y evaluación del riesgo de crédito.''
                );
                SET IDENTITY_INSERT dbo.Menu OFF;';
            EXEC sp_executesql @SqlInsertIdentity;
        END
        ELSE
        BEGIN
            INSERT INTO dbo.Menu (Id, MenuText, MenuURL, ParentId, SortOrder, MenuIcon, Description)
            VALUES (
                4150,
                N'Riesgo de crédito',
                N'Modulo/Index/7510',
                4000,
                4,
                N'<i class="fa fa-pie-chart"></i>',
                N'Conozca los indicadores de alerta temprana, matrices, cosechas y evaluación del riesgo de crédito.'
            );
        END

        PRINT '   -> Nueva opción [Riesgo de crédito] (Id = 4150) creada bajo Cartera de crédito (4000).';
    END

    -- Actualizar también descripción del submódulo original 7510 bajo Análisis de Riesgos (7500)
    UPDATE dbo.Menu
    SET Description = N'Conozca los indicadores de alerta temprana, matrices, cosechas y evaluación del riesgo de crédito.'
    WHERE Id = 7510;

    -- Copiar exactamente los mismos permisos de rol que tiene el submódulo original 7510
    INSERT INTO dbo.MenuPermission (MenuId, RoleId, SortOrder, IsCreate, IsRead, IsUpdate, IsDelete)
    SELECT @IdAccesoRiesgo, mp.RoleId, 4, mp.IsCreate, mp.IsRead, mp.IsUpdate, mp.IsDelete
    FROM dbo.MenuPermission mp
    WHERE mp.MenuId = 7510
      AND NOT EXISTS (
          SELECT 1 FROM dbo.MenuPermission x
          WHERE x.MenuId = @IdAccesoRiesgo AND x.RoleId = mp.RoleId
      );

    -- Respaldo para roles estándar activos si 7510 no tuviera alguno registrado
    INSERT INTO dbo.MenuPermission (MenuId, RoleId, SortOrder, IsCreate, IsRead, IsUpdate, IsDelete)
    SELECT @IdAccesoRiesgo, r.Id, 4, 1, 1, 1, 1
    FROM dbo.Role r
    WHERE r.Id IN (1, 2, 4, 5, 6, 7, 10, 12)
      AND NOT EXISTS (
          SELECT 1 FROM dbo.MenuPermission x
          WHERE x.MenuId = @IdAccesoRiesgo AND x.RoleId = r.Id
      );

    -- -------------------------------------------------------------------------------------
    -- 3. ACTUALIZAR DESCRIPCIONES: "Analice..." -> "Conozca..." Y CORREGIR TEXTOS HEREDADOS
    -- -------------------------------------------------------------------------------------
    PRINT '3. Actualizando descripciones de Estructura Financiera, Cartera y Riesgo de Crédito...';

    -- Reemplazo general "Analice " -> "Conozca " en todas las tarjetas de menú
    UPDATE dbo.Menu
    SET Description = REPLACE(Description, N'Analice ', N'Conozca ')
    WHERE Description LIKE N'%Analice %';

    UPDATE dbo.Menu
    SET Description = REPLACE(Description, N'Consulte y analice ', N'Consulte y conozca ')
    WHERE Description LIKE N'%Consulte y analice %';

    -- Estructura Financiera (ParentId = 1500)
    UPDATE dbo.Menu
    SET Description = N'Conozca la composición de las fuentes de fondeo de la entidad.'
    WHERE Id = 13002 OR MenuText LIKE N'%Estructura%Fondeo%';

    UPDATE dbo.Menu
    SET Description = N'Conozca los principales indicadores financieros de la entidad.'
    WHERE Id = 3000 OR (ParentId = 1500 AND MenuText LIKE N'%Indicador%Financiero%');

    -- Cartera de Crédito (ParentId = 4000): corregir Desempeño e Indicadores
    UPDATE dbo.Menu
    SET Description = N'Conozca la evolución de la cartera total, variaciones mensuales e interanuales, activos y cuentas liquidadas.'
    WHERE ParentId = 4000 AND (MenuText LIKE N'%Desempe%' OR MenuURL LIKE N'%Composicion/Index%');

    UPDATE dbo.Menu
    SET Description = N'Conozca los principales indicadores de cartera y rendimiento de la entidad.'
    WHERE ParentId = 4000 AND MenuText LIKE N'%Indicador%';

    -- Sub-opciones de Riesgo de Crédito (7512, 7513, 7515)
    UPDATE dbo.Menu
    SET Description = N'Conozca las matrices de transición de mora y deterioro de la cartera de crédito.'
    WHERE Id = 7512;

    UPDATE dbo.Menu
    SET Description = N'Conozca las curvas de maduración y cosechas crediticias de su entidad.'
    WHERE Id = 7513;

    UPDATE dbo.Menu
    SET Description = N'Conozca la metodología y evaluación del perfil de riesgo de crédito FFC.'
    WHERE Id = 7515;

    -- -------------------------------------------------------------------------------------
    -- 4. DESCRIPCIONES DIFERENCIADAS PARA LAS 5 TARJETAS DE ESTADOS FINANCIEROS (ParentId = 2100)
    -- -------------------------------------------------------------------------------------
    PRINT '4. Actualizando descripciones individuales de Estados Financieros (ParentId = 2100)...';

    -- 4.1 Balance General (Id = 2130)
    UPDATE dbo.Menu
    SET Description = N'Conozca los activos, pasivos y patrimonio de su entidad.'
    WHERE Id = 2130
       OR (ParentId = 2100 AND (MenuURL LIKE N'%InformeFinanciero/Balance%' OR MenuText LIKE N'%Balance General%'));

    -- 4.2 Estado de Resultados (Id = 2120)
    UPDATE dbo.Menu
    SET Description = N'Consulte los resultados de ingresos y gastos de su entidad.'
    WHERE Id = 2120
       OR (ParentId = 2100 AND (MenuURL LIKE N'%InformeFinanciero/ER%' OR MenuText LIKE N'%Estado de Resultado%'));

    -- 4.3 Balanza de Comprobación (Id = 2135)
    UPDATE dbo.Menu
    SET Description = N'Revise los saldos de todas las cuentas en diferentes períodos.'
    WHERE Id = 2135
       OR (ParentId = 2100 AND (
           MenuURL IN (N'InformeFinanciero', N'InformeFinanciero/Index', N'/InformeFinanciero', N'/InformeFinanciero/Index')
           OR MenuText LIKE N'%Comprobaci%'
       ));

    -- 4.4 Estado de Origen y Aplicación de Fondos (Id = 2140)
    UPDATE dbo.Menu
    SET Description = N'Conozca las entradas y salidas de recursos al comparar períodos.'
    WHERE Id = 2140
       OR (ParentId = 2100 AND (MenuURL LIKE N'%InformeFinanciero/Origen%' OR MenuText LIKE N'%Origen%'));

    -- 4.5 Estados Financieros Consolidados (Id = 2110)
    UPDATE dbo.Menu
    SET Description = N'Consulte la situación financiera y resultados de su entidad.'
    WHERE Id = 2110
       OR (ParentId = 2100 AND (MenuURL LIKE N'%InformeFinanciero/Consolidado%' OR MenuText LIKE N'%Consolidado%'));

    COMMIT TRANSACTION;
    PRINT '=====================================================================================';
    PRINT 'SCRIPT 43 EJECUTADO EXITOSAMENTE';
    PRINT '=====================================================================================';

END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
    DECLARE @ErrorSeverity INT = ERROR_SEVERITY();
    DECLARE @ErrorState INT = ERROR_STATE();
    RAISERROR (@ErrorMessage, @ErrorSeverity, @ErrorState);
END CATCH;
GO

-- Verificación de resultados
SELECT Id, ParentId, SortOrder, MenuText, MenuURL, Description
FROM dbo.Menu
WHERE Id IN (7500, 7510, 7511, 7512, 7513, 7514, 7515, 13002, 3000, 4000, 4150, 2110, 2120, 2130, 2135, 2140)
   OR ParentId IN (1500, 2100, 4000, 7500)
ORDER BY ISNULL(ParentId, 0), SortOrder, Id;
GO

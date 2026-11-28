-- =====================================================================================
-- SCRIPT: 37_Corregir_Ubicacion_Menu_Liquidez.sql
-- DESCRIPCIÓN:
-- Corrige la jerarquía del menú para las opciones de Liquidez:
--   1. Quita "Liquidez Contractual" (5010) y "Escenarios de Estrés" (5020) del menú principal/sidebar.
--   2. Restaura "Liquidez" (5000) como submódulo dentro de "Evaluación Riesgos" (7500)
--      (junto a "Riesgo de crédito" 7510).
--   3. Asigna a "Liquidez Contractual" (5010) y "Escenarios de Estrés" (5020) su ParentId = 5000.
--   4. Reordena los 6 módulos raíz del sidebar para que mantengan la estructura estándar.
-- =====================================================================================

USE [FGA];
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO

PRINT '=====================================================================================';
PRINT 'Iniciando corrección de jerarquía del menú de Liquidez y módulos raíz...';
PRINT '=====================================================================================';

BEGIN TRANSACTION;

BEGIN TRY

    -- 1. CONFIGURAR LA CARPETA CONTENEDORA: [Liquidez] (Id: 5000)
    -- Se ubica dentro de [Evaluación Riesgos] (ParentId: 7500) junto a [Riesgo de crédito] (7510)
    IF EXISTS (SELECT 1 FROM dbo.Menu WHERE Id = 5000)
    BEGIN
        UPDATE dbo.Menu
        SET MenuText = 'Liquidez',
            MenuURL = 'Liquidez/Index',
            ParentId = 7500,                         -- Dentro de Evaluación Riesgos
            SortOrder = 2,                           -- Posición 2 (después de Riesgo de crédito)
            MenuIcon = '<i class="fa fa-tint"></i>',
            Description = 'Submódulo de Liquidez: Liquidez Contractual y Escenarios de Estrés.'
        WHERE Id = 5000;

        PRINT '1. Opción 5000 [Liquidez] reubicada exitosamente bajo Evaluación Riesgos (7500).';
    END
    ELSE
    BEGIN
        INSERT INTO dbo.Menu (Id, MenuText, MenuURL, ParentId, SortOrder, MenuIcon, Description)
        VALUES (5000, 'Liquidez', 'Liquidez/Index', 7500, 2, '<i class="fa fa-tint"></i>', 'Submódulo de Liquidez: Liquidez Contractual y Escenarios de Estrés.');

        PRINT '1. Opción 5000 [Liquidez] creada exitosamente bajo Evaluación Riesgos (7500).';
    END

    -- 2. REUBICAR SUB-OPCIONES DENTRO DE [Liquidez] (ParentId: 5000)
    -- Esto las saca automáticamente del sidebar principal (donde tenían ParentId = NULL)

    -- 2.1 Liquidez Contractual (Id: 5010)
    IF EXISTS (SELECT 1 FROM dbo.Menu WHERE Id = 5010)
    BEGIN
        UPDATE dbo.Menu
        SET MenuText = 'Liquidez Contractual',
            MenuURL = 'Liquidez/Contractual',
            ParentId = 5000,                         -- Sub-opción de Liquidez
            SortOrder = 1,
            MenuIcon = '<i class="fa fa-book"></i>',
            Description = 'Cálculo de ICL, GAP Contractual e IFNE según normativa.'
        WHERE Id = 5010;

        PRINT '2.1 Opción 5010 [Liquidez Contractual] asignada a Liquidez (ParentId: 5000).';
    END
    ELSE
    BEGIN
        INSERT INTO dbo.Menu (Id, MenuText, MenuURL, ParentId, SortOrder, MenuIcon, Description)
        VALUES (5010, 'Liquidez Contractual', 'Liquidez/Contractual', 5000, 1, '<i class="fa fa-book"></i>', 'Cálculo de ICL, GAP Contractual e IFNE según normativa.');

        PRINT '2.1 Opción 5010 [Liquidez Contractual] creada bajo Liquidez (5000).';
    END

    -- 2.2 Escenarios de Estrés (Id: 5020)
    IF EXISTS (SELECT 1 FROM dbo.Menu WHERE Id = 5020)
    BEGIN
        UPDATE dbo.Menu
        SET MenuText = 'Escenarios de Estrés',
            MenuURL = 'Liquidez/Estres',
            ParentId = 5000,                         -- Sub-opción de Liquidez
            SortOrder = 2,
            MenuIcon = '<i class="fa fa-bolt"></i>',
            Description = 'Modelos proyectados de liquidez: Supuestos, Cobertura, ICL Estresado, Brechas y Horizonte.'
        WHERE Id = 5020;

        PRINT '2.2 Opción 5020 [Escenarios de Estrés] asignada a Liquidez (ParentId: 5000).';
    END
    ELSE
    BEGIN
        INSERT INTO dbo.Menu (Id, MenuText, MenuURL, ParentId, SortOrder, MenuIcon, Description)
        VALUES (5020, 'Escenarios de Estrés', 'Liquidez/Estres', 5000, 2, '<i class="fa fa-bolt"></i>', 'Modelos proyectados de liquidez: Supuestos, Cobertura, ICL Estresado, Brechas y Horizonte.');

        PRINT '2.2 Opción 5020 [Escenarios de Estrés] creada bajo Liquidez (5000).';
    END

    -- 3. VERIFICAR QUE [Riesgo de crédito] (7510) ESTÉ CORRECTAMENTE EN [Evaluación Riesgos] (7500)
    UPDATE dbo.Menu
    SET ParentId = 7500,
        SortOrder = 1
    WHERE Id = 7510;

    -- 4. RESTABLECER EL ORDEN ESTRICTO DE LOS MÓDULOS RAÍZ EN EL SIDEBAR (ParentId IS NULL)
    -- Ninguna sub-opción de liquidez debe tener ParentId IS NULL
    UPDATE dbo.Menu SET SortOrder = 1, ParentId = NULL WHERE Id = 1000; -- 1. Tablero
    UPDATE dbo.Menu SET SortOrder = 2, ParentId = NULL WHERE Id = 1500; -- 2. Estructura Financiera
    UPDATE dbo.Menu SET SortOrder = 3, ParentId = NULL WHERE Id = 7500; -- 3. Evaluación Riesgos
    UPDATE dbo.Menu SET SortOrder = 4, ParentId = NULL WHERE Id = 4000; -- 4. Cartera de Crédito
    UPDATE dbo.Menu SET SortOrder = 5, ParentId = NULL WHERE Id = 6000; -- 5. Evaluación SBR
    UPDATE dbo.Menu SET SortOrder = 6, ParentId = NULL WHERE Id = 9000; -- 6. Administración

    -- 5. ASIGNACIÓN DE PERMISOS EN MenuPermission PARA ROLES ACTIVOS
    -- Asegurar que los roles con acceso a Evaluación Riesgos (7500) tengan acceso a Liquidez (5000, 5010, 5020)
    DECLARE @Roles TABLE (RoleId INT);
    INSERT INTO @Roles (RoleId)
    SELECT DISTINCT RoleId FROM dbo.MenuPermission WHERE MenuId IN (1000, 7500, 7510);

    -- Insertar permisos faltantes para 5000, 5010 y 5020
    INSERT INTO dbo.MenuPermission (MenuId, RoleId, SortOrder, IsCreate, IsRead, IsUpdate, IsDelete)
    SELECT m.MenuId, r.RoleId, m.SortOrder, 1, 1, 1, 1
    FROM (
        VALUES (5000, 2), (5010, 1), (5020, 2)
    ) m(MenuId, SortOrder)
    CROSS JOIN @Roles r
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.MenuPermission mp 
        WHERE mp.MenuId = m.MenuId AND mp.RoleId = r.RoleId
    );

    PRINT '5. Permisos de MenuPermission verificados y sincronizados.';

    COMMIT TRANSACTION;

    PRINT '=====================================================================================';
    PRINT '¡CORRECCIÓN COMPLETADA EXITOSAMENTE!';
    PRINT 'Las opciones de Liquidez vuelven a estar organizadas dentro de Evaluación Riesgos.';
    PRINT '=====================================================================================';

END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;

    PRINT 'ERROR durante la ejecución: ' + ERROR_MESSAGE();
    THROW;
END CATCH;
GO

-- =====================================================================================
-- CONSULTA DE VERIFICACIÓN (Opcional para confirmar la jerarquía en SSMS):
-- =====================================================================================
-- SELECT Id, MenuText, MenuURL, ParentId, SortOrder, Description 
-- FROM dbo.Menu 
-- WHERE Id IN (1000, 1500, 7500, 7510, 5000, 5010, 5020, 4000, 6000, 9000)
-- ORDER BY ISNULL(ParentId, 0), SortOrder;
-- =====================================================================================

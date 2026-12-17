$(function () {

    $('.ui-state-disabled').removeClass('ui-state-disabled');

    // Configuración moderna de idioma español para MonthPicker
    if (window.jQuery && jQuery.MonthPicker) {
        jQuery.MonthPicker.i18n = {
            year: 'A\u00f1o',
            prevYear: 'A\u00f1o Previo',
            nextYear: 'A\u00f1o Siguiente',
            next12Years: 'Saltar 12 a\u00f1os',
            prev12Years: 'Ir 12 a\u00f1os atr\u00e1s',
            nextLabel: 'Sig',
            prevLabel: 'Ant',
            buttonText: 'Abrir',
            jumpYears: 'Ver a\u00f1os',
            backTo: 'Regresar a',
            months: ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Set', 'Oct', 'Nov', 'Dic']
        };
    }

    // Corrección de posicionamiento para que MonthPicker se muestre siempre directamente debajo del input
    if (window.jQuery && jQuery.KidSysco && jQuery.KidSysco.MonthPicker) {
        jQuery.KidSysco.MonthPicker.prototype._position = function ($menu) {
            var _el = this.element;
            var offset = _el.offset();
            if (offset) {
                var menuWidth = 215;
                var leftPos = offset.left;
                var winWidth = $(window).width();
                if (leftPos + menuWidth > winWidth - 10) {
                    leftPos = Math.max(10, winWidth - menuWidth - 10);
                }
                return $menu.css({
                    top: (offset.top + _el.outerHeight() + 6) + 'px',
                    left: leftPos + 'px',
                    position: 'absolute',
                    zIndex: 99999
                });
            }
        };
    }

    function posicionarMenu($input) {
        var offset = $input.offset();
        if (offset) {
            var menuWidth = 215;
            var leftPos = offset.left;
            var winWidth = $(window).width();
            if (leftPos + menuWidth > winWidth - 10) {
                leftPos = Math.max(10, winWidth - menuWidth - 10);
            }
            var $menu = $('#MonthPicker_' + $input.attr('id'));
            $menu.css({
                top: (offset.top + $input.outerHeight() + 6) + 'px',
                left: leftPos + 'px',
                position: 'absolute',
                zIndex: 99999
            });
            $menu.find('.ui-state-highlight').removeClass('ui-state-highlight');
        }
    }

    var resolvedSiteRoot = ((window.FFC_CONFIG && window.FFC_CONFIG.siteRoot) || window.siteRoot || '').replace(/\/+$/, '');
    var calImgSrc = resolvedSiteRoot + '/Content/images/calendar.png';
    var mpAutoIdCounter = 0;

    window.initDateControls = function (container) {
        var $scope = container ? $(container) : $(document);
        var $inputs = $scope.find('.datecontrol');
        if (!$inputs.length) return;

        $inputs.each(function () {
            var $input = $(this);
            if (!$input.attr('id')) {
                $input.attr('id', 'datecontrol_auto_' + (++mpAutoIdCounter));
            }
            if ($.fn.datepicker) {
                try { $input.datepicker('destroy'); } catch (e) { }
            }
            if (!$input.parent().hasClass('modern-input-wrapper')) {
                $input.wrap('<div class="modern-input-wrapper" style="position: relative; display: inline-flex; align-items: center; width: 100%;"></div>');
            }
            if ($.fn.MonthPicker && !$input.hasClass('month-year-input')) {
                $input.MonthPicker({
                    Button: '<img class="month-picker-open-button" src="' + calImgSrc + '" onerror="this.onerror=null;this.style.display=\'none\';" />',
                    OnAfterMenuOpen: function () {
                        posicionarMenu($(this));
                        $('#MonthPicker_' + $(this).attr('id')).find('.ui-state-highlight').removeClass('ui-state-highlight');
                    },
                    OnAfterChooseMonth: function () {
                        $(this).trigger('change');
                    }
                });
            }
        });
    };

    window.initDateControls(document);

    // Abrir también al hacer clic o foco en el campo de texto
    $(document).on('click', '.datecontrol', function () {
        var $btn = $(this).siblings('img, .month-picker-open-button');
        if ($btn.length) {
            $btn.trigger('click');
        }
    });

    $(".date").datepicker({
        showOn: "button",
        buttonImage: calImgSrc,
        dateFormat: 'dd-mm-yy',
        onSelect: function () {
            $(this).trigger('change');
        }
    });

    // Prevencion de arrastre en opciones del menu lateral para evitar bloqueo de puntero / congelamiento
    $(document).on('dragstart', '.main-sidebar, .sidebar-menu, .sidebar-menu a, .sidebar-menu li, .sidebar-logout-btn', function (e) {
        e.preventDefault();
        return false;
    });

    // Helper global para mostrar estado "Procesando..." en el botón de lupa de la barra de filtros
    window.setSearchButtonLoading = function (target, isLoading) {
        var $btn = target ? $(target) : $('.modern-filter-toolbar, .report-filter-form, .alertas-filter-form')
            .find('button.btn-modern-generate, button.btn-modern-filter, button#btn_buscar, button[type="submit"]')
            .not('.no-loading, .dropdown-toggle')
            .filter(function () {
                return $(this).data('is-search-btn') === true || $(this).find('.fa-search').length > 0;
            })
            .first();

        if (!$btn.length) return;
        $btn.data('is-search-btn', true);

        if (isLoading) {
            if (!$btn.data('orig-search-html') && $btn.find('.fa-spinner').length === 0) {
                $btn.data('orig-search-html', $btn.html());
            }
            if (!$btn.data('is-loading')) {
                $btn.data('is-loading', true);
                $btn.prop('disabled', true);
                $btn.html('<i class="fa fa-spinner fa-spin" style="margin-right: 5px;"></i> Procesando...');
            }
            clearTimeout($btn.data('loading-failsafe'));
            $btn.data('loading-failsafe', setTimeout(function () {
                window.setSearchButtonLoading($btn, false);
            }, 15000));
        } else {
            clearTimeout($btn.data('loading-failsafe'));
            $btn.data('is-loading', false);
            $btn.prop('disabled', false);
            if ($btn.data('orig-search-html')) {
                $btn.html($btn.data('orig-search-html'));
            }
        }
    };

    // Activar "Procesando..." automáticamente en pantallas que consultan datos por AJAX
    var activeQueryAjaxCount = 0;
    var ajaxIgnoredUrls = [
        'chatbot', 'getpartial', 'getresumen', 'getseriealerta', 'actualizarfiltros',
        'getgraphoptions', 'gethistoricoindicador', 'alertas/obtener', 'marcarleida',
        'obtenerpendientes', 'notificac', 'signalr', 'export', 'excel', 'getsearchmenucatalog'
    ];

    function isMainQueryAjax(url) {
        if (!url) return false;
        var low = url.toLowerCase();
        for (var i = 0; i < ajaxIgnoredUrls.length; i++) {
            if (low.indexOf(ajaxIgnoredUrls[i]) !== -1) return false;
        }
        // Si es un gráfico dentro de un modal abierto en el Tablero, no bloquear la barra principal
        if (low.indexOf('indicadores/graficadetalle') !== -1 && $('#graphModal').hasClass('in')) {
            return false;
        }
        return true;
    }

    $(document).ajaxSend(function (event, jqxhr, settings) {
        if (settings && isMainQueryAjax(settings.url)) {
            jqxhr._isMainQuery = true;
            activeQueryAjaxCount++;
            window.setSearchButtonLoading(null, true);
        }
    });

    $(document).ajaxComplete(function (event, jqxhr) {
        if (jqxhr && jqxhr._isMainQuery) {
            activeQueryAjaxCount = Math.max(0, activeQueryAjaxCount - 1);
            if (activeQueryAjaxCount === 0) {
                window.setSearchButtonLoading(null, false);
            }
        }
    });

    // Prevención de doble envío en formularios y feedback visual de procesamiento
    $(document).on('submit', 'form:not([target="_blank"])', function (e) {
        var $form = $(this);
        var action = ($form.attr('action') || '').toLowerCase();
        
        // Excluir descargas/exportaciones donde no hay recarga de página completa
        if (action.indexOf('export') !== -1 || action.indexOf('excel') !== -1 || action.indexOf('descargar') !== -1 || $form.hasClass('no-double-submit-prevent')) {
            return;
        }

        if ($form.data('submitting') === true) {
            e.preventDefault();
            return false;
        }

        if (typeof $form.valid === 'function' && !$form.valid()) {
            return;
        }

        $form.data('submitting', true);
        var $btn = $form.find('button[type="submit"], input[type="submit"]').not('.no-loading').first();
        if ($btn.length) {
            var originalHtml = $btn.html();
            $btn.data('original-html', originalHtml);
            if ($btn.is('button')) {
                $btn.css('min-width', $btn.outerWidth() + 'px');
                $btn.html('<i class="fa fa-spinner fa-spin" style="margin-right: 5px;"></i> Procesando...');
            }
            
            // Failsafe timeout por si la respuesta es rápida o el usuario permanece en pantalla
            setTimeout(function () {
                $form.data('submitting', false);
                if ($btn.is('button') && $btn.data('original-html')) {
                    $btn.html($btn.data('original-html'));
                }
            }, 15000);
        }
    });
});

// =============================================================================
// Impresión limpia por pestaña activa (Balance General, ER, Origen y Aplicación)
// Aislado en IIFE independiente para garantizar disponibilidad en todas las vistas
// =============================================================================
(function () {
    var isPreparedForPrint = false;

    function getActivePrintTabPane() {
        return document.querySelector('.ffc-print-active-tab-page .tab-content > .tab-pane.active');
    }

    function updateDynamicPrintOrientation() {
        var activePane = getActivePrintTabPane();
        if (!activePane) return 'landscape';

        // Orientación horizontal (landscape) por defecto en todos los reportes financieros tabulados y gráficos
        var orientation = activePane.getAttribute('data-print-orientation') || 'landscape';

        var styleEl = document.getElementById('ffcDynamicPrintPageStyle');
        if (!styleEl) {
            styleEl = document.createElement('style');
            styleEl.id = 'ffcDynamicPrintPageStyle';
            document.head.appendChild(styleEl);
        }
        var pageMargin = (orientation === 'landscape') ? '8mm' : '10mm';
        styleEl.textContent = '@page { size: ' + orientation + '; margin: ' + pageMargin + '; }';
        return orientation;
    }

    function reflowChartsInActivePane(isPrintMode) {
        if (typeof Highcharts === 'undefined' || !Highcharts.charts) return;
        var activePane = getActivePrintTabPane();
        if (!activePane) return;

        Highcharts.charts.forEach(function (chart) {
            if (chart && chart.renderTo && activePane.contains(chart.renderTo)) {
                try {
                    if (isPrintMode === true) {
                        if (typeof chart._ffcOrigSpacingTop === 'undefined') {
                            var curTop = (chart.options && chart.options.chart && typeof chart.options.chart.spacingTop === 'number')
                                ? chart.options.chart.spacingTop
                                : (chart.spacing ? chart.spacing[0] : 55);
                            var curBot = (chart.options && chart.options.chart && typeof chart.options.chart.spacingBottom === 'number')
                                ? chart.options.chart.spacingBottom
                                : (chart.spacing ? chart.spacing[2] : 15);
                            chart._ffcOrigSpacingTop = curTop;
                            chart._ffcOrigSpacingBottom = curBot;
                            chart._ffcOrigAnim = chart.options && chart.options.chart ? chart.options.chart.animation : null;
                        }
                        var isPie = chart.options && chart.options.chart && chart.options.chart.type === 'pie';
                        var upd = {
                            chart: { animation: false },
                            plotOptions: { series: { animation: false } }
                        };
                        if (isPie) {
                            upd.chart.spacingTop = 6;
                            upd.chart.spacingBottom = 6;
                        } else if (chart._ffcOrigSpacingTop > 18) {
                            upd.chart.spacingTop = 18;
                        }
                        chart.update(upd, false);
                    } else if (isPrintMode === false && typeof chart._ffcOrigSpacingTop !== 'undefined') {
                        var restoreUpd = {
                            chart: {
                                animation: chart._ffcOrigAnim,
                                spacingTop: chart._ffcOrigSpacingTop,
                                spacingBottom: chart._ffcOrigSpacingBottom
                            },
                            plotOptions: { series: { animation: chart._ffcOrigAnim } }
                        };
                        chart.update(restoreUpd, false);
                    }
                    var w = chart.renderTo.clientWidth;
                    var h = chart.renderTo.clientHeight;
                    if (w > 0 && h > 0) {
                        chart.setSize(w, h, false);
                    } else {
                        chart.reflow();
                    }
                } catch (e) { }
            }
        });
    }

    function restoreAfterActiveTabPrint() {
        isPreparedForPrint = false;
        if (document.body && document.body.classList.contains('ffc-print-reflow-landscape')) {
            document.body.classList.remove('ffc-print-reflow-landscape');
            setTimeout(function () { reflowChartsInActivePane(false); }, 80);
        }
    }

    function initActiveTabPrintHooks() {
        if (!document.querySelector('.ffc-print-active-tab-page')) return;

        updateDynamicPrintOrientation();

        if (window.jQuery) {
            window.jQuery(document).on('shown.bs.tab', '.ffc-print-active-tab-page a[data-toggle="tab"]', function () {
                updateDynamicPrintOrientation();
            });
        }

        window.addEventListener('beforeprint', function () {
            if (isPreparedForPrint) return;
            var orientation = updateDynamicPrintOrientation();
            var activePane = getActivePrintTabPane();
            if (activePane && activePane.id === 'tab_composicion' && typeof window.ffcEnsureBalanceComposicionCharts === 'function') {
                try { window.ffcEnsureBalanceComposicionCharts(); } catch (e) { }
            }
            if (orientation === 'landscape' && activePane && (activePane.id === 'tab_composicion' || activePane.querySelector('.highcharts-container'))) {
                isPreparedForPrint = true;
                document.body.classList.add('ffc-print-reflow-landscape');
                reflowChartsInActivePane(true);
            }
        });

        window.addEventListener('afterprint', restoreAfterActiveTabPrint);

        if (window.matchMedia) {
            var mql = window.matchMedia('print');
            var onPrintMediaChange = function (e) {
                if (!e.matches) {
                    restoreAfterActiveTabPrint();
                }
            };
            if (typeof mql.addEventListener === 'function') {
                mql.addEventListener('change', onPrintMediaChange);
            } else if (typeof mql.addListener === 'function') {
                mql.addListener(onPrintMediaChange);
            }
        }
    }

    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', initActiveTabPrintHooks);
    } else {
        initActiveTabPrintHooks();
    }

    window.ffcPrintActiveTab = function (opts) {
        opts = opts || {};
        if (window.jQuery) {
            window.jQuery('.btn-group.open').removeClass('open');
        }

        var orientation = updateDynamicPrintOrientation();
        var activePane = getActivePrintTabPane();

        if (typeof opts.prepareCharts === 'function') {
            try { opts.prepareCharts(); } catch (e) { }
        }

        var hasCharts = activePane && (activePane.id === 'tab_composicion' || activePane.querySelector('.highcharts-container'));
        if (hasCharts && orientation === 'landscape') {
            isPreparedForPrint = true;
            document.body.classList.add('ffc-print-reflow-landscape');
            setTimeout(function () {
                reflowChartsInActivePane(true);
                setTimeout(function () {
                    window.print();
                }, 150);
            }, 80);
        } else {
            window.print();
        }
        return false;
    };
})();


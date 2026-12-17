// ==========================================================================
// FFC / SAC - CONFIGURACIÓN CORPORATIVA UNIFICADA DE HIGHCHARTS
// Consolida los 3 bloques históricos en una única configuración autoritativa
// Paleta Corporativa FFC: #0071AD (Primario), #003F6B (Oscuro), #FE7235 (Naranja)
// ==========================================================================
(function () {
    'use strict';

    var FONT_STACK = '-apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif';
    var FFC_PALETTE = [
        '#0071AD', '#6DB5CB', '#003F6B', '#B7D8DF', '#94A3B8',
        '#FE7235', '#565656', '#0099D6', '#CBD5E1', '#D95B26'
    ];

    // Normalización universal de etiquetas de período (ej. "08/2026" -> "Ago.-26")
    window.formatearMesPeriodo = function (val) {
        if (!val && val !== 0) return '';
        var str = ('' + val).trim();
        if (!str) return '';
        var meses = ['Ene.', 'Feb.', 'Mar.', 'Abr.', 'May.', 'Jun.', 'Jul.', 'Ago.', 'Set.', 'Oct.', 'Nov.', 'Dic.'];

        // 1. M-yyyy, MM-yyyy, M.yyyy, M/yyyy
        var m = str.match(/^(\d{1,2})[-/. ](\d{2,4})$/);
        if (m) {
            var mes = parseInt(m[1], 10);
            var anio = parseInt(m[2], 10);
            if (mes >= 1 && mes <= 12) {
                if (anio >= 1990 && anio <= 2100) {
                    return meses[mes - 1] + '-' + ('' + anio).slice(-2);
                } else if (anio >= 20 && anio <= 45) {
                    return meses[mes - 1] + '-' + anio;
                }
            }
        }

        // 2. yyyy-M o yyyy-MM
        var mY = str.match(/^(\d{4})[-/. ](\d{1,2})$/);
        if (mY) {
            var anio2 = parseInt(mY[1], 10);
            var mes2 = parseInt(mY[2], 10);
            if (mes2 >= 1 && mes2 <= 12 && anio2 >= 1990 && anio2 <= 2100) {
                return meses[mes2 - 1] + '-' + ('' + anio2).slice(-2);
            }
        }

        // 3. yyyy-MM-dd
        var mISO = str.match(/^(\d{4})[-/. ](\d{1,2})[-/. ](\d{1,2})/);
        if (mISO) {
            var anio3 = parseInt(mISO[1], 10);
            var mes3 = parseInt(mISO[2], 10);
            if (mes3 >= 1 && mes3 <= 12 && anio3 >= 1990 && anio3 <= 2100) {
                return meses[mes3 - 1] + '-' + ('' + anio3).slice(-2);
            }
        }

        // 4. dd/MM/yyyy o dd-MM-yyyy
        var mDMY = str.match(/^(\d{1,2})[-/. ](\d{1,2})[-/. ](\d{4})$/);
        if (mDMY) {
            var mes4 = parseInt(mDMY[2], 10);
            var anio4 = parseInt(mDMY[3], 10);
            if (mes4 >= 1 && mes4 <= 12 && anio4 >= 1990 && anio4 <= 2100) {
                return meses[mes4 - 1] + '-' + ('' + anio4).slice(-2);
            }
        }

        // 5. Mes en texto (ej. "Enero 2025", "ene.-25")
        var mTxt = str.match(/^([a-zA-ZáéíóúÁÉÍÓÚ.]+)[-/\s]+(\d{2,4})$/);
        if (mTxt) {
            var txt = mTxt[1].toLowerCase().replace(/\./g, '');
            var anioVal = parseInt(mTxt[2], 10);
            var dictMeses = {
                'ene': 1, 'enero': 1, 'feb': 2, 'febrero': 2, 'mar': 3, 'marzo': 3,
                'abr': 4, 'abril': 4, 'may': 5, 'mayo': 5, 'jun': 6, 'junio': 6,
                'jul': 7, 'julio': 7, 'ago': 8, 'agosto': 8,
                'set': 9, 'sep': 9, 'setiembre': 9, 'septiembre': 9,
                'oct': 10, 'octubre': 10, 'nov': 11, 'noviembre': 11, 'dic': 12, 'diciembre': 12
            };
            if (dictMeses[txt] && ((anioVal >= 1990 && anioVal <= 2100) || (anioVal >= 20 && anioVal <= 45))) {
                var anioStr = anioVal >= 100 ? ('' + anioVal).slice(-2) : ('' + anioVal);
                return meses[dictMeses[txt] - 1] + '-' + anioStr;
            }
        }

        return str;
    };

    window.formatGlobalChartTooltip = function (ctx) {
        if (!ctx) return '';
        var p0 = (ctx.points && ctx.points.length > 0) ? ctx.points[0] : (ctx.point || ctx);
        var xAxis = (p0 && p0.series && p0.series.xAxis) ? p0.series.xAxis : null;
        var sanitize = window.sanitizeTextAccents || function (s) { return s; };

        var headerText = '';
        if (ctx.category !== undefined && ctx.category !== null && ('' + ctx.category).trim() !== '') {
            headerText = '' + ctx.category;
        } else if (p0 && p0.category !== undefined && p0.category !== null && ('' + p0.category).trim() !== '') {
            headerText = '' + p0.category;
        } else if (xAxis && xAxis.categories && p0 && p0.x !== undefined && xAxis.categories[p0.x]) {
            headerText = '' + xAxis.categories[p0.x];
        } else if (p0 && p0.key !== undefined && p0.key !== null) {
            var kStr = '' + p0.key;
            if (isNaN(Number(kStr)) || kStr.indexOf('-') !== -1 || kStr.indexOf('/') !== -1) {
                headerText = kStr;
            }
        } else if (p0 && p0.name) {
            headerText = '' + p0.name;
        }

        if (headerText && /^\d+$/.test(headerText.trim())) {
            headerText = '';
        }
        headerText = window.formatearMesPeriodo(sanitize(headerText));

        function formatTooltipVal(point) {
            var val = point.y;
            if (val === null || typeof val === 'undefined') return '-';

            var sName = (point.series && point.series.name) ? point.series.name.toLowerCase() : '';
            var yAxisOpts = (point.series && point.series.yAxis && point.series.yAxis.options) ? point.series.yAxis.options : {};
            var yTitle = (yAxisOpts.title && yAxisOpts.title.text) ? yAxisOpts.title.text.toLowerCase() : '';
            var yLabels = yAxisOpts.labels || {};
            var sSuffix = (point.series && point.series.tooltipOptions && point.series.tooltipOptions.valueSuffix) ||
                          (point.series && point.series.userOptions && point.series.userOptions.tooltip && point.series.userOptions.tooltip.valueSuffix) ||
                          (point.series && point.series.options && point.series.options.tooltip && point.series.options.tooltip.valueSuffix) || '';

            var isExplicitNonPercent = sName.indexOf('monto') !== -1 ||
                                       sName.indexOf('saldo') !== -1 ||
                                       sName.indexOf('financiamiento') !== -1 ||
                                       sName.indexOf('cantidad') !== -1 ||
                                       sName.indexOf('personas') !== -1 ||
                                       sName.indexOf('asociados') !== -1 ||
                                       sName.indexOf('ahorrantes') !== -1 ||
                                       (sSuffix.indexOf('M') !== -1) ||
                                       (sSuffix.indexOf('personas') !== -1);

            if (point.percentage !== undefined && point.series && point.series.type === 'column' &&
                point.series.chart && point.series.chart.options && point.series.chart.options.plotOptions &&
                point.series.chart.options.plotOptions.column && point.series.chart.options.plotOptions.column.stacking === 'percent' &&
                !isExplicitNonPercent) {
                return Highcharts.numberFormat(point.percentage, 2, '.', ',') + '%';
            }

            var isYAxisPercent = yTitle.indexOf('%') !== -1 ||
                                 yTitle.indexOf('porcent') !== -1 ||
                                 (yLabels.formatter && ('' + yLabels.formatter).indexOf('Percent') !== -1);

            var isPct = !isExplicitNonPercent && (
                        sSuffix.indexOf('%') !== -1 ||
                        sName.indexOf('%') !== -1 ||
                        sName.indexOf('variac') !== -1 ||
                        sName.indexOf('tasa') !== -1 ||
                        sName.indexOf('ponderada') !== -1 ||
                        sName.indexOf('porcent') !== -1 ||
                        sName.indexOf('margen') !== -1 ||
                        sName.indexOf('suficiencia') !== -1 ||
                        sName.indexOf('cobertura') !== -1 ||
                        sName.indexOf('mora') !== -1 ||
                        sName.indexOf('al d') !== -1 ||
                        isYAxisPercent);

            if (isPct) {
                return Highcharts.numberFormat(val, 2, '.', ',') + '%';
            }

            if (sSuffix && sSuffix.trim() !== '') {
                if (sSuffix.trim() === 'M' || sName.indexOf('monto') !== -1 || sName.indexOf('financiamiento') !== -1) {
                    return '\u20a1' + Highcharts.numberFormat(val, 2, '.', ',') + ' M';
                }
                return Highcharts.numberFormat(val, 2, '.', ',') + ' ' + sSuffix.trim();
            }

            if (sName.indexOf('monto') !== -1 || sName.indexOf('financiamiento') !== -1) {
                return '\u20a1' + Highcharts.numberFormat(val, 2, '.', ',') + ' M';
            }

            return (val % 1 !== 0)
                ? Highcharts.numberFormat(val, 2, '.', ',')
                : Highcharts.numberFormat(val, 0, '.', ',');
        }

        var html = '<div class="fga-chart-tooltip" style="min-width: 260px; padding: 12px 16px;">';
        if (headerText && headerText.trim() !== '') {
            html += '<div class="tt-header">' + headerText + '</div>';
        }
        html += '<table class="tt-table">';

        var pointsList = (ctx.points && ctx.points.length > 0) ? ctx.points : [ctx.point || ctx];
        for (var i = 0; i < pointsList.length; i++) {
            var pt = pointsList[i];
            if (pt.series && pt.series.visible === false) continue;
            var sColor = (pt.color || (pt.series && pt.series.color) || (ctx.series && ctx.series.color) || '#0071AD');
            var sName = (pt.series && pt.series.name) ? pt.series.name : ((ctx.series && ctx.series.name) ? ctx.series.name : (pt.name || 'Valor'));
            sName = sanitize(sName);
            var sVal = formatTooltipVal(pt);

            html += '<tr>';
            html += '<td class="tt-bullet" style="padding: 4px 8px 4px 0; vertical-align: middle;"><span style="display:inline-block;width:9px;height:9px;border-radius:50%;background-color:' + sColor + ';"></span></td>';
            html += '<td class="tt-name" style="padding: 4px 18px 4px 0; vertical-align: middle; white-space: nowrap;">' + sName + ':</td>';
            html += '<td class="tt-val" style="padding: 4px 0; vertical-align: middle; white-space: nowrap;">' + sVal + '</td>';
            html += '</tr>';
        }

        html += '</table></div>';
        return html;
    };

    window.formatMillion = function () {
        if (typeof Highcharts !== 'undefined' && Highcharts.numberFormat) {
            return Highcharts.numberFormat(this.value, 0, '.', ',');
        }
        return this.value;
    };

    window.formatPercent = function () {
        return this.value + ' %';
    };

    if (typeof Highcharts === 'undefined') return;

    // Ícono personalizado de descarga en menú de Highcharts
    if (Highcharts.SVGRenderer && Highcharts.SVGRenderer.prototype.symbols) {
        var customDownloadSymbol = function (x, y) {
            return [
                'M', x + 1, y + 8, 'L', x + 1, y + 12, 'L', x + 11, y + 12, 'L', x + 11, y + 8,
                'M', x + 6, y + 2, 'L', x + 6, y + 8,
                'M', x + 3, y + 5, 'L', x + 6, y + 8, 'L', x + 9, y + 5
            ];
        };
        Highcharts.SVGRenderer.prototype.symbols.download = customDownloadSymbol;
        Highcharts.SVGRenderer.prototype.symbols.menu = customDownloadSymbol;
        Highcharts.SVGRenderer.prototype.symbols.printer = customDownloadSymbol;
        Highcharts.SVGRenderer.prototype.symbols.menuball = customDownloadSymbol;
    }

    var anim = null;
    try {
        anim = localStorage.getItem('fga_charts_animation');
        if (anim === null) {
            localStorage.setItem('fga_charts_animation', 'true');
        }
    } catch (e) { }
    var isAnimEnabled = (anim === null || anim === 'true');
    var animFast = isAnimEnabled ? { duration: 350, easing: 'easeOutCubic' } : false;

    // Única llamada autoritativa a Highcharts.setOptions
    Highcharts.setOptions({
        credits: { enabled: false },
        colors: FFC_PALETTE,
        lang: {
            decimalPoint: '.',
            thousandsSep: ',',
            numericSymbols: null,
            categoryHeader: 'Per\u00edodo',
            categoryDatetimeHeader: 'Fecha',
            viewData: '<i class="fa fa-table" style="color: #0071AD; margin-right: 10px; width: 16px; text-align: center;"></i> Ver datos',
            hideData: '<i class="fa fa-table" style="color: #0071AD; margin-right: 10px; width: 16px; text-align: center;"></i> Ocultar datos',
            exportData: {
                annotationHeader: 'Anotaciones',
                categoryHeader: 'Per\u00edodo',
                categoryDatetimeHeader: 'Fecha/Hora'
            },
            downloadPNG: '<i class="fa fa-picture-o" style="color: #0071AD; margin-right: 10px; width: 16px; text-align: center;"></i> Descargar PNG',
            downloadJPEG: '<i class="fa fa-picture-o" style="color: #0071AD; margin-right: 10px; width: 16px; text-align: center;"></i> Descargar JPEG',
            downloadSVG: '<i class="fa fa-share-alt" style="color: #0071AD; margin-right: 10px; width: 16px; text-align: center;"></i> Descargar SVG',
            downloadCSV: '<i class="fa fa-file-excel-o" style="color: #15803d; margin-right: 10px; width: 16px; text-align: center;"></i> Descargar CSV',
            downloadXLS: '<i class="fa fa-file-excel-o" style="color: #15803d; margin-right: 10px; width: 16px; text-align: center;"></i> Descargar Excel (XLS)',
            downloadPDF: '<i class="fa fa-file-pdf-o" style="color: #dc2626; margin-right: 10px; width: 16px; text-align: center;"></i> Descargar PDF',
            contextButtonTitle: 'Descargar opciones del gr\u00e1fico'
        },
        chart: {
            backgroundColor: '#ffffff',
            spacingTop: 55,
            spacingRight: 15,
            animation: animFast,
            style: { fontFamily: FONT_STACK }
        },
        title: {
            margin: 28,
            style: { fontSize: '15px', fontWeight: '700', color: '#0f172a', fontFamily: FONT_STACK }
        },
        subtitle: {
            margin: 22,
            style: { fontSize: '12px', fontWeight: '500', color: '#64748b', fontFamily: FONT_STACK }
        },
        xAxis: {
            lineColor: '#cbd5e1',
            tickColor: '#cbd5e1',
            labels: {
                style: { color: '#334155', fontSize: '11.5px', fontWeight: '600', fontFamily: FONT_STACK },
                formatter: function () {
                    var val = (this.value !== undefined && this.value !== null) ? this.value : '';
                    return window.formatearMesPeriodo ? window.formatearMesPeriodo(val) : val;
                }
            }
        },
        yAxis: {
            maxPadding: 0.14,
            labels: {
                style: { color: '#334155', fontSize: '11.5px', fontWeight: '600', fontFamily: FONT_STACK }
            },
            title: {
                style: { color: '#003F6B', fontSize: '12.5px', fontWeight: '700', fontFamily: FONT_STACK }
            }
        },
        legend: {
            itemStyle: { color: '#334155', fontWeight: '600', fontSize: '12px', fontFamily: FONT_STACK },
            itemHoverStyle: { color: '#0071AD' }
        },
        tooltip: {
            shared: true,
            useHTML: true,
            outside: true,
            formatter: function () {
                return window.formatGlobalChartTooltip ? window.formatGlobalChartTooltip(this) : null;
            },
            backgroundColor: 'transparent',
            borderColor: 'transparent',
            borderRadius: 0,
            borderWidth: 0,
            shadow: false,
            padding: 0,
            style: { color: '#1e293b', fontSize: '12px', fontFamily: FONT_STACK }
        },
        plotOptions: {
            series: {
                animation: animFast,
                marker: { radius: 4, lineWidth: 0 },
                dataLabels: {
                    style: { fontSize: '11.5px', fontWeight: '700', fontFamily: FONT_STACK, textOutline: 'none' }
                }
            },
            spline: {
                animation: animFast,
                lineWidth: 3,
                dataLabels: {
                    style: { fontSize: '11.5px', fontWeight: '700' },
                    backgroundColor: 'rgba(255, 255, 255, 0.95)',
                    borderColor: '#cbd5e1',
                    borderWidth: 1,
                    borderRadius: 4,
                    padding: 3,
                    y: -10
                }
            },
            areaspline: {
                animation: animFast,
                fillOpacity: 0.18,
                lineWidth: 2,
                dataLabels: {
                    style: { fontSize: '11.5px', fontWeight: '700' },
                    backgroundColor: 'rgba(255, 255, 255, 0.95)',
                    borderColor: '#cbd5e1',
                    borderWidth: 1,
                    borderRadius: 4,
                    padding: 3,
                    y: -10
                }
            },
            line: {
                animation: animFast,
                lineWidth: 2.5,
                dataLabels: {
                    style: { fontSize: '11.5px', fontWeight: '700' },
                    backgroundColor: 'rgba(255, 255, 255, 0.95)',
                    borderColor: '#cbd5e1',
                    borderWidth: 1,
                    borderRadius: 4,
                    padding: 3,
                    y: -10
                }
            },
            column: {
                animation: animFast,
                borderRadius: 4,
                borderWidth: 0,
                dataLabels: { style: { fontSize: '11.5px', fontWeight: '700' } }
            },
            bar: {
                animation: animFast,
                borderRadius: 4,
                borderWidth: 0,
                dataLabels: { style: { fontSize: '11.5px', fontWeight: '700' } }
            },
            pie: {
                dataLabels: { style: { fontSize: '11.5px', fontWeight: '700' } }
            }
        },
        navigation: {
            menuStyle: {
                background: '#ffffff',
                border: '1px solid #e2e8f0',
                borderRadius: '10px',
                boxShadow: '0 10px 25px -5px rgba(15, 23, 42, 0.12), 0 8px 10px -6px rgba(15, 23, 42, 0.08)',
                padding: '6px',
                zIndex: 99999
            },
            menuItemStyle: {
                color: '#003F6B',
                background: '#ffffff',
                padding: '8px 14px',
                fontWeight: '600',
                fontSize: '12px',
                fontFamily: FONT_STACK,
                borderRadius: '6px',
                cursor: 'pointer',
                transition: 'all 0.15s ease'
            },
            menuItemHoverStyle: {
                background: '#e6f1f8',
                color: '#0071AD'
            }
        },
        exporting: {
            tableCaption: 'Detalle de Datos',
            csv: { categoryHeader: 'Per\u00edodo', categoryDatetimeHeader: 'Fecha' },
            buttons: {
                contextButton: {
                    align: 'right',
                    verticalAlign: 'top',
                    y: -44,
                    x: 0,
                    width: 105,
                    zIndex: 999,
                    text: 'Descargar \u25be',
                    theme: {
                        fill: '#ffffff',
                        stroke: '#cbd5e1',
                        'stroke-width': 1,
                        r: 6,
                        padding: 6,
                        height: 16,
                        style: {
                            color: '#475569',
                            fontWeight: '600',
                            fontSize: '12px',
                            fontFamily: FONT_STACK,
                            cursor: 'pointer'
                        },
                        states: {
                            hover: {
                                fill: '#e6f1f8',
                                stroke: '#6DB5CB',
                                style: { color: '#0071AD' }
                            },
                            select: { fill: '#e6f1f8' }
                        }
                    },
                    menuItems: [
                        'viewData', 'separator',
                        'downloadPNG', 'downloadJPEG', 'downloadSVG', 'separator',
                        'downloadCSV', 'downloadXLS', 'downloadPDF'
                    ]
                }
            }
        }
    });

    if (Highcharts.defaultOptions && Highcharts.defaultOptions.lang) {
        Highcharts.defaultOptions.lang.thousandsSep = ',';
        Highcharts.defaultOptions.lang.decimalPoint = '.';
    }

    // Interceptores globales para normalizar meses y mantener visible el botón Descargar
    if (Highcharts.wrap) {
        Highcharts.wrap(Highcharts.Chart.prototype, 'init', function (proceed, userOptions, callback) {
            try {
                if (userOptions && userOptions.xAxis) {
                    var axes = Array.isArray(userOptions.xAxis) ? userOptions.xAxis : [userOptions.xAxis];
                    axes.forEach(function (axis) {
                        if (axis && axis.categories && Array.isArray(axis.categories)) {
                            for (var i = 0; i < axis.categories.length; i++) {
                                axis.categories[i] = window.formatearMesPeriodo(axis.categories[i]);
                            }
                        }
                    });
                }
                if (userOptions && userOptions.tooltip && typeof userOptions.tooltip.formatter === 'function' && !userOptions.tooltip._ffcWrapped) {
                    var origFmt = userOptions.tooltip.formatter;
                    userOptions.tooltip.useHTML = true;
                    userOptions.tooltip.backgroundColor = 'transparent';
                    userOptions.tooltip.borderColor = 'transparent';
                    userOptions.tooltip.borderWidth = 0;
                    userOptions.tooltip.shadow = false;
                    userOptions.tooltip.padding = 0;
                    userOptions.tooltip._ffcWrapped = true;
                    userOptions.tooltip.formatter = function () {
                        var html = origFmt.apply(this, arguments);
                        if (typeof html === 'string' && html.indexOf('fga-chart-tooltip') === -1) {
                            return '<div class="fga-chart-tooltip" style="min-width: 220px; padding: 12px 15px;">' + html + '</div>';
                        }
                        return html;
                    };
                }
            } catch (e) { }
            return proceed.call(this, userOptions, callback);
        });

        if (Highcharts.Axis && Highcharts.Axis.prototype.setCategories) {
            Highcharts.wrap(Highcharts.Axis.prototype, 'setCategories', function (proceed, newCategories, redraw) {
                try {
                    if (newCategories && Array.isArray(newCategories)) {
                        for (var i = 0; i < newCategories.length; i++) {
                            newCategories[i] = window.formatearMesPeriodo(newCategories[i]);
                        }
                    }
                } catch (e) { }
                return proceed.call(this, newCategories, redraw);
            });
        }

        function bringExportFront(chart) {
            try {
                if (chart.exportingGroup) {
                    chart.exportingGroup.attr({ zIndex: 999 });
                    if (typeof chart.exportingGroup.toFront === 'function') chart.exportingGroup.toFront();
                }
                if (chart.exportSVGElements && chart.exportSVGElements[0]) {
                    chart.exportSVGElements[0].attr({ zIndex: 999 });
                    if (typeof chart.exportSVGElements[0].toFront === 'function') chart.exportSVGElements[0].toFront();
                }
            } catch (e) { }
        }

        Highcharts.wrap(Highcharts.Chart.prototype, 'render', function (proceed) {
            var res = proceed.apply(this, Array.prototype.slice.call(arguments, 1));
            bringExportFront(this);
            return res;
        });

        Highcharts.wrap(Highcharts.Chart.prototype, 'redraw', function (proceed) {
            var res = proceed.apply(this, Array.prototype.slice.call(arguments, 1));
            bringExportFront(this);
            return res;
        });
    }
})();

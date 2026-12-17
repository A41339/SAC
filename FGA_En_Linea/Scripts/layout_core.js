// ==========================================================================
// FFC / SAC - NÚCLEO JS DEL LAYOUT (Toasts, Navegación, Búsqueda, Alertas, Modales)
// Extraído de Views/Shared/_Layout.cshtml para caché estático y reducción de HTML
// ==========================================================================
(function () {
    'use strict';

    // ----------------------------------------------------------------------
    // 1. Sistema Universal de Notificaciones Toast Flotantes (FFC Modern UI)
    // ----------------------------------------------------------------------
    var shownMessages = {};

    window.sanitizeTextAccents = function (str) {
        if (!str) return str;
        var res = '' + str;
        if (res.indexOf('&') !== -1) {
            try { res = $('<textarea/>').html(res).text(); } catch (e) { }
        }
        res = res
            .replace(/Categor\u00c3a/g, 'Per\u00edodo')
            .replace(/categor\u00c3a/g, 'per\u00edodo')
            .replace(/Men\u00c3\u0192\u00c2\u00ba/g, 'Men\u00fa')
            .replace(/Men\u00c3\u00c2\u00ba/g, 'Men\u00fa')
            .replace(/Men\u00c3\u00ba/g, 'Men\u00fa')
            .replace(/\u00c3\u0192\u00c2\u00a1/g, '\u00e1').replace(/\u00c3\u0192\u00c2\u00a9/g, '\u00e9').replace(/\u00c3\u0192\u00c2\u00ad/g, '\u00ed')
            .replace(/\u00c3\u0192\u00c2\u00b3/g, '\u00f3').replace(/\u00c3\u0192\u00c2\u00ba/g, '\u00fa').replace(/\u00c3\u0192\u00c2\u00b1/g, '\u00f1')
            .replace(/\u00c3\u00a1/g, '\u00e1').replace(/\u00c3\u00a9/g, '\u00e9').replace(/\u00c3\u00ad/g, '\u00ed')
            .replace(/\u00c3\u00b3/g, '\u00f3').replace(/\u00c3\u00ba/g, '\u00fa').replace(/\u00c3\u00b1/g, '\u00f1')
            .replace(/\u00c3\u2030/g, '\u00c9').replace(/\u00c3\u201c/g, '\u00d3').replace(/\u00c3\u0161/g, '\u00da').replace(/\u00c3\u2018/g, '\u00d1');
        return res;
    };

    window.fixDomEncoding = function (root) {
        try {
            if (document.title && (document.title.indexOf('\u00c3') !== -1 || document.title.indexOf('&') !== -1)) {
                document.title = window.sanitizeTextAccents(document.title);
            }
            var target = root || document.body;
            if (!target) return;
            var walker = document.createTreeWalker(target, NodeFilter.SHOW_TEXT, null, false);
            var node;
            while ((node = walker.nextNode())) {
                if (node.nodeValue && node.nodeValue.indexOf('\u00c3') !== -1) {
                    node.nodeValue = window.sanitizeTextAccents(node.nodeValue);
                }
            }
        } catch (e) { }
    };

    window.mostrarToast = function (mensaje, tipo, titulo, duracion) {
        if (!mensaje) return;
        tipo = tipo || 'success';
        duracion = duracion || (tipo === 'error' || tipo === 'danger' ? 5000 : 3500);

        var iconClass = 'fa-check-circle';
        if (tipo === 'error' || tipo === 'danger') {
            tipo = 'error';
            iconClass = 'fa-times-circle';
        } else if (tipo === 'warning' || tipo === 'advertencia') {
            tipo = 'warning';
            iconClass = 'fa-exclamation-triangle';
        } else if (tipo === 'info') {
            iconClass = 'fa-info-circle';
        } else {
            tipo = 'success';
        }

        var cleanMsg = window.sanitizeTextAccents(mensaje);
        if (typeof cleanMsg === 'string') {
            cleanMsg = cleanMsg.replace(/^(\s*<br\s*\/?>)+/gi, '').trim();
        }

        var dedupeKey = tipo + ':' + cleanMsg;
        if (shownMessages[dedupeKey]) return;
        shownMessages[dedupeKey] = true;
        setTimeout(function () { delete shownMessages[dedupeKey]; }, 1500);

        var $container = $('#fgaToastContainer');
        if ($container.length === 0) {
            $container = $('<div id="fgaToastContainer" class="fga-toast-container"></div>').appendTo('body');
        }

        var cleanTitle = titulo ? window.sanitizeTextAccents(titulo) : '';
        var titleHtml = cleanTitle ? '<div class="toast-title">' + cleanTitle + '</div>' : '';

        var $toast = $(
            '<div class="fga-toast-item toast-' + tipo + '">' +
                '<i class="fa ' + iconClass + ' toast-icon"></i>' +
                '<div class="toast-body">' +
                    titleHtml +
                    '<div class="toast-message">' + cleanMsg + '</div>' +
                '</div>' +
                '<button type="button" class="toast-close" title="Cerrar">&times;</button>' +
            '</div>'
        );

        $container.append($toast);

        function cerrarToast() {
            clearTimeout(removeTimer);
            $toast.css('animation', 'fgaToastFadeOut 0.3s forwards');
            setTimeout(function () { $toast.remove(); }, 300);
        }

        var removeTimer = setTimeout(cerrarToast, duracion);
        $toast.find('.toast-close').on('click', cerrarToast);
    };

    window.mostrarToastExito = function (m, t) { window.mostrarToast(m, 'success', t); };
    window.mostrarToastError = function (m, t) { window.mostrarToast(m, 'error', t || 'Atenci\u00f3n'); };
    window.mostrarToastInfo = function (m, t) { window.mostrarToast(m, 'info', t); };
    window.mostrarToastAdvertencia = function (m, t) { window.mostrarToast(m, 'warning', t || 'Advertencia'); };

    // Modal de confirmación institucional FFC (reemplaza confirm() nativo del navegador)
    window.confirmarAccionFFC = function (mensaje, onConfirm, opciones) {
        opciones = opciones || {};
        var titulo = opciones.titulo || 'Confirmar acci\u00f3n';
        var textoConfirmar = opciones.textoConfirmar || 'Confirmar';
        var textoCancelar = opciones.textoCancelar || 'Cancelar';
        var peligroso = !!opciones.peligroso;

        if (!window.jQuery || typeof jQuery.fn.modal !== 'function') {
            if (window.confirm(mensaje) && typeof onConfirm === 'function') {
                onConfirm();
            }
            return;
        }

        var $modal = $('#modalConfirmarAccionFFC');
        if (!$modal.length) {
            var html =
                '<div class="modal fade" id="modalConfirmarAccionFFC" tabindex="-1" role="dialog" aria-hidden="true" style="z-index: 10900;">' +
                '  <div class="modal-dialog modal-sm" style="max-width: 440px; width: 92%; margin: 110px auto;">' +
                '    <div class="modal-content" style="border-radius: 12px; overflow: hidden; border: none; box-shadow: 0 18px 40px rgba(15,23,42,0.22);">' +
                '      <div class="modal-header" style="background: linear-gradient(135deg, #003F6B 0%, #0071AD 100%); color: #ffffff; padding: 13px 18px; display: flex; align-items: center; justify-content: space-between;">' +
                '        <h4 class="modal-title" id="ffcConfirmTitle" style="margin: 0; font-size: 14.5px; font-weight: 700; color: #ffffff !important; display: flex; align-items: center; gap: 8px;"></h4>' +
                '        <button type="button" class="close" data-dismiss="modal" aria-label="Cerrar" style="color: #ffffff !important; opacity: 0.9; font-size: 20px; line-height: 1; margin: 0;">&times;</button>' +
                '      </div>' +
                '      <div class="modal-body" style="padding: 20px 20px 18px 20px; background: #ffffff;">' +
                '        <p id="ffcConfirmMessage" style="margin: 0; font-size: 13.5px; color: #334155; line-height: 1.55;"></p>' +
                '      </div>' +
                '      <div class="modal-footer" style="background: #f8fafc; border-top: 1px solid #e2e8f0; padding: 11px 18px; display: flex; justify-content: flex-end; gap: 8px;">' +
                '        <button type="button" id="ffcConfirmCancelBtn" class="btn btn-default" data-dismiss="modal" style="border-radius: 7px; font-weight: 600; font-size: 12.5px; padding: 6px 15px;"></button>' +
                '        <button type="button" id="ffcConfirmOkBtn" class="btn btn-primary" style="border-radius: 7px; font-weight: 600; font-size: 12.5px; padding: 6px 16px;"></button>' +
                '      </div>' +
                '    </div>' +
                '  </div>' +
                '</div>';
            $('body').append(html);
            $modal = $('#modalConfirmarAccionFFC');
        }

        var iconClass = peligroso ? 'fa-exclamation-triangle' : 'fa-question-circle';
        $modal.find('#ffcConfirmTitle').html('<i class="fa ' + iconClass + '"></i> ' + $('<div>').text(titulo).html());
        $modal.find('#ffcConfirmMessage').text(mensaje || '');
        $modal.find('#ffcConfirmCancelBtn').text(textoCancelar);

        var $okBtn = $modal.find('#ffcConfirmOkBtn');
        $okBtn.text(textoConfirmar);
        if (peligroso) {
            $okBtn.css({ background: '#FE7235', borderColor: '#ea580c', color: '#ffffff' });
        } else {
            $okBtn.css({ background: '#0071AD', borderColor: '#005A8C', color: '#ffffff' });
        }

        $okBtn.off('click.ffcConfirm').on('click.ffcConfirm', function () {
            $modal.modal('hide');
            if (typeof onConfirm === 'function') {
                onConfirm();
            }
        });

        $modal.modal('show');
    };

    if (window.jQuery) {
        jQuery.sticky = function (msg, opts) {
            var tipo = 'success';
            if (opts && opts.stickyClass) {
                var sc = ('' + opts.stickyClass).toLowerCase();
                if (sc.indexOf('error') !== -1 || sc.indexOf('danger') !== -1 || sc.indexOf('fail') !== -1) tipo = 'error';
                else if (sc.indexOf('warn') !== -1) tipo = 'warning';
                else if (sc.indexOf('info') !== -1) tipo = 'info';
            }
            window.mostrarToast(msg, tipo);
            return { id: Math.floor(Math.random() * 99999), duplicate: 'no', displayed: true, position: 'top-right' };
        };
        if (jQuery.fn) {
            jQuery.fn.sticky = function (msg, opts) { return jQuery.sticky(msg || $(this).html(), opts); };
        }
    }

    // ----------------------------------------------------------------------
    // 2. Inicialización principal al cargar el DOM
    // ----------------------------------------------------------------------
    $(document).ready(function () {
        var cfg = window.FFC_CONFIG || {};

        // Corrección ligera de encoding solo al cargar y al redibujar tablas (sin MutationObserver global en document.body)
        document.title = window.sanitizeTextAccents(document.title);
        window.fixDomEncoding();
        $(document).on('draw.dt init.dt', function (e) {
            if (e && e.target) window.fixDomEncoding(e.target);
        });

        // Auto-captura de alertas estáticas heredadas (alert-success / alert-danger)
        setTimeout(function () {
            $('.alert.alert-success:visible, .alert.alert-danger:visible').each(function () {
                var $el = $(this);
                if ($el.hasClass('no-toast') || $el.closest('.modal').length) return;
                var msg = $el.clone().children('button, .close, i.fa').remove().end().text().trim();
                if (msg && msg.length > 2) {
                    window.mostrarToast(msg, $el.hasClass('alert-danger') ? 'error' : 'success');
                    $el.slideUp(200);
                }
            });
        }, 120);

        // Preferencias del sistema (ParameterPartial)
        $(document).on('change', '.config', function () {
            if ($('#ckc_configMenu').is(':checked')) $('body').addClass('sidebar-collapse');
            else $('body').removeClass('sidebar-collapse');

            if (cfg.parameterConfigUrl) {
                $.ajax({
                    async: true,
                    type: 'GET',
                    dataType: 'json',
                    global: false,
                    url: cfg.parameterConfigUrl,
                    data: {
                        yAxis: $('#ckc_configYAxis').is(':checked'),
                        columnDetail: $('#ckc_configColumnDetail').is(':checked'),
                        lineDetail: $('#ckc_configLineDetail').is(':checked'),
                        dateDetail: $('#ckc_configDateEach').is(':checked'),
                        menuDetail: $('#ckc_configMenu').is(':checked')
                    }
                });
            }
        });

        if ($('.tableHighChart').length && $.fn.DataTable) {
            $('.tableHighChart').DataTable();
        }

        // ------------------------------------------------------------------
        // 3. Resaltado de elemento activo en el menú lateral
        // ------------------------------------------------------------------
        var currentPath = (window.location.pathname || '').toLowerCase().replace(/\/+$/, '');
        var appPath = (cfg.appPath || '').toLowerCase().replace(/\/+$/, '');
        var relPath = currentPath;
        if (appPath && relPath.indexOf(appPath) === 0) relPath = relPath.substring(appPath.length);
        relPath = relPath.replace(/^\/+/, '');
        var relPathNoIndex = relPath.replace(/\/index$/, '');

        var bestLink = null;
        var bestScore = -1;

        $('.sidebar-menu li a').each(function () {
            var href = $(this).attr('href');
            if (!href || href === '#' || href.indexOf('javascript:') === 0) return;

            var linkPath = (this.pathname || '').toLowerCase().replace(/\/+$/, '');
            var linkRel = linkPath;
            if (appPath && linkRel.indexOf(appPath) === 0) linkRel = linkRel.substring(appPath.length);
            linkRel = linkRel.replace(/^\/+/, '');
            var linkRelNoIndex = linkRel.replace(/\/index$/, '');
            if (!linkRel) return;

            var score = -1;
            if (relPath === linkRel || (relPathNoIndex && relPathNoIndex === linkRelNoIndex)) {
                score = 10000 + linkRel.length;
            } else if (relPath.indexOf(linkRel + '/') === 0) {
                score = 5000 + linkRel.length;
            } else if (linkRel.indexOf('/') === -1 && relPath.indexOf(linkRel + '/') === 0) {
                score = 1000 + linkRel.length;
            }

            if (score > bestScore) {
                bestScore = score;
                bestLink = $(this);
            }
        });

        if (bestLink) {
            $('.sidebar-menu li').removeClass('active');
            $('.sidebar-menu li.treeview').removeClass('menu-open active');
            bestLink.closest('li').addClass('active');
            bestLink.parents('.treeview').addClass('active menu-open');
        }

        // ------------------------------------------------------------------
        // 4. Decoración de menú y tablas de exportación de Highcharts (bajo demanda)
        // ------------------------------------------------------------------
        function bringExportButtonsToFront() {
            try {
                $('.highcharts-exporting-group').each(function () {
                    var svg = this.ownerSVGElement;
                    if (svg && svg.lastElementChild !== this) svg.appendChild(this);
                });
            } catch (e) { }
        }

        function formatHighchartsDataTable() {
            $('.highcharts-data-table').each(function () {
                var $tbl = $(this).find('table');
                if (!$tbl.length || $tbl.data('ffc-formatted')) return;
                $tbl.data('ffc-formatted', true);

                var $caption = $tbl.find('caption, .highcharts-table-caption');
                if ($caption.length) {
                    var capText = $.trim($caption.text());
                    if (!capText || capText === 'Chart Title' || capText === 'T\u00edtulo de la gr\u00e1fica') capText = 'Detalle de Datos';
                    capText = window.sanitizeTextAccents(capText);
                    if ($caption.find('i.fa-table').length === 0) {
                        $caption.html('<i class="fa fa-table" style="color: #0071AD; margin-right: 8px;"></i> ' + capText);
                    }
                }

                $tbl.find('thead th, thead td').each(function (idx) {
                    var $cell = $(this);
                    var $btn = $cell.find('button');
                    var targetEl = $btn.length ? $btn : $cell;
                    var txt = $.trim(targetEl.text());
                    var lower = txt.toLowerCase();
                    if (idx === 0 || lower.indexOf('categor') !== -1) {
                        targetEl.html('<i class="fa fa-calendar" style="color: #0071AD; margin-right: 6px;"></i> Per\u00edodo');
                    } else {
                        var cleaned = window.sanitizeTextAccents(txt);
                        if (cleaned !== txt) targetEl.text(cleaned);
                    }
                });

                $tbl.find('tbody tr').each(function () {
                    var $firstCell = $(this).find('th:first-child, td:first-child');
                    if ($firstCell.length) {
                        var txt = $firstCell.text();
                        var cleaned = window.sanitizeTextAccents(txt);
                        if (cleaned !== txt) $firstCell.text(cleaned);
                    }
                });
            });
        }

        function cleanHighchartsSeparators() {
            $('.highcharts-separator, .highcharts-contextmenu hr, .highcharts-menu hr').each(function () {
                var $el = $(this);
                if ($el.data('ffc-sep')) return;
                $el.data('ffc-sep', true);
                $el.attr('style', 'display:block !important; padding:0 !important; margin:5px 6px !important; height:1px !important; background:#e2e8f0 !important; border:none !important; width:calc(100% - 12px) !important; opacity:0.85 !important;');
            });

            $('.highcharts-menu-item, .highcharts-contextmenu li').each(function () {
                var $t = $(this);
                var raw = $.trim($t.text()).toLowerCase();
                if (raw === 'hide data table' || raw.indexOf('hide data') !== -1) {
                    $t.html('<i class="fa fa-table" style="color: #0071AD; margin-right: 10px; width: 16px; text-align: center;"></i> Ocultar datos');
                } else if (raw === 'view data table' || raw.indexOf('view data') !== -1) {
                    $t.html('<i class="fa fa-table" style="color: #0071AD; margin-right: 10px; width: 16px; text-align: center;"></i> Ver datos');
                }
            });

            formatHighchartsDataTable();
            bringExportButtonsToFront();
        }

        $(document).on('click', '.highcharts-contextbutton, .highcharts-button, .highcharts-exporting-group', function () {
            setTimeout(cleanHighchartsSeparators, 20);
            setTimeout(cleanHighchartsSeparators, 120);
        });

        $(document).on('click', '.highcharts-menu-item, .highcharts-contextmenu li', function () {
            setTimeout(formatHighchartsDataTable, 60);
            setTimeout(formatHighchartsDataTable, 220);
        });

        // ------------------------------------------------------------------
        // 5. Redimensionamiento universal de Highcharts en modales
        // ------------------------------------------------------------------
        function getHighchartsRenderElement(chart) {
            if (!chart) return null;
            if (chart.renderTo) {
                if (typeof chart.renderTo === 'string') {
                    return document.getElementById(chart.renderTo.replace(/^#/, ''));
                } else if (chart.renderTo.nodeType) {
                    return chart.renderTo;
                } else if (chart.renderTo.length && chart.renderTo[0] && chart.renderTo[0].nodeType) {
                    return chart.renderTo[0];
                }
            }
            return chart.container ? (chart.container.parentNode || chart.container) : null;
        }

        function computeModalChartHeight(modalDom, chartWrapElem) {
            var $modal = $(modalDom);
            var vh = window.innerHeight || $(window).height() || 768;
            var $dialog = $modal.find('.modal-dialog').first();
            var mTop = parseFloat($dialog.css('margin-top'));
            var mBot = parseFloat($dialog.css('margin-bottom'));
            var dialogMarginV = (isNaN(mTop) ? 8 : mTop) + (isNaN(mBot) ? 8 : mBot);
            if (dialogMarginV < 16) dialogMarginV = 16;

            var headerH = $modal.find('.modal-header:visible').first().outerHeight() || 56;
            var footerH = $modal.find('.modal-footer:visible').first().outerHeight() || 46;

            var extraBarH = 0;
            $modal.find('.modal-content').first().children(':visible').not('.modal-header, .modal-body, .modal-footer, #grafica').each(function () {
                extraBarH += $(this).outerHeight(true) || 0;
            });

            var $body = $modal.find('.modal-body').first();
            var bodyPadV = 14;
            var siblingsH = 0;
            if ($body.length) {
                var pTop = parseFloat($body.css('padding-top')) || 0;
                var pBot = parseFloat($body.css('padding-bottom')) || 0;
                bodyPadV = pTop + pBot;

                var chartDirectChild = null;
                if (chartWrapElem) {
                    $body.children().each(function () {
                        if (this === chartWrapElem || $.contains(this, chartWrapElem)) {
                            chartDirectChild = this;
                            return false;
                        }
                    });
                }

                $body.children(':visible').each(function () {
                    var $ch = $(this);
                    if (chartDirectChild && this === chartDirectChild) return;
                    if ($ch.hasClass('highcharts-data-table')) return;
                    siblingsH += $ch.outerHeight(true) || 0;
                });
            }

            var avail = Math.floor(vh - dialogMarginV - headerH - extraBarH - footerH - bodyPadV - siblingsH - 12);
            var isXlModal = $modal.hasClass('modal-xl') || $modal.find('.modal-xl').length > 0 || $modal.attr('id') === 'mPopUp';
            var maxCap = isXlModal ? 600 : 500;
            return Math.max(260, Math.min(maxCap, avail));
        }
        window.computeModalChartHeight = computeModalChartHeight;

        function resizeAllChartsInModal(modalDom) {
            if (!modalDom || typeof Highcharts === 'undefined' || !Highcharts.charts) return;
            var $modal = $(modalDom);
            if (!$modal.length || !$modal.is(':visible')) return;

            var $body = $modal.find('.modal-body').first();
            var bodyWidth = Math.floor($body.width() || 0);
            if (!bodyWidth || bodyWidth < 250) {
                bodyWidth = Math.floor(($modal.find('.modal-dialog').width() || $modal.width() || $(window).width()) - 40);
            }
            var targetWidth = Math.max(bodyWidth, 280);

            Highcharts.charts.forEach(function (c) {
                if (!c) return;
                var renderElem = getHighchartsRenderElement(c);
                if (!renderElem) return;
                var isInModal = false;
                try { isInModal = $.contains($modal[0], renderElem) || $(renderElem).closest($modal).length > 0; } catch (ex) { }
                if (isInModal && $(renderElem).is(':visible')) {
                    try {
                        var h = computeModalChartHeight(modalDom, renderElem);
                        var $directWrap = $body.children().filter(function () {
                            return this === renderElem || $.contains(this, renderElem);
                        });
                        if ($directWrap.length) {
                            $directWrap.css({ 'min-height': '0' });
                        }
                        $(renderElem).css({ width: '100%', height: h + 'px', 'min-height': '0', display: 'block' });
                        if (c.container) {
                            $(c.container).css({ width: '100%', height: h + 'px' });
                        }
                        var finalWidth = Math.floor($(renderElem).width() || targetWidth);
                        if (!finalWidth || finalWidth < 250) finalWidth = targetWidth;
                        if (c.options && c.options.chart) {
                            c.options.chart.width = finalWidth;
                            c.options.chart.height = h;
                        }
                        c.hasUserSize = true;
                        c.setSize(finalWidth, h, false);
                    } catch (e) { }
                }
            });
            bringExportButtonsToFront();
        }

        $(document).on('shown.bs.modal', '.modal', function () {
            var modalElem = this;
            resizeAllChartsInModal(modalElem);
            setTimeout(function () { resizeAllChartsInModal(modalElem); }, 180);
        });

        var globalResizeTimer = null;
        $(window).on('resize', function () {
            if (globalResizeTimer) clearTimeout(globalResizeTimer);
            globalResizeTimer = setTimeout(function () {
                if (typeof Highcharts !== 'undefined' && Highcharts.charts) {
                    $('.modal.in, .modal.show').each(function () { resizeAllChartsInModal(this); });
                    Highcharts.charts.forEach(function (c) {
                        if (!c) return;
                        var renderElem = getHighchartsRenderElement(c);
                        if (renderElem && !$(renderElem).closest('.modal').length) {
                            try { c.reflow(); } catch (e) { }
                        }
                    });
                }
            }, 150);
        });

        // Prevención de arrastre accidental en menú lateral y ventana
        $(document).on('dragstart', '.main-sidebar, .sidebar-menu, .sidebar-menu a, .sidebar-menu li, .sidebar-logout-btn', function (e) {
            e.preventDefault();
            e.stopPropagation();
            return false;
        });
        $('.main-sidebar a, .sidebar-menu a, .sidebar-menu li').attr('draggable', 'false');
        window.addEventListener('dragover', function (e) { e.preventDefault(); }, false);
        window.addEventListener('drop', function (e) { e.preventDefault(); }, false);

        // Panel de Preferencias (Control Sidebar)
        function openControlSidebar() {
            var $backdrop = $('#control-sidebar-backdrop');
            if (!$backdrop.length) $backdrop = $('<div id="control-sidebar-backdrop" class="control-sidebar-backdrop"></div>').appendTo('body');
            $('.control-sidebar').addClass('control-sidebar-open');
            $('body').addClass('control-sidebar-open');
            $backdrop.stop(true, true).fadeIn(200);
        }
        function closeControlSidebar() {
            $('.control-sidebar').removeClass('control-sidebar-open');
            $('body').removeClass('control-sidebar-open');
            $('#control-sidebar-backdrop').stop(true, true).fadeOut(200);
        }
        $(document).off('click', '[data-toggle="control-sidebar"]').on('click', '[data-toggle="control-sidebar"]', function (e) {
            e.preventDefault();
            e.stopPropagation();
            if ($('.control-sidebar').hasClass('control-sidebar-open') || $('body').hasClass('control-sidebar-open')) closeControlSidebar();
            else openControlSidebar();
        });
        $(document).off('click', '.pref-close-btn, #control-sidebar-backdrop').on('click', '.pref-close-btn, #control-sidebar-backdrop', function (e) {
            e.preventDefault();
            e.stopPropagation();
            closeControlSidebar();
        });
        $(document).on('keydown', function (e) { if (e.keyCode === 27) closeControlSidebar(); });

        // ------------------------------------------------------------------
        // 6. Fondo geométrico estático (1 solo frame; 0% CPU continua)
        // ------------------------------------------------------------------
        function initCanvas(canvasId, particleCount) {
            var canvas = document.getElementById(canvasId);
            if (!canvas || !canvas.parentElement) return;
            var ctx = canvas.getContext('2d');
            if (!ctx) return;

            function renderStaticBackdrop() {
                if (!canvas.parentElement) return;
                var rect = canvas.parentElement.getBoundingClientRect();
                var w = Math.round(rect.width || 300);
                var h = Math.round(rect.height || 100);
                if (!w || !h) return;
                canvas.width = w;
                canvas.height = h;
                ctx.clearRect(0, 0, w, h);

                var particles = [];
                var seed = canvasId.length * 137;
                function rand() {
                    seed = (seed * 9301 + 49297) % 233280;
                    return seed / 233280;
                }
                for (var i = 0; i < particleCount; i++) {
                    particles.push({ x: rand() * w, y: rand() * h, radius: rand() * 1.6 + 0.8, alpha: rand() * 0.4 + 0.2 });
                }
                for (var i = 0; i < particles.length; i++) {
                    var p = particles[i];
                    ctx.beginPath();
                    ctx.arc(p.x, p.y, p.radius, 0, Math.PI * 2);
                    ctx.fillStyle = 'rgba(183, 216, 223, ' + p.alpha + ')';
                    ctx.fill();
                    for (var j = i + 1; j < particles.length; j++) {
                        var p2 = particles[j];
                        var dx = p.x - p2.x, dy = p.y - p2.y;
                        var dist = Math.sqrt(dx * dx + dy * dy);
                        if (dist < 85) {
                            ctx.beginPath();
                            ctx.moveTo(p.x, p.y);
                            ctx.lineTo(p2.x, p2.y);
                            ctx.strokeStyle = 'rgba(109, 181, 203, ' + (0.18 * (1 - dist / 85)) + ')';
                            ctx.lineWidth = 0.7;
                            ctx.stroke();
                        }
                    }
                }
            }

            renderStaticBackdrop();
            var resizeTimer = null;
            $(window).on('resize', function () {
                if (resizeTimer) clearTimeout(resizeTimer);
                resizeTimer = setTimeout(renderStaticBackdrop, 200);
            });
        }
        initCanvas('headerCanvas', 22);
        initCanvas('sidebarCanvas', 28);

        // ------------------------------------------------------------------
        // 7. Breadcrumbs dinámicos y auto-inyección de "Volver a [Módulo]"
        // ------------------------------------------------------------------
        var moduloBaseUrl = cfg.moduloBaseUrl || '/Modulo/Index';
        var homeBaseUrl = cfg.homeBaseUrl || '/Home/Index';

        function decodeHtml(html) {
            var txt = document.createElement('textarea');
            txt.innerHTML = html;
            return txt.value;
        }
        function normalizar(texto) {
            if (!texto) return '';
            try {
                texto = decodeHtml(texto);
                return texto.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9\s]/g, ' ').replace(/\s+/g, ' ').trim();
            } catch (e) {
                return texto.toLowerCase().replace(/\u00e1/g, 'a').replace(/\u00e9/g, 'e').replace(/\u00ed/g, 'i').replace(/\u00f3/g, 'o').replace(/\u00fa/g, 'u').replace(/\u00f1/g, 'n').trim();
            }
        }

        $(document).on('click', '.breadcrumb-parent-pill, .breadcrumb-back-btn, .header-back-link', function (e) {
            var href = $(this).attr('href');
            if (href && href !== '#' && href.indexOf('javascript:') !== 0) return true;
            e.preventDefault();
            if (document.referrer && document.referrer.indexOf(window.location.host) !== -1) {
                try {
                    var refUrl = new URL(document.referrer, window.location.origin);
                    var curPath = window.location.pathname.toLowerCase().replace(/\/+$/, '');
                    var refPath = refUrl.pathname.toLowerCase().replace(/\/+$/, '');
                    if (refPath !== curPath && refPath.indexOf('/account') === -1 && refPath.indexOf('/login') === -1) {
                        window.location.href = document.referrer;
                        return false;
                    }
                } catch (ex) { }
            }
            window.location.href = homeBaseUrl;
            return false;
        });

        var parentModuleUrl = null, parentModuleName = null, parentModuleIcon = null;
        var $activeSidebarLink = $('.sidebar-menu li.active > a').first();
        if ($activeSidebarLink.length > 0) {
            var $parentTree = $activeSidebarLink.parents('li.treeview').first();
            var $parentA = $parentTree.length > 0 ? $parentTree.children('a').first() : $activeSidebarLink;
            if ($parentA.length > 0) {
                var rawHref = $parentA.attr('href');
                parentModuleName = $.trim($parentA.find('span').first().text());
                if (rawHref && rawHref !== '#' && rawHref.indexOf('javascript:') !== 0) parentModuleUrl = rawHref;
                else if (parentModuleName) parentModuleUrl = moduloBaseUrl + '?modulo=' + encodeURIComponent(parentModuleName);
                var $i = $parentA.find('i').first();
                parentModuleIcon = ($i.length && $i.attr('class')) ? $i.attr('class') : 'fa fa-folder-open-o';
            }
        }

        function resolverUrlModulo(texto, existingHref) {
            if (existingHref && existingHref !== '#' && existingHref.indexOf('javascript:') !== 0) return existingHref;
            if (!texto) return parentModuleUrl || homeBaseUrl;
            var cleanText = decodeHtml(texto).trim();
            var tNorm = normalizar(cleanText);
            if (!tNorm || tNorm === 'inicio') return homeBaseUrl;

            var found = null;
            $('.sidebar-menu li a').each(function () {
                var h = $(this).attr('href');
                if (!h || h === '#' || h.indexOf('javascript:') === 0) return;
                var sText = normalizar($(this).find('span').first().text());
                if (sText && (sText === tNorm || tNorm.indexOf(sText) !== -1 || sText.indexOf(tNorm) !== -1)) {
                    found = h;
                    return false;
                }
            });
            if (found && found !== '#' && found.indexOf('javascript:') !== 0) return found;
            if (parentModuleUrl && parentModuleUrl !== '#' && parentModuleUrl.indexOf('javascript:') !== 0) return parentModuleUrl;
            return moduloBaseUrl + '?modulo=' + encodeURIComponent(cleanText);
        }

        $('.breadcrumb').each(function () {
            var $bc = $(this);
            $bc.addClass('modern-breadcrumb-pill');
            var $homeLink = $bc.find('li:first-child a');
            if ($homeLink.length > 0) {
                $homeLink.attr('title', 'Ir a la pantalla de Inicio');
                if ($homeLink.find('i').length === 0) $homeLink.prepend('<i class="fa fa-dashboard" style="margin-right: 4px;"></i> ');
            }

            var $items = $bc.find('li');
            var $active = $bc.find('li.active');
            var activeText = $active.length ? normalizar($active.text()) : '';

            if ($items.length === 2 && parentModuleName && parentModuleUrl) {
                var pNorm = normalizar(parentModuleName);
                if (pNorm !== 'inicio' && pNorm !== activeText && activeText.indexOf(pNorm) === -1) {
                    $('<li class="breadcrumb-parent-item"><a href="' + parentModuleUrl + '" class="breadcrumb-parent-pill" title="Volver a ' + parentModuleName + '"><i class="' + parentModuleIcon + '"></i> ' + parentModuleName + '</a></li>').insertAfter($items.first());
                }
            }

            $bc.find('li:not(:first-child):not(.active)').each(function () {
                var $li = $(this);
                var $a = $li.find('a');
                var rawText = $.trim($a.length ? $a.text() : $li.text());
                var norm = normalizar(rawText);
                if (!norm || norm === 'inicio') return;
                var existingHref = $a.length ? $a.attr('href') : null;
                var targetUrl = resolverUrlModulo(rawText, existingHref);
                if ($a.length === 0) {
                    $li.html('<a href="' + targetUrl + '" class="breadcrumb-parent-pill" title="Volver al men\u00fa de ' + rawText + '">' + rawText + '</a>');
                } else {
                    if (!existingHref || existingHref === '#' || existingHref.indexOf('javascript:') === 0) $a.attr('href', targetUrl);
                    $a.addClass('breadcrumb-parent-pill');
                    if (!$a.attr('title')) $a.attr('title', 'Volver al men\u00fa de ' + rawText);
                }
            });
        });

        var $parentPill = $('.breadcrumb .breadcrumb-parent-pill').last();
        if ($parentPill.length === 0) $parentPill = $('.breadcrumb li:not(:first-child):not(.active) a').last();

        if (parentModuleName && parentModuleUrl && $parentPill.length > 0) {
            var totalBcItems = $('.breadcrumb li').length;
            var isPreservedPill = ($parentPill.attr('data-preserve-back') === 'true' || $parentPill.hasClass('no-auto-override'));
            if (totalBcItems <= 3 && !isPreservedPill && normalizar($parentPill.text()) !== normalizar(parentModuleName)) {
                var $pIcon = $parentPill.find('i').first();
                var pIconHtml = $pIcon.length ? $pIcon.prop('outerHTML') + ' ' : '<i class="' + parentModuleIcon + '" style="margin-right: 4px;"></i> ';
                $parentPill.html(pIconHtml + parentModuleName).attr('href', parentModuleUrl).attr('title', 'Volver al men\u00fa de ' + parentModuleName);
            }
        }

        var headerBackUrl = null, headerBackName = null;
        if ($parentPill.length > 0) {
            headerBackName = $.trim($parentPill.text());
            headerBackUrl = resolverUrlModulo(headerBackName, $parentPill.attr('href'));
        } else if (parentModuleName) {
            headerBackName = parentModuleName;
            headerBackUrl = resolverUrlModulo(parentModuleName, parentModuleUrl);
        }

        var currentPathNorm = window.location.pathname.toLowerCase().replace(/\/+$/, '');
        var isHomePage = (!currentPathNorm || currentPathNorm === '' || currentPathNorm === '/' || currentPathNorm.indexOf('/home') !== -1);
        if (!headerBackUrl && !isHomePage) {
            headerBackUrl = homeBaseUrl;
            headerBackName = 'Inicio';
        }

        var $existingBack = $('.header-back-link').first();
        var hasExplicitBack = ($existingBack.length > 0 && ($existingBack.attr('data-preserve-back') === 'true' || $existingBack.hasClass('no-auto-override')));

        if (headerBackName && headerBackUrl && !isHomePage && !hasExplicitBack) {
            var $header = $('.content-header').first();
            if ($header.length > 0 && $header.find('.header-back-link').length === 0 && $header.find('.hub-header').length === 0) {
                var $titleEl = $header.find('.alertas-header-top-row, .modern-page-title, .cuenta-header-title, h1').first();
                var backHtml = '<div class="header-back-container">' +
                    '<a href="' + headerBackUrl + '" class="breadcrumb-back-btn header-back-link" title="Volver a ' + headerBackName + '">' +
                    '<i class="fa fa-arrow-left"></i> Volver a ' + headerBackName +
                    '</a></div>';
                if ($titleEl.length > 0) $(backHtml).insertBefore($titleEl);
                else $header.prepend(backHtml);
            }
        }

        // ------------------------------------------------------------------
        // 8. Buscador Global de Módulos y Pantallas (Ctrl + K) con caché sessionStorage
        // ------------------------------------------------------------------
        (function initGlobalSearch() {
            var $searchInput = $('#globalMenuSearch');
            var $searchResults = $('#globalSearchResults');
            if ($searchInput.length === 0 || $searchResults.length === 0) return;

            var indexedMenus = [];
            var paletteColors = [
                { f: '#e6f1f8', c: '#0071AD' }, { f: '#fff1eb', c: '#FE7235' },
                { f: '#ebf6f9', c: '#6DB5CB' }, { f: '#e6ecf1', c: '#003F6B' },
                { f: '#fff7ec', c: '#FFB347' }, { f: '#e6f6fc', c: '#0099D6' },
                { f: '#f0f7f9', c: '#0071AD' }, { f: '#f3f3f3', c: '#565656' }
            ];

            var searchCatalogUrl = cfg.searchCatalogUrl || '/Modulo/GetSearchMenuCatalog';
            var menuCatalogCacheKey = 'sac_menu_catalog_v1_' + (cfg.roleId || '') + '_' + (cfg.appPath || '');

            function escapeHtml(str) {
                if (!str) return '';
                return str.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
            }

            function applyMenuCatalog(data) {
                indexedMenus = [];
                var colorIdx = 0;
                var addedUrls = {};

                if (data && data.length > 0) {
                    $.each(data, function (idx, item) {
                        if (!item.url || item.url === '#' || addedUrls[item.url]) return;
                        var color = paletteColors[colorIdx % paletteColors.length];
                        colorIdx++;
                        addedUrls[item.url] = true;
                        indexedMenus.push({
                            title: item.title, normTitle: normalizar(item.title),
                            url: item.url, icon: item.icon || 'fa fa-file-text-o',
                            parent: item.parent || '', normParent: normalizar(item.parent || ''), color: color
                        });
                    });

                    // Sincronización de título/breadcrumb con catálogo oficial de BD
                    try {
                        var curPath = window.location.pathname.toLowerCase().replace(/\/+$/, '');
                        if (curPath && curPath !== '' && curPath !== '/' && curPath.indexOf('/home') === -1) {
                            var matchItem = null;
                            for (var k = 0; k < data.length; k++) {
                                var item = data[k];
                                if (!item || !item.url) continue;
                                if (item.url.split('?')[0].toLowerCase().replace(/\/+$/, '') === curPath) { matchItem = item; break; }
                            }
                            if (!matchItem) {
                                var parts = curPath.split('/').filter(Boolean);
                                if (parts.length >= 1) {
                                    var ctrl = parts[0], act = parts.length >= 2 ? parts[1] : 'index';
                                    var combo = '/' + ctrl + '/' + act;
                                    for (var k2 = 0; k2 < data.length; k2++) {
                                        var item2 = data[k2];
                                        if (!item2 || !item2.url) continue;
                                        var ip = item2.url.split('?')[0].toLowerCase().replace(/\/+$/, '');
                                        if (ip === combo || (act === 'index' && ip === '/' + ctrl)) { matchItem = item2; break; }
                                    }
                                }
                            }

                            if (matchItem && matchItem.title) {
                                var officialTitle = matchItem.title.trim();
                                var $h1 = $('.content-header h1, .modern-page-title, .cuenta-header-title, .param-header-title, .entidad-header-title').first();
                                if ($h1.length > 0 && !$h1.closest('.hub-header').length) {
                                    var $icon = $h1.find('i').first();
                                    var $small = $h1.find('small').first();
                                    $h1.html(($icon.length ? $icon.prop('outerHTML') + ' ' : '') + officialTitle + ($small.length ? ' ' + $small.prop('outerHTML') : ''));
                                }
                                var $bcActive = $('.breadcrumb li.active').first();
                                if ($bcActive.length > 0) $bcActive.text(officialTitle);

                                if (matchItem.parent) {
                                    var $headerBack = $('.header-back-link');
                                    var isPreserved = ($headerBack.attr('data-preserve-back') === 'true' || $headerBack.hasClass('no-auto-override'));
                                    if (!isPreserved && $('.breadcrumb li').length <= 3) {
                                        var parentItem = null, pNorm2 = normalizar(matchItem.parent);
                                        for (var p = 0; p < data.length; p++) {
                                            if (data[p] && data[p].title && normalizar(data[p].title) === pNorm2) { parentItem = data[p]; break; }
                                        }
                                        var parentTargetUrl = (parentItem && parentItem.url) ? parentItem.url : resolverUrlModulo(matchItem.parent);
                                        var $bcParent = $('.breadcrumb .breadcrumb-parent-pill').first();
                                        if ($bcParent.length > 0 && !$bcParent.hasClass('no-auto-override') && $bcParent.attr('data-preserve-back') !== 'true') {
                                            var $pIco = $bcParent.find('i').first();
                                            $bcParent.html(($pIco.length ? $pIco.prop('outerHTML') + ' ' : '') + matchItem.parent).attr('href', parentTargetUrl).attr('title', 'Volver al men\u00fa de ' + matchItem.parent);
                                        }
                                        if ($headerBack.length > 0) {
                                            $headerBack.attr('href', parentTargetUrl).attr('title', 'Volver a ' + matchItem.parent).html('<i class="fa fa-arrow-left"></i> Volver a ' + matchItem.parent);
                                        }
                                    }
                                }
                                document.title = officialTitle + ' - FFC';
                            }
                        }
                    } catch (err) { }
                }

                $('.sidebar-menu li a, .hub-card').each(function () {
                    var $a = $(this);
                    var href = $a.attr('href');
                    if (!href || href === '#' || href.indexOf('javascript:') === 0 || addedUrls[href]) return;
                    var title = $.trim($a.find('.hub-card-title, span').first().text());
                    if (!title) return;
                    var $ic = $a.find('i').first();
                    var parentName = '';
                    var $pTree = $a.parents('li.treeview').first();
                    if ($pTree.length > 0) parentName = $.trim($pTree.children('a').find('span').first().text());
                    else if ($a.hasClass('hub-card')) parentName = $.trim($('.content-header h1').first().text());

                    var color = paletteColors[colorIdx % paletteColors.length];
                    colorIdx++;
                    addedUrls[href] = true;
                    indexedMenus.push({
                        title: title, normTitle: normalizar(title), url: href,
                        icon: ($ic.length && $ic.attr('class')) ? $ic.attr('class') : 'fa fa-folder-open-o',
                        parent: parentName, normParent: normalizar(parentName), color: color
                    });
                });
            }

            var pathLow = (window.location.pathname || '').toLowerCase();
            var isAdminMenuScreen = pathLow.indexOf('/menu') !== -1 || pathLow.indexOf('/role') !== -1;
            var loadedFromCache = false;
            if (!isAdminMenuScreen) {
                try {
                    var cachedRaw = sessionStorage.getItem(menuCatalogCacheKey);
                    if (cachedRaw) {
                        var cachedObj = JSON.parse(cachedRaw);
                        if (cachedObj && Array.isArray(cachedObj.data) && cachedObj.data.length > 0 && (Date.now() - cachedObj.ts) < 600000) {
                            applyMenuCatalog(cachedObj.data);
                            loadedFromCache = true;
                        }
                    }
                } catch (e) { }
            } else {
                try { sessionStorage.removeItem(menuCatalogCacheKey); } catch (e) { }
            }

            if (!loadedFromCache) {
                $.ajax({
                    url: searchCatalogUrl,
                    type: 'GET',
                    dataType: 'json',
                    global: false,
                    success: function (data) {
                        if (Array.isArray(data) && data.length > 0) {
                            try { sessionStorage.setItem(menuCatalogCacheKey, JSON.stringify({ ts: Date.now(), data: data })); } catch (e) { }
                        }
                        applyMenuCatalog(data);
                    }
                });
            }

            window.addEventListener('keydown', function (e) {
                var isK = e.keyCode === 75 || e.key === 'k' || e.key === 'K' || e.code === 'KeyK';
                if ((e.ctrlKey || e.metaKey) && isK) {
                    e.preventDefault();
                    e.stopPropagation();
                    if (typeof e.stopImmediatePropagation === 'function') e.stopImmediatePropagation();
                    $searchInput.focus().select();
                } else if (e.key === '/' && !$(e.target).is('input, textarea, select')) {
                    e.preventDefault();
                    e.stopPropagation();
                    $searchInput.focus().select();
                }
            }, true);

            function highlightMatch(text, query) {
                if (!query) return escapeHtml(text);
                var idx = normalizar(text).indexOf(normalizar(query));
                if (idx === -1) return escapeHtml(text);
                return escapeHtml(text.substr(0, idx)) + '<span class="match-highlight">' + escapeHtml(text.substr(idx, query.length)) + '</span>' + escapeHtml(text.substr(idx + query.length));
            }

            $searchInput.on('input focus', function () {
                var query = $.trim($(this).val());
                if (query.length === 0) { $searchResults.hide().empty(); return; }
                var qNorm = normalizar(query);
                var matches = indexedMenus.filter(function (m) {
                    return m.normTitle.indexOf(qNorm) !== -1 || (m.normParent && m.normParent.indexOf(qNorm) !== -1);
                });

                $searchResults.empty();
                if (matches.length === 0) {
                    $searchResults.html(
                        '<div style="padding: 20px 16px; text-align: center; color: #64748b;">' +
                        '<i class="fa fa-search" style="font-size: 22px; color: #cbd5e1; margin-bottom: 6px;"></i>' +
                        '<div style="font-size: 13px; font-weight: 600;">Sin resultados</div>' +
                        '<div style="font-size: 11.5px; color: #94a3b8;">No encontramos pantallas que coincidan con "' + escapeHtml(query) + '"</div>' +
                        '</div>'
                    ).show();
                    return;
                }

                var html = '';
                var maxResults = Math.min(matches.length, 12);
                for (var i = 0; i < maxResults; i++) {
                    var m = matches[i];
                    var parentTag = m.parent ? '<div style="font-size: 11px; color: #64748b; font-weight: 500; margin-top: 1px;">M\u00f3dulo: <span style="color: #0071AD; font-weight: 600;">' + escapeHtml(m.parent) + '</span></div>' : '';
                    html += '<a href="' + m.url + '" class="search-result-item' + (i === 0 ? ' selected' : '') + '">' +
                        '<div style="width: 32px; height: 32px; border-radius: 8px; background: ' + m.color.f + '; color: ' + m.color.c + '; display: flex; align-items: center; justify-content: center; font-size: 14px; flex-shrink: 0;">' +
                        '<i class="' + m.icon + '"></i></div>' +
                        '<div style="flex: 1; min-width: 0;">' +
                        '<div style="font-size: 13px; font-weight: 600; color: #1e293b; text-overflow: ellipsis; overflow: hidden; white-space: nowrap;">' + highlightMatch(m.title, query) + '</div>' +
                        parentTag + '</div>' +
                        '<i class="fa fa-chevron-right" style="font-size: 11px; color: #94a3b8; margin-left: 6px;"></i></a>';
                }
                $searchResults.html(html).show();
            });

            $searchInput.on('keydown', function (e) {
                var $items = $searchResults.find('.search-result-item');
                if ($items.length === 0 || !$searchResults.is(':visible')) return;
                var currentIndex = $items.index($items.filter('.selected'));
                if (e.keyCode === 40) {
                    e.preventDefault();
                    $items.removeClass('selected').eq((currentIndex + 1) % $items.length).addClass('selected');
                } else if (e.keyCode === 38) {
                    e.preventDefault();
                    $items.removeClass('selected').eq((currentIndex - 1 + $items.length) % $items.length).addClass('selected');
                } else if (e.keyCode === 13) {
                    e.preventDefault();
                    var $sel = $items.filter('.selected');
                    if ($sel.length > 0) {
                        if (window.showNavigationLoading) {
                            var selTitle = $.trim($sel.find('div').eq(1).find('div').first().text());
                            window.showNavigationLoading(selTitle, $sel);
                        }
                        window.location.href = $sel.attr('href');
                    }
                } else if (e.keyCode === 27) {
                    $searchResults.hide();
                    $searchInput.blur();
                }
            });

            $(document).on('click', function (e) {
                if (!$(e.target).closest('.header-search-wrapper').length) $searchResults.hide();
            });
        })();

        // Panel de usuario flotando por encima del contenido
        $(document).on('show.bs.dropdown', '.navbar-nav > .user-menu', function () {
            $('.main-header').addClass('user-dropdown-open').css('z-index', '999999');
        });
        $(document).on('hide.bs.dropdown', '.navbar-nav > .user-menu', function () {
            $('.main-header').removeClass('user-dropdown-open').css('z-index', '');
        });
        $(document).on('click', function (e) {
            if (!$(e.target).closest('.user-menu').length) $('.main-header').removeClass('user-dropdown-open').css('z-index', '');
        });

        // ------------------------------------------------------------------
        // 9. Campana de Notificaciones y Alertas Financieras en Navbar
        // ------------------------------------------------------------------
        if (cfg.alertasHabilitadas) {
            var cargarAlertasNavbar = function (entidadId) {
                var reqData = {};
                if (entidadId !== undefined && entidadId !== null && entidadId !== '') reqData.entidad = entidadId;
                $.ajax({
                    url: cfg.alertasResumenUrl,
                    type: 'GET',
                    data: reqData,
                    dataType: 'json',
                    cache: false,
                    global: false,
                    success: function (res) {
                        if (!res || !res.success) return;
                        var $badge = $('#fgaAlertBadge');
                        var $toggle = $('#fgaAlertsToggle');
                        var unread = res.totalNoLeidas || 0;
                        if (unread > 0) {
                            $badge.text(unread > 99 ? '99+' : unread).show();
                            $toggle.addClass('has-unread');
                            $toggle.find('i').removeClass('fa-bell-o').addClass('fa-bell');
                            $('#fgaAlertsHeaderSub').text(unread + (unread === 1 ? ' alerta pendiente' : ' alertas pendientes'));
                        } else {
                            $badge.hide();
                            $toggle.removeClass('has-unread');
                            $toggle.find('i').removeClass('fa-bell').addClass('fa-bell-o');
                            $('#fgaAlertsHeaderSub').text('Al d\u00eda \u2022 Sin pendientes');
                        }

                        var $list = $('#fgaAlertsList');
                        $list.empty();
                        if (!res.alertas || res.alertas.length === 0) {
                            $list.html(
                                '<li class="fga-alerts-empty">' +
                                    '<div style="width: 44px; height: 44px; border-radius: 50%; background: #e6f1f8; color: #0071AD; display: inline-flex; align-items: center; justify-content: center; font-size: 20px; margin-bottom: 8px;"><i class="fa fa-check"></i></div>' +
                                    '<div style="font-size: 13.5px; font-weight: 700; color: #1e293b;">\u00a1Todo en orden!</div>' +
                                    '<div style="font-size: 11.5px; color: #64748b; margin-top: 2px;">No se detectaron variaciones financieras at\u00edpicas en las cooperativas.</div>' +
                                '</li>'
                            );
                            return;
                        }

                        $.each(res.alertas, function (idx, item) {
                            var isCrit = item.tipo && item.tipo.toUpperCase() === 'CRITICA';
                            var $li = $(
                                '<li class="fga-alert-item ' + (!item.leido ? 'fga-item-unread' : 'fga-item-read') + '">' +
                                    '<div class="fga-alert-row">' +
                                        '<div class="fga-alert-icon-box ' + (isCrit ? 'fga-badge-crit' : 'fga-badge-adv') + '" title="' + item.tipo + '"><i class="fa ' + (isCrit ? 'fa-exclamation-triangle' : 'fa-info-circle') + '"></i></div>' +
                                        '<div class="fga-alert-body">' +
                                            '<div class="fga-alert-headline"><span class="fga-alert-acc" title="' + item.cuenta + ' - ' + item.nombreCuenta + '">' + item.cuenta + ' ' + item.nombreCuenta + '</span><span class="fga-alert-time">' + item.tiempoRelativo + '</span></div>' +
                                            '<div class="fga-alert-subline"><span class="fga-alert-entity" title="' + item.entidad + '"><i class="fa fa-university" style="margin-right: 3px; font-size: 10px;"></i>' + item.entidad + '</span>' +
                                            '<span class="fga-alert-diff ' + (item.esPositivo ? 'var-up' : 'var-down') + '">' + (item.esPositivo ? '\u25b2 ' : '\u25bc ') + item.porcFormato + ' (' + item.montoFormato + ')' + (item.periodoAnterior ? ' vs. ' + item.periodoAnterior : '') + '</span></div>' +
                                        '</div>' +
                                        '<button type="button" class="fga-single-mark-btn" title="' + (!item.leido ? 'Marcar como le\u00edda' : 'Le\u00edda') + '"><i class="fa ' + (!item.leido ? 'fa-circle' : 'fa-check') + '"></i></button>' +
                                    '</div>' +
                                '</li>'
                            );
                            $li.find('.fga-single-mark-btn').on('click', function (e) {
                                e.stopPropagation();
                                if (!item.leido) {
                                    $.post(cfg.alertasMarcarLeidaUrl, { id: item.id }, function () { cargarAlertasNavbar(); });
                                }
                            });
                            $li.on('click', function () {
                                if (!item.leido) {
                                    $.post(cfg.alertasMarcarLeidaUrl, { id: item.id }, function () { cargarAlertasNavbar(); });
                                }
                                window.location.href = cfg.alertasIndexUrl;
                            });
                            $list.append($li);
                        });
                    }
                });
            };

            window.actualizarCampanaAlertas = cargarAlertasNavbar;
            setTimeout(cargarAlertasNavbar, 350);
            setInterval(function () { if (!document.hidden) cargarAlertasNavbar(); }, 60000);

            $(document).on('click', '#btnMarcarTodasNavbar', function (e) {
                e.preventDefault();
                e.stopPropagation();
                $.post(cfg.alertasMarcarTodasUrl, function (res) {
                    if (res && res.success) cargarAlertasNavbar();
                });
            });
        } else {
            window.actualizarCampanaAlertas = function () { };
        }

        // ------------------------------------------------------------------
        // 10. Indicador Global de Carga en Navegación (Hubs, Sidebar, Búsqueda)
        // ------------------------------------------------------------------
        (function () {
            var navResetTimer = null;
            var downloadPatterns = [
                'export', 'excel', 'descargar', 'download', 'getbalance_sf',
                'geter_sf', 'generararchivo', 'exportar', '.xlsx', '.xls', '.csv', '.pdf', '.zip'
            ];

            function ensureNavElements() {
                var $bar = $('#fgaNavProgressBar');
                if (!$bar.length) {
                    $bar = $('<div id="fgaNavProgressBar" aria-hidden="true"></div>').appendTo('body');
                }
                var $pill = $('#fgaNavLoadingPill');
                if (!$pill.length) {
                    $pill = $(
                        '<div id="fgaNavLoadingPill" role="status" aria-live="polite">' +
                            '<i class="fa fa-circle-o-notch fa-spin fga-nav-spinner"></i>' +
                            '<span class="fga-nav-pill-text">Cargando pantalla...</span>' +
                        '</div>'
                    ).appendTo('body');
                }
                return { $bar: $bar, $pill: $pill };
            }

            function resetNavigationLoading() {
                clearTimeout(navResetTimer);
                $('body').removeClass('fga-navigating');
                $('#fgaNavProgressBar').removeClass('is-active').css('width', '0%');
                $('#fgaNavLoadingPill').removeClass('is-active');

                $('.hub-cards-grid').removeClass('is-navigating');
                $('.is-navigating-grid').removeClass('is-navigating-grid');

                $('.hub-card.is-loading').each(function () {
                    var $c = $(this).removeClass('is-loading');
                    var $actionBtn = $c.find('.hub-card-action-btn');
                    if ($actionBtn.length && $actionBtn.data('orig-icon-html')) {
                        $actionBtn.html($actionBtn.data('orig-icon-html'));
                    }
                    $c.find('.hub-card-loading-tag').remove();
                });

                $('.liquidez-hub-card.is-loading').each(function () {
                    var $c = $(this).removeClass('is-loading');
                    var $action = $c.find('.hub-action-btn');
                    if ($action.length && $action.data('orig-action-html')) {
                        $action.html($action.data('orig-action-html'));
                    }
                });

                $('.sidebar-menu a.is-nav-loading').each(function () {
                    $(this).removeClass('is-nav-loading').find('.fga-sidebar-nav-spin').remove();
                });
            }

            function showNavigationLoading(label, $triggerEl) {
                var els = ensureNavElements();
                var text = label ? ('Cargando ' + label + '...') : 'Cargando pantalla...';
                els.$pill.find('.fga-nav-pill-text').text(text);

                $('body').addClass('fga-navigating');
                // Forzar reflow para disparar transición fluida de la barra superior
                if (els.$bar[0]) { void els.$bar[0].offsetWidth; }
                els.$bar.addClass('is-active');
                els.$pill.addClass('is-active');

                if ($triggerEl && $triggerEl.length) {
                    if ($triggerEl.hasClass('hub-card')) {
                        $triggerEl.closest('.hub-cards-grid').addClass('is-navigating');
                        $triggerEl.addClass('is-loading');
                        var $actionBtn = $triggerEl.find('.hub-card-action-btn');
                        if ($actionBtn.length) {
                            if (!$actionBtn.data('orig-icon-html')) {
                                $actionBtn.data('orig-icon-html', $actionBtn.html());
                            }
                            $actionBtn.html('<i class="fa fa-spinner fa-spin"></i>');
                        }
                        var $footer = $triggerEl.find('.hub-card-footer-extra');
                        if ($footer.length && $footer.find('.hub-card-loading-tag').length === 0) {
                            $footer.prepend('<span class="hub-card-loading-tag"><i class="fa fa-spinner fa-spin"></i> Cargando...</span>');
                        }
                    } else if ($triggerEl.hasClass('liquidez-hub-card')) {
                        $triggerEl.closest('.row').addClass('is-navigating-grid');
                        $triggerEl.addClass('is-loading');
                        var $lAction = $triggerEl.find('.hub-action-btn');
                        if ($lAction.length) {
                            if (!$lAction.data('orig-action-html')) {
                                $lAction.data('orig-action-html', $lAction.html());
                            }
                            $lAction.html('<i class="fa fa-spinner fa-spin"></i> Cargando...');
                        }
                    } else if ($triggerEl.closest('.sidebar-menu').length) {
                        $triggerEl.addClass('is-nav-loading');
                        if ($triggerEl.find('.fga-sidebar-nav-spin').length === 0) {
                            $triggerEl.append('<i class="fa fa-spinner fa-spin fga-sidebar-nav-spin"></i>');
                        }
                    }
                }

                clearTimeout(navResetTimer);
                navResetTimer = setTimeout(resetNavigationLoading, 18000);
            }

            window.showNavigationLoading = showNavigationLoading;
            window.resetNavigationLoading = resetNavigationLoading;

            function isNavigableLink($a, e) {
                if (e.isDefaultPrevented()) return false;
                if (e.which === 2 || e.ctrlKey || e.metaKey || e.shiftKey || e.altKey) return false;
                if ($a.hasClass('no-nav-loading') || $a.hasClass('is-loading') || $a.hasClass('is-nav-loading')) return false;
                if ($a.attr('download') !== undefined) return false;
                if ($a.attr('data-toggle') || $a.attr('data-dismiss')) return false;

                var target = ($a.attr('target') || '').toLowerCase();
                if (target && target !== '_self') return false;

                var href = $.trim($a.attr('href') || '');
                if (!href || href === '#' || href.charAt(0) === '#' ||
                    href.indexOf('javascript:') === 0 || href.indexOf('mailto:') === 0 || href.indexOf('tel:') === 0) {
                    return false;
                }

                var lowHref = href.toLowerCase();
                for (var i = 0; i < downloadPatterns.length; i++) {
                    if (lowHref.indexOf(downloadPatterns[i]) !== -1) return false;
                }

                try {
                    var url = new URL(href, window.location.href);
                    if (url.origin !== window.location.origin) return false;
                    if (url.pathname === window.location.pathname && url.search === window.location.search && url.hash) {
                        return false;
                    }
                } catch (err) { }

                return true;
            }

            function extractLinkLabel($a) {
                var txt = '';
                if ($a.hasClass('hub-card')) {
                    txt = $.trim($a.find('.hub-card-title').first().text());
                } else if ($a.hasClass('liquidez-hub-card')) {
                    txt = $.trim($a.find('h3, h4').first().text());
                } else if ($a.hasClass('search-result-item')) {
                    txt = $.trim($a.find('div').eq(1).find('div').first().text());
                } else if ($a.closest('.sidebar-menu').length) {
                    txt = $.trim($a.find('span').first().text() || $a.text());
                } else {
                    txt = $.trim($a.text());
                }
                txt = txt.replace(/\s+/g, ' ');
                if (txt.length > 42) txt = txt.substring(0, 42) + '...';
                return txt;
            }

            $(document).on('click', 'a.hub-card, a.liquidez-hub-card, .sidebar-menu a, .breadcrumb a, a.header-back-link, a.search-result-item', function (e) {
                var $a = $(this);
                if ($a.hasClass('is-loading') || $a.hasClass('is-nav-loading')) {
                    e.preventDefault();
                    return false;
                }
                if (!isNavigableLink($a, e)) return;
                var label = extractLinkLabel($a);
                showNavigationLoading(label, $a);
            });

            // Limpiar estado al volver con el botón Atrás/Adelante del navegador (bfcache)
            window.addEventListener('pageshow', function () {
                resetNavigationLoading();
            });

            // Permitir cancelar visualmente con Escape si el usuario detuvo la carga
            $(document).on('keydown', function (e) {
                if (e.keyCode === 27 && $('body').hasClass('fga-navigating')) {
                    resetNavigationLoading();
                }
            });
        })();
    });

    // ----------------------------------------------------------------------
    // 11. Carga bajo demanda de pdfmake + vfs_fonts (-1.06 MB en carga inicial)
    // ----------------------------------------------------------------------
    (function () {
        var _pdfMakeLoading = false;
        var _pdfMakeQueue = [];

        window.ensurePdfMake = function (onReady, onError) {
            if (typeof window.pdfMake !== 'undefined' && window.pdfMake.vfs) {
                if (typeof onReady === 'function') onReady();
                return;
            }
            _pdfMakeQueue.push({ ok: onReady, err: onError });
            if (_pdfMakeLoading) return;
            _pdfMakeLoading = true;

            var base = ((window.FFC_CONFIG && window.FFC_CONFIG.siteRoot) || window.siteRoot || '').replace(/\/+$/, '');
            function loadScript(src, done, fail) {
                var s = document.createElement('script');
                s.src = src;
                s.async = true;
                s.onload = done;
                s.onerror = fail;
                document.head.appendChild(s);
            }
            function finish(success) {
                _pdfMakeLoading = false;
                var q = _pdfMakeQueue.slice();
                _pdfMakeQueue = [];
                for (var i = 0; i < q.length; i++) {
                    try {
                        if (success && typeof q[i].ok === 'function') q[i].ok();
                        else if (!success && typeof q[i].err === 'function') q[i].err();
                    } catch (e) { }
                }
            }

            loadScript(base + '/Content/DataTable/new/pdfmake.min.js', function () {
                loadScript(base + '/Content/DataTable/new/vfs_fonts.js', function () {
                    finish(typeof window.pdfMake !== 'undefined');
                }, function () { finish(false); });
            }, function () { finish(false); });
        };

        // Mantener visible el botón pdfHtml5 en DataTables y cargar pdfMake al primer clic
        if (window.jQuery && $.fn && $.fn.dataTable && $.fn.dataTable.ext && $.fn.dataTable.ext.buttons && $.fn.dataTable.ext.buttons.pdfHtml5) {
            var pdfBtnDef = $.fn.dataTable.ext.buttons.pdfHtml5;
            var origPdfAction = pdfBtnDef.action;
            pdfBtnDef.available = function () {
                return typeof window.FileReader !== 'undefined';
            };
            pdfBtnDef.action = function (e, dt, node, config) {
                var self = this;
                var args = arguments;
                if (typeof window.pdfMake !== 'undefined' && window.pdfMake.vfs) {
                    return origPdfAction.apply(self, args);
                }
                var $node = $(node);
                var origTxt = $node.html();
                $node.prop('disabled', true).html('<i class="fa fa-spinner fa-spin"></i> PDF...');
                window.ensurePdfMake(function () {
                    $node.prop('disabled', false).html(origTxt);
                    origPdfAction.apply(self, args);
                }, function () {
                    $node.prop('disabled', false).html(origTxt);
                    if (window.mostrarToastError) {
                        window.mostrarToastError('No se pudo cargar el m\u00f3dulo de exportaci\u00f3n PDF.');
                    }
                });
            };
        }
    })();
})();

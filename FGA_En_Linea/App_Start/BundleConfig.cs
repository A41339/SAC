using System.Web;
using System.Web.Optimization;

namespace FGA
{
    public class BundleConfig
    {
        public static void RegisterBundles(BundleCollection bundles)
        {           
            bundles.Add(new StyleBundle("~/Content/css")
                .Include(
                    "~/Content/theme/dist/css/AdminLTE.min.css",
                    "~/Content/theme/dist/css/skins/_all-skins.min.css",
                    "~/Content/notifire/noti.css",
                    "~/Content/Site.css",
                    "~/Content/highchart.css",
                    "~/Content/theme/bower_components/bootstrap/dist/css/bootstrap.min.css")
                .Include("~/Content/theme/bower_components/font-awesome/css/font-awesome.min.css", new CssRewriteUrlTransformFixed())
                .Include(
                    "~/Content/theme/bower_components/select2/dist/css/select2.min.css",
                    "~/Content/jquery.datetimepicker.css",
                    "~/Content/theme/plugins/iCheck/flat/blue.css",
                    "~/Content/theme/plugins/bootstrap-wysihtml5/bootstrap3-wysihtml5.min.css",
                    "~/Content/DataTable/new/dataTables.bootstrap.css",
                    "~/Content/DataTable/new/jquery.dataTables.min.css",
                    "~/Content/DataTable/new/buttons.dataTables.min.css",
                    "~/Content/jquery-steps/demo/css/jquery.steps.css",
                    "~/Content/jquery-ui.css",
                    "~/Content/dashboard_modern.css",
                    "~/Content/modulo_hub.css",
                    "~/Content/informe_financiero.css",
                    "~/Content/facturacion.css",
                    "~/Content/entidades.css",
                    "~/Content/estructura_fondeo.css",
                    "~/Content/alertas.css",
                    "~/Content/layout_modern.css",
                    "~/Content/chatbot.css",
                    "~/Content/mantenimiento_admin.css",
                    "~/Content/evaluacion.css",
                    "~/Content/indicadores.css",
                    "~/Content/riesgo_credito.css",
                    "~/Content/liquidez.css",
                    "~/Content/proyeccion_matriz.css",
                    "~/Content/ffc_tokens.css"));

            bundles.Add(new ScriptBundle("~/bundles/javascript").Include(
                    "~/Content/theme/plugins/jQuery/jQuery-2.1.3.min.js",
                    "~/Content/theme/plugins/jQueryUI/jquery-ui.min.js",
                    "~/Scripts/jquery.maskedinput.js",
                    "~/Content/select2/dist/js/select2.full.min.js",
                    "~/Content/notifire/notij.js",
                    "~/Scripts/jquery.datetimepicker.js",
                    "~/Content/DataTable/new/jquery.dataTables.min.js",
                    "~/Content/DataTable/new/dataTables.buttons.min.js",
                    "~/Content/DataTable/new/jszip.min.js",
                    "~/Content/DataTable/new/buttons.html5.min.js",
                    "~/Content/DataTable/new/buttons.print.min.js",
                    "~/Content/DataTable/new/buttons.colVis.min.js",
                    "~/Content/theme/bower_components/bootstrap/dist/js/bootstrap.min.js",
                    "~/Scripts/Site.js",
                    "~/Scripts/layout_core.js",
                    "~/Content/theme/dist/js/adminlte.min.js",
                    "~/Content/ModelPopup/jquery.unobtrusive-ajax.js",
                    "~/Content/ModelPopup/modaldialog.js",
                    "~/Content/theme/plugins/iCheck/icheck.min.js",
                    "~/Scripts/jquery.form.js",
                    "~/Scripts/autocomplete.js"
            ));

            // Highcharts v11.4.8 alojado localmente (sin JsMinify ES5; Content-Type explícito para compatibilidad con nosniff)
            var highchartsBundle = new Bundle("~/bundles/highcharts", new PassthroughJsTransform())
            {
                ConcatenationToken = ";\r\n"
            };
            highchartsBundle.Include(
                    "~/Scripts/highcharts/highcharts.js",
                    "~/Scripts/highcharts/highcharts-3d.js",
                    "~/Scripts/highcharts/exporting.js",
                    "~/Scripts/highcharts/export-data.js",
                    "~/Scripts/highcharts/offline-exporting.js",
                    "~/Scripts/highcharts_config.js"
            );
            bundles.Add(highchartsBundle);
        }

        private sealed class PassthroughJsTransform : IBundleTransform
        {
            public void Process(BundleContext context, BundleResponse response)
            {
                response.ContentType = "text/javascript";
            }
        }

        private sealed class CssRewriteUrlTransformFixed : IItemTransform
        {
            public string Process(string includedVirtualPath, string input)
            {
                return new CssRewriteUrlTransform().Process(
                    "~" + VirtualPathUtility.ToAbsolute(includedVirtualPath), input);
            }
        }
    }
}   


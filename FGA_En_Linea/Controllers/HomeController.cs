using DotNet.Highcharts.Enums;
using DotNet.Highcharts.Helpers;
using DotNet.Highcharts.Options;
using Entities.Entities.Procedures;
using FGA.Model;
using FGA.Models;
using FGA.Utility;
using System;
using System.Collections.Generic;
using System.Data;
using System.Drawing;
using System.Linq;
using System.Threading.Tasks;
using System.Web.Mvc;

namespace FGA.Controllers
{
    public class HomeController : BaseController
    {

        #region Variables

        private List<FGA_Consultar_Estado_Proyeccion_Result> getIRL()
        {
            return (List<FGA_Consultar_Estado_Proyeccion_Result>)Session["DatosIRL"];
        }

        private void setIRL(List<FGA_Consultar_Estado_Proyeccion_Result> lista)
        {
            Session["DatosIRL"] = lista;
        }
        #endregion

        public ActionResult Index()
        {
            int roleId = 0;
            int.TryParse(Env.GetUserInfo("roleid"), out roleId);

            var allPermitted = Env.GetRoleMenuPermissions(roleId);
            bool hasHomeAccess = allPermitted.Any(p => p.Menu_MenuId != null &&
                (p.Menu_MenuId.Id == 1000 ||
                 (p.Menu_MenuId.MenuURL != null && p.Menu_MenuId.MenuURL.Trim().Trim('/').Equals("home/index", StringComparison.OrdinalIgnoreCase))));

            if (!hasHomeAccess)
            {
                string landingUrl = BaseController.GetRoleLandingUrl(roleId);
                if (!landingUrl.Trim().Trim('~', '/').Equals("home/index", StringComparison.OrdinalIgnoreCase))
                {
                    return Redirect(landingUrl);
                }
            }

            Load();
            Session["Check"] = true;
            DateTime fechaEntidad = Utilitarios.ConvertirAFecha(Session["Periodo"].ToString());

            if (Session["Periodo2"] is null)
                Session["Periodo2"] = fechaEntidad.AddMonths(-1).ToShortDateString();

            DateTime p2 = Utilitarios.ConvertirAFecha(Session["Periodo2"].ToString());
            string tipoComp = Session["TipoComparacion"]?.ToString() ?? "Interanual";
            if (Session["Periodo1"] is null || (tipoComp.Equals("Interanual", StringComparison.OrdinalIgnoreCase) && Utilitarios.ConvertirAFecha(Session["Periodo1"].ToString()) >= p2.AddMonths(-2)))
            {
                Session["Periodo1"] = p2.AddYears(-1).ToShortDateString();
            }

            return View();
        }

        private class DashboardSpCacheEntry
        {
            public List<FGA_Consultar_Grafico_Suficiencia_Result> Suficiencia { get; set; }
            public List<FGA_Consultar_Matrices_PerdidaEstimada_Result> Perdida { get; set; }
            public FGA_Consultar_Dashboard_Result[] DashboardRows { get; set; }
        }

        public ActionResult GetContent(String IdEntidad, string Periodo1, string Periodo2)
        {
            try
            {
                if (!string.IsNullOrEmpty(IdEntidad))
                {
                    Session["IdEntidad"] = IdEntidad;
                }
                Load();
                DateTime p1 = Utilitarios.ConvertirAFecha(Periodo1);
                DateTime p2 = Utilitarios.ConvertirAFecha(Periodo2);

                Session["Periodo1"] = p1.ToShortDateString();
                Session["Periodo2"] = p2.ToShortDateString();

                Dashboard view = CargarDashboard(IdEntidad, p1, p2, alreadyLoaded: true);
                return PartialView("_Intro", view);
            }
            catch (Exception)
            {
                try
                {
                    DateTime p1 = DateTime.Now.AddMonths(-3);
                    DateTime p2 = DateTime.Now.AddMonths(-1);
                    Dashboard view = CargarDashboard(IdEntidad, p1, p2, alreadyLoaded: true);
                    return PartialView("_Intro", view);
                }
                catch
                {
                    return PartialView("_Intro", new Dashboard());
                }
            }
        }

        private Dashboard CargarDashboard(string IdEntidad, DateTime PeriodoI, DateTime PeriodoF, bool alreadyLoaded = false)
        {
            if (string.IsNullOrEmpty(IdEntidad) && Session["IdEntidad"] != null)
            {
                IdEntidad = Session["IdEntidad"].ToString();
            }
            Session["IdEntidad"] = IdEntidad;
            if (!alreadyLoaded)
            {
                Load();
            }

            var view = new Dashboard();

            try
            {
                if (!string.IsNullOrEmpty(IdEntidad))
                {
                    var allEnts = Session["AllEntidades"] as Entidad[];
                    var entRes = allEnts?.FirstOrDefault(e => e != null && e.Id != null && e.Id.Trim() == IdEntidad.Trim())
                                 ?? WcfHelper.Execute<FGA_En_Linea.EntidadService.EntidadServiceClient, Entidad>(c => c.Get(IdEntidad));
                    if (entRes != null)
                    {
                        view.prudencial = entRes.Perfil_Entidad_Id == 2;
                    }
                }
            }
            catch { }

            string dashCacheKey = string.Format("HomeDashSP_{0}_{1:yyyyMMdd}_{2:yyyyMMdd}", IdEntidad ?? "", PeriodoI, PeriodoF);
            var cachedSp = System.Web.HttpRuntime.Cache?.Get(dashCacheKey) as DashboardSpCacheEntry;

            List<FGA_Consultar_Grafico_Suficiencia_Result> takSuficiencia;
            List<FGA_Consultar_Matrices_PerdidaEstimada_Result> listPerdida;
            FGA_Consultar_Dashboard_Result[] dashResult;

            if (cachedSp != null)
            {
                takSuficiencia = cachedSp.Suficiencia ?? new List<FGA_Consultar_Grafico_Suficiencia_Result>();
                listPerdida = cachedSp.Perdida;
                dashResult = cachedSp.DashboardRows;
            }
            else
            {
                takSuficiencia = new List<FGA_Consultar_Grafico_Suficiencia_Result>();
                listPerdida = null;
                dashResult = null;

                // Ejecutar en paralelo únicamente los 3 SPs que realmente se renderizan en _Intro.cshtml,
                // usando un cliente WCF independiente por hilo (thread-safe).
                Parallel.Invoke(
                    () =>
                    {
                        try
                        {
                            takSuficiencia = WcfHelper.Execute<FGA_En_Linea.SPService.SPClient, FGA_Consultar_Grafico_Suficiencia_Result[]>(
                                c => c.FGA_Consultar_Grafico_Suficiencia(IdEntidad, PeriodoI, PeriodoF)
                            )?.ToList() ?? new List<FGA_Consultar_Grafico_Suficiencia_Result>();
                        }
                        catch { }
                    },
                    () =>
                    {
                        try
                        {
                            if (!string.IsNullOrEmpty(IdEntidad))
                            {
                                DateTime fechaInicioHistoria = PeriodoI < PeriodoF.AddMonths(-14) ? PeriodoI : PeriodoF.AddMonths(-14);
                                listPerdida = WcfHelper.Execute<FGA_En_Linea.SPService.SPClient, FGA_Consultar_Matrices_PerdidaEstimada_Result[]>(
                                    c => c.FGA_Consultar_Matrices_PerdidaEstimada(IdEntidad, fechaInicioHistoria, PeriodoF)
                                )?.ToList();
                            }
                        }
                        catch { }
                    },
                    () =>
                    {
                        if (!string.IsNullOrEmpty(IdEntidad))
                        {
                            try
                            {
                                dashResult = WcfHelper.Execute<FGA_En_Linea.SPService.SPClient, FGA_Consultar_Dashboard_Result[]>(
                                    c => c.FGA_Consultar_Dashboard(IdEntidad, PeriodoI, PeriodoF)
                                );
                            }
                            catch { }
                        }
                    }
                );

                if (System.Web.HttpRuntime.Cache != null && dashResult != null && dashResult.Length > 0)
                {
                    System.Web.HttpRuntime.Cache.Insert(
                        dashCacheKey,
                        new DashboardSpCacheEntry
                        {
                            Suficiencia = takSuficiencia,
                            Perdida = listPerdida,
                            DashboardRows = dashResult
                        },
                        null,
                        DateTime.UtcNow.AddMinutes(5),
                        System.Web.Caching.Cache.NoSlidingExpiration);
                }
            }

            try
            {
                if (listPerdida != null && listPerdida.Count > 0)
                {
                    var regActual = listPerdida.OrderByDescending(o => o.PERIODO).FirstOrDefault(o => o.PERIODO <= PeriodoF)
                                    ?? listPerdida.LastOrDefault();

                    var regAnterior = listPerdida.FirstOrDefault(o => o.PERIODO.Year == PeriodoI.Year && o.PERIODO.Month == PeriodoI.Month)
                                      ?? (listPerdida.Count > 1 ? listPerdida[listPerdida.Count - 2] : null);

                    DateTime mesAntFecha = regActual.PERIODO.AddMonths(-1);
                    var regMesAnt = listPerdida.FirstOrDefault(o => o.PERIODO.Year == mesAntFecha.Year && o.PERIODO.Month == mesAntFecha.Month);

                    DateTime anoAntFecha = regActual.PERIODO.AddYears(-1);
                    var regAnoAnt = listPerdida.FirstOrDefault(o => o.PERIODO.Year == anoAntFecha.Year && o.PERIODO.Month == anoAntFecha.Month);

                    decimal actualMonto = regActual?.PERDIDA_ESTIMADA ?? 0;
                    decimal anteriorMonto = regAnterior?.PERDIDA_ESTIMADA ?? 0;
                    decimal mesAntMonto = regMesAnt?.PERDIDA_ESTIMADA ?? 0;
                    decimal anoAntMonto = regAnoAnt?.PERDIDA_ESTIMADA ?? 0;

                    decimal varMensualMonto = actualMonto - mesAntMonto;
                    decimal varMensualPct = mesAntMonto != 0 ? (varMensualMonto / Math.Abs(mesAntMonto)) * 100 : 0;

                    decimal varInteranualMonto = actualMonto - anoAntMonto;
                    decimal varInteranualPct = anoAntMonto != 0 ? (varInteranualMonto / Math.Abs(anoAntMonto)) * 100 : 0;

                    view.PerdidaEsperadaTabla = new TablaPerdidaEsperada
                    {
                        PeriodoAnterior = regAnterior != null ? regAnterior.PERIODO.ToString("MM/yyyy") : PeriodoI.ToString("MM/yyyy"),
                        PeriodoActual = regActual != null ? regActual.PERIODO.ToString("MM/yyyy") : PeriodoF.ToString("MM/yyyy"),
                        PeriodoRefMensual = regMesAnt != null ? regMesAnt.PERIODO.ToString("MM/yyyy") : mesAntFecha.ToString("MM/yyyy"),
                        PeriodoRefInteranual = regAnoAnt != null ? regAnoAnt.PERIODO.ToString("MM/yyyy") : anoAntFecha.ToString("MM/yyyy"),
                        MontoAnterior = anteriorMonto,
                        MontoActual = actualMonto,
                        VarMensualMonto = varMensualMonto,
                        VarMensualPct = varMensualPct,
                        VarInteranualMonto = varInteranualMonto,
                        VarInteranualPct = varInteranualPct,
                        HasData = true,
                        HasMensual = regMesAnt != null,
                        HasInteranual = regAnoAnt != null
                    };
                }
            }
            catch { }

            try
            {
                if (dashResult != null && dashResult.Length > 0)
                {
                    SetDashboardValue(view.Riesgo, dashResult, view.idRiesgo);
                    SetDashboardValue(view.Activo, dashResult, view.idActivo);
                    SetDashboardValue(view.CalceMes, dashResult, view.idCalceMes);
                    SetDashboardValue(view.Morosidad, dashResult, view.idMorosidad);
                    SetDashboardValue(view.Compromiso, dashResult, view.idCompromiso);
                    SetDashboardValue(view.Calce3Meses, dashResult, view.idCalce3Mes);
                    SetDashboardValue(view.CostoAdmin, dashResult, view.idCostoAdmin);
                    SetDashboardValue(view.Suficiencia, dashResult, view.idSuficiencia);
                    SetDashboardValue(view.RiesgoTasa, dashResult, view.idRiesgoTasa);
                    SetDashboardValue(view.RiesgoCambiario, dashResult, view.idRiesgoCambiario);
                    SetDashboardValue(view.PerdidaAcumulada, dashResult, view.idPerdidaAcumulada);
                    SetDashboardValue(view.PerdidaEsperada, dashResult, view.idPerdidaEsperada);

                    try
                    {
                        SetDashboardValue(view.ICL, dashResult, view.idICL);
                        SetDashboardValue(view.Apalancamiento, dashResult, view.idApalancamiento);
                        SetDashboardValue(view.CN1, dashResult, view.idCN1);
                        SetDashboardValue(view.CNN1, dashResult, view.idCCN1);

                        SetDashboardValue(view.ResultadoPeriodo, dashResult, view.idResultadoPeriodo);
                        SetDashboardValue(view.CarteraCredito, dashResult, view.idCarteraCredito);
                        SetDashboardValue(view.ObligacionesPublico, dashResult, view.idObligacionesPublico);

                        SetDashboardValue(view.Deudores100, dashResult, view.idDeudores100);
                        SetDashboardValue(view.InversionesTitulos, dashResult, view.idInversionesTitulos);
                        SetDashboardValue(view.CaptacionesPlazo, dashResult, view.idCaptacionesPlazo);
                        SetDashboardValue(view.EstimacionesMora, dashResult, view.idEstimacionesMora);
                        SetDashboardValue(view.Rentabilidad, dashResult, view.idRentabilidad);

                        // 4 Indicadores Fase I (FFC-112)
                        SetDashboardValue(view.MargenActivos, dashResult, view.idMargenActivos);
                        SetDashboardValue(view.MargenPromedio, dashResult, view.idMargenPromedio);
                        SetDashboardValue(view.Concentracion20, dashResult, view.idConcentracion20);
                        SetDashboardValue(view.DisponibilidadesVista, dashResult, view.idDisponibilidadesVista);
                    }
                    catch { }
                }
            }
            catch { }

            try { GetSuficiencia(PeriodoI, PeriodoF, ref view, takSuficiencia); } catch { }

            return view;
        }

        private void SetDashboardValue(decimal[] targetArray, FGA_Consultar_Dashboard_Result[] results, int id)
        {
            var items = results.Where(o => o.ID == id).ToList();
            if (items.Count > 1)
            {
                var itemsWithPeriod = items.Where(o => o.PERIODO.HasValue).OrderBy(o => o.PERIODO).ToList();
                var first = itemsWithPeriod.Count > 0 ? itemsWithPeriod.First() : items.First();
                var last = itemsWithPeriod.Count > 0 ? itemsWithPeriod.Last() : items.Last();

                targetArray[0] = first.MONTO ?? 0;
                targetArray[1] = last.MONTO ?? 0;
            }
            else if (items.Count == 1)
            {
                var item = items[0];
                targetArray[0] = item.MONTO ?? 0;
                targetArray[1] = item.CALIFICACION ?? item.MONTO ?? 0;
            }
            else
            {
                targetArray[0] = 0;
                targetArray[1] = 0;
            }
        }


        public void GetVariacionCartera(ref Dashboard view, List<FGA_Consultar_CarteraTotal_Result> tak)
        {
            if (tak.Count() > 0)
            {
                HighChart.ConfigChart(ref view.VariacionCartera, "VariacionCartera", null, 320);
                HighChart.ConfigChart(ref view.pVariacionCartera, "pVariacionCartera", null);

                string[] Fechas = new string[tak.Count()];
                object[] CarteraTotalNeta = new object[tak.Count()];
                object[] CarteraTotalBruta = new object[tak.Count()];
                int i = 0;

                foreach (FGA_Consultar_CarteraTotal_Result detalle in tak)
                {
                    Fechas[i] = detalle.PERIODO.Value.Month.ToString() + "-" + detalle.PERIODO.Value.Year.ToString();
                    CarteraTotalNeta[i] = detalle.VARIACIONNETA;
                    CarteraTotalBruta[i] = detalle.VARIACIONBRUTA;
                    i += 1;
                }

                view.VariacionCartera.SetXAxis(HighChart.GetXAxis(Fechas));
                view.VariacionCartera.SetYAxis(HighChart.GetYAxis(null, null, "formatPercent"));
                view.VariacionCartera.SetPlotOptions(HighChart.getLabelAmmount());
                view.pVariacionCartera.SetXAxis(HighChart.GetXAxis(Fechas));
                view.pVariacionCartera.SetYAxis(HighChart.GetYAxis(null, null, "formatPercent"));
                view.pVariacionCartera.SetPlotOptions(HighChart.getLabelAmmount());

                var series = new Series[]
                {
                    new Series{
                        Name = "Variaci\u00f3n interanual neta",
                        Data = new Data(CarteraTotalNeta),
                        Color = HighChart.GetColor(0),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplinePercent(3)
                    },
                    new Series
                    {
                        Name = "Variaci\u00f3n interanual bruta",
                        Data = new Data(CarteraTotalBruta),
                        Color = HighChart.GetColor(1),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplinePercent(2)
                    }
                };

                view.VariacionCartera.SetSeries(series);
                view.pVariacionCartera.SetSeries(series);

            }
        }

        public void GetCapitalizacion(ref Dashboard view, List<FGA_Consultar_Variacion_CS_Result> tak)
        {
            if (tak.Count() > 0)
            {
                HighChart.ConfigChart(ref view.CapitalSocial, "VariacionCapitalSocial", null, 320);
                HighChart.ConfigChart(ref view.pCapitalSocial, "pVariacionCapitalSocial", null);

                string[] Fechas = new string[tak.Count()];
                object[] Variacion = new object[tak.Count()];
                int i = 0;

                foreach (FGA_Consultar_Variacion_CS_Result detalle in tak)
                {
                    Fechas[i] = detalle.PERIODO.Month.ToString() + "-" + detalle.PERIODO.Year.ToString();
                    Variacion[i] = detalle.VARIACION;
                    i += 1;
                }

                view.CapitalSocial.SetXAxis(HighChart.GetXAxis(Fechas));
                view.CapitalSocial.SetPlotOptions(HighChart.getLabelPercent());
                view.CapitalSocial.SetYAxis(HighChart.GetYAxis(null, null, "formatPercent"));

                view.pCapitalSocial.SetXAxis(HighChart.GetXAxis(Fechas));
                view.pCapitalSocial.SetPlotOptions(HighChart.getLabelPercent());
                view.pCapitalSocial.SetYAxis(HighChart.GetYAxis(null, null, "formatPercent"));
                var series = new Series[]
                {
                    new Series{
                        Name = "Variaci\u00f3n anual del capital social",
                        Data = new Data(Variacion),
                        Color = HighChart.GetColor(4),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplinePercent(3)
                    }
                };

                view.CapitalSocial.SetSeries(series);
                view.pCapitalSocial.SetSeries(series);
            }
        }

        public void GetSuficiencia(DateTime PeriodoI, DateTime PeriodoF, ref Dashboard view, List<FGA_Consultar_Grafico_Suficiencia_Result> tak)
        {
            if (tak.Count() > 0)
            {
                HighChart.ConfigChart(ref view.pSuficiencia, "pSuficiencia", null, 460);

                var agrupadoPorPeriodo = tak
                .GroupBy(x => x.Periodo)
                .OrderBy(g => g.Key)
                .ToList();

                var maxMonto = tak.Max(o => o.Monto).Value + 2;

                string[] Fechas = new string[agrupadoPorPeriodo.Count];
                object[] Suficiencia = new object[agrupadoPorPeriodo.Count];
                object[] CN1 = new object[agrupadoPorPeriodo.Count];
                object[] CNN1 = new object[agrupadoPorPeriodo.Count];
                object[] Apalancamiento = new object[agrupadoPorPeriodo.Count];

                int i = 0;

                foreach (var grupo in agrupadoPorPeriodo)
                {
                    Fechas[i] = grupo.Key.Value.Month.ToString () + "-" + grupo.Key.Value.Year.ToString();
                    Suficiencia[i] = grupo.FirstOrDefault(x => x.Nombre.Trim().Equals("Suficiencia", StringComparison.OrdinalIgnoreCase))?.Monto ?? 0;
                    CN1[i] = grupo.FirstOrDefault(x => x.Nombre.Trim().Equals("CN1", StringComparison.OrdinalIgnoreCase))?.Monto ?? 0;
                    CNN1[i] = grupo.FirstOrDefault(x => x.Nombre.Trim().Equals("CCN1", StringComparison.OrdinalIgnoreCase))?.Monto ?? 0;
                    Apalancamiento[i] = grupo.FirstOrDefault(x => x.Nombre.Trim().Equals("Indicador de Apalancamiento", StringComparison.OrdinalIgnoreCase))?.Monto ?? 0;
                    i++;
                }

                view.pSuficiencia.SetXAxis(HighChart.GetXAxis(Fechas));
                view.pSuficiencia.SetPlotOptions(HighChart.getLabelPercent());
                view.pSuficiencia.SetYAxis(HighChart.GetYAxisMax(null, maxMonto + 1, "formatPercent"));

                var series = new Series[]
                {
                    new Series{
                        Name = "Suficiencia",
                        Data = new Data(Suficiencia),
                        Color = HighChart.GetColor(0),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplinePercent(3)
                    },
                    new Series{
                        Name = "CN1",
                        Data = new Data(CN1),
                        Color = HighChart.GetColor(1),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplinePercent(2)
                    },
                    new Series{
                        Name = "CCN1",
                        Data = new Data(CNN1),
                        Color = HighChart.GetColor(2),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplinePercent(2)
                    },
                    new Series{
                        Name = "Apalancamiento",
                        Data = new Data(Apalancamiento),
                        Color = HighChart.GetColor(4),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplinePercent(2)
                    }
                };

                view.pSuficiencia.SetSeries(series);
            }
        }

        public void GetBrechas(ref Dashboard view, List<FGA_Consultar_Estado_Proyeccion_Result> info)
        {
            try
            {
                if (info.Count() > 0)
                {
                    #region IRL
                    string[] Rangos = new string[6];
                    object[] Brecha = new object[6];
                    object[] Acumulada = new object[6];

                    var brecha = info.Where(o => o.ID == Utilitarios.idIRLBanda);
                    var acumulada = info.Where(o => o.ID == Utilitarios.idIRLBandaAcum);
                    decimal max = 0;
                    decimal min = 10000;

                    Brecha[0] = brecha.FirstOrDefault().RANGO1.Value;
                    Brecha[1] = brecha.FirstOrDefault().RANGO2.Value;
                    Brecha[2] = brecha.FirstOrDefault().RANGO3.Value;
                    Brecha[3] = brecha.FirstOrDefault().RANGO4.Value;
                    Brecha[4] = brecha.FirstOrDefault().RANGO5.Value;
                    Brecha[5] = brecha.FirstOrDefault().RANGO6.Value;

                    Acumulada[0] = acumulada.FirstOrDefault().RANGO1.Value;
                    Acumulada[1] = acumulada.FirstOrDefault().RANGO2.Value;
                    Acumulada[2] = acumulada.FirstOrDefault().RANGO3.Value;
                    Acumulada[3] = acumulada.FirstOrDefault().RANGO4.Value;
                    Acumulada[4] = acumulada.FirstOrDefault().RANGO5.Value;
                    Acumulada[5] = acumulada.FirstOrDefault().RANGO6.Value;

                    for (int i = 0; i < 6; i++)
                    {
                        Rangos[i] = "Banda " + (i + 1).ToString();
                        min = min < decimal.Parse(Acumulada[i].ToString()) ? min : decimal.Parse(Acumulada[i].ToString());
                        min = min < decimal.Parse(Brecha[i].ToString()) ? min : decimal.Parse(Brecha[i].ToString());
                        max = max > decimal.Parse(Acumulada[i].ToString()) ? max : decimal.Parse(Acumulada[i].ToString());
                        max = max > decimal.Parse(Brecha[i].ToString()) ? max : decimal.Parse(Brecha[i].ToString());
                    }

                    XAxis x = HighChart.GetXAxis(Rangos);

                    HighChart.ConfigChart(ref view.BrechaLiquidez, "IRL", null, 320);
                    view.BrechaLiquidez.SetPlotOptions(HighChart.getLabelPercent());
                    view.BrechaLiquidez.SetXAxis(x);
                    view.BrechaLiquidez.SetYAxis(HighChart.GetYAxis(min - 1M, max + 1M, "formatPercent"));

                    HighChart.ConfigChart(ref view.pBrechaLiquidez, "pBrechaLiquidez", null);
                    view.pBrechaLiquidez.SetPlotOptions(HighChart.getLabelPercent());
                    view.pBrechaLiquidez.SetXAxis(x);
                    view.pBrechaLiquidez.SetYAxis(HighChart.GetYAxis(min - 1M, max + 1M, "formatPercent"));

                    var series = new Series[]
                        {
                            new Series{
                                Name = "Raz\u00f3n IRL por banda",
                                Data = new Data(Brecha),
                                Color = HighChart.GetColor(0),
                                Type = ChartTypes.Spline,
                                PlotOptionsSpline = HighChart.getSplinePercent(3)
                            },
                            new Series{
                                Name = "Raz\u00f3n IRL acumulado",
                                Data = new Data(Acumulada),
                                Color = HighChart.GetColor(1),
                                Type = ChartTypes.Spline,
                                PlotOptionsSpline = HighChart.getSplineDashPercent(2)
                            }
                        };

                    view.BrechaLiquidez.SetSeries(series);
                    view.pBrechaLiquidez.SetSeries(series);
                    #endregion
                }
            }
            catch (Exception)
            {
            }
        }

        public void GetTasas(ref Dashboard view, List<FGA_Consultar_Modelo_Tasas_Result> takTasas)
        {

            if (takTasas.Count() > 0)
            {
                int i = 0;
                object[] TasaPasivo = new object[takTasas.Count()];
                object[] TasaActivo = new object[takTasas.Count()];
                string[] Fechas = new string[takTasas.Count()];
                object[] Margen = new object[takTasas.Count()];

                foreach (FGA_Consultar_Modelo_Tasas_Result detalle in takTasas)
                {
                    Fechas[i] = detalle.PERIODO.Month.ToString() + "-" + detalle.PERIODO.Year.ToString();
                    TasaPasivo[i] = detalle.TASAPASIVA;
                    TasaActivo[i] = detalle.TASAACTIVA;
                    Margen[i] = detalle.MARGENPONDERADO;
                    i += 1;
                }

                HighChart.ConfigChart(ref view.DiferencialTasas, "Margen", null, 320);
                view.DiferencialTasas.SetXAxis(HighChart.GetXAxis(Fechas));
                view.DiferencialTasas.SetYAxis(HighChart.GetYAxis(null, null, "formatPercent"));

                HighChart.ConfigChart(ref view.pDiferencialTasas, "pDiferencialTasas", null);
                view.pDiferencialTasas.SetXAxis(HighChart.GetXAxis(Fechas));
                view.pDiferencialTasas.SetYAxis(HighChart.GetYAxis(null, null, "formatPercent"));

                var series = new Series[]
                {
                    new Series{
                        Name = "Margen Ponderado",
                        Data = new Data(Margen),
                        Color = HighChart.GetColor(2),
                        Type = ChartTypes.Areaspline,
                        PlotOptionsAreaspline = HighChart.getAreasplinePercent(0.18, 2)
                    },
                    new Series{
                        Name = "Tasa Activa Impl\u00edcita",
                        Data = new Data(TasaActivo),
                        Color = HighChart.GetColor(0),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplinePercent(3)
                    },
                    new Series{
                        Name = "Tasa Pasiva Impl\u00edcita",
                        Data = new Data(TasaPasivo),
                        Color = HighChart.GetColor(1),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplineDashPercent(2)
                    }
                };

                view.DiferencialTasas.SetSeries(series);
                view.pDiferencialTasas.SetSeries(series);
            }
        }

        public void GetRentabilidad(ref Dashboard view, List<FGA_Consultar_Modelo_Margen_Result> takRenta)
        {
            int i = 0;
            string[] Fechas = new string[takRenta.Count()];
            object[] Monto = new object[takRenta.Count()];
            object[] Porcentaje = new object[takRenta.Count()];
            object[] MargenTotal = new object[takRenta.Count()];
            object[] MargenOperativo = new object[takRenta.Count()];
            object[] MargenFinanciero = new object[takRenta.Count()];

            foreach (FGA_Consultar_Modelo_Margen_Result detalle in takRenta)
            {
                /*Margen Financiero*/
                Fechas[i] = detalle.PERIODO.Month.ToString() + "-" + detalle.PERIODO.Year.ToString();
                Monto[i] = detalle.MARGENINTERMFINANC;
                Porcentaje[i] = detalle.COBERTURAINTERM;

                /*Cobertura*/
                MargenFinanciero[i] = detalle.COBERTURAINTERM;
                MargenOperativo[i] = detalle.MARGENOPERATIVO;
                MargenTotal[i] = detalle.MARGENTOTAL;
                i += 1;
            }

            HighChart.ConfigChart(ref view.IndicadoresRentabilidad, "CoberturaMargenes", null, 320);
            view.IndicadoresRentabilidad.SetXAxis(HighChart.GetXAxis(Fechas));
            view.IndicadoresRentabilidad.SetPlotOptions(HighChart.getLabelPercent());
            view.IndicadoresRentabilidad.SetYAxis(HighChart.GetYAxis(null, null, "formatPercent"));
          
            HighChart.ConfigChart(ref view.pIndicadoresRentabilidad, "pCoberturaMargenes", null);
            view.pIndicadoresRentabilidad.SetXAxis(HighChart.GetXAxis(Fechas));
            view.pIndicadoresRentabilidad.SetPlotOptions(HighChart.getLabelPercent());
            view.pIndicadoresRentabilidad.SetYAxis(HighChart.GetYAxis(null, null, "formatPercent"));

            var series = new Series[]
            {
                    new Series{
                        Name = "Margen Financiero",
                        Data = new Data(MargenFinanciero),
                        Color = HighChart.GetColor(0),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplinePercent(3)
                    },
                    new Series{
                        Name = "Margen Operativo",
                        Data = new Data(MargenOperativo),
                        Color = HighChart.GetColor(3),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplinePercent(2)
                    },
                    new Series{
                        Name = "Margen Total",
                        Data = new Data(MargenTotal),
                        Color = HighChart.GetColor(2),
                        Type = ChartTypes.Spline,
                        PlotOptionsSpline = HighChart.getSplinePercent(3)
                    }
           };

            view.IndicadoresRentabilidad.SetSeries(series);
            view.pIndicadoresRentabilidad.SetSeries(series);
        }

        public void GetMora(DateTime PeriodoI, DateTime PeriodoF, ref Dashboard view, List<FGA_Consultar_Grafico_Mora_Cartera_Result> takMora)
        {
            try
            {
                if (takMora.Count() > 0)
                {
                    int numPeriodos = takMora.Count();

                    HighChart.ConfigChart(ref view.Mora, "Mora", null, 320);
                    HighChart.ConfigChart(ref view.pMora, "pGraphMora", null);

                    object[] ListaMora = new object[takMora.Count() - 1];
                    string[] fechas = new string[numPeriodos];
                    object[] AlDia = new object[numPeriodos];

                    List<Serie> listaSeries = new List<Serie>();
                    listaSeries.Add(new Serie(numPeriodos, "1 - 30 d\u00edas"));
                    listaSeries.Add(new Serie(numPeriodos, "31 - 60 d\u00edas"));
                    listaSeries.Add(new Serie(numPeriodos, "61 - 90 d\u00edas"));
                    listaSeries.Add(new Serie(numPeriodos, "91 - 180 d\u00edas"));
                    listaSeries.Add(new Serie(numPeriodos, "M\u00e1s de 180 d\u00edas"));
                    listaSeries.Add(new Serie(numPeriodos, "Cobro Judicial"));

                    for (int j = 0; j < numPeriodos; j++)
                    {
                        fechas[j] = takMora[j].PERIODO.Value.Month.ToString() + "-" + takMora[j].PERIODO.Value.Year.ToString();
                        AlDia[j] = takMora[j].ALDIA;
                        listaSeries[0].valores[j] = takMora[j].HASTA30;
                        listaSeries[1].valores[j] = takMora[j].HASTA60;
                        listaSeries[2].valores[j] = takMora[j].HASTA90;
                        listaSeries[3].valores[j] = takMora[j].HASTA180;
                        listaSeries[4].valores[j] = takMora[j].MAS180;
                        listaSeries[5].valores[j] = takMora[j].CJ;
                    }

                    view.Mora.SetXAxis(HighChart.GetXAxis(fechas));
                    view.pMora.SetXAxis(HighChart.GetXAxis(fechas));

                    List<YAxis> yAsis = new List<YAxis>()
                    {
                        new YAxis()
                        {
                            Id = "Mora",
                            GridLineWidth = 1,
                            GridLineColor = ColorTranslator.FromHtml("#f1f5f9"),
                            GridLineDashStyle = DashStyles.Dash,
                            LineColor = ColorTranslator.FromHtml("#cbd5e1"),
                            Title = new YAxisTitle()
                            {
                                Text = "Mora",
                                Style = "fontSize: '11px', color: '#64748b', fontWeight: '500', fontFamily: '-apple-system, BlinkMacSystemFont, Segoe UI, Roboto, sans-serif'",
                            },
                            Labels = new YAxisLabels()
                            {
                                Formatter = "formatPercent",
                                Style = "fontSize: '11px', color: '#64748b', fontWeight: '500', fontFamily: '-apple-system, BlinkMacSystemFont, Segoe UI, Roboto, sans-serif'",
                            },
                            Opposite = true,
                            Min = 0
                        },
                        new YAxis()
                        {
                            Id = "AlDia",
                            GridLineWidth = 0,
                            Title = new YAxisTitle()
                            {
                                Text = "Al d\u00eda",
                                Style = "fontSize: '0px', color: 'transparent'",
                            },
                            Labels = new YAxisLabels()
                            {
                                Style = "fontSize: '0px', color: 'transparent'",
                            },
                        }
                    };

                    view.Mora.SetYAxis(yAsis.ToArray());
                    view.pMora.SetYAxis(yAsis.ToArray());

                    view.Mora.SetPlotOptions(HighChart.getPlotOptionsColumn(4, true));
                    view.pMora.SetPlotOptions(HighChart.getPlotOptionsColumn(4, true));

                    var series = new Series[listaSeries.Count() + 1];
                    Series serie;
                    int i = 0;

                    // Paleta graduada semafórica para los tramos de mora (centralizada en HighChart)
                    Color[] moraColores = new Color[]
                    {
                        HighChart.GetMoraColor(0), // 1 - 30 días: Verde esmeralda (#10b981)
                        HighChart.GetMoraColor(1), // 31 - 60 días: Cyan (#06b6d4)
                        HighChart.GetMoraColor(2), // 61 - 90 días: Ámbar (#f59e0b)
                        HighChart.GetMoraColor(3), // 91 - 180 días: Naranja cálido (#ea580c)
                        HighChart.GetMoraColor(4), // Más de 180 días: Rojo alerta (#e11d48)
                        HighChart.GetMoraColor(5)  // Cobro Judicial: Borgoña / Rojo oscuro (#991b1b)
                    };

                    foreach (Serie detalle in listaSeries.OrderByDescending(o => o.total))
                    {
                        serie = new Series
                        {
                            Type = ChartTypes.Column,
                            Name = detalle.nombre,
                            Data = new Data(detalle.valores),
                            Color = i < moraColores.Length ? moraColores[i] : HighChart.GetColor(i),
                            YAxis = "Mora",
                            PlotOptionsColumn = HighChart.getColumnStyled(4, true)
                        };

                        series[i] = serie;
                        i += 1;
                    }

                    serie = new Series
                    {
                        Type = ChartTypes.Spline,
                        Name = "Al d\u00eda",
                        Data = new Data(AlDia),
                        Color = HighChart.GetColor(0),
                        YAxis = "AlDia",
                        PlotOptionsSpline = HighChart.getSplinePercent(3)
                    };

                    series[i] = serie;
                    view.Mora.SetSeries(series);
                    view.pMora.SetSeries(series);
                }
            }
            catch (Exception)
            {
            }
        }

        protected override void Dispose(bool disposing)
        {
            base.Dispose(disposing);
        }
    }
}
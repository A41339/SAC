using FGA.Models;
using FGA.Utility;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using System.Web.Mvc;

namespace FGA.Filters
{
    public class TraceAttribute : ActionFilterAttribute
    {
        public override void OnActionExecuting(ActionExecutingContext filterContext)
        {
            try
            {
                if (filterContext != null && !filterContext.IsChildAction)
                {
                    var req = filterContext.HttpContext?.Request;
                    string controllerName = filterContext.ActionDescriptor?.ControllerDescriptor?.ControllerName;

                    // Solo auditar envíos POST con datos de formulario (evita hilos y viajes WCF en GET/child actions)
                    if (req != null
                        && string.Equals(req.HttpMethod, "POST", StringComparison.OrdinalIgnoreCase)
                        && !string.Equals(controllerName, "Layout", StringComparison.OrdinalIgnoreCase)
                        && req.Form != null
                        && req.Form.Count > 0)
                    {
                        var dictionary = new Dictionary<string, string>(req.Form.Count);
                        foreach (string key in req.Form.AllKeys)
                        {
                            if (string.IsNullOrEmpty(key)) continue;
                            string lowKey = key.ToLowerInvariant();
                            if (lowKey == "contrasena" || lowKey == "password" || lowKey == "__requestverificationtoken")
                                continue;
                            dictionary[key] = req.Form[key];
                        }

                        if (dictionary.Count > 0)
                        {
                            int idUsuario = 0;
                            int.TryParse(Env.GetUserInfo("userid"), out idUsuario);
                            if (idUsuario > 0)
                            {
                                string actionName = filterContext.ActionDescriptor?.ActionName ?? string.Empty;
                                string jsonPostedData = JsonConvert.SerializeObject(dictionary);
                                if (!string.IsNullOrEmpty(jsonPostedData) && jsonPostedData.Length > 2)
                                {
                                    DateTime fecha = DateTime.Now;
                                    Task.Run(() => PersistirLog(controllerName, actionName, jsonPostedData, fecha, idUsuario));
                                }
                            }
                        }
                    }
                }
            }
            catch
            {
            }

            base.OnActionExecuting(filterContext);
        }

        private static void PersistirLog(string controllerName, string actionName, string jsonPostedData, DateTime fecha, int idUsuario)
        {
            FGA_En_Linea.LogService.ServiceOf_LogClient log = null;
            try
            {
                log = new FGA_En_Linea.LogService.ServiceOf_LogClient();
                var traceLog = new Log
                {
                    Controller = controllerName,
                    Action = actionName,
                    Mensaje = jsonPostedData,
                    Fecha = fecha,
                    IdUsuario_Id = idUsuario
                };
                log.Add(ref traceLog);
            }
            catch
            {
            }
            finally
            {
                log.SafeClose();
            }
        }
    }
}

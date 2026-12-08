using System;
using System.Linq;
using System.Threading.Tasks;
using System.Web.Mvc;
using FGA.Services.Chatbot;
using FGA.Utility;
using FGA_En_Linea.EntidadService;

namespace FGA.Controllers
{
    public class ChatbotController : Controller
    {
        private readonly IChatbotAiProvider _aiProvider;

        public ChatbotController()
        {
            _aiProvider = new GeminiChatbotProvider();
        }

        public ChatbotController(IChatbotAiProvider aiProvider)
        {
            _aiProvider = aiProvider ?? new GeminiChatbotProvider();
        }

        private bool IsAuthenticatedSession()
        {
            if (Session == null) return false;
            string uid = Env.GetUserInfo("userid");
            string name = Env.GetUserInfo("name");
            return !string.IsNullOrWhiteSpace(uid) && !string.IsNullOrWhiteSpace(name);
        }

        private bool IsInstitutionalAdmin(out FGA.Models.Usuario currentUser)
        {
            currentUser = Session?["CurrentUserObj"] as FGA.Models.Usuario ?? Session?["Usuario"] as FGA.Models.Usuario;
            if (currentUser == null)
            {
                try
                {
                    string uid = Env.GetUserInfo("userid");
                    if (!string.IsNullOrWhiteSpace(uid))
                    {
                        currentUser = Utility.WcfHelper.Execute<FGA_En_Linea.UsuarioService.UsuarioServiceClient, FGA.Models.Usuario>(
                            c => c.Get(uid)
                        );
                        if (currentUser != null && Session != null)
                        {
                            Session["CurrentUserObj"] = currentUser;
                        }
                    }
                }
                catch { }
            }

            if (Session != null && Session["IsFGA"] != null && Session["IsFGA"].ToString() == "0")
                return false;

            if (Env.GetUserInfo("esentidad") == "1")
                return false;

            if (currentUser != null && !string.IsNullOrEmpty(currentUser.Entidad_Usuario_Id) &&
                currentUser.Entidad_Usuario_Id != Utility.Utilitarios.entidadAdministradora)
                return false;

            int roleId = 0;
            int.TryParse(Env.GetUserInfo("roleid"), out roleId);
            if (roleId != 0 && !FGAConstants.Roles.EsAdministrador(roleId))
                return false;

            bool isFgaSession = Session != null && Session["IsFGA"] != null && Session["IsFGA"].ToString() == "1";
            return isFgaSession || FGAConstants.Roles.EsAdministrador(roleId);
        }

        [HttpPost]
        public async Task<JsonResult> Preguntar(string mensaje, string historial, string periodoContexto = null, string entidadContexto = null, string pantallaContexto = null)
        {
            try
            {
                // 0. Autenticación obligatoria (cierra acceso anónimo directo al endpoint)
                if (!IsAuthenticatedSession())
                {
                    Response.StatusCode = 401;
                    Response.TrySkipIisCustomErrors = true;
                    return Json(new
                    {
                        success = false,
                        unauthorized = true,
                        respuesta = "Tu sesión ha expirado. Por favor vuelve a iniciar sesión para utilizar el Asistente Virtual."
                    });
                }

                // 1. Verificación del Interruptor / Parámetro de activación
                if (!Env.IsChatbotEnabled())
                {
                    return Json(new
                    {
                        success = false,
                        respuesta = "El Asistente Virtual se encuentra actualmente desactivado por configuración del sistema."
                    });
                }

                // 2. Validación de entrada
                if (string.IsNullOrWhiteSpace(mensaje))
                {
                    return Json(new
                    {
                        success = false,
                        respuesta = "Por favor ingresa una pregunta o consulta."
                    });
                }

                // 3. Extracción de contexto de entidad seguro (Aislamiento estricto multi-tenant)
                FGA.Models.Usuario currentUser;
                bool esAdmin = IsInstitutionalAdmin(out currentUser);
                string entidadId = null;
                string entidadNombre = null;

                // Obtener catálogo de entidades activas desde caché compartida (fallback WCF)
                FGA.Models.Entidad[] listaEnt = null;
                try
                {
                    var cachedCombo = HttpContext?.Cache?["CatEntidadesCombo"] as System.Collections.Generic.List<FGA.Models.Entidad>;
                    if (cachedCombo != null && cachedCombo.Count > 0)
                    {
                        listaEnt = cachedCombo.ToArray();
                    }
                    else
                    {
                        listaEnt = Utility.WcfHelper.Execute<EntidadServiceClient, FGA.Models.Entidad[]>(
                            c => c.GetAll()
                        );
                    }
                }
                catch (Exception exEnt)
                {
                    System.Diagnostics.Trace.TraceWarning("ChatbotController: Error al consultar catálogo de entidades WCF: " + exEnt.Message);
                }

                if (!esAdmin)
                {
                    // AISLAMIENTO MULTI-TENANT ESTRICTO:
                    // Un usuario de cooperativa afiliada NUNCA puede consultar otra entidad por texto ni por parámetro
                    string idPropia = currentUser?.Entidad_Usuario_Id;
                    if (!FGAConstants.Entidades.EsEntidadEspecifica(idPropia))
                    {
                        idPropia = Env.GetUserInfo("identidad");
                    }
                    if (!FGAConstants.Entidades.EsEntidadEspecifica(idPropia) && Session?[FGAConstants.Sesion.IdEntidad] != null)
                    {
                        idPropia = Session[FGAConstants.Sesion.IdEntidad].ToString().Trim();
                    }

                    if (!FGAConstants.Entidades.EsEntidadEspecifica(idPropia))
                    {
                        return Json(new
                        {
                            success = false,
                            respuesta = "No se pudo validar la entidad cooperativa asociada a tu sesión."
                        });
                    }

                    entidadId = idPropia.Trim();
                    Session[FGAConstants.Sesion.IdEntidad] = entidadId;
                }
                else
                {
                    // Administrador institucional FFC: puede consultar cualquier cooperativa por nombre o selector
                    if (listaEnt != null && listaEnt.Length > 0 && !string.IsNullOrWhiteSpace(mensaje))
                    {
                        string msgNorm = mensaje.ToLower();
                        foreach (var e in listaEnt.Where(x => x.Activo == true && FGAConstants.Entidades.EsEntidadEspecifica(x.Id)))
                        {
                            string nom = (e.Nombre ?? "").Trim().ToLower();
                            if (nom.Length >= 4 && msgNorm.Contains(nom))
                            {
                                entidadId = e.Id;
                                entidadNombre = e.Nombre.Trim();
                                break;
                            }

                            // Buscar también palabras distintivas del nombre (ej. "alianza" para Coopealianza, "credecoop", etc.)
                            string palLimpia = nom.Replace("cooperativa", "").Replace("coope", "").Trim();
                            if (palLimpia.Length >= 4 && msgNorm.Contains(palLimpia))
                            {
                                entidadId = e.Id;
                                entidadNombre = e.Nombre.Trim();
                                break;
                            }
                        }
                    }

                    // Si no se mencionó por nombre, priorizar el selector activo del frontend
                    if (string.IsNullOrWhiteSpace(entidadId) && FGAConstants.Entidades.EsEntidadEspecifica(entidadContexto))
                    {
                        entidadId = entidadContexto.Trim();
                    }

                    // Si no, verificar Session["IdEntidad"]
                    if (string.IsNullOrWhiteSpace(entidadId) && Session?[FGAConstants.Sesion.IdEntidad] != null)
                    {
                        string sId = Session[FGAConstants.Sesion.IdEntidad].ToString().Trim();
                        if (FGAConstants.Entidades.EsEntidadEspecifica(sId))
                        {
                            entidadId = sId;
                        }
                    }

                    // Fallback: si aún es nulo o filtro global (admin FFC sin entidad seleccionada), tomar la primera entidad activa válida con datos
                    if (FGAConstants.Entidades.EsFiltroTodas(entidadId))
                    {
                        var primera = listaEnt?.FirstOrDefault(e => FGAConstants.Entidades.EsEntidadEspecifica(e.Id) && e.Activo == true);
                        entidadId = primera != null ? primera.Id : FGAConstants.Alertas.EntidadDefecto;
                    }
                }

                // Nombre oficial de la entidad
                if (string.IsNullOrWhiteSpace(entidadNombre))
                {
                    var entObj = listaEnt?.FirstOrDefault(e => e.Id != null && e.Id.Trim() == entidadId);
                    if (entObj != null && !string.IsNullOrWhiteSpace(entObj.Nombre))
                    {
                        entidadNombre = entObj.Nombre.Trim();
                    }
                }
                if (string.IsNullOrWhiteSpace(entidadNombre))
                {
                    string sNom = Session?[FGAConstants.Sesion.NomEntidad]?.ToString();
                    if (!string.IsNullOrWhiteSpace(sNom) && !sNom.Equals("FGA", StringComparison.OrdinalIgnoreCase) && !sNom.Equals(FGAConstants.Entidades.NombreAdministradora, StringComparison.OrdinalIgnoreCase))
                    {
                        entidadNombre = sNom.Trim();
                    }
                }
                if (string.IsNullOrWhiteSpace(entidadNombre))
                {
                    entidadNombre = Env.GetUserInfo(FGAConstants.Sesion.Entidad) ?? "Entidad Cooperativa";
                }

                string usuario = Env.GetUserInfo(FGAConstants.Sesion.Nombre);

                // Periodo prioritario: enviado explícitamente desde la UI de la pantalla activa
                string periodo = !string.IsNullOrWhiteSpace(periodoContexto) ? periodoContexto.Trim() : null;

                if (string.IsNullOrEmpty(periodo))
                {
                    periodo = Session["Periodo2"]?.ToString() 
                           ?? Session["Periodo"]?.ToString() 
                           ?? Session["Periodo1"]?.ToString() 
                           ?? "";
                }

                // Consultar fecha de cierre oficial de la entidad vía DBService para anclar a datos contables existentes
                DateTime maxFechaDatos = DateTime.MinValue;
                try
                {
                    var fc = Utility.WcfHelper.Execute<FGA_En_Linea.SPService.SPClient, DateTime>(
                        c => c.FGA_Consultar_FechaCierre(entidadId)
                    );
                    if (fc > new DateTime(2000, 1, 1))
                    {
                        // FGA_Consultar_FechaCierre retorna DATEADD(MONTH, 1, MAX(PERIODO)), por lo que el último mes cerrado con datos es fc.AddMonths(-1)
                        DateTime mesCorte = fc.AddMonths(-1);
                        maxFechaDatos = new DateTime(mesCorte.Year, mesCorte.Month, 1);
                    }
                }
                catch (Exception exFc)
                {
                    System.Diagnostics.Trace.TraceWarning("ChatbotController: Error al consultar fecha de cierre: " + exFc.Message);
                }

                if (maxFechaDatos == DateTime.MinValue)
                {
                    maxFechaDatos = new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1).AddMonths(-1);
                }

                // Parsear periodo de forma segura reconociendo formatos MM/yyyy
                DateTime dtPeriodoParsed = ChatbotDataService.ParsearFechaPeriodoSegura(periodo);

                // Si no hay periodo o la fecha solicitada supera la fecha de cierre oficial de la entidad, anclar al último corte con datos
                if (dtPeriodoParsed == DateTime.MinValue || dtPeriodoParsed > maxFechaDatos)
                {
                    periodo = maxFechaDatos.ToString("dd/MM/yyyy");
                }

                // 4. Construcción del Prompt de Sistema con contexto dinámico de fecha e indicadores
                string promptSistema = ChatbotContextBuilder.ConstruirPromptSistema(entidadId, entidadNombre, usuario, mensaje, periodo, pantallaContexto);

                // 5. Invocación del proveedor de IA
                string respuesta = await _aiProvider.GenerarRespuestaAsync(promptSistema, historial, mensaje.Trim());

                if (string.IsNullOrWhiteSpace(respuesta))
                {
                    respuesta = "No pude generar una respuesta en este momento. Por favor intenta de nuevo en unos instantes.";
                }

                return Json(new
                {
                    success = true,
                    respuesta = respuesta,
                    entidad = entidadNombre
                });
            }
            catch (Exception ex)
            {
                System.Diagnostics.Trace.TraceError("ChatbotController.Preguntar: " + ex);
                return Json(new
                {
                    success = false,
                    respuesta = "Ocurrió un inconveniente al procesar tu solicitud. Por favor intenta nuevamente en unos instantes."
                });
            }
        }

        [HttpGet]
        public JsonResult Estado()
        {
            if (!IsAuthenticatedSession())
            {
                Response.StatusCode = 401;
                Response.TrySkipIisCustomErrors = true;
                return Json(new
                {
                    habilitado = false,
                    entidad = ""
                }, JsonRequestBehavior.AllowGet);
            }

            bool habilitado = Env.IsChatbotEnabled();
            string entidad = Env.GetUserInfo("entidad");

            return Json(new
            {
                habilitado = habilitado,
                entidad = entidad
            }, JsonRequestBehavior.AllowGet);
        }
    }
}

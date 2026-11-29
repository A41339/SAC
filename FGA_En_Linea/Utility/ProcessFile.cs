using System;

namespace FGA.Utility
{
    public class ProcessFile
    {
        public static void ProcesarCierre(string id, DateTime periodo)
        {
            try
            {
                FGA_En_Linea.SPService.SPClient sp = new FGA_En_Linea.SPService.SPClient();
                sp.FGA_Cierre_Mensual(id, periodo);

                // Automatización en el cierre: calcular Alertas Tempranas de Crédito dinámicamente
                try
                {
                    DateTime fechaNormalizada = new DateTime(periodo.Year, periodo.Month, 1);
                    sp.FGA_Generar_Alertas_Tempranas_Credito(id, fechaNormalizada, "Total", "Todos", "Todos");
                    for (int s = 0; s <= 7; s++)
                    {
                        sp.FGA_Generar_Alertas_Tempranas_Credito(id, fechaNormalizada, "Total", "Todos", s.ToString());
                    }
                }
                catch (Exception)
                {
                }
            }
            catch (Exception)
            {
            }
        }   
    }
}

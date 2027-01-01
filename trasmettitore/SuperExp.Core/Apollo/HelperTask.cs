using System.Xml.Linq;

namespace SuperExp.Core.Apollo;

/// <summary>Attività pianificata dell'aiutante: la esegue il sistema, chi è seduto al PC può avviarla ma non cambiarla.</summary>
public static class HelperTask
{
    // Amministratori e sistema: tutto. Utente interattivo: leggere e avviare.
    private const string Access = "D:P(A;;FA;;;BA)(A;;FA;;;SY)(A;;GRGX;;;IU)";

    public static string Definition(string script, string file, string service)
    {
        // Le virgolette non possono stare nel nome di un file di Windows: se ci sono, qualcosa non torna.
        if (new[] { script, file, service }.Any(t => t.Contains('"'))) throw new ArgumentException("Percorso non valido.");
        XNamespace ns = "http://schemas.microsoft.com/windows/2004/02/mit/task";
        return "<?xml version=\"1.0\" encoding=\"UTF-16\"?>\r\n" + new XElement(ns + "Task", new XAttribute("version", "1.2"),
            new XElement(ns + "RegistrationInfo",
                new XElement(ns + "Description", "Cambia le impostazioni di Apollo scelte in SuperExp."),
                new XElement(ns + "SecurityDescriptor", Access)),
            new XElement(ns + "Principals", new XElement(ns + "Principal", new XAttribute("id", "Sistema"),
                new XElement(ns + "UserId", "S-1-5-18"), new XElement(ns + "RunLevel", "HighestAvailable"))),
            new XElement(ns + "Settings",
                new XElement(ns + "MultipleInstancesPolicy", "IgnoreNew"),
                new XElement(ns + "DisallowStartIfOnBatteries", false),
                new XElement(ns + "StopIfGoingOnBatteries", false),
                new XElement(ns + "ExecutionTimeLimit", "PT2M")),
            new XElement(ns + "Actions", new XAttribute("Context", "Sistema"), new XElement(ns + "Exec",
                new XElement(ns + "Command", @"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"),
                new XElement(ns + "Arguments", $"-NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"{script}\" -Impostazioni \"{file}\" -Servizio \"{service}\""))));
    }
}

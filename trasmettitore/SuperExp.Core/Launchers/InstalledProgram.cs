namespace SuperExp.Core.Launchers;

/// <summary>Programma installato, come lo descrive Windows nell'elenco per disinstallare.</summary>
public sealed record InstalledProgram(string Key, string? Name, string? Publisher, string? Folder, string? Uninstall);

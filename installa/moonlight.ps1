# Installa Moonlight su Windows dalla sua pagina ufficiale, se manca. Lo usano l'installer del ricevitore e SuperExp.
# Esce con 0 se Moonlight c'e, 5 se Windows non ha avuto il permesso, 1 negli altri casi.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

# Versione provata con SuperExp, con la sua impronta: vanno cambiate insieme.
$versione = '6.2.0'
$impronta = 'EE2A1B56EC83010F4F8A275BB71892A7DC7A3BC874DFAEBE706B74D5D10831BD'
$programma = "$env:ProgramFiles\Moonlight Game Streaming\Moonlight.exe"
$cartella = Join-Path ([IO.Path]::GetTempPath()) ('superexp-' + [guid]::NewGuid())
$blocco = $null

if (Test-Path $programma) { exit 0 }
try {
    New-Item -ItemType Directory -Path $cartella | Out-Null
    $installer = Join-Path $cartella 'MoonlightSetup.exe'
    Invoke-WebRequest "https://github.com/moonlight-stream/moonlight-qt/releases/download/v$versione/MoonlightSetup-$versione.exe" -OutFile $installer -UseBasicParsing
    # Finche resta aperto cosi, nessuno puo cambiarlo tra il controllo e l'avvio.
    $blocco = [IO.File]::Open($installer, 'Open', 'Read', 'Read')
    if ((Get-FileHash -InputStream $blocco -Algorithm SHA256).Hash -ne $impronta) { throw "Moonlight scaricato non corrisponde all'originale." }
    try {
        Start-Process $installer -ArgumentList '/quiet', '/norestart' -Verb RunAs -Wait
    } catch [InvalidOperationException] {
        exit 5
    }
    if (Test-Path $programma) { exit 0 }
    throw 'Moonlight non si e installato.'
} catch {
    Write-Host "Errore: $($_.Exception.Message)"
    exit 1
} finally {
    if ($blocco) { $blocco.Dispose() }
    Remove-Item $cartella -Recurse -Force -ErrorAction SilentlyContinue
}

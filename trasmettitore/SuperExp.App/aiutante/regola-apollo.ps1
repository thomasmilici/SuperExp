# Aiutante di SuperExp: cambia poche impostazioni di Apollo e lo riavvia.
# Gira con i permessi del sistema perche' il file di Apollo non e' dell'utente. Per questo sta in una cartella
# scrivibile solo dagli amministratori, non riceve comandi e accetta soltanto i valori elencati qui sotto.
# Le scelte arrivano dal registro di Windows; file e servizio li fissa l'attivita' pianificata.
param(
    [Parameter(Mandatory)][string]$Impostazioni,
    [Parameter(Mandatory)][string]$Servizio,
    [string]$Richiesta = 'HKLM:\SOFTWARE\SuperExp\Apollo'
)
$ErrorActionPreference = 'Stop'

$ammessi = @{
    fec_percentage = '^([1-9][0-9]?|1[0-9]{2}|2[0-4][0-9]|25[0-5])$'
    max_bitrate    = '^[0-9]{1,6}$'
    nvenc_preset   = '^[1-7]$'
    qsv_preset     = '^(veryfast|faster|fast|medium|slow|slower|veryslow)$'
    amd_quality    = '^(speed|balanced|quality)$'
}

$prima = if (Test-Path -LiteralPath $Impostazioni) { [IO.File]::ReadAllText($Impostazioni) } else { '' }
$righe = @($prima -split '\r?\n')
$chiave = Get-Item -LiteralPath $Richiesta
foreach ($nome in $chiave.GetValueNames()) {
    if (-not $ammessi.ContainsKey($nome)) { continue }
    $valore = [string]$chiave.GetValue($nome)
    # Un valore vuoto toglie la riga: Apollo torna a quello predefinito.
    if ($valore -ne '' -and $valore -cnotmatch $ammessi[$nome]) { continue }
    $righe = @($righe | Where-Object { $_ -notmatch "^\s*$nome\s*=" })
    if ($valore -ne '') { $righe = @("$nome = $valore") + $righe }
}
$dopo = $righe -join "`n"

$copia = "$Impostazioni.prima-di-superexp"
if (-not (Test-Path -LiteralPath $copia)) { [IO.File]::WriteAllText($copia, $prima) }

# Prima si ferma Apollo e poi si scrive: chi aspetta capisce cosi' che il file nuovo e' gia' quello in uso.
Stop-Service -Name $Servizio -Force
[IO.File]::WriteAllText($Impostazioni, $dopo)
try {
    Start-Service -Name $Servizio
}
catch {
    [IO.File]::WriteAllText($Impostazioni, $prima)
    Start-Service -Name $Servizio
    exit 1
}

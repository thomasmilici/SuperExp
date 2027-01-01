# Installa il ricevitore SuperExp su Windows 10 e 11 (64 bit).
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    # L'app che si aggiorna chiede una versione precisa.
    $base = if ($env:SUPEREXP_BASE) { $env:SUPEREXP_BASE } else { 'https://github.com/thomasmilici/SuperExp/releases/latest/download' }
    $file = 'superexp-ricevitore-windows-x64.exe'
    $cartella = Join-Path ([IO.Path]::GetTempPath()) ('superexp-' + [guid]::NewGuid())

    try {
        if (-not [Environment]::Is64BitOperatingSystem) { throw 'Serve Windows a 64 bit.' }
        New-Item -ItemType Directory -Path $cartella | Out-Null
        $installer = Join-Path $cartella $file
        $impronte = Join-Path $cartella 'SHA256SUMS'

        Write-Host 'Scarico SuperExp...'
        try {
            Invoke-WebRequest "$base/$file" -OutFile $installer -UseBasicParsing
            Invoke-WebRequest "$base/SHA256SUMS" -OutFile $impronte -UseBasicParsing
        } catch {
            throw 'Download non riuscito. Controlla la connessione, oppure la prima versione non è ancora uscita.'
        }

        $riga = Get-Content $impronte | Where-Object { $_ -match "^([0-9a-f]{64}) [ *]$([regex]::Escape($file))$" } | Select-Object -First 1
        if (-not $riga) { throw "Manca l'impronta del pacchetto. Non installo nulla." }
        if ((Get-FileHash $installer -Algorithm SHA256).Hash -ne $riga.Substring(0, 64)) {
            throw "Il pacchetto scaricato non corrisponde all'originale. Non installo nulla."
        }

        Write-Host 'Installo SuperExp...'
        $esito = Start-Process $installer -ArgumentList '/SILENT', '/NORESTART' -Wait -PassThru
        if ($esito.ExitCode -ne 0) { throw "Installazione interrotta (codice $($esito.ExitCode))." }

        if (Test-Path "$env:ProgramFiles\Moonlight Game Streaming\Moonlight.exe") {
            Write-Host 'Moonlight è già installato.'
        } elseif (Get-Command winget -ErrorAction SilentlyContinue) {
            Write-Host 'Installo Moonlight...'
            winget install --exact --id MoonlightGameStreamingProject.Moonlight --source winget
            if ($LASTEXITCODE -ne 0) { Write-Warning 'Moonlight non è stato installato. Scaricalo da https://moonlight-stream.org' }
        } else {
            Write-Warning 'Installa anche Moonlight da https://moonlight-stream.org'
        }
        Write-Host 'Fatto. Apri SuperExp e controlla che il codice sia uguale a quello sul PC da gioco.'
    } catch {
        Write-Host "Errore: $($_.Exception.Message)" -ForegroundColor Red
    } finally {
        Remove-Item $cartella -Recurse -Force -ErrorAction SilentlyContinue
    }
}

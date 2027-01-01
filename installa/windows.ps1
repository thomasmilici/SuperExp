# Installa il ricevitore SuperExp su Windows 10 e 11 (64 bit).
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $repo = 'thomasmilici/SuperExp'
    $file = 'superexp-ricevitore-windows-x64.exe'
    $cartella = Join-Path ([IO.Path]::GetTempPath()) ('superexp-' + [guid]::NewGuid())

    try {
        if (-not [Environment]::Is64BitOperatingSystem) { throw 'Serve Windows a 64 bit.' }
        New-Item -ItemType Directory -Path $cartella | Out-Null
        $installer = Join-Path $cartella $file
        $impronte = Join-Path $cartella 'SHA256SUMS'

        Write-Host 'Scarico SuperExp...'
        try {
            # L'app che si aggiorna chiede una versione precisa.
            $base = $env:SUPEREXP_BASE
            if (-not $base) {
                # L'ultima versione definitiva. Finché ci sono solo prove "latest" non esiste, e si prende la prova più recente.
                $base = "https://github.com/$repo/releases/latest/download"
                try { Invoke-WebRequest "$base/SHA256SUMS" -OutFile $impronte -UseBasicParsing }
                catch {
                    $prova = @(Invoke-RestMethod "https://api.github.com/repos/$repo/releases?per_page=1" -UseBasicParsing)[0].tag_name
                    $base = "https://github.com/$repo/releases/download/$prova"
                }
            }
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

        Write-Host 'Installo SuperExp e, se manca, Moonlight. Windows può chiedere il permesso...'
        $esito = Start-Process $installer -ArgumentList '/SILENT', '/NORESTART' -Wait -PassThru
        if ($esito.ExitCode -ne 0) { throw "Installazione interrotta (codice $($esito.ExitCode))." }

        # Moonlight lo installa il pacchetto stesso, la prima volta. Se non riesce, lo propone SuperExp quando si apre.
        Write-Host 'Fatto. Apri SuperExp e controlla che il codice sia uguale a quello sul PC da gioco.'
    } catch {
        Write-Host "Errore: $($_.Exception.Message)" -ForegroundColor Red
    } finally {
        Remove-Item $cartella -Recurse -Force -ErrorAction SilentlyContinue
    }
}

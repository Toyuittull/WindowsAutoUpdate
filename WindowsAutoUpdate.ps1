param(
    [string]$LogPath = "C:\Logs\WindowsUpdates",
    [switch]$IncludeDrivers = $true,
    [switch]$IncludeFeatureUpdates = $true
)

function Write-Log {
    param([string]$Message, [string]$Type = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logEntry = "[$timestamp] [$Type] $Message"
    Write-Output $logEntry
    
    if (!(Test-Path $LogPath)) {
        New-Item -ItemType Directory -Path $LogPath -Force | Out-Null
    }
    
    $logFile = Join-Path $LogPath "WindowsUpdates-$(Get-Date -Format 'yyyy-MM-dd').log"
    Add-Content -Path $logFile -Value $logEntry
}

function Install-WindowsUpdates {
    Write-Log "Controleren op Windows updates..."
    
    try {
        $UpdateSession = New-Object -ComObject Microsoft.Update.Session
        $UpdateSearcher = $UpdateSession.CreateUpdateSearcher()
        
        $searchCriteria = "IsInstalled=0"
        
        if ($IncludeDrivers -and $IncludeFeatureUpdates) {
            # Alle update types inclusief drivers en feature updates
            Write-Log "Zoeken naar alle update types (software, drivers, feature updates)..."
        } elseif ($IncludeDrivers) {
            # Software updates + drivers
            $searchCriteria += " and Type='Software' or Type='Driver'"
            Write-Log "Zoeken naar software updates en drivers..."
        } elseif ($IncludeFeatureUpdates) {
            # Alleen software updates (feature updates vallen onder software)
            $searchCriteria += " and Type='Software'"
            Write-Log "Zoeken naar software updates (inclusief feature updates)..."
        } else {
            # Alleen software updates (zonder drivers)
            $searchCriteria += " and Type='Software'"
            Write-Log "Zoeken naar software updates..."
        }
        
        Write-Log "Zoekcriteria: $searchCriteria"
        $SearchResult = $UpdateSearcher.Search($searchCriteria)
        
        if ($SearchResult.Updates.Count -eq 0) {
            Write-Log "Geen updates beschikbaar"
            return $false
        }
        
        Write-Log "Gevonden $($SearchResult.Updates.Count) updates"
        
        foreach ($Update in $SearchResult.Updates) {
            Write-Log "Update gevonden: $($Update.Title) (Type: $($Update.Type))"
        }
        
        $UpdatesToInstall = New-Object -ComObject Microsoft.Update.UpdateColl
        foreach ($Update in $SearchResult.Updates) {
            $UpdatesToInstall.Add($Update) | Out-Null
        }
        
        Write-Log "Downloads updates..."
        $Downloader = $UpdateSession.CreateUpdateDownloader()
        $Downloader.Updates = $UpdatesToInstall
        $DownloadResult = $Downloader.Download()
        
        if ($DownloadResult.ResultCode -ne 2) {
            Write-Log "Download mislukt" -Type "ERROR"
            return $false
        }
        
        Write-Log "Installeer updates..."
        $Installer = $UpdateSession.CreateUpdateInstaller()
        $Installer.Updates = $UpdatesToInstall
        $InstallResult = $Installer.Install()
        
        if ($InstallResult.ResultCode -eq 2) {
            Write-Log "Updates succesvol geïnstalleerd"
            return $true
        } else {
            Write-Log "Installatie mislukt met code: $($InstallResult.ResultCode)" -Type "ERROR"
            return $false
        }
        
    } catch {
        Write-Log "Fout bij update proces: $($_.Exception.Message)" -Type "ERROR"
        return $false
    }
}

function Test-RebootRequired {
    return (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending") -or
           (Test-Path "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\PendingFileRenameOperations") -or
           (Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager" -Name "PendingFileRenameOperations" -ErrorAction SilentlyContinue)
}

Write-Log "Windows Auto Update Script gestart"
Write-Log "IncludeDrivers: $IncludeDrivers, IncludeFeatureUpdates: $IncludeFeatureUpdates"

$UpdatesInstalled = Install-WindowsUpdates

if ($UpdatesInstalled) {
    if (Test-RebootRequired) {
        Write-Log "Herstart vereist na updates. Server wordt herstart over 1 minuut."
        
        shutdown /r /t 60 /c "Automatische herstart na Windows updates" /d P:4:1
        
        Start-Sleep -Seconds 10
    } else {
        Write-Log "Updates geïnstalleerd, geen herstart vereist"
    }
} else {
    Write-Log "Geen updates geïnstalleerd of update proces mislukt"
}

Write-Log "Windows Auto Update Script voltooid"

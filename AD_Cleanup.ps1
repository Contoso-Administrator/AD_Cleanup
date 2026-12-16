<#
.SYNOPSIS
 Silently deletes computers that have been in the designated OU ($SearchBase) for more than 60 days.

.DESCRIPTION
 Uses AD replication metadata on the 'name' attribute. A move or rename updates its
 LastOriginatingChangeTime. If its version is 1, the object hasn't been moved or
 renamed since it was created, so whenCreated is used instead.

 Runs with no console output and no prompts. All activity is written to the log file.
 The report file contains a single plain-text line with the number of computers
 deleted and whether any errors were encountered.

 Exit codes:
 0 = Success (all deletions succeeded, or nothing to delete)
 1 = ActiveDirectory module not available
 2 = Failed to contact a domain controller or query the OU
 3 = One or more deletions failed
#>

# ============================== CONFIGURATION ==============================
$SearchBase = "OU=Undiscovered Machines,OU=Computers,OU=Workstations,OU=Corp,DC=contoso,DC=com"
$Days        = 60
$SearchScope = 'Subtree'   # 'OneLevel' = top-level OU only, 'Subtree' = include sub-OUs
$LogDir      = "C:\Users\Public\Desktop\AD_Cleanup" #Verbose logs
$ReportDir   = "C:\AD_Cleanup" #Email summary reports
# ===========================================================================
$Timestamp  = Get-Date -Format 'yyyy_MMdd'
$LogPath    = Join-Path $LogDir "AD_Cleanup$Timestamp.log"
$ReportPath = Join-Path $ReportDir "AD_Cleanup.log"
# ===========================================================================

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'

# Counters used by the summary report
$deleted    = 0
$failed     = 0
$errorCount = 0

#Logging
function Write-Log {
    param([string]$Message, [ValidateSet('INFO','WARN','ERROR')][string]$Level = 'INFO')
    "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$Level] $Message" | Add-Content -Path $LogPath
}

#Summary report - single plain-text line, no headers/rows/columns
function Write-Report {
    try {
        if (-not (Test-Path $ReportDir)) {
            New-Item -Path $ReportDir -ItemType Directory -Force | Out-Null
        }
        $errorsText = if ($script:errorCount -gt 0) { 'Yes' } else { 'No' }
        "Computers Deleted: $($script:deleted) | Errors Encountered: $errorsText" |
            Set-Content -Path $ReportPath -Force
        Write-Log "Report saved: $ReportPath"
    } catch {
        Write-Log "Failed to write report: $($_.Exception.Message)" 'ERROR'
    }
}

Write-Log "Script started. SearchBase: $SearchBase | Scope: $SearchScope | Threshold: $Days days"

try {
    Import-Module ActiveDirectory -ErrorAction Stop *> $null
} catch {
    Write-Log "ActiveDirectory module not available: $($_.Exception.Message)" 'ERROR'
    $errorCount++
    Write-Report
    exit 1
}

try {
    $Server = (Get-ADDomainController -Discover -ErrorAction Stop).HostName | Select-Object -First 1
    Write-Log "Using domain controller: $Server"

    $computers = @(Get-ADComputer -Filter * -SearchBase $SearchBase -SearchScope $SearchScope `
        -Server $Server -Properties whenCreated, Enabled, LastLogonDate -ErrorAction Stop)
} catch {
    Write-Log "Failed to contact DC or query OU: $($_.Exception.Message)" 'ERROR'
    $errorCount++
    Write-Report
    exit 2
}

if (-not $computers) {
    Write-Log "No computers found in $SearchBase. Script complete."
    Write-Report
    exit 0
}

#Cleanup Threshold
$now   = Get-Date
$stale = New-Object System.Collections.Generic.List[object]

foreach ($c in $computers) {
    try {
        $meta = Get-ADReplicationAttributeMetadata -Object $c.DistinguishedName -Server $Server `
            -Properties name -ErrorAction Stop | Where-Object AttributeName -eq 'name'

        if ($meta.Version -le 1) {
            $since = $c.whenCreated
            $basis = 'Created in this OU (never moved/renamed)'
        } else {
            $since = $meta.LastOriginatingChangeTime
            $basis = 'Last moved or renamed'
        }

        $daysInOU = [math]::Round((New-TimeSpan -Start $since -End $now).TotalDays, 1)

        if ($daysInOU -gt $Days) {
            $stale.Add([pscustomobject]@{
                Name              = $c.Name
                DaysInOU          = $daysInOU
                DistinguishedName = $c.DistinguishedName
            })
            Write-Log "$($c.Name): $daysInOU days - OVER threshold ($basis)"
        } else {
            Write-Log "$($c.Name): $daysInOU days - under threshold"
        }
    } catch {
        Write-Log "$($c.Name): $($_.Exception.Message)" 'ERROR'
        $errorCount++
    }
}

$stale = @($stale | Sort-Object DaysInOU -Descending)

if (-not $stale) {
    Write-Log "No computers over threshold. Script complete."
    Write-Report
    exit 0
}

Write-Log "$($stale.Count) computer(s) over threshold. Starting deletion."

#Computer deletion
foreach ($s in $stale) {
    try {
        Remove-ADObject -Identity $s.DistinguishedName -Server $Server -Recursive -Confirm:$false -ErrorAction Stop
        $deleted++
        Write-Log "$($s.Name): DELETED ($($s.DaysInOU) days in OU)"
    } catch {
        $failed++
        $errorCount++
        Write-Log "$($s.Name): DELETE FAILED - $($_.Exception.Message)" 'ERROR'
    }
}

Write-Report
Write-Log "Script complete. Deleted: $deleted, Failed: $failed, Errors: $errorCount"

if ($failed) { exit 3 } else { exit 0 }
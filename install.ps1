<#
.SYNOPSIS
  Installs XBPM for Salesforce into an org with the Salesforce CLI (sf).

.DESCRIPTION
  Asks for what it needs, signs in to the org if the alias is new, deploys a copy of the project with your
  XBPM address (the files in this folder stay as they are), runs the XBPM Apex tests, gives the permission set
  XBPM User to you (and to the users you name) and prints the callback address to enter in XBPM.

.EXAMPLE
  .\install.ps1
.EXAMPLE
  .\install.ps1 -XbpmUrl https://xbpm.firma.pl -TargetOrg prod -Users anna@firma.pl,jan@firma.pl
.EXAMPLE
  .\install.ps1 -XbpmUrl https://xbpm.firma.pl -TargetOrg prod -CheckOnly
#>
[CmdletBinding()]
param(
  # Public HTTPS address of XBPM, for example https://xbpm.firma.pl
  [string]$XbpmUrl,
  # sf alias (or username) of the org; a new alias opens the Salesforce sign in page
  [string]$TargetOrg,
  # Sign in to a sandbox (test.salesforce.com) when the alias is new
  [switch]$Sandbox,
  # Other users (Salesforce usernames) who get the permission set XBPM User
  [string[]]$Users = @(),
  # Only check the deploy and tests, change nothing in the org
  [switch]$CheckOnly,
  # Do not open Salesforce in the browser at the end
  [switch]$NoBrowser
)

$ErrorActionPreference = "Continue"
$root = $PSScriptRoot
$placeholder = "https://xbpm.example.com"
$tests = @("XbpmClientTest", "XbpmLauncherControllerTest")

function Write-Step([string]$text) { Write-Host ""; Write-Host "==> $text" -ForegroundColor Cyan }
function Write-Warn([string]$text) { Write-Host "    ! $text" -ForegroundColor Yellow }
function Stop-Install([string]$text) { Write-Host ""; Write-Host "XBPM install stopped: $text" -ForegroundColor Red; exit 1 }

function Invoke-SfJson([string[]]$arguments) {
  $out = & sf @arguments --json 2>$null
  try { return ($out -join "`n") | ConvertFrom-Json } catch { return $null }
}

Write-Host "XBPM for Salesforce - installer" -ForegroundColor Green

# 1. sf CLI
if (-not (Get-Command sf -ErrorAction SilentlyContinue)) {
  Stop-Install "the Salesforce CLI (sf) is not on PATH. Install it from https://developer.salesforce.com/tools/salesforcecli"
}

# 2. XBPM address
while ($true) {
  if (-not $XbpmUrl) {
    $XbpmUrl = Read-Host "Public XBPM address (https://...)"
  }
  $XbpmUrl = $XbpmUrl.Trim().TrimEnd("/")
  # the address goes into metadata XML, so only plain URL characters pass
  if ($XbpmUrl -match '^https://[A-Za-z0-9.-]+(:\d{1,5})?(/[A-Za-z0-9._~/-]*)?$' -and $XbpmUrl -ne $placeholder) {
    break
  }
  Write-Warn "Enter the public HTTPS address of XBPM, for example https://xbpm.firma.pl"
  $XbpmUrl = ""
}

# 3. org
if (-not $TargetOrg) {
  $TargetOrg = Read-Host "Org alias for sf (a new name signs you in to Salesforce)"
}
$TargetOrg = $TargetOrg.Trim()
if (-not $TargetOrg) {
  Stop-Install "an org alias is needed."
}
$org = Invoke-SfJson @("org", "display", "--target-org", $TargetOrg)
if (-not $org -or $org.status -ne 0) {
  Write-Step "Signing in to Salesforce as '$TargetOrg' (a browser window opens)"
  if (-not $PSBoundParameters.ContainsKey("Sandbox")) {
    $Sandbox = (Read-Host "Is it a sandbox? (y/N)") -match '^[yYtT]'
  }
  $login = @("org", "login", "web", "--alias", $TargetOrg)
  if ($Sandbox) {
    $login += @("--instance-url", "https://test.salesforce.com")
  }
  & sf @login
  if ($LASTEXITCODE -ne 0) {
    Stop-Install "the sign in to Salesforce did not finish."
  }
  $org = Invoke-SfJson @("org", "display", "--target-org", $TargetOrg)
}
$instanceUrl = if ($org -and $org.result) { "$($org.result.instanceUrl)".TrimEnd("/") } else { "" }
$username = if ($org -and $org.result) { "$($org.result.username)" } else { $TargetOrg }
Write-Host "    Org: $instanceUrl ($username)"

# 4. a copy of the project with the XBPM address
Write-Step "Preparing the package for $XbpmUrl"
$work = Join-Path ([System.IO.Path]::GetTempPath()) ("xbpm-salesforce-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $work | Out-Null
foreach ($item in @("force-app", "translations-pl", "sfdx-project.json", ".forceignore")) {
  Copy-Item -Path (Join-Path $root $item) -Destination $work -Recurse
}
Get-ChildItem -Path (Join-Path $work "force-app") -Recurse -Filter "*.xml" | ForEach-Object {
  $text = [System.IO.File]::ReadAllText($_.FullName)
  if ($text.Contains($placeholder)) {
    [System.IO.File]::WriteAllText($_.FullName, $text.Replace($placeholder, $XbpmUrl))
    Write-Host "    $($_.Name)"
  }
}

Push-Location $work
try {
  # 5. deploy
  $verb = if ($CheckOnly) { "validate" } else { "start" }
  Write-Step "Deploying to $TargetOrg (with the XBPM Apex tests, this takes a few minutes)"
  $deploy = @("project", "deploy", $verb, "--source-dir", "force-app", "--target-org", $TargetOrg,
    "--test-level", "RunSpecifiedTests", "--wait", "30")
  foreach ($t in $tests) { $deploy += @("--tests", $t) }
  & sf @deploy
  if ($LASTEXITCODE -ne 0) {
    Stop-Install "the deploy failed, see the errors above. Nothing was changed in the org."
  }
  if ($CheckOnly) {
    Write-Host ""
    Write-Host "Check passed. Run again without -CheckOnly to install." -ForegroundColor Green
    exit 0
  }

  # 6. Polish labels: they need Polish turned on in Translation Workbench, so a failure here is only a warning
  Write-Step "Polish labels"
  & sf project deploy start --source-dir translations-pl --target-org $TargetOrg --wait 10 | Out-Null
  if ($LASTEXITCODE -ne 0) {
    Write-Warn "skipped: turn on Polish in Setup > Translation Workbench > Translation Language Settings and run the installer again."
  } else {
    Write-Host "    done"
  }
} finally {
  Pop-Location
  Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue
}

# 7. permission set
Write-Step "Permission set XBPM User"
$assignees = @($username) + @($Users | ForEach-Object { $_ -split "[,;\s]+" } | Where-Object { $_ })
foreach ($user in $assignees) {
  $result = Invoke-SfJson @("org", "assign", "permset", "--name", "XBPM_User", "--target-org", $TargetOrg, "--on-behalf-of", $user)
  if ($result -and $result.status -eq 0 -and -not $result.result.failures) {
    Write-Host "    $user"
  } elseif ($result -and "$($result.result.failures.message)" -match "Duplicate") {
    Write-Host "    $user (already had it)"
  } else {
    $why = if ($result -and $result.result.failures) { "$($result.result.failures.message)" } elseif ($result) { "$($result.message)" } else { "" }
    Write-Warn "$user : not assigned $why"
  }
}

# 8. what is left in XBPM and for each user
$callback = "$instanceUrl/services/authcallback/XBPM"
Write-Host ""
Write-Host "XBPM is installed in Salesforce." -ForegroundColor Green
Write-Host ""
Write-Host "Now in XBPM (Settings > System > External apps):"
Write-Host "  1. Turn on the external API and the Salesforce channel."
Write-Host "  2. Enter the callback address of the xbpm-salesforce client:"
Write-Host "       $callback" -ForegroundColor White
Write-Host "  3. In each process for Salesforce tick 'Available in: Salesforce'."
Write-Host ""
Write-Host "Then every user signs in to XBPM once: Settings > External Credentials > XBPM > Allow access."
Write-Host "Other users need the permission set XBPM User (run again with -Users, or Setup > Permission Sets)."

if (-not $NoBrowser) {
  Write-Host ""
  $answer = Read-Host "Press Enter when XBPM has the callback address to open the sign in page (or type n to finish)"
  if ($answer -notmatch '^[nN]') {
    & sf org open --target-org $TargetOrg --path "/lightning/settings/personal/ExternalCredentials/home"
  }
}

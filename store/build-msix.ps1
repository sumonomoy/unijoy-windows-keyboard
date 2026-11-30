param(
    [string]$ConfigPath = (Join-Path $PSScriptRoot "partner-center.json"),
    [string]$IdentityName = "",
    [string]$Publisher = "",
    [string]$PublisherDisplayName = "",
    [string]$DisplayName = "Unijoy Keyboard (bn-BD)",
    [string]$Version = "1.0.0.0",
    [string[]]$Architectures = @("x64", "x86")
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot

# 1. Load config JSON if present and CLI params not explicitly passed
if (Test-Path $ConfigPath) {
    $cfg = Get-Content -Raw -Path $ConfigPath | ConvertFrom-Json
    if ([string]::IsNullOrWhiteSpace($IdentityName)) { $IdentityName = $cfg.identityName }
    if ([string]::IsNullOrWhiteSpace($Publisher)) { $Publisher = $cfg.publisher }
    if ([string]::IsNullOrWhiteSpace($PublisherDisplayName)) { $PublisherDisplayName = $cfg.publisherDisplayName }
    if (-not [string]::IsNullOrWhiteSpace($cfg.displayName)) { $DisplayName = $cfg.displayName }
    if (-not [string]::IsNullOrWhiteSpace($cfg.version) -and $Version -eq "1.0.0.0") { $Version = $cfg.version }
}

if ([string]::IsNullOrWhiteSpace($IdentityName) -or $IdentityName -like "REPLACE_WITH_*") {
    throw "Missing IdentityName. Pass -IdentityName '<Package/Identity/Name>' or create store\partner-center.json from store\partner-center.example.json."
}
if ([string]::IsNullOrWhiteSpace($Publisher) -or $Publisher -like "*REPLACE_WITH_*") {
    throw "Missing Publisher. Pass -Publisher 'CN=<YourPublisherGuid>' (from Partner Center -> Product management -> Product identity)."
}
if (-not $Publisher.StartsWith("CN=", [System.StringComparison]::OrdinalIgnoreCase)) {
    $Publisher = "CN=$Publisher"
}
if ([string]::IsNullOrWhiteSpace($PublisherDisplayName) -or $PublisherDisplayName -like "REPLACE_WITH_*") {
    throw "Missing PublisherDisplayName. Pass -PublisherDisplayName '<Your Publisher Display Name>'."
}

# 2. Ensure MSIX visual assets exist
$assetsDir = Join-Path $PSScriptRoot "msix\Assets"
if (-not (Test-Path (Join-Path $assetsDir "StoreLogo.png"))) {
    Write-Host "Generating MSIX & Store visual assets..."
    & powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot "generate-store-assets.ps1")
}

# 3. Locate makeappx.exe from Windows 10/11 SDK
$sdkRoot = "${env:ProgramFiles(x86)}\Windows Kits\10\bin"
$makeAppx = $null
if (Test-Path $sdkRoot) {
    $makeAppx = Get-ChildItem -Path $sdkRoot -Recurse -Filter "makeappx.exe" -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -match "\\x64\\makeappx\.exe$" } |
        Sort-Object FullName -Descending |
        Select-Object -First 1 -ExpandProperty FullName
}
if (-not $makeAppx) {
    $cmd = Get-Command "makeappx.exe" -ErrorAction SilentlyContinue
    if ($cmd) { $makeAppx = $cmd.Source }
}
if (-not $makeAppx) {
    throw "makeappx.exe not found. Install the Windows 10/11 SDK (App Certification Kit / Signing Tools) OR run the 'Build Microsoft Store MSIX Package' workflow on GitHub Actions."
}
Write-Host "Using MakeAppx: $makeAppx"

# 4. Ensure app.ico is generated via base build first
$cscPath = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $cscPath)) {
    throw "C# compiler not found at $cscPath"
}
$icoPath = Join-Path $repoRoot "src\app.ico"
if (-not (Test-Path $icoPath)) {
    & powershell -ExecutionPolicy Bypass -File (Join-Path $repoRoot "build.ps1")
}

$layoutFile = Join-Path $repoRoot "Unijoy.avrolayout"
$srcFiles = Get-ChildItem -Path (Join-Path $repoRoot "src\*.cs") | Select-Object -ExpandProperty FullName
$templateXml = Get-Content -Raw -Path (Join-Path $PSScriptRoot "msix\AppxManifest.template.xml")

$distDir = Join-Path $PSScriptRoot "dist"
$stageRoot = Join-Path $PSScriptRoot "obj\msix-stage"
if (Test-Path $stageRoot) { Remove-Item -Recurse -Force $stageRoot }
New-Item -ItemType Directory -Force -Path $distDir | Out-Null

function Escape-Xml([string]$s) {
    return [System.Security.SecurityElement]::Escape($s)
}

foreach ($arch in $Architectures) {
    Write-Host "`n--- Packaging architecture: $arch ---"
    $stageDir = Join-Path $stageRoot $arch
    $stageAssets = Join-Path $stageDir "Assets"
    New-Item -ItemType Directory -Force -Path $stageAssets | Out-Null

    $stageExe = Join-Path $stageDir "UnijoyKeyboard.exe"
    $compileArgs = @(
        "/nologo",
        "/optimize+",
        "/platform:$arch",
        "/target:winexe",
        "/out:$stageExe",
        "/win32icon:$icoPath",
        "/resource:$layoutFile,UnijoyKeyboard.Unijoy.avrolayout",
        "/reference:System.dll",
        "/reference:System.Core.dll",
        "/reference:System.Drawing.dll",
        "/reference:System.Windows.Forms.dll"
    ) + $srcFiles

    & $cscPath $compileArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Compilation failed for $arch with exit code $LASTEXITCODE"
    }

    Copy-Item -Path $layoutFile -Destination (Join-Path $stageDir "Unijoy.avrolayout") -Force
    Copy-Item -Path (Join-Path $assetsDir "*.png") -Destination $stageAssets -Force

    $manifestContent = $templateXml `
        -replace "__IDENTITY_NAME__", (Escape-Xml $IdentityName) `
        -replace "__PUBLISHER__", (Escape-Xml $Publisher) `
        -replace "__PUBLISHER_DISPLAY_NAME__", (Escape-Xml $PublisherDisplayName) `
        -replace "__DISPLAY_NAME__", (Escape-Xml $DisplayName) `
        -replace "__VERSION__", (Escape-Xml $Version) `
        -replace "__ARCH__", (Escape-Xml $arch)

    $manifestPath = Join-Path $stageDir "AppxManifest.xml"
    [System.IO.File]::WriteAllText($manifestPath, $manifestContent, [System.Text.Encoding]::UTF8)

    $outMsix = Join-Path $distDir ("UnijoyKeyboard_{0}_{1}.msix" -f $Version, $arch)
    if (Test-Path $outMsix) { Remove-Item -Force $outMsix }

    & $makeAppx pack /d $stageDir /p $outMsix /nv /o
    if ($LASTEXITCODE -ne 0) {
        throw "makeappx pack failed for $arch with exit code $LASTEXITCODE"
    }
    Write-Host "Created MSIX: $outMsix"
}

if (Test-Path $stageRoot) { Remove-Item -Recurse -Force $stageRoot }
Write-Host "`nAll Microsoft Store MSIX packages created in: $distDir"
Write-Host "Note: Microsoft Partner Center signs uploaded MSIX packages automatically for free - do NOT self-sign before uploading to Partner Center."


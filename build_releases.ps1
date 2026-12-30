$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    $flutterRoots = @()
    if ($env:FLUTTER_ROOT) {
        $flutterRoots += $env:FLUTTER_ROOT
    }

    foreach ($project in @('SagittKitty', 'SagittPuppy')) {
        $propertiesFile = Join-Path $root "$project\android\local.properties"
        if (Test-Path $propertiesFile) {
            $property = Select-String -Path $propertiesFile -Pattern '^flutter\.sdk=' |
                Select-Object -First 1
            if ($property) {
                $flutterRoots += $property.Line.Substring('flutter.sdk='.Length).Replace('\\', '\')
            }
        }
    }

    foreach ($flutterRoot in $flutterRoots) {
        $flutterBin = Join-Path $flutterRoot 'bin'
        if (Test-Path (Join-Path $flutterBin 'flutter.bat')) {
            $env:PATH = "$flutterBin;$env:PATH"
            break
        }
    }
}

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter was not found. Add Flutter to PATH or set FLUTTER_ROOT.'
}

$isccCandidates = @(
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
)
$iscc = $isccCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc -and (Get-Command ISCC.exe -ErrorAction SilentlyContinue)) {
    $iscc = (Get-Command ISCC.exe).Source
}
if (-not $iscc) {
    throw 'Inno Setup 6 was not found. Install it with: winget install JRSoftware.InnoSetup'
}

$apps = @(
    [pscustomobject]@{ Folder = 'SagittKitty'; Installer = 'SagittKittySetup'; Apk = $true },
    [pscustomobject]@{ Folder = 'SagittPuppy'; Installer = 'SagittPuppySetup'; Apk = $true },
    [pscustomobject]@{ Folder = 'SagittWidgets'; Installer = 'SagittWidgetsSetup'; Apk = $false },
    [pscustomobject]@{ Folder = 'SagittDom'; Installer = 'SagittDomSetup'; Apk = $true },
    [pscustomobject]@{ Folder = 'SagittBrowser'; Installer = 'SagittBrowserSetup'; Apk = $true }
)
$builtArtifacts = @()

foreach ($app in $apps) {
    $appRoot = Join-Path $root $app.Folder
    $pubspec = Join-Path $appRoot 'pubspec.yaml'
    $versionMatch = [regex]::Match(
        (Get-Content $pubspec -Raw),
        '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)(?:\+[0-9]+)?\s*$'
    )
    if (-not $versionMatch.Success) {
        throw "Could not read the app version from $pubspec."
    }

    $version = $versionMatch.Groups[1].Value
    $installerPath = Join-Path $appRoot "build\installer\$($app.Installer)-$version.exe"
    $apkPath = Join-Path $appRoot 'build\app\outputs\flutter-apk\app-release.apk'
    Write-Host "`nBuilding $($app.Folder) $version..." -ForegroundColor Cyan

    Push-Location $appRoot
    try {
        & (Join-Path $appRoot 'tool\build_installer.ps1')
        if ($LASTEXITCODE -ne 0) {
            throw "Build failed for $($app.Folder)."
        }

        if ($app.Apk) {
            & flutter build apk --release
            if ($LASTEXITCODE -ne 0) {
                throw "Android APK build failed for $($app.Folder)."
            }
        }
    }
    finally {
        Pop-Location
    }

    if (-not (Test-Path $installerPath)) {
        throw "Expected installer was not created: $installerPath"
    }
    if ($app.Apk -and -not (Test-Path $apkPath)) {
        throw "Expected APK was not created: $apkPath"
    }

    $builtArtifacts += [pscustomobject]@{
        Source = $installerPath
        Name = Split-Path $installerPath -Leaf
    }
    if ($app.Apk) {
        $builtArtifacts += [pscustomobject]@{
            Source = $apkPath
            Name = "$($app.Folder)-$version.apk"
        }
    }
}

$releaseDirectory = Join-Path $root 'Releases'
New-Item -ItemType Directory -Path $releaseDirectory -Force | Out-Null
foreach ($artifact in $builtArtifacts) {
    Move-Item -LiteralPath $artifact.Source `
        -Destination (Join-Path $releaseDirectory $artifact.Name) -Force
    Write-Host "Release: Releases\$($artifact.Name)" -ForegroundColor Green
}

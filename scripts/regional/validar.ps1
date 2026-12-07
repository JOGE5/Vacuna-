$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\app')
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'Dependencias fallaron' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'Análisis falló' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'Pruebas fallaron' }
flutter build web --release --dart-define=VACUNAPLUS_DEMO=true
if ($LASTEXITCODE -ne 0) { throw 'Build falló' }

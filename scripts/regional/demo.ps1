$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\app')
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get falló' }
flutter run -d chrome --web-port 41287 --dart-define=VACUNAPLUS_DEMO=true

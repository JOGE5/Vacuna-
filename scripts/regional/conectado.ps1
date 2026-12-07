param([Parameter(Mandatory=$true)][string]$Url,[Parameter(Mandatory=$true)][string]$PublishableKey)
$ErrorActionPreference = 'Stop'
if ($PublishableKey.StartsWith('sb_secret_')) { throw 'No utilices una clave secreta' }
if ($PublishableKey.StartsWith('eyJ')) {
  $payload=$PublishableKey.Split('.')[1].Replace('-','+').Replace('_','/')
  while ($payload.Length % 4) { $payload += '=' }
  $claims=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload)) | ConvertFrom-Json
  if ($claims.role -ne 'anon') { throw 'Solo clave anon/publicable' }
} elseif (!$PublishableKey.StartsWith('sb_publishable_')) { throw 'Clave publicable inválida' }
Set-Location (Join-Path $PSScriptRoot '..\..\app')
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get falló' }
flutter run -d chrome --web-port 41287 "--dart-define=SUPABASE_URL=$Url" "--dart-define=SUPABASE_PUBLISHABLE_KEY=$PublishableKey"

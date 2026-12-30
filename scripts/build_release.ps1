param(
  [string]$EnvFile = "env.json",
  [string]$PrivacyPolicyUrl = "",
  [ValidateSet("apk","appbundle")]
  [string]$Target = "apk"
)

$ErrorActionPreference = "Stop"

if (!(Test-Path $EnvFile)) {
  Write-Error "Missing $EnvFile. Copy env.json.example to $EnvFile and fill SUPABASE_URL/SUPABASE_ANON_KEY (do not commit)."
}

$args = @("build", $Target, "--release", "--dart-define-from-file=$EnvFile")
if ($PrivacyPolicyUrl -ne "") {
  $args += "--dart-define=PRIVACY_POLICY_URL=$PrivacyPolicyUrl"
}

Write-Host "Running: flutter $($args -join ' ')"
& flutter @args
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host ""
Write-Host "Build complete. Verify signing, privacy URL, and test on a clean device before upload."

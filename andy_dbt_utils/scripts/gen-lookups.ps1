param(
  [string]$SpecPath = "lookup-models.yml",
  [string]$OutDir = "models/lookups",
  [bool]$EmitTests = $true,
  [bool]$Force = $false
)

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$argsJson = "{`"spec_path`":`"$SpecPath`",`"output_dir`":`"$OutDir`",`"emit_tests`":$($EmitTests.ToString().ToLower())}"
$output = & dbt run-operation render_lookup_files --args $argsJson

$current = $null
$buf = New-Object System.Text.StringBuilder

foreach ($line in $output) {
  if ($line.StartsWith("###FILE_BEGIN ")) {
    $current = $line.Substring(14)
    $buf.Clear() | Out-Null
  }
  elseif ($line.StartsWith("###FILE_END ")) {
    if ((Test-Path $current) -and (-not $Force)) {
      Write-Host "SKIP $current"
    } else {
      New-Item -ItemType Directory -Force -Path (Split-Path $current) | Out-Null
      [IO.File]::WriteAllText($current, $buf.ToString())
      Write-Host "WROTE $current"
    }
    $current = $null
  }
  elseif ($current) {
    $buf.AppendLine($line) | Out-Null
  }
}
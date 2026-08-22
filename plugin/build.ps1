param(
	[string]$Version = "seven"
)

$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Get-Command rojo -ErrorAction SilentlyContinue))
{
	Write-Error "rojo not found on PATH"
}

$versionPath = Join-Path $PSScriptRoot "src/Version.luau"
$literal = if ($Version -match '^\d+$')
{ $Version 
} else
{ "`"$Version`"" 
}
$previous = Get-Content -Raw $versionPath
Set-Content -Path $versionPath -Value "return $literal`n" -NoNewline

try
{
	New-Item -ItemType Directory -Force -Path dist | Out-Null
	rojo build plugin.project.json -o dist/pseudoxd-plugin.rbxm
	Write-Host "Built dist/pseudoxd-plugin.rbxm (version $Version)"
} finally
{
	Set-Content -Path $versionPath -Value $previous -NoNewline
}

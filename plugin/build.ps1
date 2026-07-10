$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

if (-not (Get-Command rojo -ErrorAction SilentlyContinue)) {
	Write-Error "rojo not found on PATH"
}

New-Item -ItemType Directory -Force -Path dist | Out-Null
rojo build plugin.project.json -o dist/pseudoxd-plugin.rbxm
Write-Host "Built dist/pseudoxd-plugin.rbxm"

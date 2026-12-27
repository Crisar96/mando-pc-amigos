$ErrorActionPreference = 'Stop'
$token = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'clave.txt')).Trim()
$code = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'servidor.cs')) + [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'pantalla.cs'))
if ($env:MANDO_TEST) { Add-Type -TypeDefinition $code -CompilerOptions '/langversion:5', '/define:MANDO_PRUEBA' } else { Add-Type -TypeDefinition $code -ReferencedAssemblies System.Core, System.Drawing, System.Windows.Forms, System.Numerics }
$ver = [string]([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'manifest.json')) | ConvertFrom-Json).version
[MandoPC.Servidor]::Run($PSScriptRoot, $token, $ver, 8765, [bool]$env:MANDO_TEST)

# Busca versiones nuevas en GitHub cada 5 minutos y las instala. Si la nueva no arranca, vuelve a la anterior.
param([switch]$Una)
$ErrorActionPreference = 'Stop'
$dir = $PSScriptRoot
$api = 'https://raw.githubusercontent.com/Crisar96/mando-pc-amigos'
$publico = $true # construir.py lo cambia en la version publica, que baja sin clave
if ($env:MANDO_API) { $api = $env:MANDO_API }
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

function Estado($s) { [IO.File]::WriteAllText((Join-Path $dir 'estado.txt'), $s) }
function Clave {
  if ($env:MANDO_TEST) { return 'prueba' }
  $s = [IO.File]::ReadAllText((Join-Path $dir 'github.txt')).Trim() | ConvertTo-SecureString
  return (New-Object Net.NetworkCredential '', $s).Password
}
function Bajar($ruta, $tipo) {
  $w = New-Object Net.WebClient
  try {
    $w.Headers['User-Agent'] = 'MandoPC'
    $w.Headers['Accept'] = $tipo
    if (-not $publico) { $w.Headers['Authorization'] = 'Bearer ' + (Clave) }
    return , $w.DownloadData("$api/$ruta")
  } finally { $w.Dispose() }
}
function Huella([byte[]]$b) {
  $h = [Security.Cryptography.SHA256]::Create()
  try { return ([BitConverter]::ToString($h.ComputeHash($b)) -replace '-', '').ToLower() } finally { $h.Dispose() }
}
function VersionLocal {
  try { return [int]([IO.File]::ReadAllText((Join-Path $dir 'manifest.json')) | ConvertFrom-Json).version } catch { return 0 }
}
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
function Lanzar($f) {
  Start-Process $ps -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $dir $f) + '"')
}
function Reiniciar {
  if ($env:MANDO_TEST) { return ([IO.File]::ReadAllText((Join-Path $dir 'servidor.ps1')) -notmatch 'ROTO') }
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*MandoPC\servidor.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
  Start-Sleep -Seconds 1
  Lanzar 'servidor.ps1'
  for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Milliseconds 500
    try { $c = New-Object Net.Sockets.TcpClient; $c.Connect('127.0.0.1', 8765); $c.Close(); return $true } catch { }
  }
  return $false
}
function Copiar($de, $a) { Get-ChildItem -LiteralPath $de -File | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $a $_.Name) -Force } }
function Vaciar($d) { if (Test-Path $d) { Remove-Item -Recurse -Force $d }; [void](New-Item -ItemType Directory $d) }

# Devuelve $true si ha instalado una version nueva
function Revisar {
  if ($publico) { $pre = 'main/app/'; $suf = ''; $raw = '*/*' }
  else {
    $sha = [Text.Encoding]::ASCII.GetString((Bajar 'commits/main' 'application/vnd.github.sha')).Trim()
    if ($sha -notmatch '^[0-9a-f]{40}$') { throw 'respuesta rara de GitHub' }
    $pre = 'contents/app/'; $suf = "?ref=$sha"; $raw = 'application/vnd.github.raw+json'
  }
  $mb = Bajar ($pre + 'manifest.json' + $suf) $raw
  $m = [Text.Encoding]::UTF8.GetString($mb) | ConvertFrom-Json
  $nueva = [int]$m.version; $local = VersionLocal
  $mala = Join-Path $dir 'mala.txt'
  if ($nueva -le $local) { Estado 'Actualizaciones autom&aacute;ticas activas.'; return $false }
  if ((Test-Path $mala) -and [IO.File]::ReadAllText($mala).Trim() -eq "$nueva") { return $false }
  $n = Join-Path $dir 'nuevo'; $v = Join-Path $dir 'anterior'
  Vaciar $n
  foreach ($p in $m.files.PSObject.Properties) {
    if ($p.Name -notmatch '^[a-z]+\.(ps1|cs|html|png)$') { throw 'nombre no permitido' }
    $b = Bajar ($pre + $p.Name + $suf) $raw
    if ((Huella $b) -ne $p.Value) { throw "archivo danado: $($p.Name)" }
    [IO.File]::WriteAllBytes((Join-Path $n $p.Name), $b)
  }
  [IO.File]::WriteAllBytes((Join-Path $n 'manifest.json'), $mb)
  Vaciar $v
  Get-ChildItem -LiteralPath $n -File | ForEach-Object { $o = Join-Path $dir $_.Name; if (Test-Path $o) { Copy-Item -LiteralPath $o -Destination $v } }
  Copiar $n $dir
  if (Reiniciar) { Estado 'Actualizaciones autom&aacute;ticas activas.'; return $true }
  Copiar $v $dir
  [IO.File]::WriteAllText($mala, "$nueva")
  [void](Reiniciar)
  Estado "La versi&oacute;n $nueva no arrancaba y se ha vuelto a la anterior."
  return $false
}

if (-not $Una) { Start-Sleep -Seconds 20 }
while ($true) {
  try {
    if (Revisar) { if (-not $Una) { Lanzar 'actualizar.ps1' }; exit }
  } catch {
    $e = $_.Exception; while ($e.InnerException -and $e -isnot [Net.WebException]) { $e = $e.InnerException }
    $c = 0; if ($e -is [Net.WebException] -and $e.Response) { $c = [int]$e.Response.StatusCode }
    if (-not $publico -and ($c -eq 401 -or $c -eq 403 -or $c -eq 404)) { Estado 'La clave de GitHub no vale o ha caducado. Ejecuta otra vez el instalador para poner una nueva.' }
    else { Estado 'No se ha podido buscar actualizaciones. Se volver&aacute; a intentar.' }
    if ($Una) { "error $c $($_.Exception.Message)" }
  }
  if ($Una) { exit }
  Start-Sleep -Seconds 300
}

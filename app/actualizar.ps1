# Busca versiones nuevas en GitHub cada 5 minutos y las instala. Si la nueva no arranca, vuelve a la anterior.
# Entre una vez y otra vigila el mando cada 30 segundos y lo vuelve a encender si se ha apagado.
# Al encender el ordenador instala sin preguntar; despues avisa y espera 5 minutos, o menos si se pulsa el boton.
param([switch]$Una, [int]$Espera = 20, [int]$Cada = 30, [int]$Cuenta = 300)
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
function Encendido { try { $c = New-Object Net.Sockets.TcpClient; $c.Connect('127.0.0.1', 8765); $c.Close(); return $true } catch { return $false } }
function Reiniciar {
  if ($env:MANDO_TEST) { [IO.File]::AppendAllText((Join-Path $dir 'reinicios.txt'), 'x'); return ([IO.File]::ReadAllText((Join-Path $dir 'servidor.ps1')) -notmatch 'ROTO') }
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*MandoPC\servidor.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
  Start-Sleep -Seconds 1
  Lanzar 'servidor.ps1'
  for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Milliseconds 500
    if (Encendido) { return $true }
  }
  return $false
}
# Espera hasta la siguiente busqueda. Dos fallos seguidos: el mando esta apagado (uno solo puede ser que aun este arrancando).
function Vigilar {
  $fallos = 0; $rendido = $false
  for ($i = 0; $i -lt 10; $i++) {
    Start-Sleep -Seconds $Cada
    if ($rendido) { continue }
    if (Encendido) { $fallos = 0; continue }
    $fallos++
    if ($fallos -ge 2) { $fallos = 0; try { $rendido = -not (Reiniciar) } catch { $rendido = $true } }
  }
}
# El icono del escritorio abre esperar.html y lleva el dibujo del raton. Si alguien lo ha borrado, no se vuelve a poner
function Icono {
  $png = Join-Path $dir 'raton.png'; $ico = Join-Path $dir 'raton.ico'; $html = Join-Path $dir 'esperar.html'
  if (-not (Test-Path $png) -or -not (Test-Path $html)) { return }
  # Un .ico es una cabecera de 22 bytes seguida del PNG de 256 x 256
  $p = [IO.File]::ReadAllBytes($png)
  [IO.File]::WriteAllBytes($ico, [byte[]](0,0,1,0,1,0, 0,0,0,0,1,0,32,0) + [BitConverter]::GetBytes([int]$p.Length) + [BitConverter]::GetBytes(22) + $p)
  $e = [Environment]::GetFolderPath('Desktop'); $url = Join-Path $e 'Mando PC.url'; $lnk = Join-Path $e 'Mando PC.lnk'
  if (-not ((Test-Path $url) -or (Test-Path $lnk))) { return }
  $s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
  if ($s.TargetPath -ne $html -or $s.IconLocation -ne "$ico,0") { $s.TargetPath = $html; $s.IconLocation = "$ico,0"; $s.Save() }
  if ((Test-Path $url) -and (Test-Path $lnk)) { Remove-Item $url }
}
function Copiar($de, $a) { Get-ChildItem -LiteralPath $de -File | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $a $_.Name) -Force } }
function Vaciar($d) { if (Test-Path $d) { Remove-Item -Recurse -Force $d }; [void](New-Item -ItemType Directory $d) }

function Avisar($version, $novedades) {
  if ($env:MANDO_TEST) { [IO.File]::AppendAllText((Join-Path $dir 'avisos.txt'), "$version $novedades`n"); return }
  Cartel 'Mando PC: version nueva' ('Hay una versi' + [char]0xF3 + 'n nueva de Mando PC') $novedades 'Actualizar ahora' 'Se actualiza sola en {0}:{1:00}' { } $false
}
# El ayudante deja usar el mando con programas de administrador (elevar.ps1). Hace falta el permiso de Windows, una sola vez.
# Se pregunta al encender el ordenador, tres veces como mucho, y solo a quien es administrador.
function Permiso {
  if ($env:MANDO_TEST -or (Test-Path (Join-Path $env:ProgramFiles 'MandoPC\ayudante1.exe')) -or -not (Test-Path (Join-Path $dir 'elevar.ps1'))) { return }
  $f = Join-Path $dir 'permiso.txt'; $n = 0; if (Test-Path $f) { $n = [int][IO.File]::ReadAllText($f) }
  if ($n -ge 3 -or -not (whoami /groups | Select-String -SimpleMatch 'S-1-5-32-544')) { return }
  [IO.File]::WriteAllText($f, "$($n + 1)")
  Cartel 'Mando PC: permiso' 'Usar el mando con todo' ('Para manejar juegos y programas de administrador, Windows te pedir' + [char]0xE1 + ' permiso una sola vez. Acepta con el rat' + [char]0xF3 + 'n del ordenador.') 'Dar permiso' '' { Elevar } $true
}
# Se comprueba la huella ya con permisos: solo se ejecuta el archivo que hay ahora, aunque otro programa lo cambie mientras se pregunta
function Elevar {
  $r = Join-Path $dir 'elevar.ps1'; $h = Huella ([IO.File]::ReadAllBytes($r)); $yo = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  $o = '$b=[IO.File]::ReadAllBytes(''' + $r.Replace("'", "''") + '''); if(([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($b)) -replace ''-'','''') -ne ''' + $h + '''){exit 3}; $quien=''' + $yo + '''; iex ([Text.Encoding]::UTF8.GetString($b).TrimStart([char]0xFEFF))'
  try { Start-Process $ps -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -Command "' + $o + '"') } catch { }
}

# Cartel abajo a la derecha, sin quitar el foco. Se cierra al pulsar el boton o al acabar la cuenta. La X lo cierra o, si no, solo lo esconde
function Cartel($nombre, $titulo, $texto, $boton, $pie, $accion, $cerrar) {
  Add-Type -AssemblyName System.Windows.Forms, System.Drawing
  if (-not ('MandoPC.Aviso' -as [type])) {
    Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Windows.Forms; using System.Runtime.InteropServices;
namespace MandoPC { public class Aviso : Form {
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  protected override bool ShowWithoutActivation { get { return true; } }
  protected override CreateParams CreateParams { get { CreateParams p = base.CreateParams; p.ExStyle |= 0x08000088; return p; } }
  public static bool Compartiendo() { IntPtr h = FindWindow(null, "Mando PC: pantalla compartida"); return h != IntPtr.Zero && IsWindowVisible(h); }
} }
'@
  }
  $claro = [Drawing.Color]::White; $verde = [Drawing.Color]::FromArgb(55, 221, 157); $gris = [Drawing.Color]::FromArgb(169, 176, 186)
  $f = New-Object MandoPC.Aviso
  $f.Text = $nombre; $f.FormBorderStyle = 'None'; $f.StartPosition = 'Manual'; $f.ShowInTaskbar = $false; $f.TopMost = $true
  $f.BackColor = [Drawing.Color]::FromArgb(20, 23, 28); $f.ForeColor = $claro; $f.ClientSize = New-Object Drawing.Size 360, 168
  function Letrero($t, $tam, $estilo, $color, $x, $y, $w, $h) {
    $l = New-Object Windows.Forms.Label; $l.Text = $t; $l.UseMnemonic = $false; $l.ForeColor = $color
    $l.Font = New-Object Drawing.Font 'Segoe UI', $tam, ([Drawing.FontStyle]$estilo); $l.SetBounds($x, $y, $w, $h); $f.Controls.Add($l); return $l
  }
  function Boton($t, $fondo, $color, $x, $y, $w, $h) {
    $b = New-Object Windows.Forms.Button; $b.Text = $t; $b.BackColor = $fondo; $b.ForeColor = $color; $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0
    $b.Font = New-Object Drawing.Font 'Segoe UI', 10, ([Drawing.FontStyle]'Bold'); $b.SetBounds($x, $y, $w, $h); $f.Controls.Add($b); return $b
  }
  [void](Letrero $titulo 11 'Bold' $claro 14 12 300 26)
  [void](Letrero $texto 10 'Regular' $claro 15 42 332 64)
  $c = Letrero '' 9 'Regular' $gris 15 118 160 40; $c.TextAlign = 'MiddleLeft'
  $ya = Boton $boton $verde ([Drawing.Color]::FromArgb(4, 48, 34)) 186 118 160 38
  $x = Boton 'X' $f.BackColor $gris 322 6 32 28
  $fin = (Get-Date).AddSeconds($Cuenta)
  $pinta = { $q = [int][Math]::Max(0, [Math]::Ceiling(($fin - (Get-Date)).TotalSeconds)); $c.Text = $pie -f [Math]::Floor($q / 60), ($q % 60); if ($q -le 0) { $f.Close() } }
  $r = New-Object Windows.Forms.Timer; $r.Interval = 500; $r.Add_Tick($pinta)
  $ya.Add_Click({ $r.Stop(); $f.Activate(); & $accion; $f.Close() }); $x.Add_Click({ if ($cerrar) { $f.Close() } else { $f.Opacity = 0; $f.Left = -5000 } })
  $a = [Windows.Forms.Screen]::PrimaryScreen.WorkingArea; $sube = 12; if ([MandoPC.Aviso]::Compartiendo()) { $sube = 170 }
  $f.Location = New-Object Drawing.Point ($a.Right - $f.Width - 12), ($a.Bottom - $f.Height - $sube)
  & $pinta; $r.Start()
  try { [Windows.Forms.Application]::Run($f) } finally { $r.Dispose(); $f.Dispose() }
}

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
  if ($script:avisa) { try { Avisar $nueva ([string]$m.novedades) } catch { } }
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

if (-not $Una) { try { Icono } catch { }; Start-Sleep -Seconds $Espera; try { Permiso } catch { } }
$avisa = $false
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
  $avisa = $true
  Vigilar
}

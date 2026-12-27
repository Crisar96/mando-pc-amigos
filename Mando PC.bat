@echo off
title Mando PC
set "MANDO_SRC=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:MANDO_SRC); $a=$t.IndexOf('#---PS'+'---'); $b=$t.IndexOf('#---FIN PS'+'---'); iex $t.Substring($a,$b-$a)"
pause
exit /b
#---PS---
$ErrorActionPreference = 'Stop'
try {
  $dir = Join-Path $env:LOCALAPPDATA 'MandoPC'
  [void](New-Item -ItemType Directory -Force $dir)
  $u8 = New-Object Text.UTF8Encoding $true
  function Sec($n) {
    $a = $t.LastIndexOf("#---$n---"); $a = $t.IndexOf("`n", $a) + 1
    $b = $t.IndexOf("#---FIN $n---", $a); return $t.Substring($a, $b - $a)
  }
  Write-Host 'Instalando Mando PC...'
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { ($_.CommandLine -like '*MandoPC\servidor.ps1*' -or $_.CommandLine -like '*MandoPC\actualizar.ps1*') } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
  foreach ($f in 'manifest.json','actualizar.ps1','elevar.ps1','servidor.ps1','servidor.cs','pantalla.cs','mando.html','conectar.html','esperar.html','desinstalar.ps1') { [IO.File]::WriteAllText((Join-Path $dir $f), (Sec $f), $u8) }
  foreach ($f in 'icono.png','raton.png') { [IO.File]::WriteAllBytes((Join-Path $dir $f), [Convert]::FromBase64String((Sec $f).Trim())) }
  # Un .ico es una cabecera de 22 bytes seguida del PNG de 256 x 256
  $p = [IO.File]::ReadAllBytes((Join-Path $dir 'raton.png')); $ico = Join-Path $dir 'raton.ico'
  [IO.File]::WriteAllBytes($ico, [byte[]](0,0,1,0,1,0, 0,0,0,0,1,0,32,0) + [BitConverter]::GetBytes([int]$p.Length) + [BitConverter]::GetBytes(22) + $p)
  $k = Join-Path $dir 'clave.txt'
  if (-not (Test-Path $k)) { [IO.File]::WriteAllText($k, [Guid]::NewGuid().ToString('N').Substring(0, 12)) }

  Write-Host 'Windows te va a pedir permiso para que el movil pueda conectarse y manejar cualquier programa. Pulsa Si.'
  try {
    # elevar.ps1 abre el puerto del mando en la wifi de casa y deja puesto el ayudante para los programas de administrador
    $r = Join-Path $dir 'elevar.ps1'; $h = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes($r))) -replace '-', ''; $yo = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $o = '$b=[IO.File]::ReadAllBytes(''' + $r.Replace("'", "''") + '''); if(([BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($b)) -replace ''-'','''') -ne ''' + $h + '''){exit 3}; $quien=''' + $yo + '''; iex ([Text.Encoding]::UTF8.GetString($b).TrimStart([char]0xFEFF))'
    Start-Process (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -Command "' + $o + '"')
  } catch { Write-Host 'AVISO: sin ese permiso puede que el movil no conecte. Si pasa, ejecuta otra vez este archivo.' -ForegroundColor Yellow }

  $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $arg = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $dir 'servidor.ps1') + '"'
  $sh = New-Object -ComObject WScript.Shell
  $s = $sh.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Startup')) 'Mando PC.lnk'))
  $s.TargetPath = $ps; $s.Arguments = $arg; $s.WindowStyle = 7; $s.Save()
  $e = [Environment]::GetFolderPath('Desktop')
  $s = $sh.CreateShortcut((Join-Path $e 'Mando PC.lnk'))
  $s.TargetPath = Join-Path $dir 'esperar.html'; $s.IconLocation = "$ico,0"; $s.Save()
  Remove-Item -ErrorAction SilentlyContinue (Join-Path $e 'Mando PC.url')
  $s = $sh.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Programs')) 'Desinstalar Mando PC.lnk'))
  $s.TargetPath = $ps; $s.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $dir 'desinstalar.ps1') + '"'; $s.Save()

  Start-Process $ps -ArgumentList $arg -WindowStyle Hidden
  $ok = $false
  for ($i = 0; $i -lt 40 -and -not $ok; $i++) {
    Start-Sleep -Milliseconds 500
    try { $c = New-Object Net.Sockets.TcpClient; $c.Connect('127.0.0.1', 8765); $c.Close(); $ok = $true } catch { }
  }
  if (-not $ok) { throw 'El mando no ha arrancado.' }
  $lnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Mando PC actualizaciones.lnk'
  $arg2 = $arg.Replace('servidor.ps1', 'actualizar.ps1')
  $s = $sh.CreateShortcut($lnk); $s.TargetPath = $ps; $s.Arguments = $arg2; $s.WindowStyle = 7; $s.Save()
  [IO.File]::WriteAllText((Join-Path $dir 'estado.txt'), 'Actualizaciones autom&aacute;ticas activas.')
  Start-Process $ps -ArgumentList $arg2 -WindowStyle Hidden
  Write-Host 'Las versiones nuevas se instalaran solas.' -ForegroundColor Green
  Start-Process 'http://localhost:8765/conectar'
  Write-Host 'Listo. Sigue los pasos que se han abierto en el navegador para conectar el movil.' -ForegroundColor Green
} catch { Write-Host ('ERROR: ' + $_.Exception.Message) -ForegroundColor Red }
#---FIN PS---
#---servidor.ps1---
$ErrorActionPreference = 'Stop'
$token = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'clave.txt')).Trim()
$code = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'servidor.cs')) + [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'pantalla.cs'))
if ($env:MANDO_TEST) { Add-Type -TypeDefinition $code -CompilerOptions '/langversion:5', '/define:MANDO_PRUEBA' } else { Add-Type -TypeDefinition $code -ReferencedAssemblies System.Core, System.Drawing, System.Windows.Forms, System.Numerics }
$ver = [string]([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'manifest.json')) | ConvertFrom-Json).version
[MandoPC.Servidor]::Run($PSScriptRoot, $token, $ver, 8765, [bool]$env:MANDO_TEST)

#---FIN servidor.ps1---
#---servidor.cs---
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace MandoPC {
  [StructLayout(LayoutKind.Sequential)] public struct MouseIn { public int dx, dy; public uint data, flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Sequential)] public struct KeyIn { public ushort vk, scan; public uint flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Explicit)] public struct Union { [FieldOffset(0)] public MouseIn m; [FieldOffset(0)] public KeyIn k; }
  [StructLayout(LayoutKind.Sequential)] public struct Input { public uint type; public Union u; }

#if !MANDO_PRUEBA
  // El ayudante (elevar.ps1) tiene permisos de administrador y pulsa por el mando, que sin ellos no puede tocar esos programas.
  // Si no esta, porque no se ha dado el permiso, el mando sigue funcionando con todo lo demas.
  static class Ayudante {
    static readonly object turno = new object(); static System.IO.Pipes.NamedPipeClientStream tubo;
    public static void Buscar() {
      string n = "MandoPC-" + System.Security.Principal.WindowsIdentity.GetCurrent().User.Value;
      Thread th = new Thread(delegate() {
        while (true) {
          if (tubo == null) {
            System.IO.Pipes.NamedPipeClientStream t = new System.IO.Pipes.NamedPipeClientStream(".", n, System.IO.Pipes.PipeDirection.Out);
            try { t.Connect(100); lock (turno) tubo = t; } catch (Exception) { t.Dispose(); }
          }
          Thread.Sleep(2000);
        }
      });
      th.IsBackground = true; th.Start();
    }
    public static bool Enviar(List<Input> l) {
      if (tubo == null) return false;
      byte[] b = new byte[1 + l.Count * 20]; b[0] = (byte)l.Count; int o = 1;
      foreach (Input i in l) {
        int[] v = i.type == 0 ? new int[] { 0, i.u.m.dx, i.u.m.dy, unchecked((int)i.u.m.data), (int)i.u.m.flags } : new int[] { 1, i.u.k.vk, i.u.k.scan, 0, (int)i.u.k.flags };
        Buffer.BlockCopy(v, 0, b, o, 20); o += 20;
      }
      lock (turno) {
        if (tubo == null) return false;
        try { tubo.Write(b, 0, b.Length); return true; } catch (Exception) { tubo.Dispose(); tubo = null; return false; }
      }
    }
  }
#endif

  public static class Servidor {
    [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint n, Input[] i, int size);
    [DllImport("user32.dll")] static extern uint MapVirtualKey(uint c, uint t);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern short VkKeyScan(char c);
    [DllImport("user32.dll")] static extern bool LockWorkStation();
    [DllImport("powrprof.dll")] static extern byte SetSuspendState(byte hibernate, byte force, byte noWake);
    [DllImport("powrprof.dll")] static extern byte IsPwrHibernateAllowed();

    static string dir, token, ver; static int port; static bool test;
    static readonly object gate = new object();
    static int clients;

    public static void Run(string d, string t, string v, int p, bool tst) {
      dir = d; token = t; ver = v; port = p; test = tst; Pantalla.Dir = d;
      if (test) Log("INPUT " + Marshal.SizeOf(typeof(Input)));
#if !MANDO_PRUEBA
      Ayudante.Buscar();
#endif
      TcpListener l = new TcpListener(IPAddress.Any, port);
      l.Start();
      while (true) {
        TcpClient c;
        try { c = l.AcceptTcpClient(); } catch (SocketException) { continue; }
        if (Interlocked.Increment(ref clients) > 40) { Interlocked.Decrement(ref clients); c.Close(); continue; }
        Thread th = new Thread(delegate() {
          try { Handle(c); } catch (Exception) { } finally { c.Close(); Interlocked.Decrement(ref clients); }
        });
        th.IsBackground = true; th.Start();
      }
    }
    public static bool Prueba { get { return test; } }
    public static void Log(string s) { lock (gate) File.AppendAllText(Path.Combine(dir, "test.log"), s + "\n"); }

    // ---------- red ----------
    static string GetIp() {
      using (Socket s = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp)) {
        try { s.Connect("8.8.8.8", 53); return ((IPEndPoint)s.LocalEndPoint).Address.ToString(); } catch (SocketException) { return ""; }
      }
    }
    static string Estado() { try { return File.ReadAllText(Path.Combine(dir, "estado.txt")); } catch (IOException) { return ""; } }
    static void Send(Stream st, string code, string type, byte[] body) {
      byte[] h = Encoding.ASCII.GetBytes("HTTP/1.1 " + code + "\r\nContent-Type: " + type + "\r\nContent-Length: " + body.Length +
        "\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nX-Frame-Options: DENY\r\nConnection: close\r\n\r\n");
      st.Write(h, 0, h.Length); st.Write(body, 0, body.Length); st.Flush();
    }
    static string Head(string req, string name) {
      Match m = Regex.Match(req, "^" + name + ":[ \\t]*(.*?)[ \\t]*\\r?$", RegexOptions.IgnoreCase | RegexOptions.Multiline);
      return m.Success ? m.Groups[1].Value : "";
    }
    static void Handle(TcpClient c) {
      c.NoDelay = true; c.ReceiveTimeout = 5000; c.SendTimeout = 3000;
      NetworkStream st = c.GetStream();
      StringBuilder sb = new StringBuilder();
      while (true) {
        int b = st.ReadByte(); if (b < 0) return;
        sb.Append((char)b); int n = sb.Length;
        if (n > 16384) return;
        if (b == 10 && n > 3 && sb[n - 2] == 13 && sb[n - 3] == 10) break;
      }
      string req = sb.ToString(); string[] p = req.Split('\r')[0].Split(' ');
      if (p.Length < 2 || p[0] != "GET") { Send(st, "404 Not Found", "text/plain", new byte[0]); return; }
      string path = p[1].Split('?')[0], root = "/" + token + "/";
      bool local = IPAddress.IsLoopback(((IPEndPoint)c.Client.RemoteEndPoint).Address);
      if (path == "/conectar" && local && Regex.IsMatch(Head(req, "Host"), "^(localhost|127\\.0\\.0\\.1):")) {
        string ip = GetIp(), url = ip == "" ? "" : "http://" + ip + ":" + port + root;
        string t = File.ReadAllText(Path.Combine(dir, "conectar.html")).Replace("__URL__", url).Replace("__VER__", ver).Replace("__ESTADO__", Estado());
        Send(st, "200 OK", "text/html; charset=utf-8", Encoding.UTF8.GetBytes(t));
      } else if (path == root) Send(st, "200 OK", "text/html; charset=utf-8", File.ReadAllBytes(Path.Combine(dir, "mando.html")));
      else if (path == root + "icono.png") Send(st, "200 OK", "image/png", File.ReadAllBytes(Path.Combine(dir, "icono.png")));
      else if ((path == root + "ws" || path == root + "ver") && Head(req, "Sec-WebSocket-Key") != "") {
        string acc;
        using (SHA1 sha = SHA1.Create()) acc = Convert.ToBase64String(sha.ComputeHash(Encoding.ASCII.GetBytes(Head(req, "Sec-WebSocket-Key") + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")));
        byte[] h = Encoding.ASCII.GetBytes("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " + acc + "\r\n\r\n");
        st.Write(h, 0, h.Length);
        c.ReceiveTimeout = 20000;
        if (path == root + "ver") Pantalla.Sesion(c, st); else Session(st);
      } else Send(st, "404 Not Found", "text/plain", new byte[0]);
    }
    static byte[] Read(Stream st, int n) {
      byte[] b = new byte[n]; int o = 0;
      while (o < n) { int r = st.Read(b, o, n - o); if (r <= 0) throw new IOException(); o += r; }
      return b;
    }
    public static void Trama(Stream st, int op, byte[] d) {
      int n = d.Length, c = n < 126 ? 2 : n < 65536 ? 4 : 10; byte[] f = new byte[n + c]; f[0] = (byte)(0x80 | op);
      if (c == 2) f[1] = (byte)n; else { f[1] = (byte)(c == 4 ? 126 : 127); for (int i = 0; i < 4 && i < c - 2; i++) f[c - 1 - i] = (byte)(n >> (8 * i)); }
      Array.Copy(d, 0, f, c, n); st.Write(f, 0, f.Length);
    }
    public static void Texto(Stream st, string s) { Trama(st, 1, Encoding.ASCII.GetBytes(s)); }
    // Siguiente mensaje de texto del movil, o null si se ha ido
    public static string Leer(Stream st) {
      while (true) {
        byte[] h = Read(st, 2); int op = h[0] & 15, len = h[1] & 127;
        if ((h[1] & 128) == 0 || (h[0] & 128) == 0) return null;
        if (len == 126) { byte[] e = Read(st, 2); len = e[0] * 256 + e[1]; } else if (len == 127) return null;
        byte[] mask = Read(st, 4), d = Read(st, len);
        for (int i = 0; i < len; i++) d[i] ^= mask[i & 3];
        if (op == 8) return null;
        if (op == 9) { if (len < 126) Trama(st, 10, d); continue; }
        if (op == 1 && len > 0) return Encoding.UTF8.GetString(d);
      }
    }
    static void Session(Stream st) {
      bool[] held = new bool[2];
      try {
        while (true) {
          string m = Leer(st), r = null; if (m == null) return;
          try { r = Command(m, held); } catch (FormatException) { } catch (OverflowException) { } catch (IndexOutOfRangeException) { }
          if (r != null) Texto(st, r);
        }
      } finally { for (int i = 0; i < 2; i++) if (held[i]) Button(i, false); }
    }

    // ---------- ordenes ----------
    static int Num(string s) { return int.Parse(s, CultureInfo.InvariantCulture); }
    static int Clamp(int v, int m) { return Math.Max(-m, Math.Min(m, v)); }
    static string Command(string s, bool[] held) {
      if (s[0] != 'h') { if (Pantalla.Bloqueado && s[0] != 'u') return "w"; Pantalla.Tocado = Environment.TickCount; }
      string a = s.Substring(1); string[] p = a.Split(',');
      switch (s[0]) {
        case 'h': return "h" + ver;
        case 'm': Mouse(Clamp(Num(p[0]), 3000), Clamp(Num(p[1]), 3000), 0, 1); break;
        case 'a': Mover(p); break;
        case 's': Mouse(0, 0, Clamp(Num(p[0]), 2400), 0x800); break;
        case 'd': { int b = Num(a); held[b] = true; Button(b, true); break; }
        case 'u': { int b = Num(a); if (held[b]) { held[b] = false; Button(b, false); } break; }
        case 'c': { int b = Num(p[0]); int m = Num(p[1]); lock (gate) { Mods(m, true); Button(b, true); Button(b, false); Mods(m, false); } break; }
        case 'k': Press(Num(p[0]), Num(p[1])); break;
        case 'x': { int i = a.IndexOf(','); Combo(a[i + 1], Num(a.Substring(0, i))); break; }
        case 'b': { int n = Math.Min(Num(a), 500); for (int i = 0; i < n; i++) Press(8, 0); break; }
        case 't': Text(a); break;
        case 'p': return Power(a);
      }
      return null;
    }
    static void Emit(List<Input> l) {
      if (test) { foreach (Input i in l) Log(i.type == 0 ? "raton " + i.u.m.dx + " " + i.u.m.dy + " " + (int)i.u.m.data + " f" + i.u.m.flags : "tecla " + i.u.k.vk + " s" + i.u.k.scan + " f" + i.u.k.flags); return; }
#if !MANDO_PRUEBA
      if (Ayudante.Enviar(l)) return;
#endif
      SendInput((uint)l.Count, l.ToArray(), Marshal.SizeOf(typeof(Input)));
    }
    static void Mover(string[] p) { Sistema.Mover(Num(p[0]), Math.Max(0, Math.Min(65535, Num(p[1]))), Math.Max(0, Math.Min(65535, Num(p[2])))); }
    public static void Mouse(int x, int y, int data, uint flags) {
      Input i = new Input(); i.type = 0; i.u.m.dx = x; i.u.m.dy = y; i.u.m.data = unchecked((uint)data); i.u.m.flags = flags;
      List<Input> l = new List<Input>(); l.Add(i); Emit(l);
    }
    static void Button(int b, bool down) { Mouse(0, 0, 0, b == 0 ? (down ? 2u : 4u) : (down ? 8u : 16u)); }
    static Input Key(int vk, bool up) {
      Input i = new Input(); i.type = 1; i.u.k.vk = (ushort)vk;
      i.u.k.scan = test ? (ushort)0 : (ushort)MapVirtualKey((uint)vk, 0);
      bool ext = (vk >= 0x21 && vk <= 0x28) || vk == 0x2D || vk == 0x2E || vk == 0x5B || (vk >= 0xAD && vk <= 0xB3);
      i.u.k.flags = (ext ? 1u : 0u) | (up ? 2u : 0u);
      return i;
    }
    static readonly int[] modVk = { 0x11, 0x12, 0x10, 0x5B }; // Ctrl 1, Alt 2, Mayus 4, Windows 8
    static void Mods(int m, bool down) {
      List<Input> l = new List<Input>();
      for (int j = 0; j < 4; j++) { int i = down ? j : 3 - j; if ((m & (1 << i)) != 0) l.Add(Key(modVk[i], !down)); }
      if (l.Count > 0) Emit(l);
    }
    static void Press(int vk, int m) {
      if (vk < 1 || vk > 254) return;
      lock (gate) {
        List<Input> l = new List<Input>();
        Mods(m, true); l.Add(Key(vk, false)); Emit(l);
        Thread.Sleep(15);
        l.Clear(); l.Add(Key(vk, true)); Emit(l); Mods(m, false);
      }
    }
    static void Combo(char ch, int m) {
      int v = test ? (int)char.ToUpperInvariant(ch) : (int)VkKeyScan(ch);
      if (v == -1) return;
      int st = (v >> 8) & 7;
      Press(v & 255, m | ((st & 1) != 0 ? 4 : 0) | ((st & 2) != 0 ? 1 : 0) | ((st & 4) != 0 ? 2 : 0));
    }
    static void Text(string s) {
      lock (gate) foreach (char ch in s) {
        if (ch == '\n') { Press(13, 0); continue; }
        if (ch < 32) continue;
        List<Input> l = new List<Input>();
        for (int n = 0; n < 2; n++) { Input i = new Input(); i.type = 1; i.u.k.scan = ch; i.u.k.flags = n == 0 ? 4u : 6u; l.Add(i); }
        Emit(l);
      }
    }
    static string Power(string a) {
      if (a != "apagar" && a != "reiniciar" && a != "suspender" && a != "hibernar" && a != "bloquear") return "e";
      if (test) { Log("energia " + a); return a == "hibernar" ? "nohib" : "ok"; }
      if (a == "hibernar" && IsPwrHibernateAllowed() == 0) return "nohib";
      Thread th = new Thread(delegate() {
        Thread.Sleep(400); // deja salir la respuesta al movil
        try {
          if (a == "bloquear") LockWorkStation();
          else if (a == "suspender" || a == "hibernar") SetSuspendState((byte)(a == "hibernar" ? 1 : 0), 0, 0);
          else { // sin /f: Windows avisa si hay trabajo sin guardar
            ProcessStartInfo i = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "shutdown.exe"), a == "apagar" ? "/s /t 0" : "/r /t 0");
            i.UseShellExecute = false; i.CreateNoWindow = true; Process.Start(i);
          }
        } catch (Exception) { }
      });
      th.IsBackground = true; th.Start();
      return "ok";
    }
  }
}

#---FIN servidor.cs---
#---pantalla.cs---

// ---------- apartado Pantalla: ver el ordenador en el movil ----------
// Se compila junto a servidor.cs. La imagen solo va a moviles autorizados desde el propio ordenador, y va cifrada:
// el movil y el ordenador acuerdan una clave (Diffie-Hellman) que no viaja por la wifi. El navegador no da cifrado sin https.
namespace MandoPC {
  using System.Numerics;
#if !MANDO_PRUEBA
  using System.Drawing;
  using System.Drawing.Drawing2D;
  using System.Drawing.Imaging;
  using System.Windows.Forms;
#endif

  public static class Pantalla {
    // true: el permiso solo se puede dar con el raton o el teclado del ordenador, porque se ignora el mando mientras se pregunta.
    // false: tambien se puede aceptar con el raton de la app.
    const bool SoloEnElOrdenador = true;
    // Grupo 14 de la RFC 3526
    static readonly BigInteger P = Hex("FFFFFFFFFFFFFFFFC90FDAA22168C234C4C6628B80DC1CD129024E088A67CC74020BBEA63B139B22514A08798E3404DDEF9519B3CD3A431B302B0A6DF25F14374FE1356D6D51C245E485B576625E7EC6F44C42E9A637ED6B0BFF5CB6F406B7EDEE386BFB5A899FA5AE9F24117C4B1FE649286651ECE45B3DC2007CB8A163BF0598DA48361C55D39A69163FA8FD24CF5F83655D23DCA3AD961C62F356208552BB9ED529077096966D670C354E4ABC9804F1746C08CA18217C32905E462E36CE3BE39E772C180E86039B2783A2EC07A28FB5C55DF06F4C52C9DE2BCBF6955817183995497CEA956AE515D2261898FA051015728E5A8AACAA68FFFFFFFFFFFFFFFF");
    static readonly object llave = new object();
    static readonly List<string> viendo = new List<string>(), cortados = new List<string>();
    static bool preguntando; static DateTime espera = DateTime.MinValue;
    public static string Dir;
    public static volatile int Tocado; // ultimo momento en que se uso el mando

    public static bool Bloqueado { get { return SoloEnElOrdenador && preguntando; } }
    static BigInteger Hex(string s) { return BigInteger.Parse("0" + s, NumberStyles.HexNumber, CultureInfo.InvariantCulture); }
    static string Hex(byte[] b) { return BitConverter.ToString(b).Replace("-", "").ToLowerInvariant(); }
    static string Hex(BigInteger n) { return n.ToString("x", CultureInfo.InvariantCulture).TrimStart('0'); }
    static byte[] Sha(string s) { using (SHA256 h = SHA256.Create()) return h.ComputeHash(Encoding.ASCII.GetBytes(s)); }
    static string Azar(int n) { byte[] b = new byte[n]; using (RandomNumberGenerator r = RandomNumberGenerator.Create()) r.GetBytes(b); return Hex(b); }

    // moviles.txt: una linea por movil autorizado (id,clave,nombre)
    static string Archivo { get { return Path.Combine(Dir, "moviles.txt"); } }
    static List<string> Lineas(string sin) {
      List<string> l = new List<string>();
      if (File.Exists(Archivo)) foreach (string x in File.ReadAllLines(Archivo)) if (x.Length > 0 && !x.StartsWith(sin + ",")) l.Add(x);
      return l;
    }
    static string ClaveDe(string id) {
      lock (llave) { foreach (string x in Lineas("-")) { string[] p = x.Split(','); if (p.Length == 3 && p[0] == id) return p[1]; } return null; }
    }
    static void Guardar(string id, string clave, string nombre) {
      lock (llave) { List<string> l = Lineas(id); if (clave != null) l.Add(id + "," + clave + "," + nombre); cortados.Remove(id); File.WriteAllLines(Archivo, l.ToArray()); }
    }
    // Boton Cortar (uno, o todos con null): deja de ver la pantalla y tendra que volver a pedir permiso
    public static void Cortar(string uno) {
      lock (llave) foreach (string id in new List<string>(viendo)) if (uno == null || id == uno) { Guardar(id, null, null); if (!cortados.Contains(id)) cortados.Add(id); }
    }
    // Lista para el aviso: id y nombre de cada movil que esta mirando
    static void Avisar() {
      List<string[]> l = new List<string[]>();
      foreach (string id in viendo) {
        if (l.Exists(delegate(string[] x) { return x[0] == id; })) continue;
        string n = "M\u00f3vil"; foreach (string x in Lineas("-")) { string[] p = x.Split(','); if (p.Length == 3 && p[0] == id) n = p[2]; }
        string b = n; for (int i = 2; l.Exists(delegate(string[] x) { return x[1] == n; }); i++) n = b + " " + i;
        l.Add(new string[] { id, n });
      }
      Sistema.Aviso(l);
    }

    public static void Sesion(TcpClient c, Stream st) {
      string id = null, clave = null, sal = null; bool dentro = false; Cifra cifra = null; Camara cam = null;
      try {
        while (true) {
          string s = Servidor.Leer(st); if (s == null) return;
          if (s.Length == 0) continue;
          string a = s.Substring(1);
          if (s[0] == 'a' && !dentro) {
            id = a; clave = ClaveDe(a);
            if (clave == null) { Servidor.Texto(st, "n"); continue; }
            sal = Azar(16); Servidor.Texto(st, "r" + sal);
          } else if (s[0] == 'p' && !dentro && sal != null) {
            if (a != Hex(Sha(clave + sal + "prueba"))) { sal = null; Servidor.Texto(st, "n"); continue; }
            dentro = true; cifra = new Cifra(Sha(clave + sal + "clave")); cam = new Camara();
            lock (llave) { viendo.Add(id); cortados.Remove(id); Avisar(); }
            Servidor.Texto(st, "o");
          } else if (s[0] == 'f' && dentro) {
            // Desconectar desde el movil: se olvida su permiso, como con Cortar
            Cortar(id); dentro = false; sal = null; cam.Dispose(); cam = null;
            lock (llave) { viendo.Remove(id); Avisar(); }
            Servidor.Texto(st, "n");
          } else if (s[0] == 'd' && !dentro) Pedir(c, st, a);
          else if (s[0] == 'n' && dentro) {
            string[] p = a.Split(',');
            if (!Imagen(c, st, cam, cifra, id, int.Parse(p[0], CultureInfo.InvariantCulture), int.Parse(p[1], CultureInfo.InvariantCulture))) return;
          }
        }
      } finally {
        if (cam != null) cam.Dispose();
        if (dentro) lock (llave) { viendo.Remove(id); Avisar(); }
      }
    }

    static void Pedir(TcpClient c, Stream st, string a) {
      string[] p = a.Split(',');
      if (p.Length != 3 || !Regex.IsMatch(p[0], "^[0-9a-f]{32}$") || !Regex.IsMatch(p[1], "^[A-Za-z0-9 ]{1,20}$") || !Regex.IsMatch(p[2], "^[0-9a-f]{1,512}$")) return;
      BigInteger suyo = Hex(p[2]); if (suyo < 2 || suyo > P - 2) return;
      lock (llave) { if (preguntando || DateTime.UtcNow < espera) { Servidor.Texto(st, "z"); return; } preguntando = true; }
      bool si = false, ido = false;
      try {
        BigInteger mio = Hex(Azar(32));
        string clave = Hex(Sha(Hex(BigInteger.ModPow(suyo, mio, P))));
        byte[] h = Sha(clave + "codigo"); string cod = (((h[0] << 8) | h[1]) % 10000).ToString("0000", CultureInfo.InvariantCulture);
        Servidor.Texto(st, "b" + Hex(BigInteger.ModPow(2, mio, P)));
        // El movil no manda nada mientras espera: si llega algo es que se ha ido, y la pregunta se cierra sola
        si = Sistema.Preguntar(p[1], cod, delegate() { try { ido = c.Client.Poll(0, SelectMode.SelectRead); } catch (Exception) { ido = true; } return ido; });
        if (si) Guardar(p[0], clave, p[1]);
      } finally { lock (llave) { preguntando = false; /* solo hace esperar si han dicho que no */ if (!si && !ido) espera = DateTime.UtcNow.AddSeconds(Servidor.Prueba ? 2 : 15); } }
      Servidor.Texto(st, si ? "y" : "x");
    }

    // Contesta con la siguiente imagen distinta. Si nada cambia, a los 4 segundos manda solo la cabecera.
    static bool Imagen(TcpClient c, Stream st, Camara cam, Cifra cifra, string id, int mon, int ancho) {
      ancho = Math.Max(320, Math.Min(2560, ancho));
      int t0 = Environment.TickCount;
      while (true) {
        lock (llave) if (cortados.Contains(id)) { Servidor.Texto(st, "q"); return false; }
        if (c.Client.Poll(0, SelectMode.SelectRead)) return true; // el movil ha dicho algo, o se ha ido
        int ini = Environment.TickCount;
        byte[] d = cam.Foto(mon, ancho); // cabecera de 10 bytes y, si ha cambiado, el JPEG; null si no hay nada nuevo
        if (cam.Oculta) { Servidor.Texto(st, "l"); Thread.Sleep(700); return true; }
        if (d == null && ini - t0 > 4000) d = cam.Cabecera();
        if (d != null) { Servidor.Trama(st, 2, cifra.Cifrar(d)); Thread.Sleep(Math.Max(0, 50 - (Environment.TickCount - ini))); return true; }
        // Con la pantalla quieta mira menos veces, para no gastar ordenador
        Thread.Sleep(ini - t0 > 1500 && Environment.TickCount - Tocado > 1500 ? 200 : 50);
      }
    }
  }

  // ChaCha20 (RFC 8439). Delante de cada mensaje van 4 bytes con su numero, que no se repite con la misma clave
  public class Cifra {
    readonly uint[] k = new uint[8]; uint n;
    public Cifra(byte[] clave) { for (int i = 0; i < 8; i++) k[i] = BitConverter.ToUInt32(clave, i * 4); }
    public byte[] Cifrar(byte[] d) {
      byte[] r = new byte[d.Length + 4]; uint num = ++n; Buffer.BlockCopy(BitConverter.GetBytes(num), 0, r, 0, 4);
      uint[] e = new uint[16], b = new uint[16]; byte[] f = new byte[64];
      e[0] = 0x61707865; e[1] = 0x3320646e; e[2] = 0x79622d32; e[3] = 0x6b206574; Array.Copy(k, 0, e, 4, 8); e[13] = num;
      for (int o = 0; o < d.Length; o += 64) {
        Array.Copy(e, b, 16);
        for (int i = 0; i < 10; i++) { Q(b, 0, 4, 8, 12); Q(b, 1, 5, 9, 13); Q(b, 2, 6, 10, 14); Q(b, 3, 7, 11, 15); Q(b, 0, 5, 10, 15); Q(b, 1, 6, 11, 12); Q(b, 2, 7, 8, 13); Q(b, 3, 4, 9, 14); }
        unchecked { for (int i = 0; i < 16; i++) b[i] += e[i]; e[12]++; }
        Buffer.BlockCopy(b, 0, f, 0, 64);
        for (int i = 0, m = Math.Min(64, d.Length - o); i < m; i++) r[4 + o + i] = (byte)(d[o + i] ^ f[i]);
      }
      return r;
    }
    static void Q(uint[] x, int a, int b, int c, int d) {
      unchecked {
        uint t; x[a] += x[b]; t = x[d] ^ x[a]; x[d] = (t << 16) | (t >> 16); x[c] += x[d]; t = x[b] ^ x[c]; x[b] = (t << 12) | (t >> 20);
        x[a] += x[b]; t = x[d] ^ x[a]; x[d] = (t << 8) | (t >> 24); x[c] += x[d]; t = x[b] ^ x[c]; x[b] = (t << 7) | (t >> 25);
      }
    }
  }

  public class Cabeza {
    public static byte[] Hacer(int monitores, bool cursor, int x, int y, int ancho, int alto) {
      return new byte[] { (byte)monitores, (byte)(cursor ? 1 : 0), (byte)(x >> 8), (byte)x, (byte)(y >> 8), (byte)y, (byte)(ancho >> 8), (byte)ancho, (byte)(alto >> 8), (byte)alto };
    }
  }

#if MANDO_PRUEBA
  // Pruebas sin Windows: la pantalla es captura.jpg y la respuesta a la pregunta, permiso.txt
  public class Camara : IDisposable {
    string antes = ""; public bool Oculta;
    public byte[] Cabecera() { return Cabeza.Hacer(2, true, 32768, 32768, 1920, 1080); }
    public byte[] Foto(int mon, int ancho) {
      Oculta = File.Exists(Path.Combine(Pantalla.Dir, "oculta.txt"));
      string f = Path.Combine(Pantalla.Dir, "captura.jpg"), v = mon + " " + ancho + " " + File.GetLastWriteTimeUtc(f).Ticks; if (v == antes) return null;
      antes = v; Servidor.Log("foto " + mon + " " + ancho); byte[] a = Cabecera(), b = File.ReadAllBytes(f), r = new byte[a.Length + b.Length]; a.CopyTo(r, 0); b.CopyTo(r, a.Length); return r;
    }
    public void Dispose() { }
  }
  public static class Sistema {
    public static void Aviso(List<string[]> l) { string s = "aviso"; foreach (string[] x in l) s += " " + x[1]; Servidor.Log(s); }
    public static void Mover(int mon, int x, int y) { Servidor.Log("mover " + mon + " " + x + " " + y); }
    public static bool Preguntar(string nombre, string cod, Func<bool> ido) {
      Servidor.Log("pregunta " + nombre + " " + cod); string f = Path.Combine(Pantalla.Dir, "permiso.txt");
      while (!File.Exists(f)) { if (ido()) { Servidor.Log("se ha ido"); return false; } Thread.Sleep(50); }
      Thread.Sleep(50); string r = File.ReadAllText(f); File.Delete(f); return r == "si";
    }
  }
#else
  public class Camara : IDisposable {
    [DllImport("msvcrt.dll", CallingConvention = CallingConvention.Cdecl)] static extern int memcmp(IntPtr a, IntPtr b, UIntPtr n);
    static readonly ImageCodecInfo jpeg = Array.Find(ImageCodecInfo.GetImageEncoders(), delegate(ImageCodecInfo i) { return i.MimeType == "image/jpeg"; });
    Bitmap uno, dos; Rectangle r; int anchoAntes, cx, cy, n; public bool Oculta;
    public byte[] Cabecera() { return Cabeza.Hacer(n, cx >= 0, Math.Max(0, cx), Math.Max(0, cy), r.Width, r.Height); }
    public byte[] Foto(int mon, int ancho) {
      Sistema.Nitido();
      Oculta = !Sistema.Accesible(); if (Oculta) { anchoAntes = 0; return null; }
      List<Rectangle> l = Sistema.Monitores(); n = l.Count; if (n == 0) { Oculta = true; return null; }
      Rectangle q = l[Math.Max(0, Math.Min(n - 1, mon))];
      bool nuevo = q != r || ancho != anchoAntes || uno == null;
      if (uno == null || q.Size != r.Size) { Soltar(); uno = new Bitmap(q.Width, q.Height, PixelFormat.Format32bppRgb); dos = new Bitmap(q.Width, q.Height, PixelFormat.Format32bppRgb); }
      r = q;
      try { using (Graphics g = Graphics.FromImage(uno)) g.CopyFromScreen(r.X, r.Y, 0, 0, r.Size, CopyPixelOperation.SourceCopy); }
      catch (System.ComponentModel.Win32Exception) { Oculta = true; anchoAntes = 0; return null; } // Windows la acaba de proteger
      Point c = Sistema.Cursor(); int x = -1, y = -1;
      if (r.Contains(c)) { x = (int)((c.X - r.X) * 65535L / Math.Max(1, r.Width - 1)); y = (int)((c.Y - r.Y) * 65535L / Math.Max(1, r.Height - 1)); }
      bool movido = x != cx || y != cy; cx = x; cy = y;
      if (!nuevo && Iguales()) return movido ? Cabecera() : null;
      anchoAntes = ancho; byte[] cab = Cabecera();
      using (MemoryStream m = new MemoryStream()) using (EncoderParameters e = new EncoderParameters(1)) {
        m.Write(cab, 0, cab.Length); e.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 60L);
        if (ancho >= r.Width) uno.Save(m, jpeg, e);
        else using (Bitmap b = new Bitmap(ancho, Math.Max(1, r.Height * ancho / r.Width), PixelFormat.Format24bppRgb)) {
          using (Graphics g = Graphics.FromImage(b)) { g.CompositingMode = CompositingMode.SourceCopy; g.InterpolationMode = InterpolationMode.HighQualityBilinear; g.PixelOffsetMode = PixelOffsetMode.Half; g.DrawImage(uno, 0, 0, b.Width, b.Height); }
          b.Save(m, jpeg, e);
        }
        Bitmap t = uno; uno = dos; dos = t; return m.ToArray();
      }
    }
    bool Iguales() {
      Rectangle t = new Rectangle(0, 0, uno.Width, uno.Height);
      BitmapData a = uno.LockBits(t, ImageLockMode.ReadOnly, PixelFormat.Format32bppRgb), b = dos.LockBits(t, ImageLockMode.ReadOnly, PixelFormat.Format32bppRgb);
      try { return memcmp(a.Scan0, b.Scan0, (UIntPtr)(uint)(a.Stride * t.Height)) == 0; } finally { uno.UnlockBits(a); dos.UnlockBits(b); }
    }
    void Soltar() { if (uno != null) { uno.Dispose(); dos.Dispose(); uno = dos = null; } }
    public void Dispose() { Soltar(); }
  }

  public static class Sistema {
    delegate bool CadaMonitor(IntPtr m, IntPtr dc, IntPtr r, IntPtr x);
    [StructLayout(LayoutKind.Sequential)] struct Lados { public int l, t, r, b; }
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, CadaMonitor f, IntPtr x);
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll")] static extern bool GetCursorPos(out Point p);
    [DllImport("user32.dll", SetLastError = true)] static extern IntPtr OpenInputDesktop(uint f, bool h, uint a);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr d);

    // Pixeles reales, aunque Windows tenga la pantalla ampliada al 125 o 150 %
    public static void Nitido() {
      try { if (SetThreadDpiAwarenessContext((IntPtr)(-4)) == IntPtr.Zero) SetThreadDpiAwarenessContext((IntPtr)(-3)); } catch (EntryPointNotFoundException) { SetProcessDPIAware(); }
    }
    // Falso en la pantalla de bloqueo y en los permisos de administrador: Windows no deja verlos
    public static bool Accesible() { IntPtr d = OpenInputDesktop(0, false, 1); if (d == IntPtr.Zero) return false; CloseDesktop(d); return true; }
    public static List<Rectangle> Monitores() {
      List<Rectangle> l = new List<Rectangle>();
      CadaMonitor f = delegate(IntPtr m, IntPtr dc, IntPtr p, IntPtr x) {
        Lados r = (Lados)Marshal.PtrToStructure(p, typeof(Lados)); Rectangle q = Rectangle.FromLTRB(r.l, r.t, r.r, r.b);
        if (q.X == 0 && q.Y == 0) l.Insert(0, q); else l.Add(q); return true; // el principal, primero
      };
      EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, f, IntPtr.Zero); GC.KeepAlive(f); return l;
    }
    public static Point Cursor() { Point p; return GetCursorPos(out p) ? p : new Point(-100000, -100000); }
    // x, y: de 0 a 65535 dentro de ese monitor
    public static void Mover(int mon, int x, int y) {
      Nitido(); List<Rectangle> l = Monitores(); if (l.Count == 0) return;
      Rectangle r = l[Math.Max(0, Math.Min(l.Count - 1, mon))];
      long px = r.X + (long)x * (r.Width - 1) / 65535 - GetSystemMetrics(76), py = r.Y + (long)y * (r.Height - 1) / 65535 - GetSystemMetrics(77);
      int w = GetSystemMetrics(78), h = GetSystemMetrics(79);
      Servidor.Mouse((int)((px * 65536 + 32768) / w), (int)((py * 65536 + 32768) / h), 0, 0xC001);
    }

    // ---------- ventanas en el ordenador ----------
    class Marco : Form {
      protected override bool ShowWithoutActivation { get { return true; } }
      protected override CreateParams CreateParams { get { CreateParams p = base.CreateParams; p.ExStyle |= 0x08000088; return p; } } // sin foco, siempre encima y fuera de Alt+Tab
    }
    static readonly object ui = new object(); static Control hilo; static Form aviso;
    static readonly Color Fondo = Color.FromArgb(20, 23, 28), Verde = Color.FromArgb(55, 221, 157);
    static void Ventana(MethodInvoker f) {
      lock (ui) {
        if (hilo == null) {
          ManualResetEvent listo = new ManualResetEvent(false);
          Thread t = new Thread(delegate() { Control k = new Control(); k.CreateControl(); IntPtr h = k.Handle; hilo = k; listo.Set(); Application.Run(); });
          t.SetApartmentState(ApartmentState.STA); t.IsBackground = true; t.Start(); listo.WaitOne();
        }
      }
      hilo.BeginInvoke(f);
    }
    static Button Boton(string t, Color f, Color l, int x, int y, int w, int h) {
      Button b = new Button(); b.Text = t; b.BackColor = f; b.ForeColor = l; b.FlatStyle = FlatStyle.Flat; b.FlatAppearance.BorderSize = 0; b.SetBounds(x, y, w, h); return b;
    }
    static Label Letrero(string t, float tam, FontStyle e, int x, int y, int w, int h) {
      Label l = new Label(); l.Text = t; l.Font = new Font("Segoe UI", tam, e); l.SetBounds(x, y, w, h); return l;
    }
    static Button Corta(string t, string id, int x, int y, int w) {
      Button b = Boton(t, Color.FromArgb(240, 80, 60), Color.White, x, y, w, 28); b.Font = new Font("Segoe UI", 10, FontStyle.Bold); b.Click += delegate { Pantalla.Cortar(id); }; return b;
    }
    // Abajo a la derecha: que moviles estan viendo la pantalla, con un boton para cortar cada uno
    public static void Aviso(List<string[]> l) {
      Ventana(delegate() {
        if (aviso == null) {
          aviso = new Marco(); aviso.Text = "Mando PC: pantalla compartida"; aviso.FormBorderStyle = FormBorderStyle.None; aviso.StartPosition = FormStartPosition.Manual;
          aviso.BackColor = Fondo; aviso.ForeColor = Color.White; aviso.ShowInTaskbar = false; aviso.TopMost = true;
        }
        while (aviso.Controls.Count > 0) aviso.Controls[0].Dispose();
        if (l.Count == 0) { aviso.Hide(); return; }
        int y = 6; if (l.Count > 1) { aviso.Controls.Add(Letrero("Est\u00e1n viendo la pantalla:", 10, FontStyle.Bold, 12, 9, 290, 22)); y = 36; }
        foreach (string[] m in l) {
          Label t = Letrero(l.Count > 1 ? m[1] : m[1] + " est\u00e1 viendo la pantalla", 10, FontStyle.Regular, 12, y, 220, 28); t.TextAlign = ContentAlignment.MiddleLeft;
          aviso.Controls.Add(t); aviso.Controls.Add(Corta("Cortar", m[0], 236, y, 76)); y += 34;
        }
        if (l.Count > 1) { aviso.Controls.Add(Corta("Cortar todos", null, 12, y, 300)); y += 34; }
        aviso.ClientSize = new Size(320, y);
        Rectangle a = Screen.PrimaryScreen.WorkingArea; aviso.Location = new Point(a.Right - aviso.Width - 12, a.Bottom - aviso.Height - 12);
        aviso.Show();
      });
    }
    public static bool Preguntar(string nombre, string cod, Func<bool> ido) {
      bool si = false; ManualResetEvent fin = new ManualResetEvent(false);
      Ventana(delegate() {
        Form f = new Form(); f.Text = "Mando PC"; f.FormBorderStyle = FormBorderStyle.FixedDialog; f.MaximizeBox = f.MinimizeBox = false; f.StartPosition = FormStartPosition.CenterScreen;
        f.TopMost = true; f.BackColor = Fondo; f.ForeColor = Color.White; f.ClientSize = new Size(440, 286);
        f.Controls.Add(Letrero("\u00bfDejar que este m\u00f3vil vea la pantalla?", 14, FontStyle.Bold, 20, 16, 400, 30));
        Label n = Letrero(cod, 30, FontStyle.Bold, 20, 52, 400, 58); n.ForeColor = Verde; f.Controls.Add(n);
        f.Controls.Add(Letrero(nombre + ". Comprueba que en el m\u00f3vil sale este mismo n\u00famero. Vale hasta que se desconecte.\n\nResponde con el rat\u00f3n o el teclado del ordenador: el mando est\u00e1 en pausa.", 10, FontStyle.Regular, 22, 114, 400, 106));
        Button no = Boton("No", Color.FromArgb(59, 67, 79), Color.White, 20, 232, 195, 38), ok = Boton("Permitir", Verde, Color.FromArgb(4, 48, 34), 225, 232, 195, 38);
        no.Font = ok.Font = new Font("Segoe UI", 11, FontStyle.Bold); ok.Enabled = false; no.TabIndex = 0; ok.TabIndex = 1;
        no.Click += delegate { f.Close(); }; ok.Click += delegate { si = true; f.Close(); }; f.Controls.Add(no); f.Controls.Add(ok); f.CancelButton = no;
        int pasos = 0; System.Windows.Forms.Timer t = new System.Windows.Forms.Timer(); t.Interval = 250;
        t.Tick += delegate { if (++pasos == 4) ok.Enabled = true; if (pasos > 240 || ido()) f.Close(); }; // un segundo para no aceptar sin querer; un minuto como mucho
        f.FormClosed += delegate { t.Dispose(); fin.Set(); f.Dispose(); }; t.Start(); f.Show(); f.Activate();
      });
      fin.WaitOne(); return si;
    }
  }
#endif
}

#---FIN pantalla.cs---
#---actualizar.ps1---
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

#---FIN actualizar.ps1---
#---elevar.ps1---
# Se ejecuta una sola vez como administrador, con el permiso de Windows que acepta la persona en el ordenador ($quien: su SID).
# Deja en Archivos de programa un ayudante que solo mueve el raton y pulsa teclas, para que el mando valga tambien con programas de administrador.
# El resto de Mando PC (red, paginas y actualizaciones) sigue sin permisos. Si cambia el ayudante, subir el numero de ayudante1.exe aqui y en actualizar.ps1.
$ErrorActionPreference = 'Stop'
$regla = 'Mando PC'
netsh advfirewall firewall delete rule name="$regla" | Out-Null
netsh advfirewall firewall add rule name="$regla" dir=in action=allow protocol=TCP localport=8765 remoteip=localsubnet profile=any | Out-Null
$d = Join-Path $env:ProgramFiles 'MandoPC'; $exe = Join-Path $d 'ayudante1.exe'; $tmp = Join-Path $d 'tmp'
Stop-ScheduledTask -TaskName 'Mando PC' -ErrorAction SilentlyContinue
Get-Process -Name 'ayudante*' -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$d\*" } | Stop-Process -Force
Start-Sleep -Milliseconds 500
if (Test-Path $d) { Remove-Item -Recurse -Force $d }
[void](New-Item -ItemType Directory -Force $tmp)
$env:TEMP = $tmp; $env:TMP = $tmp # se compila en una carpeta que solo puede tocar un administrador
Add-Type -OutputAssembly $exe -OutputType WindowsApplication -ReferencedAssemblies System.Core -TypeDefinition @'
using System; using System.IO; using System.IO.Pipes; using System.Runtime.InteropServices; using System.Security.AccessControl; using System.Security.Principal; using System.Threading;
namespace MandoPC {
  [StructLayout(LayoutKind.Sequential)] struct MouseIn { public int dx, dy; public uint data, flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Sequential)] struct KeyIn { public ushort vk, scan; public uint flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Explicit)] struct Union { [FieldOffset(0)] public MouseIn m; [FieldOffset(0)] public KeyIn k; }
  [StructLayout(LayoutKind.Sequential)] struct Input { public uint type; public Union u; }
  static class Ayudante {
    [DllImport("user32.dll")] static extern uint SendInput(uint n, Input[] i, int size);
    static bool Leer(Stream s, byte[] b, int n) { int o = 0; while (o < n) { int r = s.Read(b, o, n - o); if (r <= 0) return false; o += r; } return true; }
    // Cada mensaje: cuantas ordenes van (1 byte) y, por cada una, cinco numeros: raton 0 o tecla 1, x o tecla, y o codigo, rueda, opciones
    static void Atender(Stream s) {
      byte[] b = new byte[255 * 20];
      while (Leer(s, b, 1)) {
        int n = b[0]; if (n == 0 || !Leer(s, b, n * 20)) return;
        Input[] l = new Input[n];
        for (int i = 0; i < n; i++) {
          int o = i * 20, x = BitConverter.ToInt32(b, o + 4), y = BitConverter.ToInt32(b, o + 8); uint d = BitConverter.ToUInt32(b, o + 12), f = BitConverter.ToUInt32(b, o + 16);
          if (BitConverter.ToInt32(b, o) == 0) { l[i].type = 0; l[i].u.m.dx = x; l[i].u.m.dy = y; l[i].u.m.data = d; l[i].u.m.flags = f; }
          else { l[i].type = 1; l[i].u.k.vk = (ushort)x; l[i].u.k.scan = (ushort)y; l[i].u.k.flags = f; }
        }
        SendInput((uint)n, l, Marshal.SizeOf(typeof(Input)));
      }
    }
    static void Main() {
      SecurityIdentifier yo = WindowsIdentity.GetCurrent().User; bool primero;
      using (Mutex m = new Mutex(true, "Local\\MandoPCAyudante", out primero)) {
        if (!primero) return;
        PipeSecurity p = new PipeSecurity(); // solo esta persona y solo desde este ordenador
        p.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(WellKnownSidType.NetworkSid, null), PipeAccessRights.FullControl, AccessControlType.Deny));
        p.AddAccessRule(new PipeAccessRule(yo, PipeAccessRights.ReadWrite | PipeAccessRights.CreateNewInstance, AccessControlType.Allow));
        while (true) {
          try { using (NamedPipeServerStream s = new NamedPipeServerStream("MandoPC-" + yo.Value, PipeDirection.In, 1, PipeTransmissionMode.Byte, PipeOptions.None, 8192, 8192, p)) { s.WaitForConnection(); Atender(s); } }
          catch (IOException) { Thread.Sleep(500); } catch (UnauthorizedAccessException) { Thread.Sleep(5000); }
        }
      }
    }
  }
}
'@
Remove-Item -Recurse -Force $tmp
$a = New-ScheduledTaskAction -Execute $exe
$t = New-ScheduledTaskTrigger -AtLogOn -User $quien
$p = New-ScheduledTaskPrincipal -UserId $quien -LogonType Interactive -RunLevel Highest
$s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
[void](Register-ScheduledTask -TaskName 'Mando PC' -Description 'Permite usar Mando PC con programas de administrador' -Action $a -Trigger $t -Principal $p -Settings $s -Force)
Start-ScheduledTask -TaskName 'Mando PC'

#---FIN elevar.ps1---
#---desinstalar.ps1---
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { ($_.CommandLine -like '*MandoPC\servidor.ps1*' -or $_.CommandLine -like '*MandoPC\actualizar.ps1*') } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
try { Start-Process cmd.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList '/c netsh advfirewall firewall delete rule name="Mando PC" & schtasks /end /tn "Mando PC" & schtasks /delete /f /tn "Mando PC" & ping -n 3 127.0.0.1 >nul & rd /s /q "%ProgramFiles%\MandoPC"' } catch { }
Remove-Item -ErrorAction SilentlyContinue (Join-Path ([Environment]::GetFolderPath('Startup')) 'Mando PC.lnk'), (Join-Path ([Environment]::GetFolderPath('Startup')) 'Mando PC actualizaciones.lnk'), (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Mando PC.url'), (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Mando PC.lnk'), (Join-Path ([Environment]::GetFolderPath('Programs')) 'Desinstalar Mando PC.lnk')
Set-Location $env:TEMP
Remove-Item -Recurse -Force (Join-Path $env:LOCALAPPDATA 'MandoPC')

#---FIN desinstalar.ps1---
#---mando.html---
<!doctype html><html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover,user-scalable=no,interactive-widget=resizes-visual">
<meta name="apple-mobile-web-app-capable" content="yes"><meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="default"><meta name="theme-color" content="#14171c">
<meta name="apple-mobile-web-app-title" content="Mando PC"><title>Mando PC</title>
<link rel="apple-touch-icon" href="icono.png"><link rel="icon" href="icono.png">
<style>
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
html,body{height:100%;margin:0;background:#14171c;color:#f2f0ea;font:600 16px -apple-system,system-ui,sans-serif;overflow:hidden;overscroll-behavior:none;-webkit-user-select:none;user-select:none;-webkit-touch-callout:none}
#app{position:fixed;top:0;left:0;right:0;height:100dvh;max-width:560px;margin:auto;padding:calc(env(safe-area-inset-top) + 10px) 16px max(env(safe-area-inset-bottom),12px);display:flex;flex-direction:column;gap:12px}
button{touch-action:manipulation;border:0;border-radius:18px;background:#262b33;color:inherit;font:inherit;padding:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:8px}
button:active,button.on{background:#3b434f}
svg{width:30px;height:30px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round;flex:none}
[hidden]{display:none!important}
header{display:flex;gap:12px;height:48px;flex:none}
.tabs{flex:1;display:flex;background:#1d2127;border-radius:16px;padding:4px}
.tabs button{flex:1;background:none;border-radius:12px;color:#a9b0ba}
.tabs button[aria-selected=true]{background:#3b434f;color:#f2f0ea}
#pw,#vp{width:48px;flex:none;border-radius:16px}#pw{color:#ff9d7a}#pw svg,#vp svg{width:24px;height:24px}
#s{position:absolute;left:50%;transform:translateX(-50%);top:calc(env(safe-area-inset-top) + 68px);z-index:2;background:#ff9d7a;color:#14171c;border-radius:12px;padding:8px 16px;font-size:15px;width:max-content;max-width:calc(100% - 32px);text-align:center;text-wrap:balance;pointer-events:none}
#s:empty{display:none}
#simple{flex:1;min-height:0;display:grid;grid-template-columns:repeat(6,1fr);grid-template-rows:1fr 2fr 1fr 1fr;gap:12px}
.w{grid-column:1/-1}.h{grid-column:span 3}.t{grid-column:span 2}
.p{background:#f2b84b;color:#14171c;font-size:20px}.p:active{background:#d99f33}.p svg{width:72px;height:72px;fill:currentColor}
#raton{flex:1;min-height:0;display:flex;flex-direction:column;gap:10px}
.pad{flex:1;min-height:0;display:flex;background:#1d2127;border-radius:18px;overflow:hidden}
#pad{flex:1;touch-action:none;display:grid;place-items:center;color:#7f8894;font-weight:500;font-size:15px}
#scr{width:48px;touch-action:none;display:grid;place-items:center;padding:20px 0}
#scr i{width:5px;height:100%;border-radius:3px;background:#4a5462}#scr.on i{background:#f2b84b}
/* apartado Pantalla: solo la imagen, de lado a lado, y debajo teclado y pantalla completa. Sin teclas rapidas */
#pan{flex:1;min-height:0;display:flex;margin:0 -16px;position:relative}
#vis{flex:1;min-width:0;position:relative;overflow:hidden;touch-action:none}
#cv{position:absolute;left:0;top:0;transform-origin:0 0}
#cur{position:absolute;left:0;top:0;width:22px;height:22px;margin:-2px 0 0 -4px;fill:#fff;stroke:#000;stroke-width:1.5;pointer-events:none}
#aro{position:absolute;width:56px;height:56px;margin:-28px 0 0 -28px;border-radius:50%;border:3px solid #37dd9d;pointer-events:none}
#vm{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:14px;padding:18px;text-align:center;overflow:auto}
#vm p{margin:0;max-width:340px;line-height:1.4;font-weight:500}#vm b{font-size:44px;letter-spacing:.12em;line-height:1}#vm button{height:50px;flex:none;padding:0 24px}
.ver .pad,.ver .mb,.ver .win,.ver #keys,#raton:not(.ver) #pan,#ful,#mon,#raton:not(.ver) #kb span,#ful .menos,.gc #ful .mas,.ver:not(.con) #kb,.ver:not(.con) #mon,.ver:not(.con) .bar{display:none}
.ver #ful,.ver #mon.hay,.gc #ful .menos{display:flex}
#ful,#mon,.ver #kb{width:auto;flex:1;border-radius:13px;flex-direction:row;font-size:15px;white-space:nowrap}#ful svg,#mon svg,.ver #kb svg{width:22px;height:22px}#mon{flex:none;padding:0 16px}#ful{flex:1.5}@media(max-width:350px){#ful,.ver #kb{font-size:13px}#mon{padding:0 12px}}
.kbd #ful{display:none}.kbd .ver #kb span{display:none}.gc.gc .kbd #ful{display:flex}.gc .kbd #kb{flex:none;width:58px}
/* pantalla completa. gc: esta puesta; gr: se ve en grande, con un solo boton, el del teclado; rot: el movil sigue de pie y se gira la pagina.
   Al abrir el teclado aparece el de salir. El boton va en la esquina, donde no estan ni la isla ni la barra de inicio del iPhone */
html.gr[data-t]{background:#000}.gr #bg,.gr header{display:none}
html.gr #app{max-width:none;padding:0}.gr #pan{margin:0}.gr #s{top:16px}
html.gr.rot #app{right:auto;width:100dvh;height:100vw;margin:0;transform-origin:0 0;transform:translateX(100vw) rotate(90deg)}
.gr .ver .bar{display:flex!important;position:absolute;right:16px;bottom:20px;z-index:2;flex-direction:column-reverse;height:auto}.gr .kbd .bar{bottom:8px}
.gr .bar>button{width:44px!important;height:44px;flex:none!important;padding:0!important}.gr .bar span,.gr body:not(.kbd) .con #ful,.gr body:not(.kbd) #mon.mon{display:none}
.mb{display:flex;gap:10px;height:60px;flex:none}.mb button{flex:1;touch-action:none;font-size:15px}
.bar{display:flex;gap:10px;height:46px;flex:none}
#keys{flex:1;min-width:0;display:flex;gap:8px;overflow-x:auto;scrollbar-width:none;-webkit-overflow-scrolling:touch}
#keys::-webkit-scrollbar{display:none}
#keys button{touch-action:pan-x;flex:none;padding:0 14px;border-radius:13px;font-size:clamp(12px,3.8vw,16px);white-space:nowrap}
#keys button.fx{width:calc((100% - 46px)/5);padding:0}
#keys .kw,.kbd .win{display:none}.kbd #keys .kw{display:flex}
.win{display:flex;gap:10px;height:62px;flex:none}.win button{flex:1;min-width:0;gap:5px;border-radius:14px;font-size:clamp(11px,3.3vw,14px);line-height:1.1;letter-spacing:-.01em;white-space:nowrap}@media(max-width:350px){.win button{white-space:normal}}.win svg{width:22px;height:22px}
#raton{position:relative}
#cross{position:absolute;right:0;bottom:var(--cb,130px);z-index:2;width:216px;height:216px;padding:12px;background:#2e343e;border-radius:22px;box-shadow:0 10px 34px #000b;display:grid;grid-template-columns:repeat(3,1fr);grid-template-rows:repeat(3,1fr);gap:6px}
#cross button{background:#454e5b;border-radius:14px}#cross button:active{background:#f2b84b;color:#14171c}
#cross :nth-child(1){grid-area:1/2}#cross :nth-child(2){grid-area:2/1}#cross :nth-child(3){grid-area:2/3}#cross :nth-child(4){grid-area:3/2}
#keys button.arm{background:#f2b84b;color:#14171c}
#keys svg{width:20px;height:20px}
#kb{width:clamp(48px,14vw,58px);border-radius:13px;flex:none}#kb.on{background:#f2b84b;color:#14171c}#kb svg{width:26px;height:26px}
#f{position:absolute;bottom:0;left:16px;width:1px;height:1px;overflow:hidden;opacity:0;margin:0}
#in{font-size:16px;width:1px;height:1px;border:0;padding:0;-webkit-user-select:text;user-select:text}
.kbd header{display:none}.kbd #app{padding-bottom:8px;gap:8px}.kbd #raton{gap:8px}.kbd .mb{height:44px}
.kbd #s{top:calc(env(safe-area-inset-top) + 16px)}
#ov{position:fixed;inset:0;z-index:3;background:#000a;display:flex;align-items:flex-end;justify-content:center}
#sh{width:100%;max-width:560px;background:#1d2127;border-radius:24px 24px 0 0;padding:22px 16px calc(env(safe-area-inset-bottom) + 16px);display:grid;gap:10px;grid-template-columns:1fr 1fr}
#sh h2{grid-column:1/-1;margin:0 0 4px;font-size:18px;text-align:center}#sh p{grid-column:1/-1;margin:0 0 4px;text-align:center;color:#b9c0c9;font-weight:400;font-size:15px}
#sh button{height:56px}#sh .f{grid-column:1/-1}.red{background:#ff9d7a!important;color:#14171c}
.sp{grid-column:1/-1;display:flex;align-items:center;gap:8px;margin-top:8px;font-size:15px}.sp span{flex:1}.sp button{height:44px!important;padding:0 14px;border-radius:12px}.sp .on{background:#f2b84b;color:#14171c}
@media(orientation:landscape) and (max-height:480px){#simple{grid-template-rows:1fr 1.4fr 1fr}#simple button{flex-direction:row}#simple .w:first-child{grid-column:span 2}#simple .p{grid-column:span 4}#simple .p svg{width:40px;height:40px}.mb{height:44px}#simple{grid-template-rows:1fr 1fr 1fr}}

/* comun a los tres */
[data-t] #app{background:none}
html[data-t]{background:var(--base)}[data-t] body{background:none;color:var(--fg)}#bg{position:fixed;top:0;left:0;right:0;height:100%;background:var(--bg)}#bg::after{content:"";position:absolute;top:0;left:0;right:0;height:calc(env(safe-area-inset-top)*1.25);background:linear-gradient(var(--bar),transparent)}
[data-t] button{background:var(--b);box-shadow:var(--bs);color:var(--fg)}
[data-t] button:active,[data-t] .mb button.on{background:var(--ba)}
[data-t] .tabs{background:var(--pan);box-shadow:var(--ps)}
[data-t] .tabs button{background:none;box-shadow:none;color:var(--mut)}
[data-t] .tabs button[aria-selected=true]{background:var(--sel);color:var(--self);box-shadow:var(--ss)}
[data-t] #pw{color:var(--pw)}[data-t] #vp[aria-pressed=true]{background:var(--ac);color:var(--acf)}
[data-t] .pad{background:var(--pan);box-shadow:var(--ps)}
[data-t] #pad{color:var(--mut)}[data-t] #scr i{background:var(--line)}[data-t] #scr.on i{background:var(--ac)}
[data-t] #keys{margin:-14px 0;padding:14px 0}[data-t] #keys button.fx{width:calc((100% - 46px)/5)}
[data-t] #keys button.arm,[data-t] #kb.on,[data-t] .sp .on{background:var(--ac);color:var(--acf)}
[data-t] #sh,[data-t] #cross{background:var(--sheet);color:var(--fg)}[data-t] #sh p{color:var(--mut)}
#sh{max-height:100%;overflow-y:auto}.sp button{gap:6px;flex-direction:row}.sp i{width:16px;height:16px;border-radius:50%;box-shadow:0 0 0 2px #ffffffb0}
[data-t] .red{background:#f0503c!important;color:#fff}
[data-t] #simple .p{background:var(--play);color:var(--playf);box-shadow:var(--pls);position:relative;overflow:hidden;aspect-ratio:1;height:100%;max-width:100%;justify-self:center;border-radius:50%;font-size:18px}
[data-t] #simple .p:active{transform:scale(.97);filter:brightness(1.06)}
[data-t] #simple .p::before{content:"";position:absolute;left:14%;right:14%;top:3%;height:42%;border-radius:50%;background:linear-gradient(#fff,#fff0);opacity:var(--gl)}
[data-t] #simple .p>*{position:relative}
/* 1 Aurora */
[data-t=aurora]{--base:#04221f;--bar:#0000;--bg:radial-gradient(95% 44% at 12% 14%,#14b27d 0,#14b27d00 100%),radial-gradient(80% 38% at 98% 44%,#187f9c 0,#187f9c00 100%),radial-gradient(105% 40% at 30% 100%,#0f9a6c 0,#0f9a6c00 100%),#04221f;--fg:#f0fffb;--mut:#b9dccb;
--b:linear-gradient(160deg,#ffffff38,#ffffff14);--ba:#ffffff4a;--bs:inset 0 1px 0 #ffffff66,inset 0 0 0 1px #ffffff1f,0 8px 22px #00101f55;
--pan:#04142640;--ps:inset 0 0 0 1px #ffffff26,inset 0 2px 14px #00101f55;--sel:linear-gradient(160deg,#ffffff4d,#ffffff26);--self:#fff;--ss:inset 0 1px 0 #ffffff80;--pw:#ffb39e;--line:#ffffff4d;--ac:#86f5b0;--acf:#06302b;--sheet:#0c3a2d;
--play:linear-gradient(155deg,#b6ffd9,#37dd9d 50%,#11a08f);--playf:#043022;--pls:0 0 60px #45ea9580,0 14px 34px #00101f66,inset 0 -10px 26px #067a5566;--gl:.55}
/* 2 Perla */
[data-t=perla]{--base:#f3f4f9;--bar:#24304d80;--bg:radial-gradient(70% 34% at 8% 12%,#cfe6ff 0,#cfe6ff00 100%),radial-gradient(80% 36% at 100% 38%,#ffdbe8 0,#ffdbe800 100%),radial-gradient(90% 36% at 10% 90%,#d3f5e6 0,#d3f5e600 100%),#f3f4f9;--fg:#24304d;--mut:#5b6785;
--b:linear-gradient(#fffffff5,#ffffffb8);--ba:#dfe7f8;--bs:inset 0 1px 0 #fff,0 0 0 1px #ffffffcc,0 8px 20px #5a6a9a2b;
--pan:#ffffff80;--ps:inset 0 2px 10px #5a6a9a26,0 0 0 1px #ffffffb3;--sel:#fff;--self:#24304d;--ss:0 3px 10px #5a6a9a38;--pw:#e0533f;--line:#a9b5d1;--ac:#2f6bff;--acf:#fff;--sheet:#f6f8fd;
--play:linear-gradient(155deg,#7fb4ff,#2f6bff 55%,#1d47d1);--playf:#fff;--pls:0 16px 36px #2f6bff66,inset 0 -10px 24px #0d2fa366;--gl:.6}
/* 3 Rosa */
[data-t=rosa]{--base:#ffe6ef;--bar:#7a1f4f80;--bg:radial-gradient(80% 36% at 8% 12%,#ffb8d2 0,#ffb8d200 100%),radial-gradient(80% 36% at 100% 40%,#ffd3c4 0,#ffd3c400 100%),radial-gradient(95% 38% at 12% 96%,#f3c4ee 0,#f3c4ee00 100%),#ffe6ef;--fg:#6b1d45;--mut:#8f4369;
--b:linear-gradient(#ffffffe6,#ffffff94);--ba:#ffd0e1;--bs:inset 0 1px 0 #fff,0 0 0 1px #ffffffa6,0 8px 20px #b03a7029;
--pan:#ffffff70;--ps:inset 0 2px 10px #b03a7024,0 0 0 1px #ffffffa6;--sel:#fff;--self:#b3245f;--ss:0 3px 10px #b03a7038;--pw:#c42a5c;--line:#e08fb2;--ac:#d92c74;--acf:#fff;--sheet:#fff0f5;
--play:linear-gradient(155deg,#ffa6c9,#f0568f 55%,#d42a74);--playf:#fff;--pls:0 0 48px #ff8fb980,0 16px 34px #d42a7459,inset 0 -10px 24px #a8145066;--gl:.65}
@media(orientation:landscape) and (max-height:480px){[data-t] #simple .p{aspect-ratio:auto;width:100%;border-radius:22px}[data-t] #simple .p::before{display:none}}
/* sombra corta en la tira: la larga se veia recortada en un rectangulo */
[data-t] #keys button{box-shadow:inset 0 1px 0 #ffffff59,inset 0 0 0 1px #ffffff1f,0 3px 7px #00101f26}
/* iPhone que corta por abajo */
.corto #app{padding-bottom:6px}.corto #sh{padding-bottom:14px}
.corto #bg::before{content:"";position:absolute;left:0;right:0;bottom:0;height:110px;background:linear-gradient(transparent,var(--base))}

</style><script>try{document.documentElement.dataset.t=localStorage.getItem('tema')}catch(e){}if(!/^(aurora|perla|rosa)$/.test(document.documentElement.dataset.t))document.documentElement.dataset.t='aurora'</script></head><body><div id="bg"></div><div id="sat" style="position:fixed;top:0;width:0;height:env(safe-area-inset-top);visibility:hidden"></div><div id="app">
<header><button id="vp" aria-label="Ver la pantalla del ordenador"><svg viewBox="0 0 24 24"><path d="M3 4h18v12H3zM8 20h8M12 16v4"/></svg></button><div class="tabs" role="tablist"><button role="tab" data-v="simple">Vídeo</button><button role="tab" data-v="raton">Ratón</button></div>
<button id="pw" aria-label="Apagar y otras opciones"><svg viewBox="0 0 24 24"><path d="M12 3v9M6.3 6.8a8 8 0 1 0 11.4 0"/></svg></button></header>
<div id="s" role="status"></div>
<div id="simple">
<button class="w" data-k="70"><svg viewBox="0 0 24 24"><path d="M4 9V4h5M15 4h5v5M20 15v5h-5M9 20H4v-5"/></svg>Pantalla completa</button>
<button class="w p" data-k="32"><svg viewBox="0 0 24 24"><path d="M3 5l9 7-9 7zM16 5v14M20 5v14"/></svg>Play / Pausa</button>
<button class="h" data-k="37" data-r><svg viewBox="0 0 24 24"><path d="M11 6l-6 6 6 6M19 6l-6 6 6 6"/></svg>Atrasar</button>
<button class="h" data-k="39" data-r><svg viewBox="0 0 24 24"><path d="M5 6l6 6-6 6M13 6l6 6-6 6"/></svg>Adelantar</button>
<button class="t" data-k="174" data-r><svg viewBox="0 0 24 24"><path d="M5 12h14"/></svg>Bajar</button>
<button class="t" data-k="173"><svg viewBox="0 0 24 24"><path d="M4 9v6h4l5 4V5L8 9zM17 9l5 6M22 9l-5 6"/></svg>Silencio</button>
<button class="t" data-k="175" data-r><svg viewBox="0 0 24 24"><path d="M5 12h14M12 5v14"/></svg>Subir</button></div>
<div id="raton" hidden><div class="pad"><div id="pad"><span id="hint">Desliza para mover, toca para hacer clic</span></div><div id="scr" aria-label="Scroll"><i></i></div></div>
<div id="pan"><div id="vis"><canvas id="cv" hidden></canvas><svg id="cur" viewBox="0 0 24 24" hidden><path d="M4 2l15 12-7 .8L8.5 21z"/></svg><div id="aro" hidden></div><div id="vm"></div></div></div>
<div class="mb"><button data-b="0" aria-label="Clic izquierdo"></button><button data-b="1" aria-label="Clic derecho"></button></div>
<div class="bar"><div id="keys"></div><button id="mon" class="mon" aria-label="Cambiar de monitor"><svg viewBox="0 0 24 24"><path d="M2 6h13v9H2zM18 9h4v9H9M6 19h5"/></svg></button><button id="kb" aria-label="Teclado"><svg viewBox="0 0 24 24"><rect x="2" y="6" width="20" height="12" rx="2"/><path d="M6 10h.01M10 10h.01M14 10h.01M18 10h.01M7 14h10"/></svg><span>Teclado</span></button><button id="ful" aria-label="Pantalla completa"><svg class="mas" viewBox="0 0 24 24"><path d="M4 9V4h5M15 4h5v5M20 15v5h-5M9 20H4v-5"/></svg><svg class="menos" viewBox="0 0 24 24"><path d="M9 4v5H4M20 9h-5V4M15 20v-5h5M4 15h5v5"/></svg><span id="fut">Pantalla completa</span></button></div>
<div class="win" id="win"></div><div id="cross" role="group" aria-label="Flechas" hidden></div>
<form id="f"><input id="in" type="text" aria-label="Escribir en el ordenador" autocapitalize="off" autocorrect="off" autocomplete="off" spellcheck="false" enterkeyhint="enter"></form></div></div>
<div id="ov" hidden><div id="sh" role="dialog" aria-modal="true"></div></div>
<script>
var $=function(i){return document.getElementById(i)},all=function(q){return document.querySelectorAll(q)};
function get(k,d){try{return localStorage.getItem(k)||d}catch(e){return d}}
function put(k,v){try{localStorage.setItem(k,v)}catch(e){}}
// ---- conexion ----
var ver='',ws,alive=0,retry,note;
function say(t,ms){clearTimeout(note);$('s').textContent=t;if(ms)note=setTimeout(function(){$('s').textContent=ws&&ws.readyState==1?'':'No encuentro el ordenador'},ms)}
function open_(){clearTimeout(retry);if(ws){ws.onclose=ws.onmessage=ws.onopen=null;try{ws.close()}catch(e){}}
 var w=ws=new WebSocket('ws://'+location.host+location.pathname.replace(/[^\/]*$/,'')+'ws');
 var to=setTimeout(function(){if(w.readyState!=1&&w==ws)fail()},4000);
 w.onopen=function(){clearTimeout(to);alive=Date.now();say('');w.send('h')};
 w.onmessage=function(e){alive=Date.now();if(e.data[0]=='h'&&e.data!='hib'){if(ver&&ver!=e.data)location.reload();ver=e.data}if(e.data=='nohib')say('La hibernación está desactivada en este ordenador',4000);if(e.data=='w')say('Acéptalo con el ratón o el teclado del ordenador',3000);if(e.data=='ok')say('Hecho',2000)};
 w.onclose=function(){clearTimeout(to);fail()}}
function fail(){say('No encuentro el ordenador');clearTimeout(retry);retry=setTimeout(open_,1500)}
function tx(m){if(ws&&ws.readyState==1){ws.send(m);return true}return false}
function ping(){if(document.hidden||!tx('h'))return;var t=Date.now();setTimeout(function(){if(!document.hidden&&alive<t)open_()},2500)}
setInterval(ping,5000);
document.addEventListener('visibilitychange',function(){if(document.hidden)return;if(!ws||ws.readyState!=1)open_();else ping()});
open_();
// ---- pestañas ----
function view(v){put('v',v);$('simple').hidden=v!='simple';$('raton').hidden=v=='simple';$('raton').classList.toggle('ver',v=='pantalla');if(v!='pantalla')chica(null);modo();$('vp').setAttribute('aria-pressed',v=='pantalla');if(window.vis)pantalla();all('.tabs button').forEach(function(b){b.setAttribute('aria-selected',b.dataset.v==v)})}
all('.tabs button').forEach(function(b){b.onclick=function(){view(b.dataset.v)}});view(get('v','simple'));
// El icono abre Pantalla y, si ya se esta viendo, desconecta. El margen es para que un doble toque al entrar no desconecte
var abierta=0;
$('vp').onclick=function(){if(get('v','')!='pantalla'){abierta=Date.now();view('pantalla')}else if(kses&&vw&&vw.readyState==1&&Date.now()-abierta>1000){kses='';put('mk','');vw.send('f');vmsg('Desconectando…')}};
// ---- pantalla completa ----
// full: true o false si se ha pulsado el boton; null, lo que toque segun como este el movil
// iPhone no deja girar la pantalla desde una pagina: si sigue de pie, se gira la pagina (rot). En Android se pide el giro de verdad
var full,tumbado;
function modo(){var l=innerWidth>innerHeight,h=document.documentElement.classList;
 if(l!==tumbado){tumbado=l;if(!l||full===false)full=null}
 var k=document.body.classList.contains('kbd'),g=$('raton').classList.contains('ver')&&(full===true||full!==false&&l&&innerHeight<=480);
 h.toggle('gc',g);$('fut').textContent=g?'Salir':'Pantalla completa';$('ful').setAttribute('aria-label',g?'Salir de pantalla completa':'Pantalla completa');
 if(!l&&k)g=false; // de pie, el teclado del movil saldria de lado: se endereza mientras se escribe
 h.toggle('gr',g);h.toggle('rot',g&&!l)}
function chica(v){full=v;if(document.fullscreenElement)document.exitFullscreen().catch(function(){})}
$('ful').onclick=function(){if(document.documentElement.classList.contains('gc')){inp.blur();chica(false)}else{full=true;
  if(/Android/.test(navigator.userAgent)&&document.documentElement.requestFullscreen)document.documentElement.requestFullscreen().then(function(){return screen.orientation.lock('landscape')}).catch(function(){})}modo()};
document.addEventListener('fullscreenchange',function(){if(!document.fullscreenElement&&full){full=null;modo()}});
// ---- simple (mantener pulsado repite volumen y avance) ----
function press(b,f,rp){var t,rep=false,stop=function(){clearTimeout(t)};
 b.addEventListener('pointerdown',function(){rep=false;if(rp)t=setTimeout(function g(){rep=true;f();t=setTimeout(g,140)},450)});
 ['pointerup','pointercancel','pointerleave'].forEach(function(e){b.addEventListener(e,stop)});
 b.addEventListener('contextmenu',function(e){e.preventDefault()});
 b.onclick=function(){if(!rep)f();rep=false}}
all('#simple button').forEach(function(b){press(b,function(){tx('k'+b.dataset.k+',0')},'r'in b.dataset)});
// ---- teclas rapidas ----
var mods=0;
function arm(m){mods=m;all('#keys [data-m]').forEach(function(b){b.classList.toggle('arm',!!(mods&b.dataset.m))})}
function key(vk,m){tx('k'+vk+','+((m||0)|mods));arm(0);clean()}
var ar=function(d){return '<svg viewBox="0 0 24 24"><path d="'+d+'"/></svg>'};
var W=[['Cambiar ventana',9,2,'M8 8V4h13v11h-5M3 8h13v12H3z'],['Escritorio',68,8,'M3 4h18v12H3zM8 20h8M12 16v4'],['Cerrar ventana',115,2,'M3 4h18v16H3zM9 9l6 6M15 9l-6 6']];
[['Win',91,0,8],['Ctrl',0,0,1],['Alt',0,0,2],['Tab',9],['Enter',13],['Esc',27],[ar('M12 20V4M5 11l7-7 7 7'),'x'],['Copiar',67,1],['Pegar',86,1]].concat(W.map(function(w){return [w[0],w[1],w[2]]})).forEach(function(d,i){
 var b=document.createElement('button'),lp,did=false;b.innerHTML=d[0];if(d[3])b.dataset.m=d[3];if(i<5)b.className='fx';if(i>8)b.className='kw';
 $('keys').appendChild(b);b.addEventListener('contextmenu',function(e){e.preventDefault()});
 if(d[1]=='x'){b.id='arr';b.setAttribute('aria-label','Flechas');b.onclick=function(){cross($('cross').hidden)};return}
 if(d[3]==8){b.addEventListener('pointerdown',function(){did=false;lp=setTimeout(function(){did=true;arm(mods^8)},450)});['pointerup','pointercancel','pointerleave'].forEach(function(e){b.addEventListener(e,function(){clearTimeout(lp)})})}
 b.onclick=function(){if(did){did=false;return}if(d[3]==8){if(mods&8)arm(mods^8);else key(91)}else if(d[3])arm(mods^d[3]);else key(d[1],d[2])}});
W.forEach(function(w){var b=document.createElement('button');b.innerHTML=ar(w[3])+w[0];b.onclick=function(){key(w[1],w[2])};$('win').appendChild(b)});
// ---- cruz de flechas: se cierra al tocar fuera ----
function cross(on){if(on)$('raton').style.setProperty('--cb',($('raton').getBoundingClientRect().bottom-$('keys').getBoundingClientRect().top+10)+'px');$('cross').hidden=!on;$('arr').classList.toggle('arm',on)}
[['Arriba',38,'M12 20V4M5 11l7-7 7 7'],['Izquierda',37,'M20 12H4M11 5l-7 7 7 7'],['Derecha',39,'M4 12h16M13 5l7 7-7 7'],['Abajo',40,'M12 4v16M5 13l7 7 7-7']].forEach(function(d){
 var b=document.createElement('button');b.innerHTML=ar(d[2]);b.setAttribute('aria-label',d[0]);press(b,function(){key(d[1])},true);$('cross').appendChild(b)});
document.addEventListener('pointerdown',function(e){if(!$('cross').hidden&&!e.target.closest('#cross,#arr'))cross(false)},true);
// ---- teclado: compara lo escrito y manda solo la diferencia ----
var inp=$('in'),Z='\u200b\u200b',prev=[];
function clean(){inp.value=Z;prev=[];try{if(document.activeElement==inp)inp.setSelectionRange(2,2)}catch(e){}}
clean();
inp.addEventListener('input',function(){var v=inp.value;
 if(v.indexOf(Z)!=0){var had=prev.length,left=Array.from(v.replace(/\u200b/g,''));if(!left.length){if(mods)key(8);else{tx('b'+(had||1));clean()}return}v=Z+left.join('')}
 var now=Array.from(v.slice(2)),i=0;
 if(mods&&now.length>prev.length){tx('x'+mods+','+now[now.length-1]);arm(0);clean();return}
 while(i<now.length&&i<prev.length&&now[i]==prev[i])i++;
 if(prev.length>i)tx('b'+(prev.length-i));
 for(var j=i;j<now.length;j+=1000)tx('t'+now.slice(j,j+1000).join(''));
 prev=now;if(prev.length>400)clean()});
$('f').addEventListener('submit',function(e){e.preventDefault();key(13)});
document.addEventListener('mousedown',function(e){if(e.target!=inp)e.preventDefault()});
$('kb').onclick=function(){if(document.activeElement==inp)inp.blur();else{clean();inp.focus({preventScroll:true})}};
inp.onfocus=function(){document.body.classList.add('kbd');$('kb').classList.add('on');fit()};
inp.onblur=function(){document.body.classList.remove('kbd');$('kb').classList.remove('on');arm(0);fit()};
var vv=window.visualViewport;
// iOS, abierto desde la pantalla de inicio, a veces da menos altura que la pantalla y corta lo que pase de ahi.
// En ese caso la barra de inicio del iPhone ya queda fuera, y no hay que dejarle hueco.
function corto(){return navigator.standalone===true&&innerHeight>innerWidth&&$('sat').offsetHeight>0&&innerHeight<Math.max(screen.width,screen.height)-20}
function fit(){var a=$('app').style,k=document.body.classList.contains('kbd');cross(false);modo();
 if(vv&&k){a.height=vv.height+'px';a.top=vv.offsetTop+'px'}else{a.height='';a.top=''}
 document.documentElement.classList.toggle('corto',corto())}
fit();window.addEventListener('resize',fit);
if(vv){vv.addEventListener('resize',fit);vv.addEventListener('scroll',fit)}
// ---- panel tactil ----
var speed=+get('sp','1.5'),pad=$('pad'),P=null,ax=0,ay=0,raf=0,lastTap=0;
function flush(){raf=0;var x=Math.trunc(ax),y=Math.trunc(ay);if(x||y){tx('m'+x+','+y);ax-=x;ay-=y}}
pad.addEventListener('pointerdown',function(e){e.preventDefault();if(P)return;try{pad.setPointerCapture(e.pointerId)}catch(_){}
 $('hint').hidden=true;P={id:e.pointerId,x:e.clientX,y:e.clientY,sx:e.clientX,sy:e.clientY,t:e.timeStamp,t0:e.timeStamp,mv:false,dr:e.timeStamp-lastTap<280}});
pad.addEventListener('pointermove',function(e){if(!P||e.pointerId!=P.id)return;
 if(!P.mv){if(Math.hypot(e.clientX-P.sx,e.clientY-P.sy)<6)return;P.mv=true;if(P.dr)tx('d0');P.x=e.clientX;P.y=e.clientY;P.t=e.timeStamp;return}
 var dx=e.clientX-P.x,dy=e.clientY-P.y,v=Math.hypot(dx,dy)/Math.max(4,e.timeStamp-P.t),g=speed*(1+Math.min(v,2.5)*.6);
 ax+=dx*g;ay+=dy*g;P.x=e.clientX;P.y=e.clientY;P.t=e.timeStamp;if(!raf)raf=requestAnimationFrame(flush)});
function end(e){if(!P||e.pointerId!=P.id)return;var q=P;P=null;flush();
 if(q.mv){if(q.dr)tx('u0');lastTap=0}else if(e.type=='pointerup'&&e.timeStamp-q.t0<300){click(0);lastTap=e.timeStamp}}
pad.addEventListener('pointerup',end);pad.addEventListener('pointercancel',end);
function click(b){tx('c'+b+','+mods);arm(0);clean()}
all('.mb button').forEach(function(b){var n=b.dataset.b,m=0,id=null;
 b.addEventListener('pointerdown',function(e){e.preventDefault();if(id!==null)return;id=e.pointerId;try{b.setPointerCapture(id)}catch(_){}b.classList.add('on');m=mods;if(!m)tx('d'+n)});
 var up=function(e){if(e.pointerId!==id)return;id=null;b.classList.remove('on');if(m){if(e.type=='pointerup')click(n)}else{tx('u'+n);clean()}};
 b.addEventListener('pointerup',up);b.addEventListener('pointercancel',up);b.addEventListener('contextmenu',function(e){e.preventDefault()})});
// ---- franja de scroll: dedo arriba, sube ----
var scr=$('scr'),S=null;
scr.addEventListener('pointerdown',function(e){e.preventDefault();if(S)return;S={id:e.pointerId,y:e.clientY,a:0};try{scr.setPointerCapture(S.id)}catch(_){}scr.classList.add('on')});
scr.addEventListener('pointermove',function(e){if(!S||e.pointerId!=S.id)return;S.a+=(S.y-e.clientY)*5;S.y=e.clientY;var n=Math.trunc(S.a/40)*40;if(n){tx('s'+n);S.a-=n}});
['pointerup','pointercancel'].forEach(function(t){scr.addEventListener(t,function(e){if(S&&e.pointerId==S.id){S=null;scr.classList.remove('on')}})});
[pad,scr,$('vis')].concat([].slice.call(all('.mb button'))).forEach(function(x){x.addEventListener('touchstart',function(e){if(!e.target.closest('#vm'))e.preventDefault()},{passive:false})});
// ---- pantalla: permiso y clave ----
// Sin https el navegador no da cifrado, asi que va aqui: SHA-256, Diffie-Hellman (RFC 3526, grupo 14) y ChaCha20 (RFC 8439)
function sha(s){var K=[],H=[],n=2,i,j,w=[],b=[],x;function fr(v){return(v-Math.floor(v))*4294967296|0}
 for(;K.length<64;n++){for(j=2,x=true;j*j<=n;j++)if(n%j==0){x=false;break}if(x){if(H.length<8)H.push(fr(Math.sqrt(n)));K.push(fr(Math.cbrt(n)))}}
 for(i=0;i<s.length;i++)b.push(s.charCodeAt(i));b.push(128);while(b.length%64!=56)b.push(0);b.push(0,0,0,0);for(i=24;i>=0;i-=8)b.push(s.length*8>>>i&255);
 function R(v,c){return v>>>c|v<<32-c}
 for(i=0;i<b.length;i+=64){for(j=0;j<16;j++)w[j]=b[i+j*4]<<24|b[i+j*4+1]<<16|b[i+j*4+2]<<8|b[i+j*4+3];
  for(;j<64;j++)w[j]=w[j-16]+w[j-7]+(R(w[j-15],7)^R(w[j-15],18)^w[j-15]>>>3)+(R(w[j-2],17)^R(w[j-2],19)^w[j-2]>>>10)|0;
  var h=H.slice();for(j=0;j<64;j++){var t=h[7]+(R(h[4],6)^R(h[4],11)^R(h[4],25))+(h[4]&h[5]^~h[4]&h[6])+K[j]+w[j]|0,u=(R(h[0],2)^R(h[0],13)^R(h[0],22))+(h[0]&h[1]^h[0]&h[2]^h[1]&h[2])|0;h=[t+u|0,h[0],h[1],h[2],h[3]+t|0,h[4],h[5],h[6]]}
  for(j=0;j<8;j++)H[j]=H[j]+h[j]|0}
 return H.map(function(v){return('0000000'+(v>>>0).toString(16)).slice(-8)}).join('')}
var DP='FFFFFFFFFFFFFFFFC90FDAA22168C234C4C6628B80DC1CD129024E088A67CC74020BBEA63B139B22514A08798E3404DDEF9519B3CD3A431B302B0A6DF25F14374FE1356D6D51C245E485B576625E7EC6F44C42E9A637ED6B0BFF5CB6F406B7EDEE386BFB5A899FA5AE9F24117C4B1FE649286651ECE45B3DC2007CB8A163BF0598DA48361C55D39A69163FA8FD24CF5F83655D23DCA3AD961C62F356208552BB9ED529077096966D670C354E4ABC9804F1746C08CA18217C32905E462E36CE3BE39E772C180E86039B2783A2EC07A28FB5C55DF06F4C52C9DE2BCBF6955817183995497CEA956AE515D2261898FA051015728E5A8AACAA68FFFFFFFFFFFFFFFF';
function elev(b,e){var m=BigInt('0x'+DP),r=BigInt(1),u=BigInt(1),z=BigInt(0);while(e>z){if(e&u)r=r*b%m;b=b*b%m;e>>=u}return r}
function azar(n){return Array.from(crypto.getRandomValues(new Uint8Array(n))).map(function(x){return('0'+x.toString(16)).slice(-2)}).join('')}
function descifra(kh,buf){var d=new Uint8Array(buf),v=new DataView(buf),e=new Uint32Array(16),x=new Uint32Array(16),f=new Uint8Array(x.buffer),n=d.length,i,o,a,b,c,g,r;
 e.set([0x61707865,0x3320646e,0x79622d32,0x6b206574]);for(i=0;i<8;i++){r=parseInt(kh.substr(i*8,8),16);e[4+i]=r>>>24|r>>>8&65280|(r&65280)<<8|r<<24}e[13]=v.getUint32(0,true);
 var Q=[[0,4,8,12],[1,5,9,13],[2,6,10,14],[3,7,11,15],[0,5,10,15],[1,6,11,12],[2,7,8,13],[3,4,9,14]];
 for(o=4;o<n;o+=64){x.set(e);for(i=0;i<80;i++){var q=Q[i&7];a=q[0];b=q[1];c=q[2];g=q[3];
   x[a]+=x[b];r=x[g]^x[a];x[g]=r<<16|r>>>16;x[c]+=x[g];r=x[b]^x[c];x[b]=r<<12|r>>>20;x[a]+=x[b];r=x[g]^x[a];x[g]=r<<8|r>>>24;x[c]+=x[g];r=x[b]^x[c];x[b]=r<<7|r>>>25}
  for(i=0;i<16;i++)x[i]+=e[i];e[12]++;for(i=0,r=Math.min(64,n-o);i<r;i++)d[o+i]^=f[i]}
 return d.subarray(4)}
// ---- pantalla: conexion ----
var vis=$('vis'),cv=$('cv'),vw=null,vt,kses='',mon=0,nmon=1,IW=0,IH=0,z=1,ox=0,oy=0,CX=-1,CY=-1,yo=get('mid','');
if(!yo){yo=azar(16);put('mid',yo)}
function vmsg(t,b,f,cod){var m=$('vm');m.textContent='';m.hidden=!t;if(!t)return;var p=document.createElement('p');p.textContent=t;m.appendChild(p);if(cod){p=document.createElement('b');p.textContent=cod;m.appendChild(p)}if(b)m.appendChild(btn(b,'',f));$('cv').hidden=$('cur').hidden=true;$('raton').classList.remove('con');IW=0}
function vcierra(){clearTimeout(vt);if(vw){vw.onclose=vw.onmessage=vw.onopen=null;try{vw.close()}catch(e){}vw=null}}
var pend=null; // mientras el ordenador pregunta, la conexion sigue abierta aunque se cambie de apartado
function pantalla(){if(pend&&pend==vw&&vw.readyState==1)return;pend=null;vcierra();if(get('v','')!='pantalla'||document.hidden)return;
 if(!IW)vmsg('Conectando…');
 var w=vw=new WebSocket('ws://'+location.host+location.pathname.replace(/[^\/]*$/,'')+'ver'),k=get('mk',''),sec,fin=false;w.binaryType='arraybuffer';
 kses='';function otra(){vt=setTimeout(pantalla,1500)}
 function pide(){pend=w;sec=BigInt('0x'+azar(32));w.send('d'+yo+','+(/iPad/.test(navigator.userAgent)?'iPad':/iPhone/.test(navigator.userAgent)?'iPhone':/Android/.test(navigator.userAgent)?'Android':'Movil')+','+elev(BigInt(2),sec).toString(16));vmsg('Preguntando al ordenador…','Cancelar',cancela)}
 function cancela(){pend=null;IW=0;pantalla()} // al cerrarse la conexion, el ordenador quita la pregunta
 function sin(t){vmsg(t,'Pedir permiso',function(){if(w.readyState==1)pide();else{IW=0;pantalla()}})}
 w.onopen=function(){w.send('a'+yo)};
 w.onclose=function(){if(w!=vw||fin)return;pend=null;if(!IW)vmsg('Conectando…');otra()};
 w.onmessage=function(e){var d=e.data;if(typeof d!='string'){if(kses)foto(w,descifra(kses,d));return}
  var c=d[0],a=d.slice(1);if(c=='y'||c=='x')pend=null;
  if(c=='n'){k='';sin('Para ver la pantalla, este móvil necesita permiso desde el ordenador.')};
  if(c=='r'){kses=sha(k+a+'clave');w.send('p'+sha(k+a+'prueba'))}
  if(c=='b'){k=sha(elev(BigInt('0x'+a),sec).toString(16));vmsg('Mira el ordenador. Si sale este mismo número, pulsa «Permitir» con su ratón.','Cancelar',cancela,('000'+parseInt(sha(k+'codigo').slice(0,4),16)%10000).slice(-4))}
  if(c=='y'){put('mk',k);if(get('v','')=='pantalla')w.send('a'+yo);else{view('pantalla')}}
  if(c=='x'){sin('No se ha dado permiso desde el ordenador.');if(get('v','')!='pantalla'){say('No se ha dado permiso desde el ordenador',3000);pantalla()}}
  if(c=='z'){vmsg('Esperando al ordenador…','Cancelar',cancela);vt=setTimeout(function(){if(w==vw&&w.readyState==1)pide()},1500)}
  if(c=='q'){fin=true;vmsg('Se ha cortado desde el ordenador.','Volver a pedir permiso',pantalla)}
  if(c=='o')sig(w);
  if(c=='l'){vmsg('Windows no deja ver esta parte: la pantalla está bloqueada o hay un aviso de permiso. Sigue desde el ordenador.');sig(w)}}}
// Pide mas detalle solo cuando hace falta
function sig(w){if(w.readyState==1)w.send('n'+mon+','+Math.min(2560,Math.max(1280,z>1.3?2560:Math.round(vis.clientWidth*(window.devicePixelRatio||1)))))}
function foto(w,d){nmon=d[0];CX=d[1]?(d[2]<<8|d[3])/65535:-1;CY=(d[4]<<8|d[5])/65535;var W=d[6]<<8|d[7],H=d[8]<<8|d[9];$('mon').classList.toggle('hay',nmon>1);if(mon>=nmon)mon=0;
 if(d.length<=10){pinta();sig(w);return}
 var u=URL.createObjectURL(new Blob([d.subarray(10)],{type:'image/jpeg'})),i=new Image();
 i.onload=function(){URL.revokeObjectURL(u);if(w!=vw||!kses)return;if(cv.width!=i.width||cv.height!=i.height){cv.width=i.width;cv.height=i.height}cv.getContext('2d').drawImage(i,0,0);
  if(IW!=W||IH!=H){IW=W;IH=H;z=1;ox=oy=0}cv.hidden=false;$('vm').hidden=true;$('raton').classList.add('con');pinta();sig(w)};
 i.onerror=function(){URL.revokeObjectURL(u);if(w==vw){vcierra();vt=setTimeout(pantalla,1500)}};i.src=u}
// ---- pantalla: zoom. z=1 es la pantalla entera; ox,oy, la esquina de la imagen ----
function escala(){return Math.min(vis.clientWidth/IW,vis.clientHeight/IH)*z}
function pinta(){if(!IW)return;var e=escala(),w=IW*e,h=IH*e,W=vis.clientWidth,H=vis.clientHeight;
 ox=w<=W?(W-w)/2:Math.min(0,Math.max(W-w,ox));oy=h<=H?(H-h)/2:Math.min(0,Math.max(H-h,oy));
 cv.style.transform='translate('+ox+'px,'+oy+'px) scale('+w/cv.width+')';
 $('cur').hidden=CX<0;$('cur').style.transform='translate('+(ox+CX*w)+'px,'+(oy+CY*h)+'px)'}
if(window.ResizeObserver)new ResizeObserver(pinta).observe(vis);
// ---- pantalla: gestos ----
var D={},nd=0,G=null,ult=0,ux=0,uy=0;
// Donde cae el dedo dentro de vis, tambien con la pagina girada
function dedo(e){var r=vis.getBoundingClientRect();return document.documentElement.classList.contains('rot')?{x:e.clientY-r.top,y:r.right-e.clientX}:{x:e.clientX-r.left,y:e.clientY-r.top}}
function sitio(x,y){var e=escala(),a=(x-ox)/(IW*e),b=(y-oy)/(IH*e);if(!IW||a<0||b<0||a>1||b>1)return false;tx('a'+mon+','+Math.round(a*65535)+','+Math.round(b*65535));CX=a;CY=b;pinta();return true}
function dos(){var k=Object.keys(D),a=D[k[0]],b=D[k[1]];return{x:(a.x+b.x)/2,y:(a.y+b.y)/2,d:Math.max(20,Math.hypot(a.x-b.x,a.y-b.y))}}
vis.addEventListener('pointerdown',function(e){if(e.target.closest('#vm'))return;e.preventDefault();if(nd>1)return;try{vis.setPointerCapture(e.pointerId)}catch(_){}
 var p=dedo(e);D[e.pointerId]=p;nd++;
 if(nd==2){clearTimeout(G.lp);G.multi=dos();return}
 G={x:p.x,y:p.y,a:0,mv:false};G.lp=setTimeout(function(){G.largo=true;if(sitio(G.x,G.y)){click(1);if(navigator.vibrate)navigator.vibrate(15);var o=$('aro');o.style.left=G.x+'px';o.style.top=G.y+'px';o.hidden=false}},500)});
vis.addEventListener('pointermove',function(e){var q=D[e.pointerId];if(!q||!G)return;var p=dedo(e),dx=p.x-q.x,dy=p.y-q.y;
 if(G.multi){q.x=p.x;q.y=p.y;if(nd<2||!IW)return;var n=dos(),m=G.multi,v=Math.min(8,Math.max(1,z*n.d/m.d)),f=v/z;ox=n.x-(m.x-ox)*f;oy=n.y-(m.y-oy)*f;z=v;G.multi=n;pinta();return}
 if(G.largo)return;
 if(!G.mv){if(Math.hypot(p.x-G.x,p.y-G.y)<9)return;G.mv=true;clearTimeout(G.lp);if(z<=1)G.fuera=!sitio(G.x,G.y)}
 q.x=p.x;q.y=p.y;
 if(z>1){ox+=dx;oy+=dy;pinta()}else if(!G.fuera){G.a+=dy*4;var s=Math.trunc(G.a/40)*40;if(s){tx('s'+s);G.a-=s}}});
function suelta(e){if(!D[e.pointerId])return;delete D[e.pointerId];nd--;var g=G;clearTimeout(g.lp);$('aro').hidden=true;
 if(nd||g.multi||g.mv||g.largo||e.type!='pointerup')return;
 // Segundo toque seguido: en el mismo punto exacto, para que Windows lo cuente como doble clic
 var x=g.x,y=g.y;if(e.timeStamp-ult<450&&Math.hypot(x-ux,y-uy)<30){x=ux;y=uy;ult=0}else{ult=e.timeStamp;ux=x;uy=y}
 if(sitio(x,y))click(0)}
vis.addEventListener('pointerup',suelta);vis.addEventListener('pointercancel',suelta);vis.addEventListener('contextmenu',function(e){e.preventDefault()});
$('mon').onclick=function(){mon=(mon+1)%nmon};
document.addEventListener('visibilitychange',pantalla);
// ---- apagar ----
var sh=$('sh');function btn(t,c,f){var b=document.createElement('button');b.textContent=t;b.className=c;b.onclick=f;return b}
function close_(){$('ov').hidden=true}
function tema(t){document.documentElement.dataset.t=t;put('tema',t);document.querySelector('meta[name=theme-color]').content={aurora:'#0b5e49',perla:'#dfeaf9',rosa:'#ffd3e2'}[t]}
tema(document.documentElement.dataset.t);
function menu(){sh.innerHTML='<h2>Ordenador</h2>';[['Apagar','apagar'],['Reiniciar','reiniciar'],['Suspender','suspender'],['Hibernar','hibernar'],['Bloquear','bloquear']].forEach(function(o){sh.appendChild(btn(o[0],o[1]=='bloquear'?'f':'',function(){ask(o)}))});
 var d=document.createElement('div');d.className='sp';d.innerHTML='<span>Velocidad del ratón</span>';[['Lenta',1],['Normal',1.5],['Rápida',2.3]].forEach(function(o){d.appendChild(btn(o[0],speed==o[1]?'on':'',function(){speed=o[1];put('sp',o[1]);menu()}))});sh.appendChild(d);
 d=document.createElement('div');d.className='sp';d.innerHTML='<span>Tema</span>';[['Aurora','aurora','#37dd9d'],['Perla','perla','#2f6bff'],['Rosa','rosa','#f0568f']].forEach(function(o){var b=btn('',document.documentElement.dataset.t==o[1]?'on':'',function(){tema(o[1]);menu()});b.innerHTML='<i style="background:'+o[2]+'"></i>'+o[0];d.appendChild(b)});sh.appendChild(d);
 sh.appendChild(btn('Cerrar','f',close_));if(ver){d=document.createElement('p');d.textContent='Versión '+ver.slice(1);d.style.cssText='margin:2px 0 0;font-size:13px';sh.appendChild(d)}$('ov').hidden=false}
function ask(o){var n={apagar:'Para encenderlo tendrás que pulsar su botón.',reiniciar:'El mando volverá cuando inicies sesión.',suspender:'Para despertarlo tendrás que ir al ordenador.',hibernar:'Para encenderlo tendrás que pulsar su botón.',bloquear:'Para desbloquearlo tendrás que ir al ordenador.'};
 sh.innerHTML='<h2>¿'+o[0]+' el ordenador?</h2><p>'+n[o[1]]+'</p>';sh.appendChild(btn('Cancelar','',close_));sh.appendChild(btn(o[0],'red',function(){close_();if(!tx('p'+o[1]))say('No encuentro el ordenador')}))}
$('pw').onclick=menu;$('ov').onclick=function(e){if(e.target==this)close_()};
pantalla();
</script></body></html>

#---FIN mando.html---
#---conectar.html---
<!doctype html><html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Conectar el móvil</title>
<style>*{box-sizing:border-box}body{margin:0;min-height:100vh;display:grid;place-items:center;background:#14171c;color:#f2f0ea;font:18px/1.5 "Segoe UI",system-ui,sans-serif}main{width:100%;max-width:1040px;padding:32px;display:grid;grid-template-columns:284px minmax(0,1fr);gap:16px 48px}h1{margin:0;line-height:1.2}h1,.pie{grid-column:1/-1}.qr{text-align:center}#q{background:#fff;padding:12px;width:284px;border-radius:12px}#q svg{display:block;width:260px;height:260px}code{color:#f2b84b;word-break:break-all;font-size:15px}ol{margin:0;padding-left:26px}li{margin-bottom:14px}li::marker{color:#37dd9d;font-weight:700}.m{display:grid;grid-template-columns:1fr 1fr;gap:12px;margin-top:8px}.m div{background:#1d2127;border-radius:12px;padding:12px 16px;font-size:16px}.m b:first-child{display:block;color:#37dd9d}.pie{color:#a9b0ba;font-size:15px}.pie p{margin:0 0 8px}@media(max-width:800px){main{grid-template-columns:minmax(0,1fr);justify-items:center}.m{grid-template-columns:1fr}}</style></head><body><main>
<h1>Conecta tu móvil en 4 pasos</h1>
<div class="qr"><div id="q"></div><p><code id="u"></code></p></div>
<ol><li>Conecta el móvil a <b>la misma wifi</b> que este ordenador.</li>
<li>Abre <b>la cámara</b> del móvil, apunta al código y toca el enlace. Se abrirá el mando.</li>
<li><b>Crea el icono</b> en la pantalla del móvil, para abrirlo como una app:
<div class="m"><div><b>iPhone (Safari)</b>Toca Compartir (si no lo ves, está en los tres puntos «···»), baja y elige <b>Añadir a pantalla de inicio</b>. Luego toca <b>Añadir</b>.</div>
<div><b>Android (Chrome)</b>Toca los tres puntos «⋮» de arriba, elige <b>Añadir a pantalla de inicio</b> y confirma.</div></div></li>
<li>Abre el mando desde ese icono. En <b>Vídeo</b> tienes los botones para ver vídeos; en <b>Ratón</b>, el ratón y el teclado.</li></ol>
<div class="pie"><p>El ordenador tiene que estar encendido y con tu sesión de Windows iniciada.</p><p>Si algún día el mando deja de conectar, abre «Mando PC» en el escritorio de este ordenador, escanea el código otra vez y vuelve a crear el icono.</p><p>Versión __VER__. __ESTADO__</p></div></main>
<script>//---------------------------------------------------------------------
//
// QR Code Generator for JavaScript
//
// Copyright (c) 2009 Kazuhiko Arase
//
// URL: http://www.d-project.com/
//
// Licensed under the MIT license:
//  http://www.opensource.org/licenses/mit-license.php
//
// The word 'QR Code' is registered trademark of
// DENSO WAVE INCORPORATED
//  http://www.denso-wave.com/qrcode/faqpatent-e.html
//
//---------------------------------------------------------------------

var qrcode = function() {

  //---------------------------------------------------------------------
  // qrcode
  //---------------------------------------------------------------------

  /**
   * qrcode
   * @param typeNumber 1 to 40
   * @param errorCorrectionLevel 'L','M','Q','H'
   */
  var qrcode = function(typeNumber, errorCorrectionLevel) {

    var PAD0 = 0xEC;
    var PAD1 = 0x11;

    var _typeNumber = typeNumber;
    var _errorCorrectionLevel = QRErrorCorrectionLevel[errorCorrectionLevel];
    var _modules = null;
    var _moduleCount = 0;
    var _dataCache = null;
    var _dataList = [];

    var _this = {};

    var makeImpl = function(test, maskPattern) {

      _moduleCount = _typeNumber * 4 + 17;
      _modules = function(moduleCount) {
        var modules = new Array(moduleCount);
        for (var row = 0; row < moduleCount; row += 1) {
          modules[row] = new Array(moduleCount);
          for (var col = 0; col < moduleCount; col += 1) {
            modules[row][col] = null;
          }
        }
        return modules;
      }(_moduleCount);

      setupPositionProbePattern(0, 0);
      setupPositionProbePattern(_moduleCount - 7, 0);
      setupPositionProbePattern(0, _moduleCount - 7);
      setupPositionAdjustPattern();
      setupTimingPattern();
      setupTypeInfo(test, maskPattern);

      if (_typeNumber >= 7) {
        setupTypeNumber(test);
      }

      if (_dataCache == null) {
        _dataCache = createData(_typeNumber, _errorCorrectionLevel, _dataList);
      }

      mapData(_dataCache, maskPattern);
    };

    var setupPositionProbePattern = function(row, col) {

      for (var r = -1; r <= 7; r += 1) {

        if (row + r <= -1 || _moduleCount <= row + r) continue;

        for (var c = -1; c <= 7; c += 1) {

          if (col + c <= -1 || _moduleCount <= col + c) continue;

          if ( (0 <= r && r <= 6 && (c == 0 || c == 6) )
              || (0 <= c && c <= 6 && (r == 0 || r == 6) )
              || (2 <= r && r <= 4 && 2 <= c && c <= 4) ) {
            _modules[row + r][col + c] = true;
          } else {
            _modules[row + r][col + c] = false;
          }
        }
      }
    };

    var getBestMaskPattern = function() {

      var minLostPoint = 0;
      var pattern = 0;

      for (var i = 0; i < 8; i += 1) {

        makeImpl(true, i);

        var lostPoint = QRUtil.getLostPoint(_this);

        if (i == 0 || minLostPoint > lostPoint) {
          minLostPoint = lostPoint;
          pattern = i;
        }
      }

      return pattern;
    };

    var setupTimingPattern = function() {

      for (var r = 8; r < _moduleCount - 8; r += 1) {
        if (_modules[r][6] != null) {
          continue;
        }
        _modules[r][6] = (r % 2 == 0);
      }

      for (var c = 8; c < _moduleCount - 8; c += 1) {
        if (_modules[6][c] != null) {
          continue;
        }
        _modules[6][c] = (c % 2 == 0);
      }
    };

    var setupPositionAdjustPattern = function() {

      var pos = QRUtil.getPatternPosition(_typeNumber);

      for (var i = 0; i < pos.length; i += 1) {

        for (var j = 0; j < pos.length; j += 1) {

          var row = pos[i];
          var col = pos[j];

          if (_modules[row][col] != null) {
            continue;
          }

          for (var r = -2; r <= 2; r += 1) {

            for (var c = -2; c <= 2; c += 1) {

              if (r == -2 || r == 2 || c == -2 || c == 2
                  || (r == 0 && c == 0) ) {
                _modules[row + r][col + c] = true;
              } else {
                _modules[row + r][col + c] = false;
              }
            }
          }
        }
      }
    };

    var setupTypeNumber = function(test) {

      var bits = QRUtil.getBCHTypeNumber(_typeNumber);

      for (var i = 0; i < 18; i += 1) {
        var mod = (!test && ( (bits >> i) & 1) == 1);
        _modules[Math.floor(i / 3)][i % 3 + _moduleCount - 8 - 3] = mod;
      }

      for (var i = 0; i < 18; i += 1) {
        var mod = (!test && ( (bits >> i) & 1) == 1);
        _modules[i % 3 + _moduleCount - 8 - 3][Math.floor(i / 3)] = mod;
      }
    };

    var setupTypeInfo = function(test, maskPattern) {

      var data = (_errorCorrectionLevel << 3) | maskPattern;
      var bits = QRUtil.getBCHTypeInfo(data);

      // vertical
      for (var i = 0; i < 15; i += 1) {

        var mod = (!test && ( (bits >> i) & 1) == 1);

        if (i < 6) {
          _modules[i][8] = mod;
        } else if (i < 8) {
          _modules[i + 1][8] = mod;
        } else {
          _modules[_moduleCount - 15 + i][8] = mod;
        }
      }

      // horizontal
      for (var i = 0; i < 15; i += 1) {

        var mod = (!test && ( (bits >> i) & 1) == 1);

        if (i < 8) {
          _modules[8][_moduleCount - i - 1] = mod;
        } else if (i < 9) {
          _modules[8][15 - i - 1 + 1] = mod;
        } else {
          _modules[8][15 - i - 1] = mod;
        }
      }

      // fixed module
      _modules[_moduleCount - 8][8] = (!test);
    };

    var mapData = function(data, maskPattern) {

      var inc = -1;
      var row = _moduleCount - 1;
      var bitIndex = 7;
      var byteIndex = 0;
      var maskFunc = QRUtil.getMaskFunction(maskPattern);

      for (var col = _moduleCount - 1; col > 0; col -= 2) {

        if (col == 6) col -= 1;

        while (true) {

          for (var c = 0; c < 2; c += 1) {

            if (_modules[row][col - c] == null) {

              var dark = false;

              if (byteIndex < data.length) {
                dark = ( ( (data[byteIndex] >>> bitIndex) & 1) == 1);
              }

              var mask = maskFunc(row, col - c);

              if (mask) {
                dark = !dark;
              }

              _modules[row][col - c] = dark;
              bitIndex -= 1;

              if (bitIndex == -1) {
                byteIndex += 1;
                bitIndex = 7;
              }
            }
          }

          row += inc;

          if (row < 0 || _moduleCount <= row) {
            row -= inc;
            inc = -inc;
            break;
          }
        }
      }
    };

    var createBytes = function(buffer, rsBlocks) {

      var offset = 0;

      var maxDcCount = 0;
      var maxEcCount = 0;

      var dcdata = new Array(rsBlocks.length);
      var ecdata = new Array(rsBlocks.length);

      for (var r = 0; r < rsBlocks.length; r += 1) {

        var dcCount = rsBlocks[r].dataCount;
        var ecCount = rsBlocks[r].totalCount - dcCount;

        maxDcCount = Math.max(maxDcCount, dcCount);
        maxEcCount = Math.max(maxEcCount, ecCount);

        dcdata[r] = new Array(dcCount);

        for (var i = 0; i < dcdata[r].length; i += 1) {
          dcdata[r][i] = 0xff & buffer.getBuffer()[i + offset];
        }
        offset += dcCount;

        var rsPoly = QRUtil.getErrorCorrectPolynomial(ecCount);
        var rawPoly = qrPolynomial(dcdata[r], rsPoly.getLength() - 1);

        var modPoly = rawPoly.mod(rsPoly);
        ecdata[r] = new Array(rsPoly.getLength() - 1);
        for (var i = 0; i < ecdata[r].length; i += 1) {
          var modIndex = i + modPoly.getLength() - ecdata[r].length;
          ecdata[r][i] = (modIndex >= 0)? modPoly.getAt(modIndex) : 0;
        }
      }

      var totalCodeCount = 0;
      for (var i = 0; i < rsBlocks.length; i += 1) {
        totalCodeCount += rsBlocks[i].totalCount;
      }

      var data = new Array(totalCodeCount);
      var index = 0;

      for (var i = 0; i < maxDcCount; i += 1) {
        for (var r = 0; r < rsBlocks.length; r += 1) {
          if (i < dcdata[r].length) {
            data[index] = dcdata[r][i];
            index += 1;
          }
        }
      }

      for (var i = 0; i < maxEcCount; i += 1) {
        for (var r = 0; r < rsBlocks.length; r += 1) {
          if (i < ecdata[r].length) {
            data[index] = ecdata[r][i];
            index += 1;
          }
        }
      }

      return data;
    };

    var createData = function(typeNumber, errorCorrectionLevel, dataList) {

      var rsBlocks = QRRSBlock.getRSBlocks(typeNumber, errorCorrectionLevel);

      var buffer = qrBitBuffer();

      for (var i = 0; i < dataList.length; i += 1) {
        var data = dataList[i];
        buffer.put(data.getMode(), 4);
        buffer.put(data.getLength(), QRUtil.getLengthInBits(data.getMode(), typeNumber) );
        data.write(buffer);
      }

      // calc num max data.
      var totalDataCount = 0;
      for (var i = 0; i < rsBlocks.length; i += 1) {
        totalDataCount += rsBlocks[i].dataCount;
      }

      if (buffer.getLengthInBits() > totalDataCount * 8) {
        throw 'code length overflow. ('
          + buffer.getLengthInBits()
          + '>'
          + totalDataCount * 8
          + ')';
      }

      // end code
      if (buffer.getLengthInBits() + 4 <= totalDataCount * 8) {
        buffer.put(0, 4);
      }

      // padding
      while (buffer.getLengthInBits() % 8 != 0) {
        buffer.putBit(false);
      }

      // padding
      while (true) {

        if (buffer.getLengthInBits() >= totalDataCount * 8) {
          break;
        }
        buffer.put(PAD0, 8);

        if (buffer.getLengthInBits() >= totalDataCount * 8) {
          break;
        }
        buffer.put(PAD1, 8);
      }

      return createBytes(buffer, rsBlocks);
    };

    _this.addData = function(data, mode) {

      mode = mode || 'Byte';

      var newData = null;

      switch(mode) {
      case 'Numeric' :
        newData = qrNumber(data);
        break;
      case 'Alphanumeric' :
        newData = qrAlphaNum(data);
        break;
      case 'Byte' :
        newData = qr8BitByte(data);
        break;
      case 'Kanji' :
        newData = qrKanji(data);
        break;
      default :
        throw 'mode:' + mode;
      }

      _dataList.push(newData);
      _dataCache = null;
    };

    _this.isDark = function(row, col) {
      if (row < 0 || _moduleCount <= row || col < 0 || _moduleCount <= col) {
        throw row + ',' + col;
      }
      return _modules[row][col];
    };

    _this.getModuleCount = function() {
      return _moduleCount;
    };

    _this.make = function() {
      if (_typeNumber < 1) {
        var typeNumber = 1;

        for (; typeNumber < 40; typeNumber++) {
          var rsBlocks = QRRSBlock.getRSBlocks(typeNumber, _errorCorrectionLevel);
          var buffer = qrBitBuffer();

          for (var i = 0; i < _dataList.length; i++) {
            var data = _dataList[i];
            buffer.put(data.getMode(), 4);
            buffer.put(data.getLength(), QRUtil.getLengthInBits(data.getMode(), typeNumber) );
            data.write(buffer);
          }

          var totalDataCount = 0;
          for (var i = 0; i < rsBlocks.length; i++) {
            totalDataCount += rsBlocks[i].dataCount;
          }

          if (buffer.getLengthInBits() <= totalDataCount * 8) {
            break;
          }
        }

        _typeNumber = typeNumber;
      }

      makeImpl(false, getBestMaskPattern() );
    };

    _this.createTableTag = function(cellSize, margin) {

      cellSize = cellSize || 2;
      margin = (typeof margin == 'undefined')? cellSize * 4 : margin;

      var qrHtml = '';

      qrHtml += '<table style="';
      qrHtml += ' border-width: 0px; border-style: none;';
      qrHtml += ' border-collapse: collapse;';
      qrHtml += ' padding: 0px; margin: ' + margin + 'px;';
      qrHtml += '">';
      qrHtml += '<tbody>';

      for (var r = 0; r < _this.getModuleCount(); r += 1) {

        qrHtml += '<tr>';

        for (var c = 0; c < _this.getModuleCount(); c += 1) {
          qrHtml += '<td style="';
          qrHtml += ' border-width: 0px; border-style: none;';
          qrHtml += ' border-collapse: collapse;';
          qrHtml += ' padding: 0px; margin: 0px;';
          qrHtml += ' width: ' + cellSize + 'px;';
          qrHtml += ' height: ' + cellSize + 'px;';
          qrHtml += ' background-color: ';
          qrHtml += _this.isDark(r, c)? '#000000' : '#ffffff';
          qrHtml += ';';
          qrHtml += '"/>';
        }

        qrHtml += '</tr>';
      }

      qrHtml += '</tbody>';
      qrHtml += '</table>';

      return qrHtml;
    };

    _this.createSvgTag = function(cellSize, margin, alt, title) {

      var opts = {};
      if (typeof arguments[0] == 'object') {
        // Called by options.
        opts = arguments[0];
        // overwrite cellSize and margin.
        cellSize = opts.cellSize;
        margin = opts.margin;
        alt = opts.alt;
        title = opts.title;
      }

      cellSize = cellSize || 2;
      margin = (typeof margin == 'undefined')? cellSize * 4 : margin;

      // Compose alt property surrogate
      alt = (typeof alt === 'string') ? {text: alt} : alt || {};
      alt.text = alt.text || null;
      alt.id = (alt.text) ? alt.id || 'qrcode-description' : null;

      // Compose title property surrogate
      title = (typeof title === 'string') ? {text: title} : title || {};
      title.text = title.text || null;
      title.id = (title.text) ? title.id || 'qrcode-title' : null;

      var size = _this.getModuleCount() * cellSize + margin * 2;
      var c, mc, r, mr, qrSvg='', rect;

      rect = 'l' + cellSize + ',0 0,' + cellSize +
        ' -' + cellSize + ',0 0,-' + cellSize + 'z ';

      qrSvg += '<svg version="1.1" xmlns="http://www.w3.org/2000/svg"';
      qrSvg += !opts.scalable ? ' width="' + size + 'px" height="' + size + 'px"' : '';
      qrSvg += ' viewBox="0 0 ' + size + ' ' + size + '" ';
      qrSvg += ' preserveAspectRatio="xMinYMin meet"';
      qrSvg += (title.text || alt.text) ? ' role="img" aria-labelledby="' +
          escapeXml([title.id, alt.id].join(' ').trim() ) + '"' : '';
      qrSvg += '>';
      qrSvg += (title.text) ? '<title id="' + escapeXml(title.id) + '">' +
          escapeXml(title.text) + '</title>' : '';
      qrSvg += (alt.text) ? '<description id="' + escapeXml(alt.id) + '">' +
          escapeXml(alt.text) + '</description>' : '';
      qrSvg += '<rect width="100%" height="100%" fill="white" cx="0" cy="0"/>';
      qrSvg += '<path d="';

      for (r = 0; r < _this.getModuleCount(); r += 1) {
        mr = r * cellSize + margin;
        for (c = 0; c < _this.getModuleCount(); c += 1) {
          if (_this.isDark(r, c) ) {
            mc = c*cellSize+margin;
            qrSvg += 'M' + mc + ',' + mr + rect;
          }
        }
      }

      qrSvg += '" stroke="transparent" fill="black"/>';
      qrSvg += '</svg>';

      return qrSvg;
    };

    _this.createDataURL = function(cellSize, margin) {

      cellSize = cellSize || 2;
      margin = (typeof margin == 'undefined')? cellSize * 4 : margin;

      var size = _this.getModuleCount() * cellSize + margin * 2;
      var min = margin;
      var max = size - margin;

      return createDataURL(size, size, function(x, y) {
        if (min <= x && x < max && min <= y && y < max) {
          var c = Math.floor( (x - min) / cellSize);
          var r = Math.floor( (y - min) / cellSize);
          return _this.isDark(r, c)? 0 : 1;
        } else {
          return 1;
        }
      } );
    };

    _this.createImgTag = function(cellSize, margin, alt) {

      cellSize = cellSize || 2;
      margin = (typeof margin == 'undefined')? cellSize * 4 : margin;

      var size = _this.getModuleCount() * cellSize + margin * 2;

      var img = '';
      img += '<img';
      img += '\u0020src="';
      img += _this.createDataURL(cellSize, margin);
      img += '"';
      img += '\u0020width="';
      img += size;
      img += '"';
      img += '\u0020height="';
      img += size;
      img += '"';
      if (alt) {
        img += '\u0020alt="';
        img += escapeXml(alt);
        img += '"';
      }
      img += '/>';

      return img;
    };

    var escapeXml = function(s) {
      var escaped = '';
      for (var i = 0; i < s.length; i += 1) {
        var c = s.charAt(i);
        switch(c) {
        case '<': escaped += '&lt;'; break;
        case '>': escaped += '&gt;'; break;
        case '&': escaped += '&amp;'; break;
        case '"': escaped += '&quot;'; break;
        default : escaped += c; break;
        }
      }
      return escaped;
    };

    var _createHalfASCII = function(margin) {
      var cellSize = 1;
      margin = (typeof margin == 'undefined')? cellSize * 2 : margin;

      var size = _this.getModuleCount() * cellSize + margin * 2;
      var min = margin;
      var max = size - margin;

      var y, x, r1, r2, p;

      var blocks = {
        '██': '█',
        '█ ': '▀',
        ' █': '▄',
        '  ': ' '
      };

      var blocksLastLineNoMargin = {
        '██': '▀',
        '█ ': '▀',
        ' █': ' ',
        '  ': ' '
      };

      var ascii = '';
      for (y = 0; y < size; y += 2) {
        r1 = Math.floor((y - min) / cellSize);
        r2 = Math.floor((y + 1 - min) / cellSize);
        for (x = 0; x < size; x += 1) {
          p = '█';

          if (min <= x && x < max && min <= y && y < max && _this.isDark(r1, Math.floor((x - min) / cellSize))) {
            p = ' ';
          }

          if (min <= x && x < max && min <= y+1 && y+1 < max && _this.isDark(r2, Math.floor((x - min) / cellSize))) {
            p += ' ';
          }
          else {
            p += '█';
          }

          // Output 2 characters per pixel, to create full square. 1 character per pixels gives only half width of square.
          ascii += (margin < 1 && y+1 >= max) ? blocksLastLineNoMargin[p] : blocks[p];
        }

        ascii += '\n';
      }

      if (size % 2 && margin > 0) {
        return ascii.substring(0, ascii.length - size - 1) + Array(size+1).join('▀');
      }

      return ascii.substring(0, ascii.length-1);
    };

    _this.createASCII = function(cellSize, margin) {
      cellSize = cellSize || 1;

      if (cellSize < 2) {
        return _createHalfASCII(margin);
      }

      cellSize -= 1;
      margin = (typeof margin == 'undefined')? cellSize * 2 : margin;

      var size = _this.getModuleCount() * cellSize + margin * 2;
      var min = margin;
      var max = size - margin;

      var y, x, r, p;

      var white = Array(cellSize+1).join('██');
      var black = Array(cellSize+1).join('  ');

      var ascii = '';
      var line = '';
      for (y = 0; y < size; y += 1) {
        r = Math.floor( (y - min) / cellSize);
        line = '';
        for (x = 0; x < size; x += 1) {
          p = 1;

          if (min <= x && x < max && min <= y && y < max && _this.isDark(r, Math.floor((x - min) / cellSize))) {
            p = 0;
          }

          // Output 2 characters per pixel, to create full square. 1 character per pixels gives only half width of square.
          line += p ? white : black;
        }

        for (r = 0; r < cellSize; r += 1) {
          ascii += line + '\n';
        }
      }

      return ascii.substring(0, ascii.length-1);
    };

    _this.renderTo2dContext = function(context, cellSize) {
      cellSize = cellSize || 2;
      var length = _this.getModuleCount();
      for (var row = 0; row < length; row++) {
        for (var col = 0; col < length; col++) {
          context.fillStyle = _this.isDark(row, col) ? 'black' : 'white';
          context.fillRect(row * cellSize, col * cellSize, cellSize, cellSize);
        }
      }
    }

    return _this;
  };

  //---------------------------------------------------------------------
  // qrcode.stringToBytes
  //---------------------------------------------------------------------

  qrcode.stringToBytesFuncs = {
    'default' : function(s) {
      var bytes = [];
      for (var i = 0; i < s.length; i += 1) {
        var c = s.charCodeAt(i);
        bytes.push(c & 0xff);
      }
      return bytes;
    }
  };

  qrcode.stringToBytes = qrcode.stringToBytesFuncs['default'];

  //---------------------------------------------------------------------
  // qrcode.createStringToBytes
  //---------------------------------------------------------------------

  /**
   * @param unicodeData base64 string of byte array.
   * [16bit Unicode],[16bit Bytes], ...
   * @param numChars
   */
  qrcode.createStringToBytes = function(unicodeData, numChars) {

    // create conversion map.

    var unicodeMap = function() {

      var bin = base64DecodeInputStream(unicodeData);
      var read = function() {
        var b = bin.read();
        if (b == -1) throw 'eof';
        return b;
      };

      var count = 0;
      var unicodeMap = {};
      while (true) {
        var b0 = bin.read();
        if (b0 == -1) break;
        var b1 = read();
        var b2 = read();
        var b3 = read();
        var k = String.fromCharCode( (b0 << 8) | b1);
        var v = (b2 << 8) | b3;
        unicodeMap[k] = v;
        count += 1;
      }
      if (count != numChars) {
        throw count + ' != ' + numChars;
      }

      return unicodeMap;
    }();

    var unknownChar = '?'.charCodeAt(0);

    return function(s) {
      var bytes = [];
      for (var i = 0; i < s.length; i += 1) {
        var c = s.charCodeAt(i);
        if (c < 128) {
          bytes.push(c);
        } else {
          var b = unicodeMap[s.charAt(i)];
          if (typeof b == 'number') {
            if ( (b & 0xff) == b) {
              // 1byte
              bytes.push(b);
            } else {
              // 2bytes
              bytes.push(b >>> 8);
              bytes.push(b & 0xff);
            }
          } else {
            bytes.push(unknownChar);
          }
        }
      }
      return bytes;
    };
  };

  //---------------------------------------------------------------------
  // QRMode
  //---------------------------------------------------------------------

  var QRMode = {
    MODE_NUMBER :    1 << 0,
    MODE_ALPHA_NUM : 1 << 1,
    MODE_8BIT_BYTE : 1 << 2,
    MODE_KANJI :     1 << 3
  };

  //---------------------------------------------------------------------
  // QRErrorCorrectionLevel
  //---------------------------------------------------------------------

  var QRErrorCorrectionLevel = {
    L : 1,
    M : 0,
    Q : 3,
    H : 2
  };

  //---------------------------------------------------------------------
  // QRMaskPattern
  //---------------------------------------------------------------------

  var QRMaskPattern = {
    PATTERN000 : 0,
    PATTERN001 : 1,
    PATTERN010 : 2,
    PATTERN011 : 3,
    PATTERN100 : 4,
    PATTERN101 : 5,
    PATTERN110 : 6,
    PATTERN111 : 7
  };

  //---------------------------------------------------------------------
  // QRUtil
  //---------------------------------------------------------------------

  var QRUtil = function() {

    var PATTERN_POSITION_TABLE = [
      [],
      [6, 18],
      [6, 22],
      [6, 26],
      [6, 30],
      [6, 34],
      [6, 22, 38],
      [6, 24, 42],
      [6, 26, 46],
      [6, 28, 50],
      [6, 30, 54],
      [6, 32, 58],
      [6, 34, 62],
      [6, 26, 46, 66],
      [6, 26, 48, 70],
      [6, 26, 50, 74],
      [6, 30, 54, 78],
      [6, 30, 56, 82],
      [6, 30, 58, 86],
      [6, 34, 62, 90],
      [6, 28, 50, 72, 94],
      [6, 26, 50, 74, 98],
      [6, 30, 54, 78, 102],
      [6, 28, 54, 80, 106],
      [6, 32, 58, 84, 110],
      [6, 30, 58, 86, 114],
      [6, 34, 62, 90, 118],
      [6, 26, 50, 74, 98, 122],
      [6, 30, 54, 78, 102, 126],
      [6, 26, 52, 78, 104, 130],
      [6, 30, 56, 82, 108, 134],
      [6, 34, 60, 86, 112, 138],
      [6, 30, 58, 86, 114, 142],
      [6, 34, 62, 90, 118, 146],
      [6, 30, 54, 78, 102, 126, 150],
      [6, 24, 50, 76, 102, 128, 154],
      [6, 28, 54, 80, 106, 132, 158],
      [6, 32, 58, 84, 110, 136, 162],
      [6, 26, 54, 82, 110, 138, 166],
      [6, 30, 58, 86, 114, 142, 170]
    ];
    var G15 = (1 << 10) | (1 << 8) | (1 << 5) | (1 << 4) | (1 << 2) | (1 << 1) | (1 << 0);
    var G18 = (1 << 12) | (1 << 11) | (1 << 10) | (1 << 9) | (1 << 8) | (1 << 5) | (1 << 2) | (1 << 0);
    var G15_MASK = (1 << 14) | (1 << 12) | (1 << 10) | (1 << 4) | (1 << 1);

    var _this = {};

    var getBCHDigit = function(data) {
      var digit = 0;
      while (data != 0) {
        digit += 1;
        data >>>= 1;
      }
      return digit;
    };

    _this.getBCHTypeInfo = function(data) {
      var d = data << 10;
      while (getBCHDigit(d) - getBCHDigit(G15) >= 0) {
        d ^= (G15 << (getBCHDigit(d) - getBCHDigit(G15) ) );
      }
      return ( (data << 10) | d) ^ G15_MASK;
    };

    _this.getBCHTypeNumber = function(data) {
      var d = data << 12;
      while (getBCHDigit(d) - getBCHDigit(G18) >= 0) {
        d ^= (G18 << (getBCHDigit(d) - getBCHDigit(G18) ) );
      }
      return (data << 12) | d;
    };

    _this.getPatternPosition = function(typeNumber) {
      return PATTERN_POSITION_TABLE[typeNumber - 1];
    };

    _this.getMaskFunction = function(maskPattern) {

      switch (maskPattern) {

      case QRMaskPattern.PATTERN000 :
        return function(i, j) { return (i + j) % 2 == 0; };
      case QRMaskPattern.PATTERN001 :
        return function(i, j) { return i % 2 == 0; };
      case QRMaskPattern.PATTERN010 :
        return function(i, j) { return j % 3 == 0; };
      case QRMaskPattern.PATTERN011 :
        return function(i, j) { return (i + j) % 3 == 0; };
      case QRMaskPattern.PATTERN100 :
        return function(i, j) { return (Math.floor(i / 2) + Math.floor(j / 3) ) % 2 == 0; };
      case QRMaskPattern.PATTERN101 :
        return function(i, j) { return (i * j) % 2 + (i * j) % 3 == 0; };
      case QRMaskPattern.PATTERN110 :
        return function(i, j) { return ( (i * j) % 2 + (i * j) % 3) % 2 == 0; };
      case QRMaskPattern.PATTERN111 :
        return function(i, j) { return ( (i * j) % 3 + (i + j) % 2) % 2 == 0; };

      default :
        throw 'bad maskPattern:' + maskPattern;
      }
    };

    _this.getErrorCorrectPolynomial = function(errorCorrectLength) {
      var a = qrPolynomial([1], 0);
      for (var i = 0; i < errorCorrectLength; i += 1) {
        a = a.multiply(qrPolynomial([1, QRMath.gexp(i)], 0) );
      }
      return a;
    };

    _this.getLengthInBits = function(mode, type) {

      if (1 <= type && type < 10) {

        // 1 - 9

        switch(mode) {
        case QRMode.MODE_NUMBER    : return 10;
        case QRMode.MODE_ALPHA_NUM : return 9;
        case QRMode.MODE_8BIT_BYTE : return 8;
        case QRMode.MODE_KANJI     : return 8;
        default :
          throw 'mode:' + mode;
        }

      } else if (type < 27) {

        // 10 - 26

        switch(mode) {
        case QRMode.MODE_NUMBER    : return 12;
        case QRMode.MODE_ALPHA_NUM : return 11;
        case QRMode.MODE_8BIT_BYTE : return 16;
        case QRMode.MODE_KANJI     : return 10;
        default :
          throw 'mode:' + mode;
        }

      } else if (type < 41) {

        // 27 - 40

        switch(mode) {
        case QRMode.MODE_NUMBER    : return 14;
        case QRMode.MODE_ALPHA_NUM : return 13;
        case QRMode.MODE_8BIT_BYTE : return 16;
        case QRMode.MODE_KANJI     : return 12;
        default :
          throw 'mode:' + mode;
        }

      } else {
        throw 'type:' + type;
      }
    };

    _this.getLostPoint = function(qrcode) {

      var moduleCount = qrcode.getModuleCount();

      var lostPoint = 0;

      // LEVEL1

      for (var row = 0; row < moduleCount; row += 1) {
        for (var col = 0; col < moduleCount; col += 1) {

          var sameCount = 0;
          var dark = qrcode.isDark(row, col);

          for (var r = -1; r <= 1; r += 1) {

            if (row + r < 0 || moduleCount <= row + r) {
              continue;
            }

            for (var c = -1; c <= 1; c += 1) {

              if (col + c < 0 || moduleCount <= col + c) {
                continue;
              }

              if (r == 0 && c == 0) {
                continue;
              }

              if (dark == qrcode.isDark(row + r, col + c) ) {
                sameCount += 1;
              }
            }
          }

          if (sameCount > 5) {
            lostPoint += (3 + sameCount - 5);
          }
        }
      };

      // LEVEL2

      for (var row = 0; row < moduleCount - 1; row += 1) {
        for (var col = 0; col < moduleCount - 1; col += 1) {
          var count = 0;
          if (qrcode.isDark(row, col) ) count += 1;
          if (qrcode.isDark(row + 1, col) ) count += 1;
          if (qrcode.isDark(row, col + 1) ) count += 1;
          if (qrcode.isDark(row + 1, col + 1) ) count += 1;
          if (count == 0 || count == 4) {
            lostPoint += 3;
          }
        }
      }

      // LEVEL3

      for (var row = 0; row < moduleCount; row += 1) {
        for (var col = 0; col < moduleCount - 6; col += 1) {
          if (qrcode.isDark(row, col)
              && !qrcode.isDark(row, col + 1)
              &&  qrcode.isDark(row, col + 2)
              &&  qrcode.isDark(row, col + 3)
              &&  qrcode.isDark(row, col + 4)
              && !qrcode.isDark(row, col + 5)
              &&  qrcode.isDark(row, col + 6) ) {
            lostPoint += 40;
          }
        }
      }

      for (var col = 0; col < moduleCount; col += 1) {
        for (var row = 0; row < moduleCount - 6; row += 1) {
          if (qrcode.isDark(row, col)
              && !qrcode.isDark(row + 1, col)
              &&  qrcode.isDark(row + 2, col)
              &&  qrcode.isDark(row + 3, col)
              &&  qrcode.isDark(row + 4, col)
              && !qrcode.isDark(row + 5, col)
              &&  qrcode.isDark(row + 6, col) ) {
            lostPoint += 40;
          }
        }
      }

      // LEVEL4

      var darkCount = 0;

      for (var col = 0; col < moduleCount; col += 1) {
        for (var row = 0; row < moduleCount; row += 1) {
          if (qrcode.isDark(row, col) ) {
            darkCount += 1;
          }
        }
      }

      var ratio = Math.abs(100 * darkCount / moduleCount / moduleCount - 50) / 5;
      lostPoint += ratio * 10;

      return lostPoint;
    };

    return _this;
  }();

  //---------------------------------------------------------------------
  // QRMath
  //---------------------------------------------------------------------

  var QRMath = function() {

    var EXP_TABLE = new Array(256);
    var LOG_TABLE = new Array(256);

    // initialize tables
    for (var i = 0; i < 8; i += 1) {
      EXP_TABLE[i] = 1 << i;
    }
    for (var i = 8; i < 256; i += 1) {
      EXP_TABLE[i] = EXP_TABLE[i - 4]
        ^ EXP_TABLE[i - 5]
        ^ EXP_TABLE[i - 6]
        ^ EXP_TABLE[i - 8];
    }
    for (var i = 0; i < 255; i += 1) {
      LOG_TABLE[EXP_TABLE[i] ] = i;
    }

    var _this = {};

    _this.glog = function(n) {

      if (n < 1) {
        throw 'glog(' + n + ')';
      }

      return LOG_TABLE[n];
    };

    _this.gexp = function(n) {

      while (n < 0) {
        n += 255;
      }

      while (n >= 256) {
        n -= 255;
      }

      return EXP_TABLE[n];
    };

    return _this;
  }();

  //---------------------------------------------------------------------
  // qrPolynomial
  //---------------------------------------------------------------------

  function qrPolynomial(num, shift) {

    if (typeof num.length == 'undefined') {
      throw num.length + '/' + shift;
    }

    var _num = function() {
      var offset = 0;
      while (offset < num.length && num[offset] == 0) {
        offset += 1;
      }
      var _num = new Array(num.length - offset + shift);
      for (var i = 0; i < num.length - offset; i += 1) {
        _num[i] = num[i + offset];
      }
      return _num;
    }();

    var _this = {};

    _this.getAt = function(index) {
      return _num[index];
    };

    _this.getLength = function() {
      return _num.length;
    };

    _this.multiply = function(e) {

      var num = new Array(_this.getLength() + e.getLength() - 1);

      for (var i = 0; i < _this.getLength(); i += 1) {
        for (var j = 0; j < e.getLength(); j += 1) {
          num[i + j] ^= QRMath.gexp(QRMath.glog(_this.getAt(i) ) + QRMath.glog(e.getAt(j) ) );
        }
      }

      return qrPolynomial(num, 0);
    };

    _this.mod = function(e) {

      if (_this.getLength() - e.getLength() < 0) {
        return _this;
      }

      var ratio = QRMath.glog(_this.getAt(0) ) - QRMath.glog(e.getAt(0) );

      var num = new Array(_this.getLength() );
      for (var i = 0; i < _this.getLength(); i += 1) {
        num[i] = _this.getAt(i);
      }

      for (var i = 0; i < e.getLength(); i += 1) {
        num[i] ^= QRMath.gexp(QRMath.glog(e.getAt(i) ) + ratio);
      }

      // recursive call
      return qrPolynomial(num, 0).mod(e);
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // QRRSBlock
  //---------------------------------------------------------------------

  var QRRSBlock = function() {

    var RS_BLOCK_TABLE = [

      // L
      // M
      // Q
      // H

      // 1
      [1, 26, 19],
      [1, 26, 16],
      [1, 26, 13],
      [1, 26, 9],

      // 2
      [1, 44, 34],
      [1, 44, 28],
      [1, 44, 22],
      [1, 44, 16],

      // 3
      [1, 70, 55],
      [1, 70, 44],
      [2, 35, 17],
      [2, 35, 13],

      // 4
      [1, 100, 80],
      [2, 50, 32],
      [2, 50, 24],
      [4, 25, 9],

      // 5
      [1, 134, 108],
      [2, 67, 43],
      [2, 33, 15, 2, 34, 16],
      [2, 33, 11, 2, 34, 12],

      // 6
      [2, 86, 68],
      [4, 43, 27],
      [4, 43, 19],
      [4, 43, 15],

      // 7
      [2, 98, 78],
      [4, 49, 31],
      [2, 32, 14, 4, 33, 15],
      [4, 39, 13, 1, 40, 14],

      // 8
      [2, 121, 97],
      [2, 60, 38, 2, 61, 39],
      [4, 40, 18, 2, 41, 19],
      [4, 40, 14, 2, 41, 15],

      // 9
      [2, 146, 116],
      [3, 58, 36, 2, 59, 37],
      [4, 36, 16, 4, 37, 17],
      [4, 36, 12, 4, 37, 13],

      // 10
      [2, 86, 68, 2, 87, 69],
      [4, 69, 43, 1, 70, 44],
      [6, 43, 19, 2, 44, 20],
      [6, 43, 15, 2, 44, 16],

      // 11
      [4, 101, 81],
      [1, 80, 50, 4, 81, 51],
      [4, 50, 22, 4, 51, 23],
      [3, 36, 12, 8, 37, 13],

      // 12
      [2, 116, 92, 2, 117, 93],
      [6, 58, 36, 2, 59, 37],
      [4, 46, 20, 6, 47, 21],
      [7, 42, 14, 4, 43, 15],

      // 13
      [4, 133, 107],
      [8, 59, 37, 1, 60, 38],
      [8, 44, 20, 4, 45, 21],
      [12, 33, 11, 4, 34, 12],

      // 14
      [3, 145, 115, 1, 146, 116],
      [4, 64, 40, 5, 65, 41],
      [11, 36, 16, 5, 37, 17],
      [11, 36, 12, 5, 37, 13],

      // 15
      [5, 109, 87, 1, 110, 88],
      [5, 65, 41, 5, 66, 42],
      [5, 54, 24, 7, 55, 25],
      [11, 36, 12, 7, 37, 13],

      // 16
      [5, 122, 98, 1, 123, 99],
      [7, 73, 45, 3, 74, 46],
      [15, 43, 19, 2, 44, 20],
      [3, 45, 15, 13, 46, 16],

      // 17
      [1, 135, 107, 5, 136, 108],
      [10, 74, 46, 1, 75, 47],
      [1, 50, 22, 15, 51, 23],
      [2, 42, 14, 17, 43, 15],

      // 18
      [5, 150, 120, 1, 151, 121],
      [9, 69, 43, 4, 70, 44],
      [17, 50, 22, 1, 51, 23],
      [2, 42, 14, 19, 43, 15],

      // 19
      [3, 141, 113, 4, 142, 114],
      [3, 70, 44, 11, 71, 45],
      [17, 47, 21, 4, 48, 22],
      [9, 39, 13, 16, 40, 14],

      // 20
      [3, 135, 107, 5, 136, 108],
      [3, 67, 41, 13, 68, 42],
      [15, 54, 24, 5, 55, 25],
      [15, 43, 15, 10, 44, 16],

      // 21
      [4, 144, 116, 4, 145, 117],
      [17, 68, 42],
      [17, 50, 22, 6, 51, 23],
      [19, 46, 16, 6, 47, 17],

      // 22
      [2, 139, 111, 7, 140, 112],
      [17, 74, 46],
      [7, 54, 24, 16, 55, 25],
      [34, 37, 13],

      // 23
      [4, 151, 121, 5, 152, 122],
      [4, 75, 47, 14, 76, 48],
      [11, 54, 24, 14, 55, 25],
      [16, 45, 15, 14, 46, 16],

      // 24
      [6, 147, 117, 4, 148, 118],
      [6, 73, 45, 14, 74, 46],
      [11, 54, 24, 16, 55, 25],
      [30, 46, 16, 2, 47, 17],

      // 25
      [8, 132, 106, 4, 133, 107],
      [8, 75, 47, 13, 76, 48],
      [7, 54, 24, 22, 55, 25],
      [22, 45, 15, 13, 46, 16],

      // 26
      [10, 142, 114, 2, 143, 115],
      [19, 74, 46, 4, 75, 47],
      [28, 50, 22, 6, 51, 23],
      [33, 46, 16, 4, 47, 17],

      // 27
      [8, 152, 122, 4, 153, 123],
      [22, 73, 45, 3, 74, 46],
      [8, 53, 23, 26, 54, 24],
      [12, 45, 15, 28, 46, 16],

      // 28
      [3, 147, 117, 10, 148, 118],
      [3, 73, 45, 23, 74, 46],
      [4, 54, 24, 31, 55, 25],
      [11, 45, 15, 31, 46, 16],

      // 29
      [7, 146, 116, 7, 147, 117],
      [21, 73, 45, 7, 74, 46],
      [1, 53, 23, 37, 54, 24],
      [19, 45, 15, 26, 46, 16],

      // 30
      [5, 145, 115, 10, 146, 116],
      [19, 75, 47, 10, 76, 48],
      [15, 54, 24, 25, 55, 25],
      [23, 45, 15, 25, 46, 16],

      // 31
      [13, 145, 115, 3, 146, 116],
      [2, 74, 46, 29, 75, 47],
      [42, 54, 24, 1, 55, 25],
      [23, 45, 15, 28, 46, 16],

      // 32
      [17, 145, 115],
      [10, 74, 46, 23, 75, 47],
      [10, 54, 24, 35, 55, 25],
      [19, 45, 15, 35, 46, 16],

      // 33
      [17, 145, 115, 1, 146, 116],
      [14, 74, 46, 21, 75, 47],
      [29, 54, 24, 19, 55, 25],
      [11, 45, 15, 46, 46, 16],

      // 34
      [13, 145, 115, 6, 146, 116],
      [14, 74, 46, 23, 75, 47],
      [44, 54, 24, 7, 55, 25],
      [59, 46, 16, 1, 47, 17],

      // 35
      [12, 151, 121, 7, 152, 122],
      [12, 75, 47, 26, 76, 48],
      [39, 54, 24, 14, 55, 25],
      [22, 45, 15, 41, 46, 16],

      // 36
      [6, 151, 121, 14, 152, 122],
      [6, 75, 47, 34, 76, 48],
      [46, 54, 24, 10, 55, 25],
      [2, 45, 15, 64, 46, 16],

      // 37
      [17, 152, 122, 4, 153, 123],
      [29, 74, 46, 14, 75, 47],
      [49, 54, 24, 10, 55, 25],
      [24, 45, 15, 46, 46, 16],

      // 38
      [4, 152, 122, 18, 153, 123],
      [13, 74, 46, 32, 75, 47],
      [48, 54, 24, 14, 55, 25],
      [42, 45, 15, 32, 46, 16],

      // 39
      [20, 147, 117, 4, 148, 118],
      [40, 75, 47, 7, 76, 48],
      [43, 54, 24, 22, 55, 25],
      [10, 45, 15, 67, 46, 16],

      // 40
      [19, 148, 118, 6, 149, 119],
      [18, 75, 47, 31, 76, 48],
      [34, 54, 24, 34, 55, 25],
      [20, 45, 15, 61, 46, 16]
    ];

    var qrRSBlock = function(totalCount, dataCount) {
      var _this = {};
      _this.totalCount = totalCount;
      _this.dataCount = dataCount;
      return _this;
    };

    var _this = {};

    var getRsBlockTable = function(typeNumber, errorCorrectionLevel) {

      switch(errorCorrectionLevel) {
      case QRErrorCorrectionLevel.L :
        return RS_BLOCK_TABLE[(typeNumber - 1) * 4 + 0];
      case QRErrorCorrectionLevel.M :
        return RS_BLOCK_TABLE[(typeNumber - 1) * 4 + 1];
      case QRErrorCorrectionLevel.Q :
        return RS_BLOCK_TABLE[(typeNumber - 1) * 4 + 2];
      case QRErrorCorrectionLevel.H :
        return RS_BLOCK_TABLE[(typeNumber - 1) * 4 + 3];
      default :
        return undefined;
      }
    };

    _this.getRSBlocks = function(typeNumber, errorCorrectionLevel) {

      var rsBlock = getRsBlockTable(typeNumber, errorCorrectionLevel);

      if (typeof rsBlock == 'undefined') {
        throw 'bad rs block @ typeNumber:' + typeNumber +
            '/errorCorrectionLevel:' + errorCorrectionLevel;
      }

      var length = rsBlock.length / 3;

      var list = [];

      for (var i = 0; i < length; i += 1) {

        var count = rsBlock[i * 3 + 0];
        var totalCount = rsBlock[i * 3 + 1];
        var dataCount = rsBlock[i * 3 + 2];

        for (var j = 0; j < count; j += 1) {
          list.push(qrRSBlock(totalCount, dataCount) );
        }
      }

      return list;
    };

    return _this;
  }();

  //---------------------------------------------------------------------
  // qrBitBuffer
  //---------------------------------------------------------------------

  var qrBitBuffer = function() {

    var _buffer = [];
    var _length = 0;

    var _this = {};

    _this.getBuffer = function() {
      return _buffer;
    };

    _this.getAt = function(index) {
      var bufIndex = Math.floor(index / 8);
      return ( (_buffer[bufIndex] >>> (7 - index % 8) ) & 1) == 1;
    };

    _this.put = function(num, length) {
      for (var i = 0; i < length; i += 1) {
        _this.putBit( ( (num >>> (length - i - 1) ) & 1) == 1);
      }
    };

    _this.getLengthInBits = function() {
      return _length;
    };

    _this.putBit = function(bit) {

      var bufIndex = Math.floor(_length / 8);
      if (_buffer.length <= bufIndex) {
        _buffer.push(0);
      }

      if (bit) {
        _buffer[bufIndex] |= (0x80 >>> (_length % 8) );
      }

      _length += 1;
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // qrNumber
  //---------------------------------------------------------------------

  var qrNumber = function(data) {

    var _mode = QRMode.MODE_NUMBER;
    var _data = data;

    var _this = {};

    _this.getMode = function() {
      return _mode;
    };

    _this.getLength = function(buffer) {
      return _data.length;
    };

    _this.write = function(buffer) {

      var data = _data;

      var i = 0;

      while (i + 2 < data.length) {
        buffer.put(strToNum(data.substring(i, i + 3) ), 10);
        i += 3;
      }

      if (i < data.length) {
        if (data.length - i == 1) {
          buffer.put(strToNum(data.substring(i, i + 1) ), 4);
        } else if (data.length - i == 2) {
          buffer.put(strToNum(data.substring(i, i + 2) ), 7);
        }
      }
    };

    var strToNum = function(s) {
      var num = 0;
      for (var i = 0; i < s.length; i += 1) {
        num = num * 10 + chatToNum(s.charAt(i) );
      }
      return num;
    };

    var chatToNum = function(c) {
      if ('0' <= c && c <= '9') {
        return c.charCodeAt(0) - '0'.charCodeAt(0);
      }
      throw 'illegal char :' + c;
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // qrAlphaNum
  //---------------------------------------------------------------------

  var qrAlphaNum = function(data) {

    var _mode = QRMode.MODE_ALPHA_NUM;
    var _data = data;

    var _this = {};

    _this.getMode = function() {
      return _mode;
    };

    _this.getLength = function(buffer) {
      return _data.length;
    };

    _this.write = function(buffer) {

      var s = _data;

      var i = 0;

      while (i + 1 < s.length) {
        buffer.put(
          getCode(s.charAt(i) ) * 45 +
          getCode(s.charAt(i + 1) ), 11);
        i += 2;
      }

      if (i < s.length) {
        buffer.put(getCode(s.charAt(i) ), 6);
      }
    };

    var getCode = function(c) {

      if ('0' <= c && c <= '9') {
        return c.charCodeAt(0) - '0'.charCodeAt(0);
      } else if ('A' <= c && c <= 'Z') {
        return c.charCodeAt(0) - 'A'.charCodeAt(0) + 10;
      } else {
        switch (c) {
        case ' ' : return 36;
        case '$' : return 37;
        case '%' : return 38;
        case '*' : return 39;
        case '+' : return 40;
        case '-' : return 41;
        case '.' : return 42;
        case '/' : return 43;
        case ':' : return 44;
        default :
          throw 'illegal char :' + c;
        }
      }
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // qr8BitByte
  //---------------------------------------------------------------------

  var qr8BitByte = function(data) {

    var _mode = QRMode.MODE_8BIT_BYTE;
    var _data = data;
    var _bytes = qrcode.stringToBytes(data);

    var _this = {};

    _this.getMode = function() {
      return _mode;
    };

    _this.getLength = function(buffer) {
      return _bytes.length;
    };

    _this.write = function(buffer) {
      for (var i = 0; i < _bytes.length; i += 1) {
        buffer.put(_bytes[i], 8);
      }
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // qrKanji
  //---------------------------------------------------------------------

  var qrKanji = function(data) {

    var _mode = QRMode.MODE_KANJI;
    var _data = data;

    var stringToBytes = qrcode.stringToBytesFuncs['SJIS'];
    if (!stringToBytes) {
      throw 'sjis not supported.';
    }
    !function(c, code) {
      // self test for sjis support.
      var test = stringToBytes(c);
      if (test.length != 2 || ( (test[0] << 8) | test[1]) != code) {
        throw 'sjis not supported.';
      }
    }('\u53cb', 0x9746);

    var _bytes = stringToBytes(data);

    var _this = {};

    _this.getMode = function() {
      return _mode;
    };

    _this.getLength = function(buffer) {
      return ~~(_bytes.length / 2);
    };

    _this.write = function(buffer) {

      var data = _bytes;

      var i = 0;

      while (i + 1 < data.length) {

        var c = ( (0xff & data[i]) << 8) | (0xff & data[i + 1]);

        if (0x8140 <= c && c <= 0x9FFC) {
          c -= 0x8140;
        } else if (0xE040 <= c && c <= 0xEBBF) {
          c -= 0xC140;
        } else {
          throw 'illegal char at ' + (i + 1) + '/' + c;
        }

        c = ( (c >>> 8) & 0xff) * 0xC0 + (c & 0xff);

        buffer.put(c, 13);

        i += 2;
      }

      if (i < data.length) {
        throw 'illegal char at ' + (i + 1);
      }
    };

    return _this;
  };

  //=====================================================================
  // GIF Support etc.
  //

  //---------------------------------------------------------------------
  // byteArrayOutputStream
  //---------------------------------------------------------------------

  var byteArrayOutputStream = function() {

    var _bytes = [];

    var _this = {};

    _this.writeByte = function(b) {
      _bytes.push(b & 0xff);
    };

    _this.writeShort = function(i) {
      _this.writeByte(i);
      _this.writeByte(i >>> 8);
    };

    _this.writeBytes = function(b, off, len) {
      off = off || 0;
      len = len || b.length;
      for (var i = 0; i < len; i += 1) {
        _this.writeByte(b[i + off]);
      }
    };

    _this.writeString = function(s) {
      for (var i = 0; i < s.length; i += 1) {
        _this.writeByte(s.charCodeAt(i) );
      }
    };

    _this.toByteArray = function() {
      return _bytes;
    };

    _this.toString = function() {
      var s = '';
      s += '[';
      for (var i = 0; i < _bytes.length; i += 1) {
        if (i > 0) {
          s += ',';
        }
        s += _bytes[i];
      }
      s += ']';
      return s;
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // base64EncodeOutputStream
  //---------------------------------------------------------------------

  var base64EncodeOutputStream = function() {

    var _buffer = 0;
    var _buflen = 0;
    var _length = 0;
    var _base64 = '';

    var _this = {};

    var writeEncoded = function(b) {
      _base64 += String.fromCharCode(encode(b & 0x3f) );
    };

    var encode = function(n) {
      if (n < 0) {
        // error.
      } else if (n < 26) {
        return 0x41 + n;
      } else if (n < 52) {
        return 0x61 + (n - 26);
      } else if (n < 62) {
        return 0x30 + (n - 52);
      } else if (n == 62) {
        return 0x2b;
      } else if (n == 63) {
        return 0x2f;
      }
      throw 'n:' + n;
    };

    _this.writeByte = function(n) {

      _buffer = (_buffer << 8) | (n & 0xff);
      _buflen += 8;
      _length += 1;

      while (_buflen >= 6) {
        writeEncoded(_buffer >>> (_buflen - 6) );
        _buflen -= 6;
      }
    };

    _this.flush = function() {

      if (_buflen > 0) {
        writeEncoded(_buffer << (6 - _buflen) );
        _buffer = 0;
        _buflen = 0;
      }

      if (_length % 3 != 0) {
        // padding
        var padlen = 3 - _length % 3;
        for (var i = 0; i < padlen; i += 1) {
          _base64 += '=';
        }
      }
    };

    _this.toString = function() {
      return _base64;
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // base64DecodeInputStream
  //---------------------------------------------------------------------

  var base64DecodeInputStream = function(str) {

    var _str = str;
    var _pos = 0;
    var _buffer = 0;
    var _buflen = 0;

    var _this = {};

    _this.read = function() {

      while (_buflen < 8) {

        if (_pos >= _str.length) {
          if (_buflen == 0) {
            return -1;
          }
          throw 'unexpected end of file./' + _buflen;
        }

        var c = _str.charAt(_pos);
        _pos += 1;

        if (c == '=') {
          _buflen = 0;
          return -1;
        } else if (c.match(/^\s$/) ) {
          // ignore if whitespace.
          continue;
        }

        _buffer = (_buffer << 6) | decode(c.charCodeAt(0) );
        _buflen += 6;
      }

      var n = (_buffer >>> (_buflen - 8) ) & 0xff;
      _buflen -= 8;
      return n;
    };

    var decode = function(c) {
      if (0x41 <= c && c <= 0x5a) {
        return c - 0x41;
      } else if (0x61 <= c && c <= 0x7a) {
        return c - 0x61 + 26;
      } else if (0x30 <= c && c <= 0x39) {
        return c - 0x30 + 52;
      } else if (c == 0x2b) {
        return 62;
      } else if (c == 0x2f) {
        return 63;
      } else {
        throw 'c:' + c;
      }
    };

    return _this;
  };

  //---------------------------------------------------------------------
  // gifImage (B/W)
  //---------------------------------------------------------------------

  var gifImage = function(width, height) {

    var _width = width;
    var _height = height;
    var _data = new Array(width * height);

    var _this = {};

    _this.setPixel = function(x, y, pixel) {
      _data[y * _width + x] = pixel;
    };

    _this.write = function(out) {

      //---------------------------------
      // GIF Signature

      out.writeString('GIF87a');

      //---------------------------------
      // Screen Descriptor

      out.writeShort(_width);
      out.writeShort(_height);

      out.writeByte(0x80); // 2bit
      out.writeByte(0);
      out.writeByte(0);

      //---------------------------------
      // Global Color Map

      // black
      out.writeByte(0x00);
      out.writeByte(0x00);
      out.writeByte(0x00);

      // white
      out.writeByte(0xff);
      out.writeByte(0xff);
      out.writeByte(0xff);

      //---------------------------------
      // Image Descriptor

      out.writeString(',');
      out.writeShort(0);
      out.writeShort(0);
      out.writeShort(_width);
      out.writeShort(_height);
      out.writeByte(0);

      //---------------------------------
      // Local Color Map

      //---------------------------------
      // Raster Data

      var lzwMinCodeSize = 2;
      var raster = getLZWRaster(lzwMinCodeSize);

      out.writeByte(lzwMinCodeSize);

      var offset = 0;

      while (raster.length - offset > 255) {
        out.writeByte(255);
        out.writeBytes(raster, offset, 255);
        offset += 255;
      }

      out.writeByte(raster.length - offset);
      out.writeBytes(raster, offset, raster.length - offset);
      out.writeByte(0x00);

      //---------------------------------
      // GIF Terminator
      out.writeString(';');
    };

    var bitOutputStream = function(out) {

      var _out = out;
      var _bitLength = 0;
      var _bitBuffer = 0;

      var _this = {};

      _this.write = function(data, length) {

        if ( (data >>> length) != 0) {
          throw 'length over';
        }

        while (_bitLength + length >= 8) {
          _out.writeByte(0xff & ( (data << _bitLength) | _bitBuffer) );
          length -= (8 - _bitLength);
          data >>>= (8 - _bitLength);
          _bitBuffer = 0;
          _bitLength = 0;
        }

        _bitBuffer = (data << _bitLength) | _bitBuffer;
        _bitLength = _bitLength + length;
      };

      _this.flush = function() {
        if (_bitLength > 0) {
          _out.writeByte(_bitBuffer);
        }
      };

      return _this;
    };

    var getLZWRaster = function(lzwMinCodeSize) {

      var clearCode = 1 << lzwMinCodeSize;
      var endCode = (1 << lzwMinCodeSize) + 1;
      var bitLength = lzwMinCodeSize + 1;

      // Setup LZWTable
      var table = lzwTable();

      for (var i = 0; i < clearCode; i += 1) {
        table.add(String.fromCharCode(i) );
      }
      table.add(String.fromCharCode(clearCode) );
      table.add(String.fromCharCode(endCode) );

      var byteOut = byteArrayOutputStream();
      var bitOut = bitOutputStream(byteOut);

      // clear code
      bitOut.write(clearCode, bitLength);

      var dataIndex = 0;

      var s = String.fromCharCode(_data[dataIndex]);
      dataIndex += 1;

      while (dataIndex < _data.length) {

        var c = String.fromCharCode(_data[dataIndex]);
        dataIndex += 1;

        if (table.contains(s + c) ) {

          s = s + c;

        } else {

          bitOut.write(table.indexOf(s), bitLength);

          if (table.size() < 0xfff) {

            if (table.size() == (1 << bitLength) ) {
              bitLength += 1;
            }

            table.add(s + c);
          }

          s = c;
        }
      }

      bitOut.write(table.indexOf(s), bitLength);

      // end code
      bitOut.write(endCode, bitLength);

      bitOut.flush();

      return byteOut.toByteArray();
    };

    var lzwTable = function() {

      var _map = {};
      var _size = 0;

      var _this = {};

      _this.add = function(key) {
        if (_this.contains(key) ) {
          throw 'dup key:' + key;
        }
        _map[key] = _size;
        _size += 1;
      };

      _this.size = function() {
        return _size;
      };

      _this.indexOf = function(key) {
        return _map[key];
      };

      _this.contains = function(key) {
        return typeof _map[key] != 'undefined';
      };

      return _this;
    };

    return _this;
  };

  var createDataURL = function(width, height, getPixel) {
    var gif = gifImage(width, height);
    for (var y = 0; y < height; y += 1) {
      for (var x = 0; x < width; x += 1) {
        gif.setPixel(x, y, getPixel(x, y) );
      }
    }

    var b = byteArrayOutputStream();
    gif.write(b);

    var base64 = base64EncodeOutputStream();
    var bytes = b.toByteArray();
    for (var i = 0; i < bytes.length; i += 1) {
      base64.writeByte(bytes[i]);
    }
    base64.flush();

    return 'data:image/gif;base64,' + base64;
  };

  //---------------------------------------------------------------------
  // returns qrcode function.

  return qrcode;
}();

// multibyte support
!function() {

  qrcode.stringToBytesFuncs['UTF-8'] = function(s) {
    // http://stackoverflow.com/questions/18729405/how-to-convert-utf8-string-to-byte-array
    function toUTF8Array(str) {
      var utf8 = [];
      for (var i=0; i < str.length; i++) {
        var charcode = str.charCodeAt(i);
        if (charcode < 0x80) utf8.push(charcode);
        else if (charcode < 0x800) {
          utf8.push(0xc0 | (charcode >> 6),
              0x80 | (charcode & 0x3f));
        }
        else if (charcode < 0xd800 || charcode >= 0xe000) {
          utf8.push(0xe0 | (charcode >> 12),
              0x80 | ((charcode>>6) & 0x3f),
              0x80 | (charcode & 0x3f));
        }
        // surrogate pair
        else {
          i++;
          // UTF-16 encodes 0x10000-0x10FFFF by
          // subtracting 0x10000 and splitting the
          // 20 bits of 0x0-0xFFFFF into two halves
          charcode = 0x10000 + (((charcode & 0x3ff)<<10)
            | (str.charCodeAt(i) & 0x3ff));
          utf8.push(0xf0 | (charcode >>18),
              0x80 | ((charcode>>12) & 0x3f),
              0x80 | ((charcode>>6) & 0x3f),
              0x80 | (charcode & 0x3f));
        }
      }
      return utf8;
    }
    return toUTF8Array(s);
  };

}();

(function (factory) {
  if (typeof define === 'function' && define.amd) {
      define([], factory);
  } else if (typeof exports === 'object') {
      module.exports = factory();
  }
}(function () {
    return qrcode;
}));
</script><script>var u='__URL__';if(u){document.getElementById('u').textContent=u;var q=qrcode(0,'M');q.addData(u);q.make();document.getElementById('q').innerHTML=q.createSvgTag({cellSize:4,margin:8,scalable:true})}else{document.getElementById('q').remove();document.getElementById('u').textContent='El ordenador no está conectado a la red. Conéctalo y recarga esta página.'}</script></body></html>

#---FIN conectar.html---
#---esperar.html---
<!doctype html><html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Mando PC</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#14171c;color:#f2f0ea;font:18px/1.5 "Segoe UI",system-ui,sans-serif;text-align:center}main{padding:32px;max-width:560px}h1{margin:0 0 8px}p{margin:0 0 8px;color:#a9b0ba}a{color:#37dd9d}i{display:block;width:44px;height:44px;margin:0 auto 24px;border:4px solid #2b313a;border-top-color:#37dd9d;border-radius:50%;animation:g 1s linear infinite}@keyframes g{to{transform:rotate(1turn)}}.mal i{display:none}[hidden]{display:none}</style></head><body><main id="m"><i></i>
<div id="a"><h1>El mando se está encendiendo…</h1><p>Se abrirá solo. Suele tardar unos segundos y, como mucho, un par de minutos.</p></div>
<div id="b" hidden><h1>El mando no responde</h1><p>Reinicia el ordenador y vuelve a abrir «Mando PC». Si sigue igual, ejecuta otra vez el instalador.</p><p>Mientras tanto, esta página lo sigue intentando. También puedes <a href="http://localhost:8765/conectar">probar a abrirlo ahora</a>.</p></div></main>
<script>var u='http://localhost:8765/conectar',t0=Date.now();
function mira(){fetch(u,{mode:'no-cors',cache:'no-store'}).then(function(){location.replace(u)},function(){if(Date.now()-t0>150000){document.getElementById('a').hidden=true;document.getElementById('b').hidden=false;document.getElementById('m').className='mal'}setTimeout(mira,1000)})}
mira()</script></body></html>

#---FIN esperar.html---
#---icono.png---
iVBORw0KGgoAAAANSUhEUgAAALQAAAC0CAIAAACyr5FlAAADF0lEQVR4nO3cy1HcQABF0cbljLwgEMJhTRiE4FAIgVy8aIoCM2/+Uv/OWU+NpKlbb6SNHh7fXwsc8qv1CdAvcRCJg0gcROIgEgeROIjEQSQOInEQiYNIHETiIBIHkTiIxEEkDiJxEImDSBxE4iASB5E4iMRBJA4icRCJg0gcROIgEgeROIjEQSQOInEQiYNIHETiIBIHkTiIxEEkDiJxEImDSBxE4iASB5E4iMRBJA6i3/sf8u3p5c/f5/2Pu523p5dzPnbyqu/1PffSZjnO/BVoq9nfytvTi0Q61/ieQx89a39DakK61T6OSh8d6iWOYkL601EclT760V0cxYR0o8c4Kn00128cxYS01nUclT5aGSCOYkIaGSOOSh87GymOYkL2NVgclT72MWQcxYTsYtQ4Kn1sauw4ignZ0vBxVPrYwiRxFBOygXniqPRxR7PFUUzI/UwYR6WP200bRzEhN5s5jkofV5s/jmJCrrVEHJU+LrVQHMWEXGitOCp9nGnFOIoJOc+icVT6OG7pOIoJOWr1OCp9HCSODybkJ3F8o4+vxPE/E/JJHIfpo4jjCBMijhNW7kMcpy07IQ1eUjucyV6pez7LccKyZRTLccTKWVSW4zBlFMvxkyw+WY5vlPGV5fggi58sRynKCFZfDlkcsfRyKOO4RZdDFudYcTmUcaa1lkMWF1loOZRxqSWWQxbXmX85lHG1mZdDFjeadjmUcbsJl0MW9zLbcijjjuZZDlnc3STLoYwtDL8cstjO2MuhjE2Nuhyy2MGQy6GMfQy2HLLY00jLoYydjbEcsmhigOVQRitdL4cs2up3OZTRXI/LIYtOdLccyuhHR8shi970shzK6FD75ZBFtxovhzJ61mw5ZNG/NsuhjCE8PL6/tj4HOtXL0wodEgeROIjEQSQOInEQiYNIHETiIBIHkTiIxEEkDiJxEImDSBxE4iASB5E4iMRBJA4icRCJg0gcROIgEgeROIjEQSQOInEQiYNIHETiIBIHkTiIxEEkDiJxEImDSBxE4iASB5E4iMRBJA4icRCJg0gcRP8Acc+m1/l1zZ8AAAAASUVORK5CYII=
#---FIN icono.png---
#---raton.png---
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
#---FIN raton.png---
#---manifest.json---
{
 "version": 17,
 "novedades": "En Pantalla puedes cancelar la petici\u00f3n de permiso y desconectarte tocando otra vez el icono del monitor.",
 "files": {
  "servidor.ps1": "dcab7cc5bf69512f7fba1edede34651e1e623f1b19788bfddd5a63ba75ac6ceb",
  "servidor.cs": "1ba9bf78be91e2e05049f0850a2d4fb3187195b4c7141ab773950600ab2ca9b3",
  "pantalla.cs": "34bb213d22a2b531b6f135f05e127c7d93b53d8f14cfd98597a1a6e8ccc5b871",
  "actualizar.ps1": "b5b9aa699c23da2b2468cf21aaed096b944067f95a46b4975cabba34409378ee",
  "elevar.ps1": "2c6f6d3942d050deceed9ca60abf1afc0325c43fd95cee5ac47d4fc001a2db67",
  "desinstalar.ps1": "2248d36545d6791649bd8c65ba0857e2b6bacfb4006ded0221b999e8a4874a88",
  "mando.html": "10ed7cf40c317320b4b6c6f78130b97e6776f1bc5bbf723c5452035dc251b7c9",
  "conectar.html": "c2b1aec9e7f786eff8a08d4b4a3d1c2aa3b71a5f9a6b02957c851a1ebbe36b99",
  "esperar.html": "47d45585db25088d7fed30214ce192c8f231c92b82be85668c7b5b16a025b7ee",
  "icono.png": "a0d2eef9a0337b7a677071988a0a03ce5d7a840b487bf1b731af778083c5143b",
  "raton.png": "27bb620adaa6224ebcf285d8d8ffc0b0eaffe49b7d7d1c11ab787cb12ff3dd6a"
 }
}
#---FIN manifest.json---

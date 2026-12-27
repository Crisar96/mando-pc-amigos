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

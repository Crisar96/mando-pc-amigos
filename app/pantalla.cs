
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
    public static bool VentanaAdmin() { return File.Exists(Path.Combine(Pantalla.Dir, "admin.txt")); }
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

    // ---------- ventana de administrador ----------
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr v, out uint pid);
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(uint acceso, bool h, uint pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("advapi32.dll", SetLastError = true)] static extern bool OpenProcessToken(IntPtr p, uint acceso, out IntPtr t);
    [DllImport("advapi32.dll")] static extern bool GetTokenInformation(IntPtr t, int clase, IntPtr d, int n, out int usado);
    [DllImport("advapi32.dll")] static extern IntPtr GetSidSubAuthorityCount(IntPtr sid);
    [DllImport("advapi32.dll")] static extern IntPtr GetSidSubAuthority(IntPtr sid, uint i);
    static int miNivel = -1;
    // Nivel de integridad del programa: 8192 normal, 12288 administrador. -1 si no se sabe
    static int Nivel(IntPtr proceso) {
      IntPtr t;
      if (!OpenProcessToken(proceso, 8, out t)) return Marshal.GetLastWin32Error() == 5 ? int.MaxValue : -1; // acceso denegado: es de administrador
      IntPtr d = Marshal.AllocHGlobal(256);
      try {
        int n; if (!GetTokenInformation(t, 25, d, 256, out n)) return -1;
        IntPtr sid = Marshal.ReadIntPtr(d); return Marshal.ReadInt32(GetSidSubAuthority(sid, (uint)Marshal.ReadByte(GetSidSubAuthorityCount(sid)) - 1));
      } finally { Marshal.FreeHGlobal(d); CloseHandle(t); }
    }
    // La ventana activa tiene mas permisos que Mando PC, asi que Windows no le deja pasar el raton ni las teclas
    public static bool VentanaAdmin() {
      uint pid; IntPtr v = GetForegroundWindow(); if (v == IntPtr.Zero || GetWindowThreadProcessId(v, out pid) == 0) return false;
      IntPtr p = OpenProcess(0x1000, false, pid); if (p == IntPtr.Zero) return false; // sin datos no se avisa: puede ser un juego con antitrampas
      try { if (miNivel < 0) miNivel = Nivel(GetCurrentProcess()); return miNivel >= 0 && Nivel(p) > miNivel; } finally { CloseHandle(p); }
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
        f.Controls.Add(Letrero(nombre + ". Comprueba que en el m\u00f3vil sale este mismo n\u00famero. Solo se pregunta una vez.\n\nResponde con el rat\u00f3n o el teclado del ordenador: el mando est\u00e1 en pausa.", 10, FontStyle.Regular, 22, 114, 400, 106));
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

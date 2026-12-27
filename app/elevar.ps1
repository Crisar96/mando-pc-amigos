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

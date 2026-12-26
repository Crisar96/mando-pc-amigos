Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { ($_.CommandLine -like '*MandoPC\servidor.ps1*' -or $_.CommandLine -like '*MandoPC\actualizar.ps1*') } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
try { Start-Process netsh.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList 'advfirewall firewall delete rule name="Mando PC"' } catch { }
Remove-Item -ErrorAction SilentlyContinue (Join-Path ([Environment]::GetFolderPath('Startup')) 'Mando PC.lnk'), (Join-Path ([Environment]::GetFolderPath('Startup')) 'Mando PC actualizaciones.lnk'), (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Mando PC.url'), (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Mando PC.lnk'), (Join-Path ([Environment]::GetFolderPath('Programs')) 'Desinstalar Mando PC.lnk')
Set-Location $env:TEMP
Remove-Item -Recurse -Force (Join-Path $env:LOCALAPPDATA 'MandoPC')

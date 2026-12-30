# Creates a desktop shortcut for the local narrative workshop launcher.
param([switch]$Force)
$ErrorActionPreference = 'Stop'
$launcher = 'E:\MyLOG\start-narrative.cmd'
if (-not (Test-Path -LiteralPath $launcher)) { throw "找不到启动器：$launcher" }
$desktop = [Environment]::GetFolderPath('Desktop')
$linkPath = Join-Path $desktop '叙事工坊.lnk'
if ((Test-Path -LiteralPath $linkPath) -and -not $Force) { throw "桌面已有同名快捷方式：$linkPath" }
$shell = New-Object -ComObject WScript.Shell
$link = $shell.CreateShortcut($linkPath)
$link.TargetPath = "$env:SystemRoot\System32\cmd.exe"
$link.Arguments = '/c "' + $launcher + '"'
$link.WorkingDirectory = 'E:\MyLOG'
$link.IconLocation = 'C:\Windows\System32\shell32.dll,13'
$link.Description = '启动本地叙事工坊并打开 http://127.0.0.1:10007/?ws=narrative'
$link.Save()
Get-Item -LiteralPath $linkPath | Select-Object FullName,Length,LastWriteTime

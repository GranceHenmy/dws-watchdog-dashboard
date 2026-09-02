Option Explicit

Dim shell, fso, appDir, mode, ps, command
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
appDir = fso.GetParentFolderName(WScript.ScriptFullName)

If WScript.Arguments.Count < 1 Then WScript.Quit 2
mode = LCase(WScript.Arguments(0))
ps = shell.ExpandEnvironmentStrings("%SystemRoot%") & "\System32\WindowsPowerShell\v1.0\powershell.exe"
shell.CurrentDirectory = appDir

Select Case mode
  Case "watch"
    command = Quote(ps) & " -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File " & Quote(appDir & "\watch-launch.ps1")
  Case "summary"
    command = Quote(ps) & " -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File " & Quote(appDir & "\safe-run.ps1") & " " & mode
  Case "guard"
    command = Quote(ps) & " -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File " & Quote(appDir & "\guard-launch.ps1")
  Case "dashboard"
    command = Quote(ps) & " -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File " & Quote(appDir & "\dashboard-server.ps1")
  Case Else
    WScript.Quit 2
End Select

WScript.Quit shell.Run(command, 0, True)

Function Quote(value)
  Quote = Chr(34) & value & Chr(34)
End Function

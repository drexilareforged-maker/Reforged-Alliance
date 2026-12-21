# fix-ui test driver: sends REAL window messages (WM_KEYDOWN, WM_CHAR, WM_KEYUP) to the hidden window of a test game that this run started,
# when the game's test script logs a sync marker ("TEST sync <name>"). The window's own message handler (ui/app/window.cpp) is what it exercises.
# Never touches another process. The clipboard is set only for the sync "clip" (see below) and the text that was on it is put back.
param([Parameter(Mandatory=$true)][string]$Out, [int]$TimeoutSec = 600, [switch]$NoClipboard)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using System.Collections.Generic; using System.Text;
public static class W {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, StringBuilder s, int n);
  public static List<IntPtr> Of(uint pid) { var r = new List<IntPtr>(); EnumWindows((h, l) => { uint p; GetWindowThreadProcessId(h, out p); if (p == pid) r.Add(h); return true; }, IntPtr.Zero); return r; }
}
'@
$log = Join-Path $Out 'game\out.log'
$leaf = Split-Path -Leaf $Out
$sw = [Diagnostics.Stopwatch]::StartNew()
$pidGame = $null
while (-not $pidGame) {
    if ($sw.Elapsed.TotalSeconds -gt $TimeoutSec) { throw "the game of $leaf did not start" }
    $p = Get-CimInstance Win32_Process -Filter "Name='moho64ui-ladder.exe'" | Where-Object { $_.CommandLine -like "*\$leaf\*" } | Select-Object -First 1
    if ($p) { $pidGame = [uint32]$p.ProcessId } else { Start-Sleep -Milliseconds 500 }
}
"driver: game pid $pidGame"
function Hwnd { foreach ($h in [W]::Of($pidGame)) { $sb = New-Object Text.StringBuilder 256; [void][W]::GetClassNameW($h, $sb, 256); if ($sb.ToString() -notmatch '^(IME|MSCTFIME|GDI\+|Default)') { return $h } } }
function Key([IntPtr]$h, [int]$vk, [int]$ch, [bool]$char = $true) {
    $scan = 0x1e
    [void][W]::PostMessageW($h, 0x100, [IntPtr]$vk, [IntPtr](1 -bor ($scan -shl 16)))      # WM_KEYDOWN
    if ($char) { [void][W]::PostMessageW($h, 0x102, [IntPtr]$ch, [IntPtr](1 -bor ($scan -shl 16))) }  # WM_CHAR (UTF-16 code)
    [void][W]::PostMessageW($h, 0x101, [IntPtr]$vk, [IntPtr](1 -bor ($scan -shl 16) -bor (1 -shl 30) -bor (1 -shl 31)))  # WM_KEYUP
}
# (the key down carries a virtual key that makes no character of its own: VK_F24. The game's message loop calls TranslateMessage, which
#  would make a character of a letter's key down by the thread's layout, and a second one beside the WM_CHAR posted here. A real
#  keyboard with the Russian layout sends the key's own VK, and TranslateMessage makes the Cyrillic WM_CHAR: the window sees the same WM_CHAR.)
function VkOf([char]$c, [int]$i) { return 0x87 }
function TypeText([IntPtr]$h, [string]$t) { $i = 0; foreach ($c in $t.ToCharArray()) { Key $h (VkOf $c $i) ([int]$c); $i++ } }
# the texts, as UTF-16 code points (this file is ASCII: nothing depends on its encoding)
function U([int[]]$codes) { -join ($codes | ForEach-Object { [char]$_ }) }
$ru1 = (U 0x41F,0x440,0x438,0x432,0x435,0x442) + ', ' + (U 0x43C,0x438,0x440) + '! ' + (U 0x42D,0x442,0x43E) + ' ' + (U 0x442,0x435,0x441,0x442) + ': ' + (U 0x401,0x451,0x42A,0x44A,0x42B,0x44B) + ' 123'
$pl  = 'Za' + (U 0x17C,0xF3,0x142,0x107) + ' g' + (U 0x119,0x15B) + 'l' + (U 0x105) + ' ja' + (U 0x17A,0x144)   # Polish: the letters whose codes the key table knows (321-365)
$mix = (U 0x3B1,0x3B2,0x3B3) + ' ' + (U 0xE4,0xF6,0xFC,0xDF) + ' ' + (U 0x41F,0x440,0x438)                      # Greek, German, Russian
$clip = (U 0x412,0x441,0x442,0x430,0x432,0x43A,0x430) + ' ' + (U 0x438,0x437) + ' ' + (U 0x431,0x443,0x444,0x435,0x440,0x430) + ': ' + (U 0x442,0x435,0x441,0x442) + ' ' + (U 0x416,0x436)
Set-Content -Path (Join-Path $Out 'driver-texts.txt') -Value @($ru1, $pl, $mix, $clip) -Encoding UTF8
$done = @{}
$saved = $null; $savedOk = $false
while ($true) {
    if ($sw.Elapsed.TotalSeconds -gt $TimeoutSec) { "driver: timeout"; break }
    if (-not (Get-Process -Id $pidGame -ErrorAction SilentlyContinue)) { "driver: the game ended"; break }
    $lines = Get-Content $log -ErrorAction SilentlyContinue | Where-Object { $_ -match 'TEST sync (\w+)' }
    foreach ($l in $lines) {
        $name = ([regex]::Match($l, 'TEST sync (\w+)')).Groups[1].Value
        if ($done[$name]) { continue }
        $done[$name] = $true
        $h = Hwnd
        if (-not $h) { "driver: no window for $name"; continue }
        switch -Regex ($name) {
            '^ru'    { TypeText $h $ru1; "driver: typed Russian ($name)" }
            '^pl'    { TypeText $h $pl; "driver: typed Polish ($name)" }
            '^mix'   { TypeText $h $mix; "driver: typed Greek/German/Russian ($name)" }
            '^enter' { Key $h 13 13 $false; "driver: Enter ($name)" }
            '^clip'  {
                if ($NoClipboard) { "driver: clipboard skipped" }
                else {
                    Add-Type -AssemblyName System.Windows.Forms
                    $t = [Windows.Forms.Clipboard]::ContainsText(); $any = [Windows.Forms.Clipboard]::GetDataObject().GetFormats().Count
                    if ($any -gt 0 -and -not $t) { "driver: the clipboard holds something that is not text: not touched" }
                    else { $saved = if ($t) { [Windows.Forms.Clipboard]::GetText([Windows.Forms.TextDataFormat]::UnicodeText) } else { $null }; $savedOk = $true
                           [Windows.Forms.Clipboard]::SetText($clip, [Windows.Forms.TextDataFormat]::UnicodeText); "driver: clipboard set to the Russian line" }
                }
            }
            '^unclip' { if ($savedOk) { if ($null -ne $saved) { Add-Type -AssemblyName System.Windows.Forms; [Windows.Forms.Clipboard]::SetText($saved, [Windows.Forms.TextDataFormat]::UnicodeText) } else { Add-Type -AssemblyName System.Windows.Forms; [Windows.Forms.Clipboard]::Clear() }; $savedOk = $false; "driver: the clipboard is as it was" } }
            '^end'   { "driver: end"; return }
        }
    }
    Start-Sleep -Milliseconds 300
}
if ($savedOk) { Add-Type -AssemblyName System.Windows.Forms; if ($null -ne $saved) { [Windows.Forms.Clipboard]::SetText($saved, [Windows.Forms.TextDataFormat]::UnicodeText) } else { [Windows.Forms.Clipboard]::Clear() }; "driver: the clipboard is as it was" }

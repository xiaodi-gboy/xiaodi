param([Parameter(Mandatory)] [string[]]$Images, [string]$Tool = ".\ScreenReader.exe")
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
foreach ($name in $Images) {
    $src = [Drawing.Image]::FromFile((Resolve-Path -LiteralPath $name).Path)
    try {
        if ([Math]::Abs($src.Width/$src.Height - 1280/591) -gt 0.04) { throw "Expected landscape 19.5:9" }
        $bitmap = [Drawing.Bitmap]::new($src,1280,591)
        $rect = [Drawing.Rectangle]::new(0,0,1280,591)
        $pixels = $bitmap.LockBits($rect,[Drawing.Imaging.ImageLockMode]::ReadOnly,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $bytes = [byte[]]::new(1280*591*4)
        [Runtime.InteropServices.Marshal]::Copy($pixels.Scan0,$bytes,0,$bytes.Length)
        $bitmap.UnlockBits($pixels)
        $bitmap.Dispose()
        $info = [Diagnostics.ProcessStartInfo]::new((Resolve-Path -LiteralPath $Tool).Path)
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardInput = $true
        $info.RedirectStandardOutput = $true
        $proc = [Diagnostics.Process]::Start($info)
        $proc.StandardInput.BaseStream.Write($bytes,0,$bytes.Length)
        $proc.StandardInput.BaseStream.Close()
        $proc.StandardOutput.ReadToEnd().Trim()
        $proc.WaitForExit()
        if ($proc.ExitCode -ne 0) { throw "ScreenReader failed" }
        $proc.Dispose()
    } finally { $src.Dispose() }
}

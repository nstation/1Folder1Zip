$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

function Fill-RoundedRectangle(
    [System.Drawing.Graphics]$graphics, [System.Drawing.Brush]$brush,
    [single]$x, [single]$y, [single]$width, [single]$height, [single]$radius
) {
    $diameter = 2 * $radius
    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    try {
        $path.AddArc($x, $y, $diameter, $diameter, 180, 90)
        $path.AddArc($x + $width - $diameter, $y, $diameter, $diameter, 270, 90)
        $path.AddArc($x + $width - $diameter, $y + $height - $diameter, $diameter, $diameter, 0, 90)
        $path.AddArc($x, $y + $height - $diameter, $diameter, $diameter, 90, 90)
        $path.CloseFigure()
        $graphics.FillPath($brush, $path)
    } finally { $path.Dispose() }
}

function Draw-Folder(
    [System.Drawing.Graphics]$graphics, [System.Drawing.Brush]$brush, [single]$dx, [single]$dy
) {
    Fill-RoundedRectangle $graphics $brush (20 + $dx) (42 + $dy) 80 52 4
    Fill-RoundedRectangle $graphics $brush (20 + $dx) (34 + $dy) 30 16 4
    $tabSlope = @(
        [System.Drawing.PointF]::new(46 + $dx, 34 + $dy),
        [System.Drawing.PointF]::new(48 + $dx, 34 + $dy),
        [System.Drawing.PointF]::new(56 + $dx, 42 + $dy),
        [System.Drawing.PointF]::new(46 + $dx, 42 + $dy)
    )
    $graphics.FillPolygon($brush, [System.Drawing.PointF[]]$tabSlope)
}

$iconPath = Join-Path $PSScriptRoot '..\src\OneFolderOneZip.App\Assets\App.ico'
[System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($iconPath)) | Out-Null
$images = @()
$folderBack = [System.Drawing.SolidBrush]::new([System.Drawing.ColorTranslator]::FromHtml('#2563EB'))
$folderMiddle = [System.Drawing.SolidBrush]::new([System.Drawing.ColorTranslator]::FromHtml('#60A5FA'))
$folderFront = [System.Drawing.SolidBrush]::new([System.Drawing.ColorTranslator]::FromHtml('#FBBF24'))
$zipBrush = [System.Drawing.SolidBrush]::new([System.Drawing.ColorTranslator]::FromHtml('#1E293B'))
try {
    foreach ($size in @(16, 20, 24, 32, 40, 48, 64, 128, 256)) {
        $drawSize = $size * 4
        $scale = $drawSize * 0.94 / 90
        $supersampled = [System.Drawing.Bitmap]::new($drawSize, $drawSize, 'Format32bppPArgb')
        $graphics = [System.Drawing.Graphics]::FromImage($supersampled)
        $bitmap = [System.Drawing.Bitmap]::new($size, $size, 'Format32bppPArgb')
        $downsampler = [System.Drawing.Graphics]::FromImage($bitmap)
        $memory = [System.IO.MemoryStream]::new()
        try {
            $graphics.SmoothingMode = 'AntiAlias'
            $graphics.TranslateTransform($drawSize / 2 - 55 * $scale, $drawSize / 2 - 58 * $scale)
            $graphics.ScaleTransform($scale, $scale)
            Draw-Folder $graphics $folderBack -10 -12
            Draw-Folder $graphics $folderMiddle -5 -6
            Draw-Folder $graphics $folderFront 0 0

            if ($size -le 32) {
                $graphics.FillRectangle($zipBrush, 58, 44, 4, 28)
                Fill-RoundedRectangle $graphics $zipBrush 53 70 14 16 3
            } else {
                for ($i = 0; $i -lt 6; $i++) {
                    $graphics.FillRectangle($zipBrush, (56 + 4 * ($i % 2)), (46 + 4 * $i), 4, 4)
                }
                Fill-RoundedRectangle $graphics $zipBrush 54 72 12 14 3
                Fill-RoundedRectangle $graphics $folderFront 58 76 4 6 1
            }

            $downsampler.CompositingMode = 'SourceCopy'
            $downsampler.InterpolationMode = 'HighQualityBicubic'
            $downsampler.PixelOffsetMode = 'HighQuality'
            $downsampler.DrawImage($supersampled, 0, 0, $size, $size)
            $bitmap.Save($memory, [System.Drawing.Imaging.ImageFormat]::Png)
            $images += ,@{ Size=$size; Bytes=$memory.ToArray() }
        } finally {
            $memory.Dispose()
            $downsampler.Dispose()
            $bitmap.Dispose()
            $graphics.Dispose()
            $supersampled.Dispose()
        }
    }
} finally {
    $zipBrush.Dispose()
    $folderFront.Dispose()
    $folderMiddle.Dispose()
    $folderBack.Dispose()
}
$stream = [System.IO.File]::Create($iconPath)
$writer = New-Object System.IO.BinaryWriter($stream)
try {
    $writer.Write([UInt16]0); $writer.Write([UInt16]1); $writer.Write([UInt16]$images.Count)
    $offset = 6 + 16 * $images.Count
    foreach ($entry in $images) {
        $dimension = if ($entry.Size -eq 256) { 0 } else { $entry.Size }
        $writer.Write([Byte]$dimension); $writer.Write([Byte]$dimension)
        $writer.Write([Byte]0); $writer.Write([Byte]0); $writer.Write([UInt16]1); $writer.Write([UInt16]32)
        $writer.Write([UInt32]$entry.Bytes.Length); $writer.Write([UInt32]$offset)
        $offset += $entry.Bytes.Length
    }
    foreach ($entry in $images) { $writer.Write([Byte[]]$entry.Bytes) }
} finally { $writer.Dispose(); $stream.Dispose() }

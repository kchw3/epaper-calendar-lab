[CmdletBinding()]
param(
    [datetime] $Date = (Get-Date),
    [ValidateNotNullOrEmpty()]
    [string] $Title = 'Desk dashboard',
    [ValidateNotNullOrEmpty()]
    [string] $Status = 'Ready',
    [ValidateNotNullOrEmpty()]
    [string] $OutputPath
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

if (-not $OutputPath) {
    $OutputPath = Join-Path $PSScriptRoot 'out\calendar-dashboard.png'
}
$path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
if ([IO.Path]::GetExtension($path) -ine '.png') {
    throw 'Choose a .png output path.'
}
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null

function Write-PanelText {
    param(
        [string] $Text,
        [Drawing.RectangleF] $Bounds,
        [single] $Size,
        [Drawing.Brush] $Brush,
        [Drawing.FontStyle] $Style = [Drawing.FontStyle]::Regular
    )

    $font = [Drawing.Font]::new('Segoe UI', $Size, $Style, [Drawing.GraphicsUnit]::Pixel)
    try {
        $graphics.DrawString($Text, $font, $Brush, $Bounds, $format)
    } finally {
        $font.Dispose()
    }
}

$bitmap = [Drawing.Bitmap]::new(400, 300, [Drawing.Imaging.PixelFormat]::Format24bppRgb)
$graphics = [Drawing.Graphics]::FromImage($bitmap)
$format = [Drawing.StringFormat]::new()
try {
    $graphics.Clear([Drawing.Color]::White)
    $graphics.TextRenderingHint = [Drawing.Text.TextRenderingHint]::SingleBitPerPixelGridFit
    $format.FormatFlags = [Drawing.StringFormatFlags]::NoWrap
    $format.Trimming = [Drawing.StringTrimming]::EllipsisCharacter
    $black = [Drawing.Brushes]::Black
    $red = [Drawing.Brushes]::Red

    $graphics.FillRectangle($red, 20, 18, 360, 4)
    Write-PanelText $Title ([Drawing.RectangleF]::new(17, 35, 366, 38)) 26 $black Bold

    $culture = [Globalization.CultureInfo]::InvariantCulture
    Write-PanelText ($Date.ToString('dd', $culture)) ([Drawing.RectangleF]::new(13, 80, 142, 105)) 88 $red Bold
    Write-PanelText ($Date.ToString('dddd', $culture)) ([Drawing.RectangleF]::new(153, 102, 230, 45)) 33 $black Bold
    Write-PanelText ($Date.ToString('MMMM yyyy', $culture)) ([Drawing.RectangleF]::new(155, 149, 228, 33)) 22 $black

    $graphics.FillRectangle($black, 20, 201, 360, 1)
    Write-PanelText 'STATUS' ([Drawing.RectangleF]::new(18, 220, 226, 23)) 13 $red Bold
    Write-PanelText $Status ([Drawing.RectangleF]::new(18, 246, 228, 37)) 23 $black
    $graphics.FillRectangle($black, 252, 222, 1, 58)

    # Leave x=272..375 and y=224..279 white for a future minute widget.
    $bitmap.Save($path, [Drawing.Imaging.ImageFormat]::Png)
} finally {
    $format.Dispose()
    $graphics.Dispose()
    $bitmap.Dispose()
}

Get-Item -LiteralPath $path

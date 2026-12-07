param(
    [Parameter(Mandatory=$true)][string]$ContentJsonPath,
    [Parameter(Mandatory=$true)][string]$OutputPptxPath,
    [string]$PreviewDir = ""
)

$ErrorActionPreference = "Stop"

# Read UTF-8 JSON content cleanly in Windows PowerShell 5.1
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$jsonText = [System.IO.File]::ReadAllText($ContentJsonPath, $utf8NoBom)
$spec = $jsonText | ConvertFrom-Json

function RgbColor([int]$r, [int]$g, [int]$b) {
    return ($r + ($g * 256) + ($b * 65536))
}

$colNavy   = RgbColor 21 52 84
$colSlate  = RgbColor 67 89 109
$colTeal   = RgbColor 8 124 103
$colLight  = RgbColor 242 246 250
$colRule   = RgbColor 203 215 227
$colWhite  = RgbColor 255 255 255
$colDark   = RgbColor 32 42 52
$colRowAlt = RgbColor 247 250 253

$ppt = New-Object -ComObject PowerPoint.Application
$ppt.Visible = [Microsoft.Office.Core.MsoTriState]::msoTrue
$pres = $ppt.Presentations.Add([Microsoft.Office.Core.MsoTriState]::msoTrue)
# 16:9 widescreen (960 x 540 pt = 13.333 x 7.5 in)
$pres.PageSetup.SlideWidth = 960
$pres.PageSetup.SlideHeight = 540

$fontName = "Microsoft YaHei"

try {
    $pageIdx = 0
    foreach ($sDef in $spec.slides) {
        $pageIdx++
        $slide = $pres.Slides.Add($pageIdx, 12) # ppLayoutBlank = 12
        $slide.FollowMasterBackground = [Microsoft.Office.Core.MsoTriState]::msoFalse
        $slide.Background.Fill.Solid()
        $slide.Background.Fill.ForeColor.RGB = $colWhite

        if ($sDef.layout -eq "cover") {
            # Deep navy top accent banner
            $banner = $slide.Shapes.AddShape(1, 0, 0, 960, 14)
            $banner.Fill.ForeColor.RGB = $colNavy
            $banner.Line.Visible = [Microsoft.Office.Core.MsoTriState]::msoFalse

            $accent = $slide.Shapes.AddShape(1, 56, 130, 8, 220)
            $accent.Fill.ForeColor.RGB = $colTeal
            $accent.Line.Visible = [Microsoft.Office.Core.MsoTriState]::msoFalse

            $tb = $slide.Shapes.AddTextbox(1, 84, 128, 820, 110)
            $tb.TextFrame.WordWrap = [Microsoft.Office.Core.MsoTriState]::msoTrue
            $tb.TextFrame.TextRange.Text = [string]$sDef.title
            $tb.TextFrame.TextRange.Font.Name = $fontName
            $tb.TextFrame.TextRange.Font.Size = 32
            $tb.TextFrame.TextRange.Font.Bold = [Microsoft.Office.Core.MsoTriState]::msoTrue
            $tb.TextFrame.TextRange.Font.Color.RGB = $colNavy

            $sub = $slide.Shapes.AddTextbox(1, 84, 245, 810, 65)
            $sub.TextFrame.WordWrap = [Microsoft.Office.Core.MsoTriState]::msoTrue
            $sub.TextFrame.TextRange.Text = [string]$sDef.subtitle
            $sub.TextFrame.TextRange.Font.Name = $fontName
            $sub.TextFrame.TextRange.Font.Size = 16
            $sub.TextFrame.TextRange.Font.Color.RGB = $colSlate

            $meta = $slide.Shapes.AddTextbox(1, 84, 330, 810, 120)
            $meta.TextFrame.WordWrap = [Microsoft.Office.Core.MsoTriState]::msoTrue
            $meta.TextFrame.TextRange.Text = [string]$sDef.meta
            $meta.TextFrame.TextRange.Font.Name = $fontName
            $meta.TextFrame.TextRange.Font.Size = 12
            $meta.TextFrame.TextRange.Font.Color.RGB = $colDark

            $ft = $slide.Shapes.AddTextbox(1, 56, 495, 848, 28)
            $ft.TextFrame.TextRange.Text = [string]$sDef.footer
            $ft.TextFrame.TextRange.Font.Name = $fontName
            $ft.TextFrame.TextRange.Font.Size = 9.5
            $ft.TextFrame.TextRange.Font.Color.RGB = $colSlate
            continue
        }

        # Standard content slide header
        $topBar = $slide.Shapes.AddShape(1, 0, 0, 960, 6)
        $topBar.Fill.ForeColor.RGB = $colNavy
        $topBar.Line.Visible = [Microsoft.Office.Core.MsoTriState]::msoFalse

        $tBox = $slide.Shapes.AddTextbox(1, 36, 18, 888, 36)
        $tBox.TextFrame.WordWrap = [Microsoft.Office.Core.MsoTriState]::msoTrue
        $tBox.TextFrame.TextRange.Text = [string]$sDef.title
        $tBox.TextFrame.TextRange.Font.Name = $fontName
        $tBox.TextFrame.TextRange.Font.Size = 21
        $tBox.TextFrame.TextRange.Font.Bold = [Microsoft.Office.Core.MsoTriState]::msoTrue
        $tBox.TextFrame.TextRange.Font.Color.RGB = $colNavy

        $sBox = $slide.Shapes.AddTextbox(1, 36, 52, 888, 24)
        $sBox.TextFrame.WordWrap = [Microsoft.Office.Core.MsoTriState]::msoTrue
        $sBox.TextFrame.TextRange.Text = [string]$sDef.subtitle
        $sBox.TextFrame.TextRange.Font.Name = $fontName
        $sBox.TextFrame.TextRange.Font.Size = 10.5
        $sBox.TextFrame.TextRange.Font.Color.RGB = $colSlate

        $hRule = $slide.Shapes.AddShape(1, 36, 78, 888, 1)
        $hRule.Fill.ForeColor.RGB = $colRule
        $hRule.Line.Visible = [Microsoft.Office.Core.MsoTriState]::msoFalse

        # Optional image(s)
        if ($sDef.PSObject.Properties.Name -contains "images" -and $null -ne $sDef.images) {
            foreach ($im in $sDef.images) {
                $imgPath = [string]$im.path
                if (Test-Path $imgPath) {
                    $pic = $slide.Shapes.AddPicture($imgPath, 0, -1, [float]$im.x, [float]$im.y, [float]$im.w, [float]$im.h)
                    $pic.LockAspectRatio = [Microsoft.Office.Core.MsoTriState]::msoTrue
                    # Fit inside bounding box cleanly
                    $scaleW = [float]$im.w / $pic.Width
                    $scaleH = [float]$im.h / $pic.Height
                    $sc = [Math]::Min($scaleW, $scaleH)
                    $pic.Width = $pic.Width * $sc
                    $pic.Height = $pic.Height * $sc
                    $pic.Left = [float]$im.x + ([float]$im.w - $pic.Width) / 2
                    $pic.Top  = [float]$im.y + ([float]$im.h - $pic.Height) / 2
                }
            }
        }

        # Optional cards / bullet boxes
        if ($sDef.PSObject.Properties.Name -contains "boxes" -and $null -ne $sDef.boxes) {
            foreach ($bx in $sDef.boxes) {
                if ($bx.bg -eq $true) {
                    $bgRect = $slide.Shapes.AddShape(1, [float]$bx.x, [float]$bx.y, [float]$bx.w, [float]$bx.h)
                    $bgRect.Fill.ForeColor.RGB = $colLight
                    $bgRect.Line.ForeColor.RGB = $colRule
                    $bgRect.Line.Weight = 0.75
                }
                $tb = $slide.Shapes.AddTextbox(1, [float]$bx.x + 8, [float]$bx.y + 6, [float]$bx.w - 16, [float]$bx.h - 12)
                $tb.TextFrame.WordWrap = [Microsoft.Office.Core.MsoTriState]::msoTrue
                $tb.TextFrame.MarginLeft = 2
                $tb.TextFrame.MarginRight = 2
                $tb.TextFrame.MarginTop = 2
                $tb.TextFrame.MarginBottom = 2
                $tb.TextFrame.TextRange.Text = [string]$bx.text
                $tb.TextFrame.TextRange.Font.Name = $fontName
                $tb.TextFrame.TextRange.Font.Size = [float]$bx.fontSize
                $tb.TextFrame.TextRange.Font.Color.RGB = $colDark
                if ($bx.PSObject.Properties.Name -contains "headingLen" -and [int]$bx.headingLen -gt 0) {
                    $hdr = $tb.TextFrame.TextRange.Characters(1, [int]$bx.headingLen)
                    $hdr.Font.Bold = [Microsoft.Office.Core.MsoTriState]::msoTrue
                    $hdr.Font.Color.RGB = $colNavy
                }
            }
        }

        # Optional native PowerPoint table
        if ($sDef.PSObject.Properties.Name -contains "table" -and $null -ne $sDef.table) {
            $tDef = $sDef.table
            $nR = $tDef.rows.Count
            $nC = $tDef.rows[0].Count
            $tShape = $slide.Shapes.AddTable($nR, $nC, [float]$tDef.x, [float]$tDef.y, [float]$tDef.w, [float]$tDef.h)
            $tbl = $tShape.Table
            $rowH = [Math]::Max(16.0, [float]$tDef.h / $nR)
            for ($r = 1; $r -le $nR; $r++) {
                for ($c = 1; $c -le $nC; $c++) {
                    $cell = $tbl.Cell($r, $c)
                    $cell.Shape.TextFrame.TextRange.Text = [string]$tDef.rows[$r - 1][$c - 1]
                    $cell.Shape.TextFrame.TextRange.Font.Name = $fontName
                    $cell.Shape.TextFrame.TextRange.Font.Size = [float]$tDef.fontSize
                    $cell.Shape.TextFrame.MarginLeft = 3
                    $cell.Shape.TextFrame.MarginRight = 3
                    $cell.Shape.TextFrame.MarginTop = 1
                    $cell.Shape.TextFrame.MarginBottom = 1
                    $cell.Shape.Fill.Solid()
                    if ($r -eq 1) {
                        $cell.Shape.Fill.ForeColor.RGB = $colNavy
                        $cell.Shape.TextFrame.TextRange.Font.Color.RGB = $colWhite
                        $cell.Shape.TextFrame.TextRange.Font.Bold = [Microsoft.Office.Core.MsoTriState]::msoTrue
                    } elseif (($r % 2) -eq 0) {
                        $cell.Shape.Fill.ForeColor.RGB = $colWhite
                        $cell.Shape.TextFrame.TextRange.Font.Color.RGB = $colDark
                    } else {
                        $cell.Shape.Fill.ForeColor.RGB = $colRowAlt
                        $cell.Shape.TextFrame.TextRange.Font.Color.RGB = $colDark
                    }
                }
            }
            for ($r = 1; $r -le $nR; $r++) {
                $tbl.Rows.Item($r).Height = $rowH
            }
        }

        # Footer rule, source text, and page number
        $fRule = $slide.Shapes.AddShape(1, 36, 504, 888, 0.75)
        $fRule.Fill.ForeColor.RGB = $colRule
        $fRule.Line.Visible = [Microsoft.Office.Core.MsoTriState]::msoFalse

        $fBox = $slide.Shapes.AddTextbox(1, 36, 508, 840, 24)
        $fBox.TextFrame.TextRange.Text = [string]$sDef.footer
        $fBox.TextFrame.TextRange.Font.Name = $fontName
        $fBox.TextFrame.TextRange.Font.Size = 8.5
        $fBox.TextFrame.TextRange.Font.Color.RGB = $colSlate

        $pBox = $slide.Shapes.AddTextbox(1, 884, 508, 40, 24)
        $pBox.TextFrame.TextRange.Text = "$pageIdx / $($spec.slides.Count)"
        $pBox.TextFrame.TextRange.Font.Name = $fontName
        $pBox.TextFrame.TextRange.Font.Size = 8.5
        $pBox.TextFrame.TextRange.Font.Color.RGB = $colSlate
    }

    $outDir = Split-Path -Parent $OutputPptxPath
    if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }
    $pres.SaveAs($OutputPptxPath)
    Write-Output "PPTX_SAVED $OutputPptxPath ($pageIdx slides)"

    if ($PreviewDir -ne "") {
        if (-not (Test-Path $PreviewDir)) { New-Item -ItemType Directory -Force -Path $PreviewDir | Out-Null }
        $pres.Export($PreviewDir, "PNG", 1280, 720)
        Write-Output "PPTX_PREVIEW_EXPORTED $PreviewDir"
    }
}
finally {
    $pres.Close()
    $ppt.Quit()
    [System.Runtime.Interopservices.Marshal]::ReleaseComObject($pres) | Out-Null
    [System.Runtime.Interopservices.Marshal]::ReleaseComObject($ppt) | Out-Null
}

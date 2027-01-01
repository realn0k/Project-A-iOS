# Draws all app icons, their previews and the asset catalog. Run on Windows: powershell -File tools\make_icons.ps1
$ErrorActionPreference = 'Stop'
$catalog = Join-Path (Split-Path $PSScriptRoot) 'App\Assets.xcassets'

Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

public static class IconMaker {
    // Everything is drawn twice as large and scaled down, so edges are smooth.
    const int S = 2048;
    delegate void Paint(Graphics g);

    static Color C(string hex, int alpha) {
        return Color.FromArgb(alpha, Convert.ToInt32(hex.Substring(0, 2), 16), Convert.ToInt32(hex.Substring(2, 2), 16), Convert.ToInt32(hex.Substring(4, 2), 16));
    }
    static Color C(string hex) { return C(hex, 255); }

    static LinearGradientBrush Linear(RectangleF r, float angle, params string[] colors) {
        var b = new LinearGradientBrush(r, Color.Black, Color.White, angle);
        var blend = new ColorBlend(colors.Length);
        for (int i = 0; i < colors.Length; i++) { blend.Colors[i] = C(colors[i]); blend.Positions[i] = (float)i / (colors.Length - 1); }
        b.InterpolationColors = blend;
        return b;
    }

    static readonly RectangleF Full = new RectangleF(-2, -2, 1028, 1028);

    static void Back(Graphics g, params string[] colors) {
        using (var b = Linear(Full, 55, colors)) g.FillRectangle(b, Full);
    }

    static void Spot(Graphics g, float x, float y, float r, Color c) {
        using (var p = new GraphicsPath()) {
            p.AddEllipse(x - r, y - r, r * 2, r * 2);
            using (var b = new PathGradientBrush(p)) {
                b.CenterColor = c;
                b.SurroundColors = new[] { Color.FromArgb(0, c) };
                g.FillPath(b, p);
            }
        }
    }

    static void Round(GraphicsPath p, float x, float y, float w, float h, float r) {
        p.StartFigure();
        p.AddArc(x, y, r * 2, r * 2, 180, 90);
        p.AddArc(x + w - r * 2, y, r * 2, r * 2, 270, 90);
        p.AddArc(x + w - r * 2, y + h - r * 2, r * 2, r * 2, 0, 90);
        p.AddArc(x, y + h - r * 2, r * 2, r * 2, 90, 90);
        p.CloseFigure();
    }

    static GraphicsPath Dumbbell() {
        var p = new GraphicsPath(FillMode.Winding);
        Round(p, 172, 398, 56, 228, 28);
        Round(p, 238, 336, 80, 352, 36);
        p.AddRectangle(new RectangleF(300, 484, 424, 56));
        Round(p, 706, 336, 80, 352, 36);
        Round(p, 796, 398, 56, 228, 28);
        return p;
    }

    /// A blurred layer: small picture scaled up.
    static void Blur(Graphics g, int small, float dx, float dy, Paint paint) {
        using (var b = new Bitmap(small, small, PixelFormat.Format32bppPArgb)) {
            using (var s = Graphics.FromImage(b)) {
                s.SmoothingMode = SmoothingMode.AntiAlias;
                s.PixelOffsetMode = PixelOffsetMode.HighQuality;
                s.ScaleTransform(small / 1024f, small / 1024f);
                paint(s);
            }
            using (var a = new ImageAttributes()) {
                a.SetWrapMode(WrapMode.TileFlipXY);
                g.DrawImage(b, new[] { new PointF(dx, dy), new PointF(1024 + dx, dy), new PointF(dx, 1024 + dy) }, new RectangleF(0, 0, small, small), GraphicsUnit.Pixel, a);
            }
        }
    }

    static void Lift(Graphics g, Brush fill, Color shadow) {
        using (var p = Dumbbell()) {
            Blur(g, 44, 0, 26, delegate (Graphics s) { using (var b = new SolidBrush(shadow)) s.FillPath(b, p); });
            g.FillPath(fill, p);
        }
    }

    static void White(Graphics g) { using (var b = Linear(new RectangleF(0, 330, 1024, 364), 90, "FFFFFF", "E8EEFF")) Lift(g, b, Color.FromArgb(90, 0, 0, 40)); }

    static void Wave(Graphics g, float y, float height, float shift, Color c) {
        using (var p = new GraphicsPath()) {
            var pts = new PointF[60];
            for (int i = 0; i < 60; i++) { float x = i * 1064f / 59 - 20; pts[i] = new PointF(x, y + (float)Math.Sin(x / 165 + shift) * height); }
            p.AddCurve(pts);
            p.AddLine(1044, 1044, -20, 1044);
            p.CloseFigure();
            using (var b = new SolidBrush(c)) g.FillPath(b, p);
        }
    }

    static void Ring(Graphics g, float r, float share, string from, string to) {
        var box = new RectangleF(512 - r, 512 - r, r * 2, r * 2);
        using (var pen = new Pen(C(from, 46), 84)) g.DrawEllipse(pen, box);
        using (var b = Linear(new RectangleF(512 - r - 50, 512 - r - 50, r * 2 + 100, r * 2 + 100), 45, from, to))
        using (var pen = new Pen(b, 84)) {
            pen.StartCap = LineCap.Round;
            pen.EndCap = LineCap.Round;
            g.DrawArc(pen, box, -90, 360 * share);
        }
    }

    static void Draw(string name, Graphics g) {
        switch (name) {
            case "Main": Back(g, "3F9BFF", "3672F8", "5B4FE0"); Spot(g, 250, 120, 640, C("FFFFFF", 46)); White(g); break;
            case "MainDark": Back(g, "14213F", "0D1328", "120E2C"); Spot(g, 250, 120, 640, C("5B9BFF", 40)); using (var b = Linear(new RectangleF(160, 330, 704, 364), 20, "6FB4FF", "8F7BFF")) Lift(g, b, Color.FromArgb(120, 0, 0, 0)); break;
            case "MainTinted": Back(g, "202020", "0A0A0A"); using (var b = Linear(new RectangleF(0, 330, 1024, 364), 90, "FFFFFF", "C8C8C8")) Lift(g, b, Color.FromArgb(120, 0, 0, 0)); break;
            case "Midnight": Back(g, "1B2A56", "0C1430", "060A1A"); Spot(g, 760, 160, 520, C("5E8BFF", 70));
                for (int i = 0; i < 26; i++) { float x = (i * 379) % 1000 + 12, y = (i * 211) % 330 + 20; Spot(g, x, y, 5 + i % 4 * 3, C("FFFFFF", 200)); }
                using (var b = Linear(new RectangleF(0, 330, 1024, 364), 90, "CFE0FF", "7FA8FF")) Lift(g, b, Color.FromArgb(150, 0, 0, 20)); break;
            case "Black": Back(g, "000000", "000000"); using (var b = new SolidBrush(Color.White)) Lift(g, b, Color.FromArgb(0, 0, 0, 0)); break;
            case "Graphite": Back(g, "56595F", "33353A", "202226"); Spot(g, 250, 80, 620, C("FFFFFF", 34)); using (var b = Linear(new RectangleF(0, 330, 1024, 364), 90, "FFFFFF", "B9BDC6")) Lift(g, b, Color.FromArgb(120, 0, 0, 0)); break;
            case "Light": Back(g, "FFFFFF", "F1F4FA", "DCE3F0"); using (var b = Linear(new RectangleF(160, 330, 704, 364), 20, "2E8BFF", "5B4FE0")) Lift(g, b, Color.FromArgb(60, 30, 60, 160)); break;
            case "Green": Back(g, "4CE07B", "21B85A", "0B7F4B"); Spot(g, 250, 120, 640, C("FFFFFF", 44)); White(g); break;
            case "Orange": Back(g, "FFC14A", "FF8A1F", "EE4E12"); Spot(g, 250, 120, 640, C("FFFFFF", 50)); White(g); break;
            case "Purple": Back(g, "D07BFF", "9A44EC", "5B1FB4"); Spot(g, 250, 120, 640, C("FFFFFF", 44)); White(g); break;
            case "Red": Back(g, "FF6F61", "F0342F", "A50F2B"); Spot(g, 250, 120, 640, C("FFFFFF", 44)); White(g); break;
            case "Ocean": Back(g, "7BE3EE", "2AA8D8", "0B5FAE"); Spot(g, 220, 120, 520, C("FFFFFF", 90)); Wave(g, 720, 30, 0.4f, C("0E77BE", 150)); Wave(g, 800, 26, 2.4f, C("0A5CA3", 190)); Wave(g, 880, 22, 4.3f, C("07447F", 230)); White(g); break;
            case "Sunset": using (var b = Linear(Full, 90, "3C1E6E", "B8327A", "FF6B4A", "FFC35A")) g.FillRectangle(b, Full);
                Spot(g, 512, 560, 480, C("FFE9A8", 150)); using (var b = Linear(new RectangleF(292, 290, 440, 440), 90, "FFF3B0", "FF9A4D")) g.FillEllipse(b, 292, 292, 440, 440);
                using (var b = new SolidBrush(C("2A0F45"))) Lift(g, b, Color.FromArgb(70, 60, 0, 40)); break;
            case "Forest": Back(g, "CFE8C6", "7DBE8E", "2F7A57"); Spot(g, 730, 230, 330, C("FFFBE0", 200)); Wave(g, 560, 70, 1.2f, C("3C8A62", 200)); Wave(g, 700, 60, 3.6f, C("256B49", 230)); Wave(g, 850, 44, 5.4f, C("164B33")); White(g); break;
            case "Gold": Back(g, "26221A", "141210", "050505"); Spot(g, 512, 512, 620, C("C89B3C", 60)); using (var b = Linear(new RectangleF(150, 330, 724, 364), 28, "FFF0B8", "E2B24A", "A8741A", "F6D887", "C28F2C")) Lift(g, b, Color.FromArgb(170, 0, 0, 0)); break;
            case "Rose": Back(g, "FFD9E1", "FF9FB6", "EE6A92"); Spot(g, 250, 120, 640, C("FFFFFF", 90)); White(g); break;
            case "Ice": Back(g, "FFFFFF", "DDF2FF", "A5D8F7"); Spot(g, 800, 860, 520, C("FFFFFF", 130)); using (var b = Linear(new RectangleF(160, 330, 704, 364), 20, "1C6DB8", "0F3F7E")) Lift(g, b, Color.FromArgb(60, 20, 80, 150)); break;
            case "Neon": Back(g, "120A24", "07060F", "030308");
                using (var p = Dumbbell()) {
                    Blur(g, 26, 0, 0, delegate (Graphics s) { using (var b = Linear(new RectangleF(150, 330, 724, 364), 0, "00F0FF", "FF2BD6")) s.FillPath(b, p); });
                    Blur(g, 60, 0, 0, delegate (Graphics s) { using (var b = Linear(new RectangleF(150, 330, 724, 364), 0, "00F0FF", "FF2BD6")) s.FillPath(b, p); });
                    using (var b = new SolidBrush(C("0A0818"))) g.FillPath(b, p);
                }
                using (var o = new GraphicsPath()) {
                    // The plates and the bar as one outline.
                    using (var b = Linear(new RectangleF(150, 330, 724, 364), 0, "5FF6FF", "FF7BE6"))
                    using (var pen = new Pen(b, 15)) {
                        Round(o, 172, 398, 56, 228, 28); Round(o, 238, 336, 80, 352, 36); Round(o, 706, 336, 80, 352, 36); Round(o, 796, 398, 56, 228, 28);
                        g.DrawPath(pen, o);
                        g.DrawLine(pen, 325, 488, 699, 488);
                        g.DrawLine(pen, 325, 536, 699, 536);
                    }
                }
                break;
            case "Check": Back(g, "45D7C2", "2A9BF0", "4A55E0"); Spot(g, 250, 120, 640, C("FFFFFF", 60));
                Blur(g, 40, 0, 30, delegate (Graphics s) { using (var b = new SolidBrush(Color.FromArgb(90, 0, 10, 60))) s.FillEllipse(b, 222, 222, 580, 580); });
                using (var b = Linear(new RectangleF(222, 222, 580, 580), 90, "FFFFFF", "EAF2FF")) g.FillEllipse(b, 222, 222, 580, 580);
                using (var b = Linear(new RectangleF(340, 370, 350, 300), 35, "2AB6D8", "4A55E0"))
                using (var pen = new Pen(b, 82)) {
                    pen.StartCap = LineCap.Round; pen.EndCap = LineCap.Round; pen.LineJoin = LineJoin.Round;
                    g.DrawLines(pen, new[] { new PointF(382, 524), new PointF(478, 618), new PointF(650, 418) });
                }
                break;
            case "Rings": Back(g, "20242F", "12141B", "090A0E"); Ring(g, 336, 0.8f, "2E8BFF", "7A6BFF"); Ring(g, 232, 0.66f, "22C55E", "8BE36A"); Ring(g, 128, 0.72f, "FF8A1F", "FFD04A"); break;
        }
    }

    public static void Save(string name, string file, int size) {
        using (var big = new Bitmap(S, S, PixelFormat.Format32bppPArgb)) {
            using (var g = Graphics.FromImage(big)) {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                g.ScaleTransform(S / 1024f, S / 1024f);
                Draw(name, g);
            }
            // No alpha channel: the App Store format and AltStore both expect that.
            using (var small = new Bitmap(size, size, PixelFormat.Format24bppRgb)) {
                using (var g = Graphics.FromImage(small))
                using (var a = new ImageAttributes()) {
                    a.SetWrapMode(WrapMode.TileFlipXY);
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                    g.CompositingQuality = CompositingQuality.HighQuality;
                    g.DrawImage(big, new Rectangle(0, 0, size, size), 0, 0, S, S, GraphicsUnit.Pixel, a);
                }
                Directory.CreateDirectory(Path.GetDirectoryName(file));
                small.Save(file, ImageFormat.Png);
            }
        }
    }
}
'@

$utf8 = New-Object Text.UTF8Encoding $false
function Write-Json([string]$path, [string]$text) {
    New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
    [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n") + "`n", $utf8)
}
$info = '"info" : { "author" : "xcode", "version" : 1 }'

Write-Json "$catalog\Contents.json" "{ $info }"
$names = 'Main', 'Midnight', 'Black', 'Graphite', 'Light', 'Green', 'Orange', 'Purple', 'Red', 'Ocean', 'Sunset', 'Forest', 'Gold', 'Rose', 'Ice', 'Neon', 'Check', 'Rings'
foreach ($n in $names) {
    $set = if ($n -eq 'Main') { 'AppIcon' } else { "AppIcon-$n" }
    [IconMaker]::Save($n, "$catalog\$set.appiconset\icon.png", 1024)
    [IconMaker]::Save($n, "$catalog\Preview-$n.imageset\preview.png", 256)
    $images = '{ "filename" : "icon.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }'
    if ($n -eq 'Main') {
        [IconMaker]::Save('MainDark', "$catalog\$set.appiconset\dark.png", 1024)
        [IconMaker]::Save('MainTinted', "$catalog\$set.appiconset\tinted.png", 1024)
        $images += ",`n    { `"appearances`" : [ { `"appearance`" : `"luminosity`", `"value`" : `"dark`" } ], `"filename`" : `"dark.png`", `"idiom`" : `"universal`", `"platform`" : `"ios`", `"size`" : `"1024x1024`" }"
        $images += ",`n    { `"appearances`" : [ { `"appearance`" : `"luminosity`", `"value`" : `"tinted`" } ], `"filename`" : `"tinted.png`", `"idiom`" : `"universal`", `"platform`" : `"ios`", `"size`" : `"1024x1024`" }"
    }
    Write-Json "$catalog\$set.appiconset\Contents.json" "{`n  `"images`" : [`n    $images`n  ],`n  $info`n}"
    Write-Json "$catalog\Preview-$n.imageset\Contents.json" "{`n  `"images`" : [ { `"filename`" : `"preview.png`", `"idiom`" : `"universal`" } ],`n  $info`n}"
}

function Write-Color([string]$name, [string]$hex) {
    $r, $g, $b = 0, 2, 4 | ForEach-Object { '0x' + $hex.Substring($_, 2) }
    Write-Json "$catalog\$name.colorset\Contents.json" "{`n  `"colors`" : [ { `"color`" : { `"color-space`" : `"srgb`", `"components`" : { `"alpha`" : `"1.000`", `"red`" : `"$r`", `"green`" : `"$g`", `"blue`" : `"$b`" } }, `"idiom`" : `"universal`" } ],`n  $info`n}"
}
Write-Color 'AccentColor' '0A84FF'
Write-Color 'LaunchBackground' '0E0F13'
"Icons: $($names.Count)"

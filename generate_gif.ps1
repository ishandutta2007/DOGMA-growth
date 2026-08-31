$csharpCode = @"
using System;
using System.IO;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class SocialPreviewGifGeneratorV3 {
    [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleDC(IntPtr hdc);
    [DllImport("gdi32.dll")] public static extern bool DeleteDC(IntPtr hdc);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateDIBSection(IntPtr hdc, ref BITMAPINFO pbmi, uint iUsage, out IntPtr ppvBits, IntPtr hSection, uint dwOffset);
    [DllImport("gdi32.dll")] public static extern IntPtr SelectObject(IntPtr hdc, IntPtr hgdiobj);
    [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr hObject);
    [DllImport("gdi32.dll")] public static extern IntPtr CreateFontW(int nHeight, int nWidth, int nEscapement, int nOrientation, int fnWeight, uint fdwItalic, uint fdwUnderline, uint fdwStrikeOut, uint fdwCharSet, uint fdwOutputPrecision, uint fdwClipPrecision, uint fdwQuality, uint fdwPitchAndFamily, [MarshalAs(UnmanagedType.LPWStr)] string lpszFace);
    [DllImport("gdi32.dll")] public static extern uint SetTextColor(IntPtr hdc, uint crColor);
    [DllImport("gdi32.dll")] public static extern int SetBkMode(IntPtr hdc, int iBkMode);
    [DllImport("gdi32.dll")] public static extern int SetTextCharacterExtra(IntPtr hdc, int nCharExtra);
    [DllImport("user32.dll")] public static extern int DrawTextW(IntPtr hDC, [MarshalAs(UnmanagedType.LPWStr)] string lpString, int nCount, ref RECT lpRect, uint uFormat);

    [StructLayout(LayoutKind.Sequential)]
    public struct RECT {
        public int Left; public int Top; public int Right; public int Bottom;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct BITMAPINFOHEADER {
        public int biSize; public int biWidth; public int biHeight; public short biPlanes; public short biBitCount;
        public int biCompression; public int biSizeImage; public int biXPelsPerMeter; public int biYPelsPerMeter;
        public int biClrUsed; public int biClrImportant;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct BITMAPINFO {
        public BITMAPINFOHEADER bmiHeader;
        public int bmiColors;
    }

    public struct PointD {
        public double X;
        public double Y;
        public PointD(double x, double y) { X = x; Y = y; }
    }

    public static byte[] RenderTextBitmap(int width, int height, string text, string fontName, int fontSize, int fontWeight, int charExtra, int top, int bottom) {
        IntPtr hdc = CreateCompatibleDC(IntPtr.Zero);
        BITMAPINFO bmi = new BITMAPINFO();
        bmi.bmiHeader.biSize = Marshal.SizeOf(typeof(BITMAPINFOHEADER));
        bmi.bmiHeader.biWidth = width;
        bmi.bmiHeader.biHeight = -height; // Top-down
        bmi.bmiHeader.biPlanes = 1;
        bmi.bmiHeader.biBitCount = 32;
        bmi.bmiHeader.biCompression = 0;

        IntPtr pBits;
        IntPtr hBmp = CreateDIBSection(hdc, ref bmi, 0, out pBits, IntPtr.Zero, 0);
        IntPtr oldBmp = SelectObject(hdc, hBmp);

        IntPtr hFont = CreateFontW(-fontSize, 0, 0, 0, fontWeight, 0, 0, 0, 1, 0, 0, 5, 0, fontName); // CLEARTYPE_QUALITY
        IntPtr oldFont = SelectObject(hdc, hFont);

        SetBkMode(hdc, 1); // TRANSPARENT
        SetTextColor(hdc, 0x00FFFFFF); // White text
        if (charExtra > 0) SetTextCharacterExtra(hdc, charExtra);

        RECT rect = new RECT { Left = 0, Top = top, Right = width, Bottom = bottom };
        DrawTextW(hdc, text, text.Length, ref rect, 0x00000001 | 0x00000004 | 0x00000020); // DT_CENTER | DT_VCENTER | DT_SINGLELINE

        byte[] mask = new byte[width * height];
        byte[] rawPixels = new byte[width * height * 4];
        Marshal.Copy(pBits, rawPixels, 0, rawPixels.Length);

        for (int i = 0; i < width * height; i++) {
            byte b = rawPixels[i * 4];
            byte g = rawPixels[i * 4 + 1];
            byte r = rawPixels[i * 4 + 2];
            mask[i] = (byte)Math.Max(r, Math.Max(g, b));
        }

        SelectObject(hdc, oldFont);
        DeleteObject(hFont);
        SelectObject(hdc, oldBmp);
        DeleteObject(hBmp);
        DeleteDC(hdc);

        return mask;
    }

    private static PointD QuadBezier(PointD p0, PointD p1, PointD p2, double t) {
        double u = 1 - t;
        double x = u * u * p0.X + 2 * u * t * p1.X + t * t * p2.X;
        double y = u * u * p0.Y + 2 * u * t * p1.Y + t * t * p2.Y;
        return new PointD(x, y);
    }

    private static List<PointD> SampleSvgPath(PointD p0, PointD q1, PointD p1, PointD p2, int stepsPerSegment) {
        PointD q2 = new PointD(2 * p1.X - q1.X, 2 * p1.Y - q1.Y);

        List<PointD> points = new List<PointD>();
        for (int i = 0; i <= stepsPerSegment; i++) {
            double t = (double)i / stepsPerSegment;
            points.Add(QuadBezier(p0, q1, p1, t));
        }
        for (int i = 1; i <= stepsPerSegment; i++) {
            double t = (double)i / stepsPerSegment;
            points.Add(QuadBezier(p1, q2, p2, t));
        }
        return points;
    }

    public static void GenerateGif(string outputPath) {
        int width = 640;
        int height = 320;
        int numFrames = 40;
        int frameDelayCs = 7; // 70ms per frame (14.3 FPS, 2.8s smooth loop)

        // Banner viewBox: 0 0 800 200
        // Target: strictly 640x320 with 50px top and bottom padding
        // Content area: 640 x 220, top = 50, bottom = 270
        double scaleX = 640.0 / 800.0;
        double scaleY = 220.0 / 200.0;
        double offsetY = 50.0;

        Func<double, double, PointD> mapPt = (x, y) => new PointD(x * scaleX, offsetY + y * scaleY);

        // 5 paths from banner.svg:
        var rawCurves = new[] {
            new { p0 = mapPt(-50, 150), q1 = mapPt(150, 50), p1 = mapPt(350, 120), p2 = mapPt(850, 70), r = (byte)0x18, g = (byte)0x77, b = (byte)0xf2, delay = 0.0 }, // Meta
            new { p0 = mapPt(-50, 180), q1 = mapPt(200, 90), p1 = mapPt(400, 160), p2 = mapPt(850, 100), r = (byte)0xff, g = (byte)0x99, b = (byte)0x00, delay = 0.2 }, // Amazon
            new { p0 = mapPt(-50, 120), q1 = mapPt(250, 140), p1 = mapPt(450, 80), p2 = mapPt(850, 130), r = (byte)0x34, g = (byte)0xa8, b = (byte)0x53, delay = 0.8 }, // Alphabet
            new { p0 = mapPt(-50, 200), q1 = mapPt(300, 100), p1 = mapPt(500, 180), p2 = mapPt(850, 110), r = (byte)0xe5, g = (byte)0x09, b = (byte)0x14, delay = 0.6 }, // Netflix
            new { p0 = mapPt(-50, 100), q1 = mapPt(100, 180), p1 = mapPt(300, 140), p2 = mapPt(850, 60), r = (byte)0x00, g = (byte)0xa4, b = (byte)0xef, delay = 1.0 }  // Microsoft
        };

        var sampledCurves = new List<List<PointD>>();
        foreach (var c in rawCurves) {
            sampledCurves.Add(SampleSvgPath(c.p0, c.q1, c.p1, c.p2, 400));
        }

        // Base gradient background (#1e293b to #0f172a)
        byte[] bgR = new byte[width * height];
        byte[] bgG = new byte[width * height];
        byte[] bgB = new byte[width * height];

        for (int y = 0; y < height; y++) {
            for (int x = 0; x < width; x++) {
                int idx = y * width + x;
                double t = (double)(x + y) / (width + height);
                bgR[idx] = (byte)(30 * (1 - t) + 15 * t);
                bgG[idx] = (byte)(41 * (1 - t) + 23 * t);
                bgB[idx] = (byte)(59 * (1 - t) + 42 * t);
            }
        }

        byte[] palette = BuildOptimized128Palette();
        byte[,,] lut = BuildColorLookupTable(palette, 128);

        List<byte[]> indexedFrames = new List<byte[]>();
        double totalDuration = 4.0;

        for (int f = 0; f < numFrames; f++) {
            double curTime = ((double)f / numFrames) * totalDuration;
            
            // Smooth float oscillation
            double floatNorm = 0.5 - 0.5 * Math.Cos(2.0 * Math.PI * (double)f / numFrames);
            int floatY = -(int)Math.Round(floatNorm * 8.0);

            byte[] frameR = (byte[])bgR.Clone();
            byte[] frameG = (byte[])bgG.Clone();
            byte[] frameB = (byte[])bgB.Clone();

            // 1. Draw animated lines with stroke dash / flowing draw wave
            for (int cIdx = 0; cIdx < rawCurves.Length; cIdx++) {
                var curve = rawCurves[cIdx];
                var pts = sampledCurves[cIdx];
                
                double localTime = (curTime + curve.delay) % totalDuration;
                double tNorm = localTime / totalDuration; // 0 to 1

                // Flowing draw pulse along full line
                DrawFlowingCurve(frameR, frameG, frameB, width, height, pts, tNorm, curve.r, curve.g, curve.b);
            }

            // 2. Render Text
            int titleCenterY = 138 + floatY;
            int subtitleCenterY = 176 + floatY;

            byte[] titleMask = RenderTextBitmap(width, height, "DOGMAZ Growth", "Segoe UI", 42, 800, 0, titleCenterY - 35, titleCenterY + 35);
            byte[] subMask = RenderTextBitmap(width, height, "ENGINEERING HEADCOUNT TRENDS", "Segoe UI", 15, 600, 4, subtitleCenterY - 20, subtitleCenterY + 20);

            // Blend Title (#f8fafc -> 248, 250, 252)
            for (int i = 0; i < width * height; i++) {
                byte m = titleMask[i];
                if (m > 0) {
                    double alpha = m / 255.0;
                    frameR[i] = (byte)(frameR[i] * (1 - alpha) + 248 * alpha);
                    frameG[i] = (byte)(frameG[i] * (1 - alpha) + 250 * alpha);
                    frameB[i] = (byte)(frameB[i] * (1 - alpha) + 252 * alpha);
                }
            }

            // Blend Subtitle (#94a3b8 -> 148, 163, 184)
            for (int i = 0; i < width * height; i++) {
                byte m = subMask[i];
                if (m > 0) {
                    double alpha = m / 255.0;
                    frameR[i] = (byte)(frameR[i] * (1 - alpha) + 148 * alpha);
                    frameG[i] = (byte)(frameG[i] * (1 - alpha) + 163 * alpha);
                    frameB[i] = (byte)(frameB[i] * (1 - alpha) + 184 * alpha);
                }
            }

            // Fast quantize using LUT
            byte[] indexed = new byte[width * height];
            for (int i = 0; i < width * height; i++) {
                indexed[i] = lut[frameR[i] >> 2, frameG[i] >> 2, frameB[i] >> 2];
            }
            indexedFrames.Add(indexed);
        }

        using (FileStream fs = new FileStream(outputPath, FileMode.Create, FileAccess.Write)) {
            WriteGifFile(fs, width, height, palette, 128, indexedFrames, frameDelayCs);
        }
    }

    private static void DrawFlowingCurve(byte[] fR, byte[] fG, byte[] fB, int width, int height, List<PointD> pts, double tNorm, byte cr, byte cg, byte cb) {
        double radius = 1.9;
        int totalPts = pts.Count;

        for (int i = 0; i < totalPts - 1; i++) {
            PointD pA = pts[i];
            PointD pB = pts[i + 1];

            double ptFrac = (double)i / (totalPts - 1);
            // Dynamic brightness/alpha wave along path:
            // Base line opacity ~0.25 + glowing pulse ~0.55 traveling smoothly
            double wavePhase = (ptFrac - tNorm) * 2.0 * Math.PI;
            double wave = 0.5 + 0.5 * Math.Cos(wavePhase); // 0 to 1
            double alpha = 0.22 + 0.40 * wave; // smoothly between 0.22 and 0.62

            int minX = Math.Max(0, (int)Math.Floor(Math.Min(pA.X, pB.X) - radius - 1));
            int maxX = Math.Min(width - 1, (int)Math.Ceiling(Math.Max(pA.X, pB.X) + radius + 1));
            int minY = Math.Max(0, (int)Math.Floor(Math.Min(pA.Y, pB.Y) - radius - 1));
            int maxY = Math.Min(height - 1, (int)Math.Ceiling(Math.Max(pA.Y, pB.Y) + radius + 1));

            double dx = pB.X - pA.X;
            double dy = pB.Y - pA.Y;
            double lenSq = dx * dx + dy * dy;

            for (int y = minY; y <= maxY; y++) {
                for (int x = minX; x <= maxX; x++) {
                    double t = lenSq == 0 ? 0 : ((x - pA.X) * dx + (y - pA.Y) * dy) / lenSq;
                    t = Math.Max(0, Math.Min(1, t));
                    double projX = pA.X + t * dx;
                    double projY = pA.Y + t * dy;
                    double dist = Math.Sqrt((x - projX) * (x - projX) + (y - projY) * (y - projY));

                    if (dist <= radius) {
                        double coverage = 1.0 - (dist / radius);
                        double a = alpha * coverage;
                        int idx = y * width + x;
                        fR[idx] = (byte)(fR[idx] * (1 - a) + cr * a);
                        fG[idx] = (byte)(fG[idx] * (1 - a) + cg * a);
                        fB[idx] = (byte)(fB[idx] * (1 - a) + cb * a);
                    }
                }
            }
        }
    }

    private static byte[] BuildOptimized128Palette() {
        byte[] pal = new byte[128 * 3];
        int p = 0;

        // 1. Background gradient ramp (32 levels)
        for (int i = 0; i < 32; i++) {
            double t = i / 31.0;
            pal[p++] = (byte)(30 * (1 - t) + 15 * t);
            pal[p++] = (byte)(41 * (1 - t) + 23 * t);
            pal[p++] = (byte)(59 * (1 - t) + 42 * t);
        }

        // 2. Text colors (Title white shades + Subtitle slate shades) (32 levels)
        for (int i = 0; i < 16; i++) {
            double t = i / 15.0;
            pal[p++] = (byte)(25 * (1 - t) + 248 * t);
            pal[p++] = (byte)(35 * (1 - t) + 250 * t);
            pal[p++] = (byte)(50 * (1 - t) + 252 * t);
        }
        for (int i = 0; i < 16; i++) {
            double t = i / 15.0;
            pal[p++] = (byte)(25 * (1 - t) + 148 * t);
            pal[p++] = (byte)(35 * (1 - t) + 163 * t);
            pal[p++] = (byte)(50 * (1 - t) + 184 * t);
        }

        // 3. 5 Brand line colors (12 levels each = 60 levels)
        byte[][] brandColors = new byte[][] {
            new byte[] { 0x18, 0x77, 0xf2 }, // Meta
            new byte[] { 0xff, 0x99, 0x00 }, // Amazon
            new byte[] { 0x34, 0xa8, 0x53 }, // Alphabet
            new byte[] { 0xe5, 0x09, 0x14 }, // Netflix
            new byte[] { 0x00, 0xa4, 0xef }  // Microsoft
        };

        foreach (var bc in brandColors) {
            for (int i = 0; i < 12; i++) {
                double t = i / 11.0;
                pal[p++] = (byte)(25 * (1 - t) + bc[0] * t);
                pal[p++] = (byte)(35 * (1 - t) + bc[1] * t);
                pal[p++] = (byte)(50 * (1 - t) + bc[2] * t);
            }
        }

        while (p < 128 * 3) {
            pal[p++] = 0;
        }

        return pal;
    }

    private static byte[,,] BuildColorLookupTable(byte[] palette, int numColors) {
        byte[,,] lut = new byte[64, 64, 64];
        for (int r = 0; r < 64; r++) {
            int fullR = (r << 2) + 2;
            for (int g = 0; g < 64; g++) {
                int fullG = (g << 2) + 2;
                for (int b = 0; b < 64; b++) {
                    int fullB = (b << 2) + 2;

                    int bestDist = int.MaxValue;
                    byte bestIdx = 0;

                    for (int c = 0; c < numColors; c++) {
                        int dr = fullR - palette[c * 3];
                        int dg = fullG - palette[c * 3 + 1];
                        int db = fullB - palette[c * 3 + 2];
                        int dist = 2 * dr * dr + 4 * dg * dg + 3 * db * db;
                        if (dist < bestDist) {
                            bestDist = dist;
                            bestIdx = (byte)c;
                            if (dist == 0) break;
                        }
                    }
                    lut[r, g, b] = bestIdx;
                }
            }
        }
        return lut;
    }

    private static void WriteGifFile(Stream s, int width, int height, byte[] palette, int numColors, List<byte[]> frames, int delayCs) {
        byte[] header = System.Text.Encoding.ASCII.GetBytes("GIF89a");
        s.Write(header, 0, 6);

        int colorBits = 6; // 128 colors
        byte packed = (byte)(0x80 | (colorBits << 4) | colorBits);

        s.WriteByte((byte)(width & 0xFF));
        s.WriteByte((byte)((width >> 8) & 0xFF));
        s.WriteByte((byte)(height & 0xFF));
        s.WriteByte((byte)((height >> 8) & 0xFF));
        s.WriteByte(packed);
        s.WriteByte(0);
        s.WriteByte(0);

        s.Write(palette, 0, numColors * 3);

        s.WriteByte(0x21);
        s.WriteByte(0xFF);
        s.WriteByte(11);
        byte[] appName = System.Text.Encoding.ASCII.GetBytes("NETSCAPE2.0");
        s.Write(appName, 0, 11);
        s.WriteByte(3);
        s.WriteByte(1);
        s.WriteByte(0);
        s.WriteByte(0);
        s.WriteByte(0);

        foreach (var frame in frames) {
            s.WriteByte(0x21);
            s.WriteByte(0xF9);
            s.WriteByte(4);
            s.WriteByte(0x04);
            s.WriteByte((byte)(delayCs & 0xFF));
            s.WriteByte((byte)((delayCs >> 8) & 0xFF));
            s.WriteByte(0);
            s.WriteByte(0);

            s.WriteByte(0x2C);
            s.WriteByte(0); s.WriteByte(0);
            s.WriteByte(0); s.WriteByte(0);
            s.WriteByte((byte)(width & 0xFF));
            s.WriteByte((byte)((width >> 8) & 0xFF));
            s.WriteByte((byte)(height & 0xFF));
            s.WriteByte((byte)((height >> 8) & 0xFF));
            s.WriteByte(0);

            s.WriteByte(7);
            CompressLzw(s, frame, 7);
            s.WriteByte(0);
        }

        s.WriteByte(0x3B);
    }

    private static void CompressLzw(Stream s, byte[] pixels, int minCodeSize) {
        int clearCode = 1 << minCodeSize;
        int eoiCode = clearCode + 1;
        int nextCode = eoiCode + 1;
        int curCodeSize = minCodeSize + 1;
        int maxCode = 1 << curCodeSize;

        Dictionary<long, int> table = new Dictionary<long, int>(4096);

        int bitAccum = 0;
        int bitCount = 0;
        byte[] block = new byte[255];
        int blockPos = 0;

        Action<int> writeCode = (code) => {
            bitAccum |= (code << bitCount);
            bitCount += curCodeSize;
            while (bitCount >= 8) {
                block[blockPos++] = (byte)(bitAccum & 0xFF);
                bitAccum >>= 8;
                bitCount -= 8;
                if (blockPos == 255) {
                    s.WriteByte(255);
                    s.Write(block, 0, 255);
                    blockPos = 0;
                }
            }
        };

        writeCode(clearCode);

        int prefix = pixels[0];

        for (int i = 1; i < pixels.Length; i++) {
            int k = pixels[i];
            long key = ((long)prefix << 16) | (long)k;

            int code;
            if (table.TryGetValue(key, out code)) {
                prefix = code;
            } else {
                writeCode(prefix);

                if (nextCode < 4096) {
                    table[key] = nextCode++;
                    if (nextCode > maxCode && curCodeSize < 12) {
                        curCodeSize++;
                        maxCode = 1 << curCodeSize;
                    }
                } else {
                    writeCode(clearCode);
                    table.Clear();
                    curCodeSize = minCodeSize + 1;
                    maxCode = 1 << curCodeSize;
                    nextCode = eoiCode + 1;
                }
                prefix = k;
            }
        }

        writeCode(prefix);
        writeCode(eoiCode);

        if (bitCount > 0) {
            block[blockPos++] = (byte)(bitAccum & 0xFF);
        }
        if (blockPos > 0) {
            s.WriteByte((byte)blockPos);
            s.Write(block, 0, blockPos);
        }
    }
}
"@

Add-Type -TypeDefinition $csharpCode -ErrorAction SilentlyContinue
$target = Join-Path (Get-Location) "assets\banner.gif"
[SocialPreviewGifGeneratorV3]::GenerateGif($target)

$fileInfo = Get-Item $target
Write-Output "Generated GIF: $($fileInfo.FullName)"
Write-Output "Size: $($fileInfo.Length) bytes ($([math]::Round($fileInfo.Length / 1KB, 2)) KB)"

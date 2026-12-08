// アプリアイコン（1024px PNG）を描画する。使い方: swift scripts/make_icon.swift <出力.png>
import AppKit

let size: CGFloat = 1024
let output = CommandLine.arguments.dropFirst().first ?? "AppIcon.png"
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

// macOSアイコンの標準グリッド：824pxの角丸四角を中央に置く。
let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
let platePath = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
ctx.addPath(platePath); ctx.setFillColor(color(0x15171f)); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(platePath); ctx.clip()
let gradient = CGGradient(colorsSpace: space, colors: [color(0x272b3a), color(0x111318)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
ctx.restoreGState()

// 3本の残量ゲージ（Gemini・Codex・Claude を想定した色）。
let bars: [(UInt32, CGFloat)] = [(0x5b8def, 0.82), (0x34c38f, 0.55), (0xe8875b, 0.30)]
let barWidth: CGFloat = 150, gap: CGFloat = 70
let trackHeight: CGFloat = 560, bottom: CGFloat = 232
let startX = (size - (barWidth * 3 + gap * 2)) / 2
for (index, (hex, fraction)) in bars.enumerated() {
    let x = startX + CGFloat(index) * (barWidth + gap)
    let track = CGPath(roundedRect: CGRect(x: x, y: bottom, width: barWidth, height: trackHeight),
                       cornerWidth: 40, cornerHeight: 40, transform: nil)
    ctx.addPath(track); ctx.setFillColor(color(0xffffff, 0.08)); ctx.fillPath()
    let fill = CGPath(roundedRect: CGRect(x: x, y: bottom, width: barWidth, height: trackHeight * fraction),
                      cornerWidth: 40, cornerHeight: 40, transform: nil)
    ctx.addPath(fill); ctx.setFillColor(color(hex)); ctx.fillPath()
}

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("wrote \(output)")

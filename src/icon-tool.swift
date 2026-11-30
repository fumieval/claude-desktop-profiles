// Icon helper for install.sh.
//   icon-tool tint   <in.png> <out.png> <radians>  rotate the hue of an image and save it as PNG
//   icon-tool swatch <in.png> <radians>            print "R G B" (0-255): the icon's main color after rotating its hue
import AppKit
import CoreImage

func fail(_ message: String) -> Never {
  FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
  exit(2)
}

func tinted(_ path: String, _ radians: Double) -> CGImage {
  guard let input = CIImage(contentsOf: URL(fileURLWithPath: path)) else { fail("cannot read \(path)") }
  let filter = CIFilter(name: "CIHueAdjust")!
  filter.setValue(input, forKey: kCIInputImageKey)
  filter.setValue(radians, forKey: kCIInputAngleKey)
  return CIContext().createCGImage(filter.outputImage!, from: input.extent)!
}

let args = CommandLine.arguments
guard args.count >= 2 else { fail("usage: icon-tool tint|swatch ...") }

switch args[1] {
case "tint":
  guard args.count == 5, let radians = Double(args[4]) else { fail("usage: icon-tool tint <in.png> <out.png> <radians>") }
  let png = NSBitmapImageRep(cgImage: tinted(args[2], radians)).representation(using: .png, properties: [:])!
  do { try png.write(to: URL(fileURLWithPath: args[3])) } catch { fail("cannot write \(args[3])") }

case "swatch":
  guard args.count == 4, let radians = Double(args[3]) else { fail("usage: icon-tool swatch <in.png> <radians>") }
  // Average the opaque, saturated pixels: the background of the icon, without the white spark or the transparent margin.
  let rep = NSBitmapImageRep(cgImage: tinted(args[2], radians))
  var sum = (r: 0.0, g: 0.0, b: 0.0), count = 0.0
  for y in 0..<rep.pixelsHigh {
    for x in 0..<rep.pixelsWide {
      guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), c.alphaComponent > 0.95, c.saturationComponent > 0.4 else { continue }
      sum.r += c.redComponent; sum.g += c.greenComponent; sum.b += c.blueComponent; count += 1
    }
  }
  guard count > 0 else { fail("no colored pixels found") }
  print(Int(sum.r / count * 255), Int(sum.g / count * 255), Int(sum.b / count * 255))

default:
  fail("unknown command \(args[1])")
}

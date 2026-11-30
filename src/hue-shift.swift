// Usage: hue-shift <input.png> <output.png> <angle-in-radians>
// Rotates the hue of an image. Used to tint Claude's icon for each extra profile.
import AppKit
import CoreImage

let args = CommandLine.arguments
guard args.count == 4, let angle = Double(args[3]),
      let input = CIImage(contentsOf: URL(fileURLWithPath: args[1])) else {
  FileHandle.standardError.write("usage: hue-shift <in.png> <out.png> <radians>\n".data(using: .utf8)!)
  exit(2)
}
let filter = CIFilter(name: "CIHueAdjust")!
filter.setValue(input, forKey: kCIInputImageKey)
filter.setValue(angle, forKey: kCIInputAngleKey)
let cg = CIContext().createCGImage(filter.outputImage!, from: input.extent)!
let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!
try png.write(to: URL(fileURLWithPath: args[2]))

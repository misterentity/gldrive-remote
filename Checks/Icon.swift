import AppKit
import SwiftUI

// Rebuild with swift -swift-version 6 Checks/Icon.swift from the project root.
struct Mark: View {
    var body: some View {
        ZStack {
            Color(red:15/255,green:20/255,blue:29/255)
            VStack(spacing:65) {
                HStack(spacing:46) {
                    ForEach([Color(red:0.18, green:0.5, blue:1),.purple,.green],id:\.self) { lamp in
                        Capsule().fill(lamp).frame(width:160,height:34)
                    }
                }
                HStack(spacing:30) {
                    Image(systemName:"chevron.right").font(.system(size:335,weight:.heavy))
                    RoundedRectangle(cornerRadius:25).frame(width:250,height:70).offset(y:146)
                }.foregroundStyle(.white)
            }
        }.frame(width:1024,height:1024)
    }
}
let renderer = ImageRenderer(content:Mark())
renderer.isOpaque = true
let image = NSBitmapImageRep(cgImage:renderer.cgImage!)
try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"AppIcon.png"))

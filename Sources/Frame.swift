import AppKit
extension NSColor{
    static func rgb(_ hex:String)->NSColor{
        let n=Int(hex.dropFirst(),radix:16) ?? 0
        return NSColor(srgbRed:CGFloat(n>>16&255)/255,green:CGFloat(n>>8&255)/255,blue:CGFloat(n&255)/255,alpha:1)
    }
    var hex:String{
        guard let c=usingColorSpace(.sRGB) else{return "#ffffff"}
        return String(format:"#%02X%02X%02X",Int(round(c.redComponent*255)),Int(round(c.greenComponent*255)),Int(round(c.blueComponent*255)))
    }
}
struct Frame{
    let image:NSImage
    let rgba:Data
    let boxes:[String:CGRect]
    init(_ layout:Layout,_ s:Sample){
        let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:320,pixelsHigh:480,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bitmapFormat:[],bytesPerRow:1280,bitsPerPixel:32)!
        let context=NSGraphicsContext(bitmapImageRep:bitmap)!.cgContext
        context.translateBy(x:0,y:480);context.scaleBy(x:1,y:-1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(cgContext:context,flipped:true)
        defer{NSGraphicsContext.restoreGraphicsState()}
        var bounds=[String:CGRect]()
        func box(_ r:CGRect,_ bg:NSColor,_ stroke:NSColor?=nil,_ radius:CGFloat=8){
            let path=NSBezierPath(roundedRect:r.insetBy(dx:0.5,dy:0.5),xRadius:radius,yRadius:radius)
            bg.setFill();path.fill()
            if let line=stroke{line.setStroke();path.stroke()}
        }
        @discardableResult func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:Int,_ color:NSColor,_ bold:Bool=false,_ anchor:String="left",_ limit:CGFloat=320)->CGRect {
            let str=NSString(string:text)
            var fontSize=CGFloat(size)
            var attrs:[NSAttributedString.Key:Any]=[:]
            var dim=CGSize.zero
            repeat{
                attrs=[.foregroundColor:color,.font:NSFont.systemFont(ofSize:fontSize,weight:bold ? .bold:.regular)]
                dim=str.size(withAttributes:attrs);fontSize-=1
            }while dim.width>limit && fontSize>=8
            let dx:CGFloat=["right","ra"].contains(anchor) ? dim.width : ["center","ma","ms","mm"].contains(anchor) ? dim.width/2:0
            let r=CGRect(x:x-dx,y:y-(anchor=="mm" ? dim.height/2:0),width:max(5,ceil(dim.width)),height:ceil(dim.height))
            str.draw(at:r.origin,withAttributes:attrs)
            return r
        }
        let card=NSColor.rgb("#141c26"),grid=NSColor.rgb("#283442"),dim=NSColor.rgb("#9aabba")
        NSColor.rgb(layout.background).setFill();NSRect(x:0,y:0,width:320,height:480).fill()
        for e in layout.elements {
            let x=CGFloat(e.x),y=CGFloat(e.y),w=CGFloat(e.w ?? 296),h=CGFloat(e.h ?? 80),c=NSColor.rgb(e.color ?? "#ebf0f8")
            if e.kind=="text"{
                let template=e.text ?? ""
                var rendered=s.expand(template)
                if template.trimmingCharacters(in:.whitespaces)=="{cpu_w} W" && s.values["cpu_w"]==nil {rendered=""}
                if template.trimmingCharacters(in:.whitespaces)=="{gpu_w} W" && s.values["gpu_w"]==nil {rendered=""}
                if template=="{cpu_temp} °C" && s.values["cpu_temp"]==nil {rendered=""}
                bounds[e.id]=label(rendered,x,y,e.size ?? 16,c,e.bold ?? false,e.anchor ?? "left",e.anchor=="right" ? x : (e.anchor ?? "left")=="left" ? 320-x:320)
                continue
            }
            let r=CGRect(x:x,y:y,width:w,height:h)
            bounds[e.id]=r
            context.saveGState();defer{context.restoreGState()}
            context.clip(to:r)
            box(r,card,e.kind=="card" ? c:grid)
            guard w>=28,h>=24 else{continue}
            if e.kind=="card" {
                let key=e.metric ?? "cpu",raw=s.values[key]
                let suffix=key.hasSuffix("_temp") ? "°" : key.hasSuffix("_w") ? " W" : key.hasSuffix("_mhz") ? " MHz" : key.hasSuffix("_gb") ? "" : "%"
                let title=label(e.label ?? key.uppercased(),x+10,y+6,14,c,true,"left",w*0.49)
                label(s.value(key)+(raw == nil ? "":suffix),x+w-10,y+3,e.size ?? 24,.rgb("#ebf0f8"),true,"right",x+w-title.maxX-12)
                if let sub=e.sub,!sub.isEmpty{label(s.expand(sub),x+10,y+h-38,13,dim,false,"left",w-20)}
                box(CGRect(x:x+10,y:y+h-20,width:w-20,height:10),grid,c,5)
                if let v=raw,v>0{box(CGRect(x:x+10,y:y+h-20,width:max(3,(w-20)*min(1,v/100)),height:10),c,nil,5)}
            }else{
                let title=e.label ?? ""
                if !title.isEmpty{label(title,x+7,y+3,12,c,true)}
                let gx=x+6,gy=y+(title.isEmpty ? 6:20),gw=w-12,gh=max(1,y+h-6-gy)
                grid.setFill()
                for i in 1...3 {NSRect(x:gx,y:gy+gh*CGFloat(i)/4,width:gw,height:1).fill()}
                let line=NSBezierPath()
                let cap=max(1,s.values["mem_total_gb"] ?? 64)
                let vals=s.history.suffix(150)
                for (i,v) in vals.enumerated(){
                    let point=NSPoint(x:gx+gw*CGFloat(150-vals.count+i)/149,y:gy+gh*(1-min(1,v/cap)))
                    if i==0{line.move(to:point)}else{line.line(to:point)}
                }
                if !vals.isEmpty{
                    c.setStroke();line.lineWidth=1.5;line.stroke()
                    line.line(to:NSPoint(x:gx+gw,y:gy+gh))
                    line.line(to:NSPoint(x:gx+gw*CGFloat(150-vals.count)/149,y:gy+gh))
                    line.close();c.withAlphaComponent(0.27).setFill();line.fill()
                }
            }
        }
        boxes=bounds
        rgba=Data(bytes:bitmap.bitmapData!,count:320*480*4)
        image=NSImage(size:NSSize(width:320,height:480));image.addRepresentation(bitmap)
    }
}

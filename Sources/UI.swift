import SwiftUI

let ink=Color(nsColor:.rgb("#10141C"))
let muted=Color(nsColor:.rgb("#A3B1C6"))
let panel=Color(nsColor:.rgb("#191F2A"))
struct Caption:View{
    let name:String
    init(_ name:String){self.name=name}
    var body:some View{Text(name).font(.system(size:10,weight:.bold)).tracking(1.6).foregroundStyle(muted)}
}
struct ActionStyle:ButtonStyle{
    var primary=false
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.system(size:14,weight:.semibold)).padding(.horizontal,16).frame(height:43)
            .foregroundStyle(primary ? ink:Color.white)
            .background(primary ? accent:Color.white.opacity(0.09),in:RoundedRectangle(cornerRadius:11))
            .opacity(configuration.isPressed ? 0.6:1)
    }
}
struct Root:View{
    @ObservedObject var m:Studio
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:10){
                Image(systemName:"display").foregroundStyle(accent).font(.title2)
                Text("Turzx Studio").font(.headline)
                Text("2.1").font(.caption.bold()).foregroundStyle(accent)
                if m.editing{Text("/   Layout").foregroundStyle(muted);if m.dirty{Circle().fill(.orange).frame(width:6,height:6)}}
                Spacer()
                Circle().fill(m.connected ? accent:(m.active ? Color.orange:muted)).frame(width:8,height:8)
                Text(m.status).font(.system(size:12,weight:.medium))
            }.padding(.leading,90).padding(.trailing,24).frame(height:56)
            Divider()
            if m.editing{Editor(m:m)}else{Home(m:m)}
        }.background(ink).foregroundStyle(.white).preferredColorScheme(.dark).tint(accent)
        .frame(minWidth:930,minHeight:660)
        .alert("Turzx Studio",isPresented:Binding(get:{!m.notice.isEmpty},set:{if !$0{m.notice=""}})){Button("OK"){m.notice=""}} message:{Text(m.notice)}
    }
}
struct Home:View{
    @ObservedObject var m:Studio
    var actions:some View{
        HStack(spacing:12){
            Button{if m.active{m.stop()}else{m.start()}}label:{
                Label(m.active ? "Stop monitor":"Start monitor",systemImage:m.active ? "stop.fill":"play.fill")
            }.buttonStyle(ActionStyle(primary:true))
            Button{m.openEditor()}label:{Label("Edit layout",systemImage:"slider.horizontal.3")}.buttonStyle(ActionStyle())
        }
    }
    var body:some View{
        HStack(spacing:0){
            VStack(alignment:.leading,spacing:14){
                Spacer()
                Caption(HostInfo.current.title)
                VStack(alignment:.leading,spacing:6){
                    Text("TURZX 3.5″").font(.system(size:41,weight:.bold,design:.rounded))
                    Text("320 × 480   ·   Rev. A   ·   " + (m.sample.detected ? "USB detected":"USB not detected")).foregroundStyle(muted)
                }
                actions
                VStack(alignment:.leading,spacing:14){
                    HStack{
                        Label("Brightness",systemImage:"sun.max")
                        Slider(value:$m.brightness,in:1...50,step:1).labelsHidden()
                        Text("\(Int(m.brightness))%").monospacedDigit().frame(width:40)
                    }.help("Limited to 50% to reduce display heat.")
                    Divider()
                    DiskPicker(m:m)
                    Toggle("Start monitoring on launch",isOn:$m.auto)
                    Toggle("Open at login",isOn:Binding(get:{m.login},set:{_ in m.toggleLogin()}))
                }.toggleStyle(.switch).controlSize(.small).padding(18).background(panel,in:RoundedRectangle(cornerRadius:15))
                VStack(alignment:.leading,spacing:7){
                    if m.active && !m.connected{
                        Text("Check the cable and quit other monitors. Retrying every 4 seconds.").foregroundStyle(.orange)
                    }else{
                        Text("Closing the window keeps the app in the menu bar. Press ⌘Q to quit.").foregroundStyle(muted)
                    }
                    DisclosureGroup("Diagnostics"){
                        VStack(alignment:.leading,spacing:5){
                            Text(m.usbInfo).textSelection(.enabled)
                            Text("Last USB update   "+m.lastSent)
                            Text("Source    "+m.sample.value("source")+"   ·   USB 1A86:5722")
                            Text(m.sample.sensorList)
                            Button("Open layouts folder"){NSWorkspace.shared.open(storage)}
                        }.foregroundStyle(muted).padding(.top,5)
                    }
                }.font(.system(size:12)).fixedSize(horizontal:false,vertical:true)
                Spacer()
            }.frame(maxWidth:430).padding(.horizontal,38)
            Spacer(minLength:0)
            VStack(spacing:16){
                Caption("LIVE PREVIEW")
                ZStack{
                    Color.black
                    if let frame=m.frame{Image(nsImage:frame.image).interpolation(.none)}
                }.frame(width:320,height:480).padding(13).background(.black,in:RoundedRectangle(cornerRadius:20))
                    .overlay(RoundedRectangle(cornerRadius:20).stroke(Color.white.opacity(0.16),lineWidth:1))
                    .shadow(color:.black.opacity(0.45),radius:20,y:12)
                Text("Updates every second").foregroundStyle(muted).font(.caption)
            }.frame(maxWidth:.infinity,maxHeight:.infinity).background(RadialGradient(colors:[accent.opacity(0.13),Color.clear],center:.center,startRadius:20,endRadius:340))
        }
    }
}
struct Editor:View{
    @ObservedObject var m:Studio
    func add(_ kind:String){
        guard m.draft.elements.count<128 else{return}
        m.checkpoint()
        let new=Layer(kind:kind,x:12,y:160,w:296,h:76,size:kind=="card" ? 26:16,text:"{clock}",color:"#38BDF8",bold:false,anchor:"left",label:kind=="graph" ? "MEMORY":"CPU",metric:"cpu",sub:"")
        m.draft.elements.append(new);m.selection=new.id
    }
    var layers:some View{
        VStack(alignment:.leading,spacing:12){
            HStack{
                Caption("LAYERS")
                Spacer()
                Menu{
                    Button("Text"){add("text")}
                    Button("Card"){add("card")}
                    Button("Memory chart"){add("graph")}
                }label:{Label("Add",systemImage:"plus")}.fixedSize()
            }
            ScrollView{
                VStack(spacing:3){
                    ForEach(m.draft.elements){e in
                        Button{m.selection=e.id}label:{
                            HStack{
                                Image(systemName:e.kind=="text" ? "textformat":e.kind=="card" ? "rectangle":"chart.xyaxis.line").frame(width:20).foregroundStyle(Color(nsColor:.rgb(e.color ?? "#FFFFFF")))
                                Text(e.title).font(.system(size:12)).lineLimit(1)
                                Spacer(minLength:0)
                            }.padding(8).contentShape(Rectangle()).background(m.selection==e.id ? accent.opacity(0.17):Color.clear,in:RoundedRectangle(cornerRadius:7))
                        }.buttonStyle(.plain)
                    }
                }
            }
            Divider()
            ColorPicker("Background",selection:Binding(get:{Color(nsColor:.rgb(m.draft.background))},set:{c in m.checkpoint();m.draft.background=NSColor(c).hex}),supportsOpacity:false)
        }.padding(14).frame(width:227).background(panel)
    }
    var canvas:some View{
        VStack(spacing:13){
            Caption("320 × 480   /   PREVIEW")
            ZStack(alignment:.topLeading){
                Color.black
                if let p=m.preview{
                    Image(nsImage:p.image).interpolation(.none)
                    if let id=m.selection,let r=p.boxes[id]{
                        Rectangle().stroke(.white,style:StrokeStyle(lineWidth:1,dash:[4,3])).frame(width:r.width,height:r.height).offset(x:r.minX,y:r.minY)
                        if let i=m.index,m.draft.elements[i].kind != "text"{
                            Rectangle().fill(accent).frame(width:10,height:10).offset(x:r.maxX-10,y:r.maxY-10)
                        }
                    }
                }
            }.frame(width:320,height:480).clipped().contentShape(Rectangle())
             .gesture(DragGesture(minimumDistance:0).onChanged{ drag in
                if m.dragOrigin==nil{
                    let start=drag.startLocation
                    guard let e=m.draft.elements.reversed().first(where:{m.preview?.boxes[$0.id]?.contains(start)==true}) else{return}
                    m.selection=e.id;m.dragOrigin=e
                    m.resizing=e.kind != "text" && start.x>CGFloat(e.x+(e.w ?? 296)-14) && start.y>CGFloat(e.y+(e.h ?? 80)-14)
                    m.checkpoint()
                }
                guard let e=m.dragOrigin,let i=m.index else{return}
                var out=e
                let dx=Int(drag.translation.width.rounded()),dy=Int(drag.translation.height.rounded())
                if m.resizing{
                    out.w=max(28,min(320-e.x,(e.w ?? 296)+dx))
                    out.h=max(24,min(480-e.y,(e.h ?? 80)+dy))
                }else{
                    out.x=max(0,min(319,e.x+dx));out.y=max(0,min(479,e.y+dy))
                }
                m.draft.elements[i]=out
             }.onEnded{_ in m.dragOrigin=nil})
            Text("Drag to move. Drag the corner to resize.").font(.caption).foregroundStyle(muted)
        }.frame(maxWidth:.infinity)
    }
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:0){
                layers
                canvas
                ScrollView{
                    if let i=m.index{Inspector(m:m,id:m.draft.elements[i].id).id(m.selection)}
                    else{Text("Select a layer").padding()}
                }.frame(width:292).background(panel)
            }
            Divider()
            HStack{
                Button("Back"){m.closeEditor()}
                ProfileMenu(m:m)
                Menu("File"){
                    Button("Import JSON…"){m.importLayout()}
                    Button("Export JSON…"){m.exportLayout()}
                    Divider()
                    Button("Restore default layout"){m.load(builtin)}
                    Button("Load previous layout"){m.load(storage.appendingPathComponent("layout-anterior.json"))}
                }.fixedSize()
                Button{m.undo()}label:{Image(systemName:"arrow.uturn.backward")}.disabled(m.undoStack.isEmpty).help("Undo").keyboardShortcut("z")
                Button{m.redo()}label:{Image(systemName:"arrow.uturn.forward")}.disabled(m.redoStack.isEmpty).help("Redo").keyboardShortcut("z",modifiers:[.command,.shift])
                Spacer()
                Text(m.dirty ? "Unsaved changes":"Current layout").foregroundStyle(muted).font(.caption)
                Button("Save and apply"){m.save()}.buttonStyle(.borderedProminent).foregroundStyle(ink).keyboardShortcut("s")
            }.controlSize(.large).padding(.horizontal,18).frame(height:60)
        }.onChange(of:m.draft){_,layout in m.preview=Frame(layout,m.sample)}
    }
}

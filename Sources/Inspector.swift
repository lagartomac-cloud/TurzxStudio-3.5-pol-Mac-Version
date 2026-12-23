import SwiftUI
struct Inspector:View {
    @ObservedObject var m:Studio
    let id:String
    var index:Int?{m.draft.elements.firstIndex{$0.id==id}}
    func field<T>(_ k:WritableKeyPath<Layer,T>,_ d:T)->Binding<T>{
        Binding(get:{index.map{m.draft.elements[$0][keyPath:k]} ?? d},set:{v in
            guard let i=index else{return}
            m.checkpoint();m.draft.elements[i][keyPath:k]=v
        })
    }
    func opt<T>(_ k:WritableKeyPath<Layer,T?>,_ d:T)->Binding<T>{
        let b=field(k,nil)
        return Binding(get:{b.wrappedValue ?? d},set:{b.wrappedValue=$0})
    }
    func number(_ name:String,_ b:Binding<Int>,_ range:ClosedRange<Int>)->some View {
        HStack{
            Text(name)
            Spacer()
            TextField("",value:Binding(get:{b.wrappedValue},set:{b.wrappedValue=min(range.upperBound,max(range.lowerBound,$0))}),format:.number).frame(width:62)
            Stepper("",value:b,in:range).labelsHidden()
        }
    }
    func entry(_ title:String,_ b:Binding<String>)->some View{
        VStack(alignment:.leading){
            Text(title).foregroundStyle(muted)
            TextField(title,text:b,axis:.vertical).lineLimit(1...4)
            Menu("Insert variable"){ForEach(tags,id:\.self){k in Button(k){b.wrappedValue+="{"+k+"}"}}}
        }
    }
    var body:some View {
        if let i=index {
            let e=m.draft.elements[i]
            let c=opt(\.color,"#EBF0F8")
            VStack(alignment:.leading,spacing:12){
                Caption("PROPERTIES")
                if e.kind=="text" {
                    entry("Text",opt(\.text,""))
                    Picker("Alignment",selection:opt(\.anchor,"left")){
                        Text("Left").tag("left")
                        Text("Center").tag("center")
                        Text("Right").tag("right")
                    }
                    Toggle("Bold",isOn:opt(\.bold,false))
                }else{
                    TextField("Title",text:opt(\.label,""))
                    if e.kind=="card"{
                        Picker("Metric",selection:opt(\.metric,"cpu")){
                            ForEach(keys,id:\.self){Text($0).tag($0)}
                        }
                        entry("Details",opt(\.sub,""))
                    }
                }
                ColorPicker("Color",selection:Binding(get:{Color(nsColor:.rgb(c.wrappedValue))},set:{c.wrappedValue=NSColor($0).hex}),supportsOpacity:false)
                if e.kind != "graph"{number("Font",opt(\.size,e.kind=="text" ? 16:24),1...100)}
                Divider()
                number("Position X",field(\.x,0),0...320)
                number("Position Y",field(\.y,0),0...480)
                if e.kind != "text"{
                    number("Width",opt(\.w,296),1...320)
                    number("Height",opt(\.h,80),1...480)
                }
                Divider()
                HStack{
                    Button("Duplicate"){
                        var copy=e;copy.id=UUID().uuidString;copy.y=min(460,e.y+12)
                        m.checkpoint();m.draft.elements.append(copy);m.selection=copy.id
                    }.disabled(m.draft.elements.count>=128)
                    Spacer()
                    Button("Delete",role:.destructive){
                        m.checkpoint();m.draft.elements.removeAll{$0.id==id};m.selection=nil
                    }
                }
            }.textFieldStyle(.roundedBorder).padding(18)
        }
    }
}

import SwiftUI
import UniformTypeIdentifiers
import ServiceManagement

let fm=FileManager.default
let storage=CommandLine.arguments.contains("--test") ? fm.temporaryDirectory.appendingPathComponent(UUID().uuidString) : fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Turzx Studio")
let activeURL=storage.appendingPathComponent("layout.json")
let builtin=Bundle.main.url(forResource:"layout",withExtension:"json")!
let accent=Color(red:0.21,green:0.83,blue:0.79)

class Studio:ObservableObject {
    var dragOrigin:Layer?, resizing=false
    @Published var volumeID=UserDefaults.standard.string(forKey:"diskID") ?? "" {
        didSet{UserDefaults.standard.set(volumeID,forKey:"diskID")}
    }
    @Published var profiles=[URL]()
    @Published var saved:Layout
    @Published var draft:Layout
    @Published var selection:String?
    @Published var editing=false
    @Published var notice=""
    @Published var frame:Frame?
    @Published var preview:Frame?
    @Published var status="Monitor stopped"
    @Published var usbInfo="Waiting to connect"
    @Published var connected=false
    @Published var active=false
    @Published var sample=Sample()
    @Published var lastSent="—"
    @Published var auto=UserDefaults.standard.bool(forKey:"auto"){didSet{UserDefaults.standard.set(auto,forKey:"auto")}}
    @Published var brightness=UserDefaults.standard.object(forKey:"brightness") as? Double ?? 30 {didSet{UserDefaults.standard.set(brightness,forKey:"brightness")}}
    @Published var login=SMAppService.mainApp.status == .enabled
    @Published var undoStack=[Layout]()
    @Published var redoStack=[Layout]()
    private let io=DispatchQueue(label:"local.turzx.usb",qos:.userInitiated)
    private let sampling=DispatchQueue(label:"local.turzx.metrica",qos:.utility)
    private var samplingNow=false,busy=false
    private var epoch=0
    private var retry=Date.distantPast
    private var timer:Timer?
    var dirty:Bool{draft != saved}
    var index:Int?{draft.elements.firstIndex{$0.id==selection}}
    init(layout:Layout){
        saved=layout;draft=layout;refreshProfiles()
    }
    func begin(){
        timer=Timer(timeInterval:1,repeats:true){[weak self] _ in self?.tick()}
        RunLoop.main.add(timer!,forMode:.common)
        if auto{start()}else{tick()}
    }
    func tick(){
        guard !samplingNow else{return}
        samplingNow=true
        let disk=volumeID
        sampling.async {
            let metrics=Sample.read(volumeID:disk)
            DispatchQueue.main.async{
                self.samplingNow=false
                var next=metrics
                next.history=self.sample.history
                if let v=next.values["mem_used_gb"]{
                    next.history=Array((next.history+[v]).suffix(150))
                }
                self.sample=next
                let img=Frame(self.saved,next)
                self.frame=img
                if self.editing {self.preview=self.dirty ? Frame(self.draft,next):img}
                self.send(img.rgba)
            }
        }
    }
    func send(_ pixels:Data){
        guard active && !busy && retry<=Date() else{return}
        busy=true
        let cycle=epoch,b=Int32(min(50,max(1,brightness)))
        io.async{
            var result=usbStart(b)
            if result==0 {result=pixels.withUnsafeBytes{usbSend($0.bindMemory(to:UInt8.self).baseAddress,b)}}
            if result != 0 {usbStop()}
            let code=result,info=String(cString:usbDetail())
            DispatchQueue.main.async{
                self.busy=false
                guard self.active,self.epoch==cycle else{return}
                self.connected=code==0
                self.usbInfo=info
                switch code{
                case 0:
                    self.status="Display active"
                    self.lastSent=Date.now.formatted(date:.omitted,time:.standard)
                case -101:self.status="USB detected, connection failed"
                case -4:self.status="Waiting for USB display"
                case -6:self.status="USB in use by another process"
                case -3:self.status="USB access denied"
                default:self.status="USB error (\(code))"
                }
                if code != 0{self.retry=Date().addingTimeInterval(4)}
            }
        }
    }
    func start(){
        guard !active else{return}
        retry = .distantPast;active=true;status="Connecting…";tick()
    }
    func stop(){
        active=false;epoch+=1;connected=false;status="Monitor stopped"
        io.async{usbStop()}
    }
    func finish(){
        timer?.invalidate();active=false
        io.sync{usbStop()}
    }
    func openEditor(){
        if !editing {
            draft=saved;selection=draft.elements.first?.id
            refreshProfiles();undoStack=[];redoStack=[];preview=Frame(draft,sample);editing=true
        }
    }
    func checkpoint(){
        if undoStack.last != draft{undoStack=Array((undoStack+[draft]).suffix(60))}
        redoStack=[]
    }
    func undo(){
        guard let last=undoStack.popLast() else{return}
        redoStack.append(draft);draft=last
    }
    func redo(){
        guard let last=redoStack.popLast() else{return}
        undoStack.append(draft);draft=last
    }
    func confirm(_ title:String,_ action:String)->Bool{
        let a=NSAlert();a.messageText=title;a.addButton(withTitle:action);a.addButton(withTitle:"Cancel")
        return a.runModal() == .alertFirstButtonReturn
    }
    func closeEditor(){
        if dirty && !confirm("Discard layout changes?", "Discard"){return}
        draft=saved;editing=false;preview=nil
    }
    func save(){
        do{
            try draft.validate()
            try fm.createDirectory(at:storage,withIntermediateDirectories:true)
            if fm.fileExists(atPath:activeURL.path){
                let prior=storage.appendingPathComponent("layout-anterior.json")
                let old=try Data(contentsOf:activeURL)
                if (try? Layout.read(activeURL)) != nil {try old.write(to:prior,options:.atomic)}
                else{try old.write(to:storage.appendingPathComponent("layout-invalido-"+UUID().uuidString+".json"))}
            }
            try draft.save(activeURL)
            saved=draft;frame=Frame(saved,sample);editing=false
            retry = .distantPast;if timer != nil{tick()}
        }catch{notice=error.localizedDescription}
    }
    func load(_ url:URL){
        do{
            let new=try Layout.read(url)
            checkpoint();draft=new;selection=new.elements.first?.id
        }catch{notice=error.localizedDescription}
    }
    func importLayout(){
        let p=NSOpenPanel();p.allowedContentTypes=[.json]
        if p.runModal() == .OK,let u=p.url{load(u)}
    }
    func exportLayout(){
        let p=NSSavePanel();p.allowedContentTypes=[.json];p.nameFieldStringValue="Turzx-layout.json"
        if p.runModal() == .OK,let u=p.url {
            do{try draft.save(u)}catch{notice=error.localizedDescription}
        }
    }
    func toggleLogin(){
        do{
            if SMAppService.mainApp.status == .enabled{try SMAppService.mainApp.unregister()}
            else{try SMAppService.mainApp.register()}
            if SMAppService.mainApp.status == .requiresApproval{SMAppService.openSystemSettingsLoginItems()}
        }catch{notice="Install in Applications and check Login Items. "+error.localizedDescription}
        login=SMAppService.mainApp.status == .enabled
    }
}

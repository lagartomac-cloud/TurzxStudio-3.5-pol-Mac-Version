import AppKit

struct Layer: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var kind:String, x:Int, y:Int
    var w:Int?, h:Int?, size:Int?, text:String?, color:String?, bold:Bool?, anchor:String?, label:String?, metric:String?, sub:String?
    var title:String {
        let v = kind=="text" ? text : label
        return (v ?? "").isEmpty ? (kind=="graph" ? "Memory chart" : "Element") : v!
    }
}
enum LayoutError:LocalizedError {
    case invalid
    var errorDescription:String?{"Invalid layout. Use a 320 × 480 JSON layout with text, cards or charts and unique IDs."}
}
struct Layout: Codable, Equatable {
    var width=320,height=480; var background:String,elements:[Layer]
    static func read(_ url:URL)throws->Layout{
        guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)<1_000_000 else{throw LayoutError.invalid}
        var layout=try JSONDecoder().decode(Layout.self,from:Data(contentsOf:url))
        for i in layout.elements.indices where layout.elements[i].id=="header" && layout.elements[i].text?.range(of:"^MAC MINI - M[0-9]+( PRO)? - [0-9]+GB$",options:.regularExpression) != nil {
            layout.elements[i].text="{machine}"
        }
        let legacy=["MEMÓRIA":"MEMORY","INTERNO":"INTERNAL","EXTERNO":"EXTERNAL",
                    "térmico: {thermal}   •   swap: {swap_pct}%":"thermal: {thermal}   •   swap: {swap_pct}%",
                    "fonte: {source}":"source: {source}",
                    "{cpu_user}% usuário   ·   {cpu_sys}% sistema":"{cpu_user}% user   ·   {cpu_sys}% system"]
        for i in layout.elements.indices {
            var e=layout.elements[i]
            e.label=e.label.map{legacy[$0] ?? $0}
            e.text=e.text.map{legacy[$0] ?? $0}
            e.sub=e.sub.map{legacy[$0] ?? $0}
            layout.elements[i]=e
        }
        try layout.validate()
        return layout
    }
    func validate() throws {
        func valid(_ c:String)->Bool {c.count==7 && c.first=="#" && UInt32(c.dropFirst(),radix:16) != nil}
        guard width==320,height==480,valid(background),elements.count<=128,Set(elements.map{$0.id}).count==elements.count else{throw LayoutError.invalid}
        for e in elements {
            guard ["text","card","graph"].contains(e.kind),!e.id.isEmpty,valid(e.color ?? "#ffffff"),
              (0...320).contains(e.x),(0...480).contains(e.y),(1...100).contains(e.size ?? 12),
              (1...320).contains(e.w ?? 100),(1...480).contains(e.h ?? 80),
              [e.text,e.label,e.sub,e.metric].allSatisfy({($0?.utf8.count ?? 0)<=1024})
            else{throw LayoutError.invalid}
        }
    }
    func save(_ url:URL)throws{
        try validate()
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
        try encoder.encode(self).write(to:url,options:.atomic)
    }
}
let keys=["cpu","cpu_user","cpu_sys","gpu","mem_pct","swap_pct","mem_used_gb","mem_total_gb","cpu_temp","gpu_temp","cpu_w","gpu_w","pkg_w","gpu_mhz","cpu_e","cpu_p","cpu_e_mhz","cpu_p_mhz","ssd_int_pct","ssd_ext_pct"] + ["int","ext"].flatMap{disk in ["used","used_calc","free","total"].map{"ssd_\(disk)_\($0)_gb"}}
let tags=keys+["machine","model","chip","ram","disk","clock","uptime","source","thermal"]
struct Sample {
    var volumes=[Volume]()
    var detected=false
    var values=[String:Double]()
    var strings=[String:String]()
    var history=[Double]()
    var sensorList:String {
        let pairs=[("cpu_temp","°C CPU"),("gpu_temp","°C GPU"),("cpu_w","W CPU"),("gpu_w","W GPU"),("gpu_mhz","MHz GPU")]
        let live=pairs.filter{values[$0.0] != nil}.map{$0.1}
        return live.isEmpty ? "Basic metrics available" : live.joined(separator:" · ")
    }
    func value(_ k:String)->String{
        if let v=strings[k]{return v}
        guard let n=values[k],n.isFinite else{return "—"}
        if k.hasPrefix("ssd_") && k.hasSuffix("_gb"){return n>=1000 ? String(format:"%.2f TB",n/1000):String(format:"%.1f GB",n)}
        return String(format:k.hasSuffix("_w") ? "%.2f" : (k.hasSuffix("_gb") || k.hasSuffix("_temp") ? "%.1f" : "%.0f"),n)
    }
    func expand(_ text:String)->String{
        var result=text
        for key in tags where result.contains("{"+key+"}") {result=result.replacingOccurrences(of:"{"+key+"}",with:value(key))}
        return result
    }
    static func read(volumeID:String="")->Sample{
        let m=metrics(),sys=ProcessInfo.processInfo
        let up=Int(sys.systemUptime)
        let clock=DateFormatter();clock.dateFormat="HH:mm:ss"
        var s=Sample()
        s.strings=["clock":clock.string(from:Date()),"source":"macOS","uptime":String(format:"%dd %02d:%02d",up/86400,(up/3600)%24,up/60%60),"thermal":["nominal","fair","serious","critical"][min(3,max(0,sys.thermalState.rawValue))]]
        let machine=HostInfo.current
        s.volumes=Volume.scan()
        s.detected=displayPresent()==1
        let external=Volume.resolve(s.volumes,volumeID)
        s.strings.merge(["machine":machine.title,"model":machine.name,"chip":machine.chip,"ram":machine.ram,"disk":external?.name ?? "—"]){a,_ in a}
        let total=Double(sys.physicalMemory)
        s.values=["mem_total_gb":total/1073741824,"mem_used_gb":m.mem/1073741824,"mem_pct":100*m.mem/total,"swap_pct":m.swap,"gpu":m.gpu,"cpu_temp":m.die,"gpu_temp":m.gpuTemp,"cpu":m.user+m.system,"cpu_user":m.user,"cpu_sys":m.system].filter{$0.value>=0}
        for (disk,path) in [("int","/System/Volumes/Data"),("ext",external?.path ?? "")]{
            var v=statfs()
            guard !path.isEmpty,statfs(path,&v)==0, disk=="int" || withUnsafePointer(to:&v.f_mntonname,{String(cString:UnsafeRawPointer($0).assumingMemoryBound(to:CChar.self))})==path else{continue}
            let t=Double(v.f_blocks)*Double(v.f_bsize)/1e9,f=Double(v.f_bavail)*Double(v.f_bsize)/1e9
            guard t>0 else{continue}
            for (key,n) in ["total_gb":t,"free_gb":f,"used_gb":t-f,"used_calc_gb":t-f,"pct":100*(t-f)/t]{s.values["ssd_"+disk+"_"+key]=n}
        }
        s.power()
        return s
    }
    mutating func power(){
        // Somente o final de um arquivo regular recente, produzido pelo coletor externo.
        let fd=open("/tmp/turzx_powermetrics",O_RDONLY|O_NOFOLLOW|O_NONBLOCK)
        guard fd>=0 else{return}
        defer{close(fd)}
        var info=stat()
        guard fstat(fd,&info)==0,info.st_uid==0,info.st_mode & S_IFMT == S_IFREG,abs(Date().timeIntervalSince1970-Double(info.st_mtimespec.tv_sec))<8 else{return}
        let f=FileHandle(fileDescriptor:fd,closeOnDealloc:false)
        do{
            try f.seek(toOffset:UInt64(max(0,info.st_size-262144)))
            guard let data=try f.read(upToCount:262144) else{return}
            for block in data.split(separator:0).reversed(){
                guard let pl=try? PropertyListSerialization.propertyList(from:Data(block),format:nil) as? [String:Any],let p=pl["processor"] as? [String:Any] else{continue}
                for (id,k) in [("cpu_w","cpu_power"),("gpu_w","gpu_power"),("pkg_w","combined_power")]{
                    if let n=p[k] as? NSNumber{values[id]=n.doubleValue/1000}
                }
                if let g=pl["gpu"] as? [String:Any]{
                    if let idle=g["idle_ratio"] as? Double{values["gpu"]=100*(1-idle)}
                    if let hz=g["freq_hz"] as? Double{values["gpu_mhz"]=hz/1e6}
                }
                for prefix in ["e","p"]{
                    let clusters=(p["clusters"] as? [[String:Any]] ?? []).filter{($0["name"] as? String ?? "").lowercased().hasPrefix(prefix)}
                    let idle=clusters.compactMap{$0["idle_ratio"] as? Double}
                    if !idle.isEmpty{values["cpu_"+prefix]=100*(1-idle.reduce(0,+)/Double(idle.count))}
                    if let hz=clusters.compactMap({$0["freq_hz"] as? Double}).max(){values["cpu_"+prefix+"_mhz"]=hz/1e6}
                }
                strings["source"]="macOS + PM";return
            }
        }catch{}
    }
}

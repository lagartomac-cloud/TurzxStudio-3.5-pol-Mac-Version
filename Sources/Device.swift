import AppKit
import IOKit

struct HostInfo {
    static let current = HostInfo()
    let name:String,chip:String,ram:String
    var title:String { [name,chip,ram].filter{!$0.isEmpty}.joined(separator:" - ") }
    init(){
        let node=IORegistryEntryFromPath(kIOMainPortDefault,"IODeviceTree:/product")
        defer{if node != 0 {IOObjectRelease(node)}}
        func prop(_ k:String)->String? {
            guard node != 0,let v=IORegistryEntryCreateCFProperty(node,k as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() else{return nil}
            if let d=v as? Data{return String(decoding:d.prefix(while:{$0 != 0}),as:UTF8.self)}
            return v as? String
        }
        func sys(_ key:String)->String? {
            var bytes=[CChar](repeating:0,count:256),size=bytes.count
            guard sysctlbyname(key,&bytes,&size,nil,0)==0 else{return nil}
            return String(cString:bytes)
        }
        name=(prop("product-name") ?? sys("hw.model") ?? "Mac").components(separatedBy:" (").first ?? "Mac"
        chip=(prop("product-soc-name") ?? sys("machdep.cpu.brand_string") ?? "").replacingOccurrences(of:"Apple ",with:"")
        ram="\(ProcessInfo.processInfo.physicalMemory >> 30) GB"
    }
}

struct Volume:Identifiable,Equatable {
    let id:String,name:String,path:String
    static func scan()->[Volume]{
        var raw:UnsafeMutablePointer<statfs>?
        let count=getmntinfo(&raw,MNT_NOWAIT)
        guard count>0,let raw=raw else{return []}
        var items=[Volume]()
        for i in 0..<Int(count) {
            var v=raw[i]
            let path=withUnsafePointer(to:&v.f_mntonname){String(cString:UnsafeRawPointer($0).assumingMemoryBound(to:CChar.self))}
            guard path.hasPrefix("/Volumes/"),v.f_flags & UInt32(MNT_LOCAL) != 0,
                  v.f_flags & UInt32(MNT_RDONLY) == 0 else{continue}
            let u=URL(fileURLWithPath:path,isDirectory:true)
            let uuid=try? u.resourceValues(forKeys:[.volumeUUIDStringKey]).volumeUUIDString
            let id=uuid ?? path
            items.append(Volume(id:items.contains{$0.id==id} ? path:id,name:u.lastPathComponent,path:path))
        }
        return items.sorted{$0.path<$1.path}
    }
    static func resolve(_ list:[Volume],_ id:String)->Volume?{
        if id=="off"{return nil}
        if id.isEmpty{return list.first}
        return list.first{$0.id==id}
    }
}

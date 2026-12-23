import SwiftUI

extension Studio {
    var profileFolder:URL{storage.appendingPathComponent("Perfis",isDirectory:true)}
    func refreshProfiles(){
        profiles=((try? fm.contentsOfDirectory(at:profileFolder,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)) ?? [])
            .filter{$0.pathExtension=="json"}.sorted{$0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending}
    }
    func storeProfile(_ name:String)throws{
        let name=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !name.isEmpty,!name.hasPrefix("."),!name.contains("/"),!name.contains(":"),name.utf8.count<=120 else{
            throw NSError(domain:"Profile",code:1,userInfo:[NSLocalizedDescriptionKey:"Use a short name without slashes, colons or a leading dot."])
        }
        try fm.createDirectory(at:profileFolder,withIntermediateDirectories:true)
        try draft.validate()
        let url=profileFolder.appendingPathComponent(name+".json")
        let encoder=JSONEncoder();encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
        try encoder.encode(draft).write(to:url,options:.withoutOverwriting)
        refreshProfiles()
    }
    func requestProfile(){
        let a=NSAlert();a.messageText="Save layout profile"
        a.informativeText="Save the current preview under a new name to keep previous versions."
        let field=NSTextField(frame:NSRect(x:0,y:0,width:280,height:26))
        field.placeholderString="e.g. Work"
        a.accessoryView=field;a.addButton(withTitle:"Save");a.addButton(withTitle:"Cancel")
        a.window.initialFirstResponder=field
        if a.runModal() == .alertFirstButtonReturn{
            do{try storeProfile(field.stringValue)}catch{notice=error.localizedDescription}
        }
    }
    func preset(_ disks:Bool){
        checkpoint()
        var l=Layout(background:"#0A0E14",elements:[])
        l.elements.append(Layer(kind:"text",x:14,y:12,size:19,text:"{machine}",color:"#D9E7F7",bold:true))
        let rows = disks ?
          [("INTERNAL","ssd_int_pct","{ssd_int_used_gb} / {ssd_int_total_gb}"),("EXTERNAL","ssd_ext_pct","{disk}   {ssd_ext_used_gb} / {ssd_ext_total_gb}"),("MEMORY","mem_pct","{mem_used_gb} / {mem_total_gb} GB")] :
          [("CPU","cpu","{cpu_user}% user   ·   {cpu_sys}% system"),("GPU","gpu","{chip}"),("MEMORY","mem_pct","{mem_used_gb} / {mem_total_gb} GB")]
        for (i,row) in rows.enumerated(){
            l.elements.append(Layer(kind:"card",x:12,y:49+108*i,w:296,h:99,size:37,color:["#40BDFF","#35E7BE","#FFCA57"][i],label:row.0,metric:row.1,sub:row.2))
        }
        l.elements.append(Layer(kind:"graph",x:12,y:373,w:296,h:68,color:"#FFCA57",label:"RAM"))
        l.elements.append(Layer(kind:"text",x:14,y:450,size:13,text:"{thermal}    ·    {clock}",color:"#ADBED3"))
        draft=l;selection=l.elements.first?.id
    }
}
struct ProfileMenu:View{
    @ObservedObject var m:Studio
    var body:some View{
        Menu("Profiles"){
            Button("Save preview as profile…"){m.requestProfile()}
            Divider()
            Button("Classic"){m.load(builtin)}
            Button("Performance"){m.preset(false)}
            Button("Storage"){m.preset(true)}
            if !m.profiles.isEmpty{
                Divider()
                ForEach(m.profiles,id:\.self){u in Button(u.deletingPathExtension().lastPathComponent){m.load(u)}}
                Button("Open profiles folder"){NSWorkspace.shared.open(m.profileFolder)}
            }
        }.fixedSize()
    }
}
struct DiskPicker:View{
    @ObservedObject var m:Studio
    var body:some View{
        let list=m.sample.volumes
        Picker("External drive",selection:$m.volumeID){
            Text("Auto · "+(Volume.resolve(list,"")?.name ?? "none")).tag("")
            ForEach(list){v in Text(v.name).tag(v.id)}
            if !m.volumeID.isEmpty && m.volumeID != "off" && !list.contains(where:{$0.id==m.volumeID}){
                Text("Disconnected").tag(m.volumeID)
            }
            Text("Off").tag("off")
        }
    }
}

import SwiftUI
import Darwin

@main
struct Starter {
    static func main() throws {
        if CommandLine.arguments.contains("--test"){try test();return}
        if CommandLine.arguments.contains("--usb-check"){
            let result=usbConnect()
            print(String(cString:usbDetail()),"· result",result)
            usbStop()
            return
        }
        let app=NSApplication.shared
        let delegate=AppDelegate()
        app.delegate=delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate){app.run()}
    }
    static func test() throws {
        let l=try Layout.read(builtin)
        let temp=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString+".json")
        defer{try? fm.removeItem(at:temp)}
        try l.save(temp)
        let copy=try Layout.read(temp)
        precondition(copy==l)
        var bad=l;bad.elements.append(bad.elements[0])
        precondition((try? bad.validate())==nil)
        defer{try? fm.removeItem(at:storage)}
        let model=Studio(layout:l)
        model.openEditor()
        model.checkpoint()
        model.draft.background="#ABCDEF"
        model.undo();precondition(!model.dirty)
        model.redo();precondition(model.dirty)
        model.save()
        let first=try Layout.read(activeURL)
        precondition(first.background=="#ABCDEF" && !model.editing)
        model.openEditor();model.draft=l;model.save()
        let backup=try Layout.read(storage.appendingPathComponent("layout-anterior.json"))
        precondition(backup==first && model.saved==l)
        print("Edit, undo, redo, save and backup OK")
        model.openEditor()
        for diskMode in [false,true]{
            model.preset(diskMode)
            let name=diskMode ? "Drives":"Performance"
            try model.storeProfile(name)
            let restored=try Layout.read(model.profileFolder.appendingPathComponent(name+".json"))
            precondition(restored==model.draft)
            precondition((try? model.storeProfile(name))==nil)
            precondition(Frame(restored,Sample()).boxes.count==restored.elements.count)
        }
        precondition((try? model.storeProfile("../fora"))==nil)
        let disk=Volume(id:"uuid1",name:"Example",path:"/Volumes/Example")
        precondition(Volume.resolve([disk],"")==disk && Volume.resolve([disk],"uuid1")==disk)
        precondition(Volume.resolve([disk],"uuid2")==nil && Volume.resolve([disk],"off")==nil)
        print("Profiles, duplicates, selection and disconnection OK")
        var px=[UInt8](repeating:0,count:6)
        encode565([255,0,0,255,0,255,0,255,0,0,255,255],&px,3)
        precondition(px==[0,248,224,7,31,0])
        print("JSON, validation, RGB565 OK")
        _=Sample.read();usleep(300000)
        var s=Sample.read()
        print(s.value("machine"),s.value("disk"),"USB detected:",s.detected)
        print(s.values.keys.sorted())
        if let n=CommandLine.arguments.firstIndex(of:"--layout"), n+1<CommandLine.arguments.count{
            let original=try Layout.read(URL(fileURLWithPath:CommandLine.arguments[n+1]))
            let screen=Frame(original,s)
            precondition(screen.boxes.count==original.elements.count)
            if let header=original.elements.first(where:{$0.id=="header"})?.text {
                print("Header",s.expand(header))
            }
            print("Imported layout:",original.elements.count)
        }
        if let n=CommandLine.arguments.firstIndex(of:"--presets"), n+1<CommandLine.arguments.count{
            for disk in [false,true] {
                model.preset(disk)
                let output=Frame(model.draft,s)
                let rep=output.image.representations.first as! NSBitmapImageRep
                let url=URL(fileURLWithPath:CommandLine.arguments[n+1]).appendingPathComponent(disk ? "Drives.png":"Performance.png")
                try rep.representation(using:.png,properties:[:])!.write(to:url)
            }
        }
        s.history=Array(repeating:s.values["mem_used_gb"] ?? 0,count:150)
        let f=Frame(l,s)
        precondition(f.rgba.count==614400 && f.boxes.count==l.elements.count)
        precondition(Array(f.rgba.prefix(4))==[10,14,20,255])
        if let index=CommandLine.arguments.firstIndex(of:"--png"),index+1<CommandLine.arguments.count{
            let bitmap=f.image.representations.first as! NSBitmapImageRep
            try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[index+1]))
        }
        print("Frame 320x480, \(f.boxes.count) layers OK")
    }
}
class AppDelegate:NSObject,NSApplicationDelegate,NSWindowDelegate,NSMenuDelegate{
    var model:Studio!
    var window:NSWindow!
    var item:NSStatusItem!
    var fd:Int32 = -1
    func applicationDidFinishLaunching(_ note:Notification){
        do{
            try fm.createDirectory(at:storage,withIntermediateDirectories:true)
            fd=open(storage.appendingPathComponent("studio.lock").path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600)
            guard fd>=0,flock(fd,LOCK_EX|LOCK_NB)==0 else {
                let other=NSRunningApplication.runningApplications(withBundleIdentifier:Bundle.main.bundleIdentifier!).first{$0.processIdentifier != getpid()}
                if let other=other{other.activate(options:[])}else{let a=NSAlert();a.messageText="The monitor is already running or the settings folder is busy.";a.runModal()}
                NSApp.terminate(nil);return
            }
            let initial=try Layout.read(builtin)
            let exists=fm.fileExists(atPath:activeURL.path)
            let custom=try? Layout.read(activeURL)
            model=Studio(layout:custom ?? initial)
            if exists && custom==nil {model.notice="Could not read the saved layout. The original file is intact. Previewing the default layout."}
        }catch{NSAlert(error:error).runModal();NSApp.terminate(nil);return}
        let main=NSMenu(),appMenu=NSMenu(),edit=NSMenu()
        let first=NSMenuItem();main.addItem(first);first.submenu=appMenu
        appMenu.addItem(withTitle:"Hide Turzx Studio",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        appMenu.addItem(withTitle:"Quit Turzx Studio",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let e=NSMenuItem();e.title="Edit";main.addItem(e);e.submenu=edit;edit.title="Edit"
        for (t,a,k) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")]{
            edit.addItem(withTitle:t,action:Selector(a),keyEquivalent:k)
        }
        NSApp.mainMenu=main
        item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.button?.image=NSImage(systemSymbolName:"display",accessibilityDescription:"Turzx Studio")
        item.menu=NSMenu();item.menu?.delegate=self
        let w=NSWindow(contentRect:NSRect(x:0,y:0,width:1020,height:710),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window=w;w.isReleasedWhenClosed=false;w.title="Turzx Studio";w.titleVisibility = .hidden;w.titlebarAppearsTransparent=true;w.appearance=NSAppearance(named:.darkAqua)
        w.contentView=NSHostingView(rootView:Root(m:model));w.contentMinSize=NSSize(width:930,height:660)
        w.center();w.delegate=self;show();model.begin()
    }
    func menuNeedsUpdate(_ menu:NSMenu){
        menu.removeAllItems()
        menu.addItem(withTitle:model.status,action:nil,keyEquivalent:"")
        menu.addItem(.separator())
        for (title,action) in [("Open Turzx Studio",#selector(show)),("Edit layout",#selector(editLayout)),(model.active ? "Stop monitor":"Start monitor",#selector(toggle))]{
            menu.addItem(withTitle:title,action:action,keyEquivalent:"").target=self
        }
        menu.addItem(.separator());menu.addItem(withTitle:"Quit",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
    }
    @objc func show(){NSApp.activate(ignoringOtherApps:true);window.makeKeyAndOrderFront(nil)}
    @objc func editLayout(){show();model.openEditor()}
    @objc func toggle(){if model.active{model.stop()}else{model.start()}}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{show();return true}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{
        if model?.dirty==true && !model.confirm("Quit without saving the layout?","Quit"){return .terminateCancel}
        return .terminateNow
    }
    func applicationWillTerminate(_ note:Notification){model?.finish();if fd>=0{close(fd)}}
}

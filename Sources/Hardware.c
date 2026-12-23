#include <CoreFoundation/CoreFoundation.h>
#include "Hardware.h"
#include <mach/mach.h>
#include <sys/sysctl.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#include <unistd.h>
#include <string.h>
#include <strings.h>

// O acesso aos sensores varia conforme a versão do macOS e o chip.
static void temperatures(Stats *s) {
    typedef CFTypeRef R;
    static R (*create)(CFAllocatorRef), (*services)(R), (*prop)(R,CFStringRef),(*event)(R,int,int,int);
    static void (*match)(R,R);
    static double (*value)(R,int);
    static R client;
    static int tried;
    if(!tried){
        tried=1;
        create=dlsym(RTLD_DEFAULT,"IOHIDEventSystemClientCreate");
        services=dlsym(RTLD_DEFAULT,"IOHIDEventSystemClientCopyServices");
        match=dlsym(RTLD_DEFAULT,"IOHIDEventSystemClientSetMatching");
        prop=dlsym(RTLD_DEFAULT,"IOHIDServiceClientCopyProperty");
        event=dlsym(RTLD_DEFAULT,"IOHIDServiceClientCopyEvent");
        value=dlsym(RTLD_DEFAULT,"IOHIDEventGetFloatValue");
        if(!create||!services||!match||!prop||!event||!value)return;
        client=create(NULL);
        if(!client)return;
        int page=0xff00,usage=5;
        const void *keys[]={CFSTR("PrimaryUsagePage"),CFSTR("PrimaryUsage")};
        const void *vals[]={CFNumberCreate(NULL,kCFNumberIntType,&page),CFNumberCreate(NULL,kCFNumberIntType,&usage)};
        CFDictionaryRef dict=CFDictionaryCreate(NULL,keys,vals,2,&kCFTypeDictionaryKeyCallBacks,&kCFTypeDictionaryValueCallBacks);
        match(client,dict);
        CFRelease(dict);CFRelease(vals[0]);CFRelease(vals[1]);
    }
    if(!client)return;
    CFArrayRef a=services(client);
    if(!a)return;
    for(CFIndex i=0;i<CFArrayGetCount(a);++i){
        R device=CFArrayGetValueAtIndex(a,i);
        CFStringRef n=prop(device,CFSTR("Product"));
        if(!n)continue;
        char name[256]={0};
        if(CFGetTypeID(n)==CFStringGetTypeID())CFStringGetCString(n,name,sizeof(name),kCFStringEncodingUTF8);
        CFRelease(n);
        double *dst=strcasestr(name,"gpu")?&s->gpuTemp:
          (strcasestr(name,"tdie")||strcasestr(name,"tdev")||strcasestr(name,"cpu"))?&s->die:NULL;
        if(!dst) continue;
        R e=event(device,15,0,0);
        if(e){double v=value(e,15<<16); if(v>=10&&v<=120&&v>*dst)*dst=v;CFRelease(e);}
    }
    CFRelease(a);
}
Stats metrics(void){
    Stats s={-1,-1,-1,-1,-1,-1,-1};
    static natural_t prev[CPU_STATE_MAX];static int ready;
    host_cpu_load_info_data_t c;
    mach_msg_type_number_t n=HOST_CPU_LOAD_INFO_COUNT;
    mach_port_t host=mach_host_self();
    if(host_statistics(host,HOST_CPU_LOAD_INFO,(host_info_t)&c,&n)==KERN_SUCCESS){
        double ticks[CPU_STATE_MAX],sum=0;
        for(int i=0;i<CPU_STATE_MAX;i++){ticks[i]=c.cpu_ticks[i]-prev[i];sum+=ticks[i];prev[i]=c.cpu_ticks[i];}
        if(ready&&sum>0){s.user=100*(ticks[CPU_STATE_USER]+ticks[CPU_STATE_NICE])/sum;s.system=100*ticks[CPU_STATE_SYSTEM]/sum;}
        ready=1;
    }
    vm_statistics64_data_t vm;
    n=HOST_VM_INFO64_COUNT;
    if(host_statistics64(host,HOST_VM_INFO64,(host_info64_t)&vm,&n)==KERN_SUCCESS)
        s.mem=((double)vm.internal_page_count+vm.wire_count+vm.compressor_page_count-vm.purgeable_count)*vm_page_size;
    mach_port_deallocate(mach_task_self(),host);
    struct xsw_usage swap;size_t len=sizeof(swap);
    if(!sysctlbyname("vm.swapusage",&swap,&len,NULL,0))s.swap=swap.xsu_total?100.*swap.xsu_used/swap.xsu_total:0;
    io_iterator_t iter;
    if(IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("IOAccelerator"),&iter)==0){
        io_object_t obj;
        while((obj=IOIteratorNext(iter))){
            CFDictionaryRef d=IORegistryEntryCreateCFProperty(obj,CFSTR("PerformanceStatistics"),NULL,0);
            if(d){
                if(CFGetTypeID(d)==CFDictionaryGetTypeID()){
                    CFNumberRef v=CFDictionaryGetValue(d,CFSTR("Device Utilization %"));
                    if(v&&CFGetTypeID(v)==CFNumberGetTypeID())CFNumberGetValue(v,kCFNumberDoubleType,&s.gpu);
                }
                CFRelease(d);
            }
            IOObjectRelease(obj);
        }
        IOObjectRelease(iter);
    }
    temperatures(&s);
    return s;
}

// libusb 1.0, interface CDC de dados. Chamado somente pela fila USB.
typedef struct libusb_context Context;
typedef struct libusb_device_handle USBHandle;
extern int libusb_init(Context **);
extern void libusb_exit(Context *);
extern USBHandle *libusb_open_device_with_vid_pid(Context *,uint16_t,uint16_t);
extern int libusb_get_configuration(USBHandle *,int *);
extern int libusb_set_configuration(USBHandle *,int);
extern int libusb_claim_interface(USBHandle *,int);
extern int libusb_release_interface(USBHandle *,int);
extern void libusb_close(USBHandle *);
extern int libusb_bulk_transfer(USBHandle *,unsigned char,unsigned char *,int,int *,unsigned int);
#include "Direct.h"
static Context *ctx;
static USBHandle *handle;
static int level=-1,claimed;
static int transfer(uint8_t *p,int len){
    if(direct){
        IOReturn code=(*direct)->WritePipeTO(direct,pipeOut,p,len,1500,1500);
        if(code)snprintf(detail,sizeof detail,"IOKit · transfer 0x%08x",code);
        return code?-102:0;
    }
    int done=0;
    int r=libusb_bulk_transfer(handle,3,p,len,&done,1500);
    return r?r:(done==len?0:-100);
}
static int light(int b){
    int x=255*(100-b)/100;
    uint8_t cmd[]={x>>2,(x&3)<<6,0,0,0,110};
    int r=transfer(cmd,6);
    if(!r)level=b;
    return r;
}
void usbStop(void){
    dropDirect();
    if(handle){
        if(claimed)libusb_release_interface(handle,1);
        libusb_close(handle);
    }
    if(ctx)libusb_exit(ctx);
    handle=NULL;ctx=NULL;claimed=0;level=-1;
}
static int openLib(void){
    int r=libusb_init(&ctx);
    if(r){ctx=NULL;return r;}
    handle=libusb_open_device_with_vid_pid(ctx,0x1a86,0x5722);
    if(!handle){usbStop();return -4;}
    int config=0;
    r=libusb_get_configuration(handle,&config);
    if(!r && !config)r=libusb_set_configuration(handle,1);
    if(r){usbStop();return r;}
    r=libusb_claim_interface(handle,1);
    if(r){usbStop();return r;}
    claimed=1;
    snprintf(detail,sizeof detail,"libusb · interface 1 · output 03");
    return 0;
}
int usbConnect(void){
    if(handle||direct)return 0;
    int r=openLib();
#ifndef USB_MOCK
    if(r)r=openDirect(r);
#endif
    return r;
}
int usbStart(int b){
    if(handle||direct)return 0;
    int r=usbConnect();
    if(r)return r;
    uint8_t on[]={0,0,0,0,0,109},portrait[]={0,0,0,0,0,121,100,1,64,1,224};
    if((r=transfer(on,6))||(r=light(b))||(r=transfer(portrait,11)))usbStop();
    return r;
}
void encode565(const uint8_t *rgba,uint8_t *pixels,int count){
    for(int i=0;i<count;i++,rgba+=4){
        uint16_t pix=((rgba[0]&248)<<8)|((rgba[1]&252)<<3)|(rgba[2]>>3);
        *pixels++=pix&255;*pixels++=pix>>8;
    }
}
int usbSend(const uint8_t *rgba,int b){
    if(!handle&&!direct)return -4;
    int r;
    if(level!=b&&(r=light(b)))return r;
    static uint8_t frame[320*480*2];
    encode565(rgba,frame,320*480);
    uint8_t header[]={0,0,319>>6,((319&63)<<2)|(479>>8),479&255,197};
    if((r=transfer(header,6)))return r;
    usleep(20000);
    for(int i=0;i<sizeof(frame);i+=512)if((r=transfer(frame+i,512)))return r;
    return 0;
}

int displayPresent(void){
 io_iterator_t iter=0;
 if(IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("IOUSBHostDevice"),&iter))return -1;
 io_service_t dev;
 int found=0;
 while((dev=IOIteratorNext(iter))){
  found=propertyInt(dev,CFSTR("idVendor"))==0x1a86 && propertyInt(dev,CFSTR("idProduct"))==0x5722;
  IOObjectRelease(dev);
  if(found)break;
 }
 IOObjectRelease(iter);
 return found;
}

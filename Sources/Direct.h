#include <IOKit/IOCFPlugIn.h>
#include <IOKit/usb/IOUSBLib.h>
#include <stdio.h>
static IOUSBInterfaceInterface300 **direct;
static UInt8 pipeOut;
static char detail[256]="Waiting to connect";
const char *usbDetail(void){return detail;}
static void dropDirect(void){
 if(direct){(*direct)->USBInterfaceClose(direct);(*direct)->Release(direct);direct=NULL;}
}
static int propertyInt(io_service_t obj,CFStringRef key){
 CFTypeRef v=IORegistryEntryCreateCFProperty(obj,key,NULL,0);int n=-1;
 if(v){if(CFGetTypeID(v)==CFNumberGetTypeID())CFNumberGetValue(v,kCFNumberIntType,&n);CFRelease(v);}
 return n;
}
static int openDirect(int prior){
 io_iterator_t iter=0;
 IOReturn err=IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("IOUSBHostDevice"),&iter);
 snprintf(detail,sizeof detail,"libusb %d · IOKit 0x%08x · no device",prior,err);
 if(err)return prior;
 int result=prior;io_service_t dev;
 while((dev=IOIteratorNext(iter))){
  if(propertyInt(dev,CFSTR("idVendor"))!=0x1a86||propertyInt(dev,CFSTR("idProduct"))!=0x5722){IOObjectRelease(dev);continue;}
  io_iterator_t children=0;
  err=IORegistryEntryGetChildIterator(dev,kIOServicePlane,&children);
  IOObjectRelease(dev);
  snprintf(detail,sizeof detail,"USB detected · missing interface 1 (0x%08x)",err);
  result=-101;
  if(err)break;
  io_service_t child;
  while((child=IOIteratorNext(children))){
   if(!IOObjectConformsTo(child,"IOUSBHostInterface")||propertyInt(child,CFSTR("bInterfaceNumber"))!=1){IOObjectRelease(child);continue;}
   IOCFPlugInInterface **plugin=NULL;SInt32 score=0;
   err=IOCreatePlugInInterfaceForService(child,kIOUSBInterfaceUserClientTypeID,kIOCFPlugInInterfaceID,&plugin,&score);
   IOObjectRelease(child);
   const char *stage="plugin";
   if(!err && plugin){
    stage="interface";
    err=(*plugin)->QueryInterface(plugin,CFUUIDGetUUIDBytes(kIOUSBInterfaceInterfaceID300),(LPVOID*)&direct);
    (*plugin)->Release(plugin);
    if(!err && direct){
     stage="open";err=(*direct)->USBInterfaceOpen(direct);
     if(!err){
      UInt8 count=0;stage="output 03";err=(*direct)->GetNumEndpoints(direct,&count);
      for(int p=1;p<=count;p++){
       UInt8 dir,num,type,interval;UInt16 size;
       if(!(*direct)->GetPipeProperties(direct,p,&dir,&num,&type,&size,&interval)&&dir==kUSBOut&&num==3&&type==kUSBBulk){
        pipeOut=p;result=0;snprintf(detail,sizeof detail,"IOKit · interface 1 · output 03");break;
       }
      }
      if(result)dropDirect();
     }else{(*direct)->Release(direct);direct=NULL;}
    }
   }
   if(result){
    if(err==kIOReturnExclusiveAccess || prior==-6)result=-6;
    if(err==kIOReturnNotPermitted||err==kIOReturnNotPrivileged)result=-3;
    snprintf(detail,sizeof detail,"USB detected · %s 0x%08x · libusb %d",stage,err,prior);
   }
   break;
  }
  IOObjectRelease(children);break;
 }
 IOObjectRelease(iter);return result;
}
